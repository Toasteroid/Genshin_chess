class_name SaveStore
extends RefCounted
## P1 存档槽位读写（唯一所有者：本类）。
## 一处一个槽位文件：user://saves/slot_<n>.json；写入先写 .tmp 再改名，避免半截文件。

const DIR: String = "user://saves"
## 实例级目录（默认等于 DIR）。测试用独立目录，避免并行套件互相看到对方的槽位。
var dir: String = DIR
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
func clear_all_for_tests() -> void:
	var dir: DirAccess = DirAccess.open(dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if not dir.current_is_dir():
			DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [dir, name]))
		name = dir.get_next()
	dir.list_dir_end()


func _fail(reason: String) -> Dictionary:
	_last_error = reason
	push_error("SaveStore: " + reason)
	return {"ok": false, "reason": reason}
