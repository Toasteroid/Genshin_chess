extends Node
## 存档服务（Autoload 名：Save）——**存档状态的唯一持有者**。
##
## 分工：
##   SaveData      —— 一份存档里有什么（纯数据 + 校验）
##   SaveStore     —— 槽位读写（user://saves/slot_N.json，先写 .tmp 再改名）
##   CampaignProgress —— 通关/解锁（读写槽位的 progress 段）
##   本服务        —— 启动时读档、把「选人 / 战斗自动存 / 通关」串成一条链路
##
## 为什么不直接各处 new SaveStore：
##   存档是全局唯一状态（AGENTS §8.3）。页面各自 new 一个 store 再各写各的，
##   会出现「A 页面写好了、B 页面还拿着旧数据」的半截状态；session 化之后
##   所有入口都只跟本服务打交道。
##
## 失败一律 push_error（不静默），并把最近一次错误留在 last_error。

const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const SaveSearchClass = preload("res://scripts/systems/save/save_search.gd")

## 轮自动存档的最小间隔（秒）。太快会每帧拼快照，太慢丢进度。
const AUTOSAVE_SECONDS: float = 6.0
const DEFAULT_SLOT: int = 1
## headless（测试进程）一律用独立目录：跑套件绝不能覆盖玩家的真存档。
## user:// 在同一台机器上是共享的（编辑器进程和 headless 进程指向同一个目录）。
## 每个 headless 进程再分一个子目录：全量套件是 **8 路并行**，共用同一目录时
## 「tmp -> 覆盖旧档」会互相打架（真机踩到：SaveStore: 覆盖旧档失败）。
## （函数而不是 const：GDScript 的 const 不能跑 OS.get_process_id()）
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
	# 延迟到首次使用再读盘：Autoload 在每个进程（含 173 个测试进程）都会 _ready，
	# 启动时做磁盘 IO 既慢又会在「测试正在写同一个槽位」时互相干扰。
	pass


## 启动/切槽：读槽位。空槽位 = 全新存档（不报错）；坏档 = push_error 后按空档继续。
## 任何入口先 ensure()：没 boot 过就按默认槽位读一次。
func ensure() -> void:
	if store == null:
		boot(DEFAULT_SLOT)


func boot(p_slot: int = DEFAULT_SLOT, p_dir: String = "") -> void:
	slot = maxi(1, p_slot)
	# 只换槽位时不要丢掉当前目录（否则 resume_latest / 存档页切槽位会跳到默认目录去，
	# 读出来的可能是别的档 —— 真机踩过：快捷继续读到的是另一个槽位的内容）
	var keep_dir: String = p_dir
	if keep_dir.is_empty() and store != null:
		keep_dir = store.dir
	store = SaveStoreClass.new()
	if not keep_dir.is_empty():
		store.dir = keep_dir
	elif OS.has_feature("headless"):
		store.dir = headless_dir()
	progress = CampaignProgressClass.new()
	progress.setup(store, slot)
	progress.load_progress()
	data = store.load_slot(slot)
	if data == null:
		data = SaveDataClass.new()
		data.slot = slot
	_last_autosave_ms = 0
	last_error = ""


## 落盘。失败必报错。
func save_now() -> Dictionary:
	ensure()
	# 进度是 CampaignProgress 自己写的，落盘前必须同步进 data，
	# 否则会用旧 progress 把刚写好的通关记录覆盖掉（先红后绿抓到的真 bug）
	if progress != null:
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
		# cell 正常是 Vector2i；从 JSON/脚本传进来时可能是 [x, y]，统一规范成 Vector2i，
		# 否则 SaveData.to_dict() 会在 _party_to_json 里炸（真机验证时踩到过）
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
## 会把「关卡 + 队伍 + 进度 + 当前战斗快照」整份写进目标槽位。
func save_to_slot(p_slot: int, snapshot: Dictionary, display_name: String = "") -> Dictionary:
	ensure()
	var target: int = maxi(1, p_slot)
	data.name = display_name.strip_edges()
	if not snapshot.is_empty():
		data.battle = snapshot.duplicate(true)
	var previous_slot: int = slot
	slot = target
	data.slot = target
	var result: Dictionary = save_now()
	if not bool(result.get("ok", false)):
		# 写失败就回滚内存里的当前槽位，避免下次自动存档写到错的地方
		slot = previous_slot
		data.slot = previous_slot
	return result


## 胜利：清掉战斗快照（关卡留在存档里，方便再打/复盘）。
func clear_battle() -> Dictionary:
	ensure()
	if data.battle.is_empty():
		return {"ok": true, "reason": ""}
	data.battle = {}
	return save_now()


## 记通关 + 解锁（走 CampaignProgress，唯一写入入口），然后落盘。
func mark_cleared(level_id: String, unlocks: Array = []) -> Dictionary:
	ensure()
	if progress == null:
		return {"ok": false, "reason": "存档服务未初始化"}
	var result: Dictionary = progress.mark_cleared(level_id, unlocks)
	if not bool(result.get("ok", false)):
		last_error = str(result.get("reason", ""))
		return result
	if data.battle.is_empty() == false:
		data.battle = {}
	save_now()
	return result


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


## 删除一个槽位。删掉的若正是当前槽位，就按空档重置（不能留旧内存数据继续写回去）。
func delete_slot(p_slot: int) -> Dictionary:
	ensure()
	if not store.delete_slot(p_slot):
		last_error = store.last_error()
		return {"ok": false, "reason": last_error}
	if p_slot == slot:
		data = SaveDataClass.new()
		data.slot = slot
		_last_autosave_ms = 0
	return {"ok": true, "reason": ""}


## 最近一次保存的槽位（按 updated_at 排序，0 = 没有任何存档）。
func latest_slot() -> int:
	ensure()
	var best_slot: int = 0
	var best_stamp: String = ""
	for row: Dictionary in store.list_slots():
		var stamp: String = str(row.get("updated_at", ""))
		if stamp >= best_stamp:
			best_stamp = stamp
			best_slot = int(row.get("slot", 0))
	return best_slot


## 主页「继续游戏」的快捷入口：直接继续最近一次存档。
## 返回 {ok, slot, scene, level_id, map_path, party, snapshot}；scene 是接下来该跳的页面。
func resume_latest() -> Dictionary:
	ensure()
	var target: int = latest_slot()
	if target <= 0:
		return {"ok": false, "reason": "没有存档", "scene": ""}
	boot(target)
	if data == null or data.level_id.is_empty():
		return {"ok": false, "reason": "最近存档没有关卡 id", "scene": ""}
	return {
		"ok": true,
		"slot": target,
		"level_id": data.level_id,
		"map_path": data.map_path,
		"party": (data.party as Array).duplicate(true),
		"snapshot": pending_battle(),
		"scene": "res://scenes/battle/battle.tscn" if has_battle() else "res://scenes/ui/level_select.tscn",
	}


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
