class_name SaveStore
extends RefCounted
## P1 存档槽位读写（唯一所有者：本类）。
## 一处一个槽位文件：user://saves/slot_<n>.json；写入先写 .tmp 再改名，避免半截文件。

const DIR: String = "user://saves"
## headless（测试/命令行进程）的默认目录：按 PID 分开。
## 与 SaveService.headless_dir() 同一口径 —— 凡是直接 new 了裸 SaveStore 的代码（尾声场景、测试夹具），
## 跑测试时都不会写进玩家的真存档目录（SAVE_SYSTEM §2 的承诺）。
const HEADLESS_DIR_FORMAT: String = "user://saves_headless_%d"
## 实例级目录（默认等于 DIR；测试/headless 进程默认走 HEADLESS_DIR_FORMAT）。测试可显式覆盖。
var dir: String = DIR


## 测试/无窗口进程判定（**唯一口径**）。
## 2026-12-20 实测：Godot 4.7.2 里 `--headless` 不会让 OS.has_feature("headless") 为 true，
## 旧代码靠它判定导致测试进程全部读写玩家真存档（user://saves），全量门禁每次把玩家进度冲掉。
## 必须同时看 DisplayServer 名称与脚本入口（-s）。
static func is_headless_process() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	if OS.has_feature("headless"):
		return true
	var args: PackedStringArray = OS.get_cmdline_args()
	return args.has("-s") or args.has("--headless")


static func headless_dir() -> String:
	return HEADLESS_DIR_FORMAT % OS.get_process_id()


## 测试进程一律用按 PID 分开的目录；正式游戏仍然是 user://saves。
static func default_dir() -> String:
	return headless_dir() if is_headless_process() else DIR


func _init() -> void:
	dir = default_dir()
## 用 preload 而不是全局 class_name：headless 跑测试时全局类缓存可能还没收录新脚本
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")

var _last_error: String = ""


func path_of(slot: int) -> String:
	return "%s/slot_%d.json" % [dir, slot]


func path_of_tmp(slot: int) -> String:
	return "%s/slot_%d.tmp" % [dir, slot]


func last_error() -> String:
	return _last_error


## 写入一个槽位；失败返回 {ok: false, reason}，并且 push_error（不静默）。
## p_touch_time=false：改名这类操作不该刷新「保存时间」（否则时间排序会跳，玩家找不到自己的档）。
func save(data, p_touch_time: bool = true) -> Dictionary:
	if data == null:
		return _fail("存档对象为空")
	if data.level_id.is_empty():
		return _fail("关卡 id 为空，拒绝写入")
	if p_touch_time:
		data.updated_at = Time.get_datetime_string_from_system()
	var absolute_dir: String = ProjectSettings.globalize_path(dir)
	var mk: Error = DirAccess.make_dir_recursive_absolute(absolute_dir)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		return _fail("建目录失败：%s" % error_string(mk))
	var tmp_path: String = "%s.%d.tmp" % [path_of_tmp(data.slot), Time.get_ticks_usec()]
	var tmp_abs: String = ProjectSettings.globalize_path(tmp_path)
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return _fail("打开临时文件失败：%s" % error_string(FileAccess.get_open_error()))
	file.store_string(JSON.stringify(data.to_dict(), "\t"))
	file.close()
	var final_abs: String = ProjectSettings.globalize_path(path_of(data.slot))
	if FileAccess.file_exists(path_of(data.slot)):
		var removed: Error = DirAccess.remove_absolute(final_abs)
		var retry: int = 0
		while removed != OK and retry < 5:
			retry += 1
			OS.delay_msec(20)
			removed = DirAccess.remove_absolute(final_abs)
		if removed != OK:
			DirAccess.remove_absolute(tmp_abs)
			return _fail("覆盖旧档失败：%s" % error_string(removed))
	var renamed: Error = DirAccess.rename_absolute(tmp_abs, final_abs)
	var rename_retry: int = 0
	while renamed != OK and rename_retry < 5:
		rename_retry += 1
		OS.delay_msec(20)
		renamed = DirAccess.rename_absolute(tmp_abs, final_abs)
	if renamed != OK:
		DirAccess.remove_absolute(tmp_abs)
		return _fail("写入槽位失败：%s" % error_string(renamed))
	_last_error = ""
	return {"ok": true, "reason": "", "path": path_of(data.slot)}


## 读一个槽位；空槽位返回 null 且不报错（属于查询），坏档/版本不符返回 null 且 push_error。
func load_slot(slot: int):
	var path: String = path_of(slot)
	if not FileAccess.file_exists(path):
		_last_error = "槽位 %d 为空" % slot
		return null
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_last_error = "读取槽位 %d 失败：%s" % [slot, error_string(FileAccess.get_open_error())]
		push_error("SaveStore: " + _last_error)
		return null
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_last_error = "槽位 %d 不是合法 JSON" % slot
		push_error("SaveStore: " + _last_error)
		return null
	var data = SaveDataClass.new()
	data.load_from_dict(parsed)
	data.slot = slot
	if not data.is_valid():
		_last_error = "槽位 %d 校验失败：%s" % [slot, "；".join(data.errors)]
		push_error("SaveStore: " + _last_error)
		return null
	_last_error = ""
	return data


## 列出所有非空槽位的摘要（坏档跳过并 push_warning）。
func list_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open(dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if not dir.current_is_dir() and name.begins_with("slot_") and name.ends_with(".json"):
			var slot: int = name.trim_prefix("slot_").trim_suffix(".json").to_int()
			var data = load_slot(slot)
			if data != null:
				var battle: Dictionary = data.battle if data.battle is Dictionary else {}
				out.append({
					"slot": slot,
					"level_id": data.level_id,
					"updated_at": data.updated_at,
					"party_size": data.party.size(),
					"name": str(data.name),
					"chapter": str(battle.get("chapter", "")),
					"has_battle": not battle.is_empty(),
				})
			else:
				push_warning("SaveStore: 跳过坏档 %s（%s）" % [name, _last_error])
		name = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	return out


## 改名：只动 name 字段，保留关卡/快照/保存时间。失败返回 {ok, reason} 并 push_error。
func rename_slot(slot: int, new_name: String) -> Dictionary:
	var data = load_slot(slot)
	if data == null:
		var reason: String = "槽位 %d 读不出来，无法改名：%s" % [slot, _last_error]
		push_error("SaveStore: " + reason)
		return {"ok": false, "reason": reason}
	data.name = new_name.strip_edges()
	return save(data, false)


func delete_slot(slot: int) -> bool:
	if not FileAccess.file_exists(path_of(slot)):
		_last_error = "槽位 %d 不存在" % slot
		push_warning("SaveStore: " + _last_error)
		return false
	var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path_of(slot)))
	if err != OK:
		_last_error = "删除槽位 %d 失败：%s" % [slot, error_string(err)]
		push_error("SaveStore: " + _last_error)
		return false
	_last_error = ""
	return true


## 只给测试用：清空存档目录。
## 2026-12-07 修：旧实现用局部变量遮蔽了成员 `dir`（字符串路径），于是 `"%s/%s" % [dir, name]` 把
## **DirAccess 对象**拼进路径 —— 删除永远失败且**不报错**。后果：残留的 `slot_N.json` 在 PID 被复用
## （Windows 会复用）时让下一条测试的「初始进度可读（空）」随机变红（全量 8 路并行实测抓到一次）。
func clear_all_for_tests() -> void:
	var dir_path: String = dir
	var handle: DirAccess = DirAccess.open(dir_path)
	if handle == null:
		return
	handle.list_dir_begin()
	var name: String = handle.get_next()
	while not name.is_empty():
		if not handle.current_is_dir():
			var err: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path("%s/%s" % [dir_path, name]))
			if err != OK:
				push_warning("SaveStore: 清理测试槽位失败 %s（%s）" % [name, error_string(err)])
		name = handle.get_next()
	handle.list_dir_end()


func _fail(reason: String) -> Dictionary:
	_last_error = reason
	push_error("SaveStore: " + reason)
	return {"ok": false, "reason": reason}
