extends SceneTree
## P1 存档契约守卫：存读一致、版本/坏档被拒且有原因、槽位隔离、原子写入。
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 存档契约 ===")
	var store = SaveStoreClass.new()
	store.dir = "user://saves_test_data_%d" % OS.get_process_id()
	store.clear_all_for_tests()

	# 1) round-trip
	var save = SaveDataClass.new()
	save.slot = 1
	save.level_id = "fairy_village_01"
	save.map_path = "res://data/maps/fairy_village_01.json"
	save.seed = 20261126
	_check("加入队伍成员成功", save.add_party_member("alyosha", "sniper_01", Vector2i(10, 20)))
	_check("加入第二个成员成功", save.add_party_member("vodyanitsa", "burst_rifle", Vector2i(12, 20)))
	_check("重复成员被拒", not save.add_party_member("alyosha", "bow_01", Vector2i(1, 1)))
	_check("重复成员留下了原因", save.last_error() != "")
	save.progress["cleared"] = []
	save.battle = {"round": 3, "current_unit": 1}
	var write: Dictionary = store.save(save)
	_check("写入成功", bool(write.get("ok", false)))
	_check("写入后没有残留 .tmp", not FileAccess.file_exists(store.path_of_tmp(1)))

	var loaded = store.load_slot(1)
	_check("读档成功", loaded != null)
	if loaded != null:
		_check("等级/地图/seed 一致", loaded.level_id == save.level_id and loaded.map_path == save.map_path and loaded.seed == save.seed)
		_check("队伍一致（2 人、武器、坐标）", loaded.party.size() == 2 and loaded.party[0]["config"] == "alyosha"
			and loaded.party[0]["main_weapon"] == "sniper_01" and loaded.party[0]["cell"] == Vector2i(10, 20))
		_check("战斗快照保留", int(loaded.battle.get("round", 0)) == 3)
		_check("读档无错误", loaded.errors.is_empty())

	# 2) 槽位隔离
	var other = SaveDataClass.new()
	other.slot = 2
	other.level_id = "other_level"
	_check("写第二个槽", bool(store.save(other).get("ok", false)))
	_check("槽位隔离（1 号仍是原关卡）", store.load_slot(1).level_id == "fairy_village_01")
	var slots: Array = store.list_slots()
	_check("列出槽位（2 个）", slots.size() == 2)

	# 3) 版本不匹配被拒且给出原因
	var bad = SaveDataClass.new()
	bad.slot = 3
	bad.level_id = "x"
	var raw: Dictionary = bad.to_dict()
	raw["version"] = 999
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store.path_of(3).get_base_dir()))
	var file: FileAccess = FileAccess.open(store.path_of(3), FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	var rejected = store.load_slot(3)
	_check("版本不匹配被拒（返回 null）", rejected == null)
	_check("版本不匹配留下了原因", store.last_error().contains("版本"))

	# 4) 坏 JSON 被拒
	var broken: FileAccess = FileAccess.open(store.path_of(4), FileAccess.WRITE)
	broken.store_string("{ 这不是 json")
	broken.close()
	var broken_loaded = store.load_slot(4)
	_check("坏档被拒", broken_loaded == null)
	_check("坏档留下了原因", store.last_error() != "")

	# 5) 删除
	_check("删除槽位成功", store.delete_slot(4))
	_check("删除后不存在", not FileAccess.file_exists(store.path_of(4)))
	store.clear_all_for_tests()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
