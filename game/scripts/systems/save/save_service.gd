extends Node
## 存档服务（Autoload 名：Save）——**存档状态的唯一持有者**。
##
## 分工：
##   SaveData      —— 一份存档里有什么（纯数据 + 校验）
##   SaveStore     —— 槽位读写（user://saves/slot_N.json，先写 .tmp 再改名）
##   CampaignProgress —— 通关/解锁的内存状态（只读槽位；**不直接写盘**）
##   本服务        —— 唯一落盘者（save_now）：启动/切槽读档、选人/战斗/通关全部走这里。
##
## 唯一真相不变量（AGENTS §15「一个能力 = 一份数据面 + 一个触发者」）：
##   service.slot == data.slot == progress.slot（切槽/开档/删档后必须一致）
##   盘上 progress == progress.cleared/unlocked == data.progress（save_now 同步后写一次）
##   活跃槽指针 active_slot.txt 由本服务写，启动时 boot(0) 读取。
## 以前这里有两个写入口（CampaignProgress.mark_cleared 直接 _store.save + 本服务 save_now），
## 且 CampaignProgress.slot 不会随 save_to_slot 更新 → 槽位切换后 vol2 通关被旧槽位进度覆盖、
## 重启又默认回 1 号槽（用户 2026-12-20 再次报障「vol2 通关经常掉、vol1 从不掉」）。
##
## 失败一律 push_error（不静默），并把最近一次错误留在 last_error。

const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const SaveSearchClass = preload("res://scripts/systems/save/save_search.gd")

## 轮自动存档的最小间隔（秒）。太快会每帧拼快照，太慢丢进度。
const AUTOSAVE_SECONDS: float = 6.0
const DEFAULT_SLOT: int = 1
## 活跃槽位指针文件（与槽位文件同目录；SaveStore.list_slots 只认 slot_*.json，不会把它当存档）。
const ACTIVE_SLOT_FILE: String = "active_slot.txt"
## headless（测试进程）一律用独立目录：跑套件绝不能覆盖玩家的真存档。
static func headless_dir() -> String:
	return "user://saves_headless_%d" % OS.get_process_id()


## 进程退出时清掉本进程的测试存档目录：并行套件会造出成百上千个目录，别在 user:// 里堆垃圾
func _exit_tree() -> void:
	if not OS.has_feature("headless"):
		return
	var dir: String = ProjectSettings.globalize_path(headless_dir())
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file_name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file_name)
	DirAccess.remove_absolute(dir)


var slot: int = DEFAULT_SLOT
var store = null
var data = null
var progress = null
var last_error: String = ""

var _last_autosave_ms: int = 0


func _ready() -> void:
	# 延迟到首次使用再读盘：Autoload 在每个进程（含测试进程）都会 _ready，
	# 启动时做磁盘 IO 既慢又会在「测试正在写同一个槽位」时互相干扰。
	pass


## 当前模式下的默认存档目录（与控制台/正式运行一致）。
func _default_store_dir() -> String:
	if OS.has_feature("headless"):
		return headless_dir()
	return SaveStoreClass.DIR


func _active_slot_path(dir: String) -> String:
	return "%s/%s" % [dir, ACTIVE_SLOT_FILE]


func _read_active_slot(dir: String) -> int:
	var path: String = _active_slot_path(dir)
	if not FileAccess.file_exists(path):
		return DEFAULT_SLOT
	var text: String = FileAccess.get_file_as_string(path).strip_edges()
	if not text.is_valid_int():
		push_warning("Save: 活跃槽位文件内容非法（%s），回退 1 号槽" % text)
		return DEFAULT_SLOT
	var value: int = int(text)
	if value < 1:
		return DEFAULT_SLOT
	return value


func _write_active_slot(dir: String, p_slot: int) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(dir)
	var mk: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		push_warning("Save: 建存档目录失败，活跃槽位没记住：%s" % error_string(mk))
		return
	var file: FileAccess = FileAccess.open(_active_slot_path(dir), FileAccess.WRITE)
	if file == null:
		push_warning("Save: 写活跃槽位失败：%s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(str(maxi(1, p_slot)))
	file.close()


## 启动/切槽：读槽位。空槽位 = 全新存档（不报错）；坏档 = push_error 后按空档继续。
## 任何入口先 ensure()：没 boot 过就按默认目录的**活跃槽位**读一次。
func ensure() -> void:
	if store == null:
		var dir: String = _default_store_dir()
		boot(_read_active_slot(dir), dir)


## 读一个槽位。p_slot <= 0 = 读取上次活跃槽位（重启默认回上次继续的那一档）。
## 显式 p_slot 会更新活跃槽指针；p_dir 为空时沿用当前目录（切槽不换目录）。
func boot(p_slot: int = 0, p_dir: String = "") -> void:
	var keep_dir: String = p_dir
	if keep_dir.is_empty() and store != null:
		keep_dir = store.dir
	var new_store = SaveStoreClass.new()
	if not keep_dir.is_empty():
		new_store.dir = keep_dir
	var resolved_slot: int = p_slot
	if resolved_slot <= 0:
		resolved_slot = _read_active_slot(new_store.dir)
	slot = maxi(1, resolved_slot)
	store = new_store
	progress = CampaignProgressClass.new()
	progress.setup(store, slot)
	progress.load_progress()
	data = store.load_slot(slot)
	if data == null:
		data = SaveDataClass.new()
		data.slot = slot
	else:
		data.slot = slot
	_last_autosave_ms = 0
	last_error = ""
	_write_active_slot(store.dir, slot)


## 落盘（**唯一写槽位入口**）：同步 progress → data.progress，并保证三个槽位号一致。
## 失败必报错；调用方（尤其 mark_cleared）必须检查返回值。
func save_now() -> Dictionary:
	ensure()
	if store == null or data == null or progress == null:
		last_error = "存档服务未初始化"
		push_error("Save: " + last_error)
		return {"ok": false, "reason": last_error}
	# 单一真相不变量：槽位号三处一致；progress 是 cleared/unlocked 的唯一来源。
	progress.bind_slot(slot)
	data.slot = slot
	data.progress = {
		"cleared": progress.cleared.duplicate(),
		"unlocked": progress.unlocked.duplicate(),
	}
	var result: Dictionary = store.save(data)
	if not bool(result.get("ok", false)):
		last_error = str(result.get("reason", ""))
		push_error("Save: 写盘失败：" + last_error)
	return result


## 选人出发：关卡 + 地图 + 种子 + 队伍（清掉上一次的战斗快照）。
func record_party(level_id: String, map_path: String, seed: int,
		party: Array[Dictionary]) -> Dictionary:
	ensure()
	if level_id.is_empty():
		last_error = "关卡 id 为空"
		push_error("Save: " + last_error)
		return {"ok": false, "reason": last_error}
	data.level_id = level_id
	data.map_path = map_path
	data.seed = seed
	data.battle = {}
	data.party.clear()
	for member: Dictionary in party:
		var entry: Dictionary = (member as Dictionary).duplicate(true)
		var raw_cell: Variant = entry.get("cell", Vector2i.ZERO)
		if raw_cell is Array and (raw_cell as Array).size() == 2:
			entry["cell"] = Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1]))
		elif not (raw_cell is Vector2i):
			entry["cell"] = Vector2i.ZERO
		data.party.append(entry)
	return save_now()


## 战斗自动存档：只在有快照且过了间隔才写（由战斗场景每帧调用，内部节流）。
func autosave_battle(snapshot: Dictionary, force: bool = false) -> Dictionary:
	ensure()
	if snapshot.is_empty():
		return {"ok": false, "reason": "快照为空"}
	var now: int = Time.get_ticks_msec()
	if not force and _last_autosave_ms > 0 \
			and now - _last_autosave_ms < int(AUTOSAVE_SECONDS * 1000.0):
		return {"ok": true, "reason": "节流"}
	_last_autosave_ms = now
	data.battle = snapshot.duplicate(true)
	return save_now()


## 保存到指定槽位（关卡内 ESC -> 保存：玩家自己选槽位）。
## 会把「关卡 + 队伍 + 进度 + 当前战斗快照」整份写进目标槽位；
## 目标槽绑定为当前槽（progress.slot 同步），之后自动存档/通关都写回这一格，不串写旧槽。
func save_to_slot(p_slot: int, snapshot: Dictionary, display_name: String = "") -> Dictionary:
	ensure()
	var target: int = maxi(1, p_slot)
	data.name = display_name.strip_edges()
	if not snapshot.is_empty():
		data.battle = snapshot.duplicate(true)
	var previous_slot: int = slot
	var previous_data_slot: int = int(data.slot)
	var previous_progress_slot: int = progress.slot if progress != null else previous_slot
	slot = target
	data.slot = target
	if progress != null:
		progress.bind_slot(target)
	var result: Dictionary = save_now()
	if not bool(result.get("ok", false)):
		# 写失败就回滚三处槽位号，避免下次自动存档写到错的地方
		slot = previous_slot
		data.slot = previous_data_slot
		if progress != null:
			progress.bind_slot(previous_progress_slot)
		return result
	_write_active_slot(store.dir, target)
	return result


## 胜利：清掉战斗快照（关卡留在存档里，方便再打/复盘）。
func clear_battle() -> Dictionary:
	ensure()
	if data.battle.is_empty():
		return {"ok": true, "reason": ""}
	data.battle = {}
	return save_now()


## 记通关 + 解锁（**日志唯一写入口**）：
##   ① CampaignProgress.apply_cleared 只改内存；
##   ② save_now 单次写盘（同步 data.progress，槽位已绑定）；
##   ③ 回读盘验证；失败回滚内存并返回 {ok:false}，不静默。
## 解锁关系只有一份来源：campaign.json 的 next + requires（CampaignProgress.unlocks_after）。
func mark_cleared(level_id: String) -> Dictionary:
	ensure()
	if progress == null or store == null:
		last_error = "存档服务未初始化"
		push_error("Save: " + last_error)
		return {"ok": false, "reason": last_error}
	progress.bind_slot(slot)
	var unlocks: Array = CampaignProgressClass.unlocks_after(level_id)
	var result: Dictionary = progress.apply_cleared(level_id, unlocks)
	if not bool(result.get("ok", false)):
		last_error = str(result.get("reason", ""))
		return result
	if not data.battle.is_empty():
		data.battle = {}
	# 空档/直接进战斗（没有 record_party）时补一个合法 level_id，否则 SaveStore 会拒绝写入；
	# 旧实现是 CampaignProgress.mark_cleared 在它自己加载的 data 上补的，现在只有本服务写盘。
	if data.level_id.is_empty():
		data.level_id = level_id
	var saved: Dictionary = save_now()
	if not bool(saved.get("ok", false)):
		last_error = "通关写盘失败：%s" % str(saved.get("reason", ""))
		push_error("Save: " + last_error)
		progress.load_progress()
		return {"ok": false, "reason": last_error}
	# 写入口自带回读验证（AGENTS §16.2 血律一）：必须能从盘上读回来。
	var persisted = store.load_slot(slot)
	var disk_cleared: Array = []
	if persisted != null and persisted.progress is Dictionary:
		disk_cleared = (persisted.progress as Dictionary).get("cleared", []) as Array
	if persisted == null or not disk_cleared.has(level_id):
		last_error = "通关写入后回读不到：%s" % level_id
		push_error("Save: " + last_error)
		progress.load_progress()
		return {"ok": false, "reason": last_error}
	return {"ok": true, "reason": ""}


## 列出所有槽位摘要（存档页/搜索共用；坏档由 store 跳过并 push_warning）。
func list_slots() -> Array[Dictionary]:
	ensure()
	return store.list_slots()


## 搜索 / 排序槽位摘要（主页「继续游戏」页用）。
## 口径只有一份：SaveSearch（页面直接注入 store 时也用同一个类）。
func search_slots(query: String, sort_by: String = "time") -> Array[Dictionary]:
	return SaveSearchClass.apply(list_slots(), query, sort_by)


## 改名（只改自定义名，不动保存时间/快照）。失败 push_error 并返回错误。
func rename_slot(p_slot: int, new_name: String) -> Dictionary:
	ensure()
	var result: Dictionary = store.rename_slot(p_slot, new_name)
	if not bool(result.get("ok", false)):
		last_error = str(result.get("reason", ""))
		return result
	# 改的正好是当前槽位：同步内存里的名字，避免下次 save_now 用旧名字覆盖回去
	if data != null and p_slot == slot:
		data.name = new_name.strip_edges()
	return result


## 删除一个槽位。删掉的若正是当前槽位，必须把 data/progress 都重置为空档
## （以前只重置 data、progress 留着旧 cleared：下一次写档会把已删进度复活）。
func delete_slot(p_slot: int) -> Dictionary:
	ensure()
	if not store.delete_slot(p_slot):
		last_error = store.last_error()
		return {"ok": false, "reason": last_error}
	if p_slot == slot:
		data = SaveDataClass.new()
		data.slot = slot
		progress = CampaignProgressClass.new()
		progress.setup(store, slot)
		progress.load_progress()
		_last_autosave_ms = 0
		_write_active_slot(store.dir, slot)
	return {"ok": true, "reason": ""}


## 有没有可以「继续」的战斗（有快照 + 有关卡 id）。
func has_battle() -> bool:
	ensure()
	return data != null and not data.battle.is_empty() and not data.level_id.is_empty()


func pending_battle() -> Dictionary:
	ensure()
	if data == null:
		return {}
	return (data.battle as Dictionary).duplicate(true)


func battle_level_id() -> String:
	ensure()
	return "" if data == null else data.level_id


func battle_map_path() -> String:
	ensure()
	return "" if data == null else data.map_path


func battle_party() -> Array:
	ensure()
	return [] if data == null else (data.party as Array).duplicate(true)


func is_cleared(level_id: String) -> bool:
	ensure()
	return progress != null and progress.is_cleared(level_id)


func last_error_text() -> String:
	return last_error
