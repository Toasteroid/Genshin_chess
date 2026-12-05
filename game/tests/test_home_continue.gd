extends SceneTree
## 主页「继续游戏」：直接继续最近一次存档（不用先进存档页）。
##   ① 没有任何存档 -> 走存档页（continue_scene）；
##   ② 有存档 -> 直接进战场，且 BattleRequest 带的是最近那一档的关卡/队伍/快照；
##   ③ 最近一档按 updated_at 选（不是槽位号最大）。

const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const HomeScene = preload("res://scenes/ui/home.tscn")

var _checks: int = 0
var _failures: int = 0
var _dir: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_dir = "user://saves_home_%d" % OS.get_process_id()
	print("=== 主页「继续游戏」快捷继续 ===")
	# 用现成的 autoload（headless 下也存在），把目录指到测试目录
	var service = root.get_node_or_null("Save")
	if service == null:
		service = SaveServiceClass.new()
		service.name = "Save"
		root.add_child(service)
		await process_frame
	service.boot(1, _dir)

	# ① 没有存档
	var home = HomeScene.instantiate()
	root.add_child(home)
	await _frames(3)
	var empty: Dictionary = home.latest_continue()
	_check("没有存档时不快捷继续（%s）" % str(empty.get("ok", false)), not bool(empty.get("ok", false)))
	_check("没有存档时回落到存档页（%s）" % str(home._config.get("continue_scene", "")),
		str(home._config.get("continue_scene", "")).ends_with("saves.tscn"))
	home.queue_free()
	await _frames(2)

	# ② 两个存档：槽 1 较早、槽 3 较新
	var store = SaveStoreClass.new()
	store.dir = _dir
	var older = SaveDataClass.new()
	older.slot = 1
	older.level_id = "fairy_village_01"
	older.map_path = "res://data/maps/fairy_village_01.json"
	older.battle = {"chapter": "wave_1", "units": []}
	older.updated_at = "2026-12-06T00:00:00"
	_check("写旧档", bool(store.save(older).get("ok", false)))
	var newer = SaveDataClass.new()
	newer.slot = 3
	newer.level_id = "fairy_village_01"
	newer.map_path = "res://data/maps/fairy_village_01.json"
	newer.battle = {"chapter": "wave_2", "units": []}
	newer.updated_at = "2026-12-06T09:00:00"
	_check("写新档", bool(store.save(newer).get("ok", false)))

	service.boot(1, _dir)
	_check("最近存档是 3 号（%d）" % service.latest_slot(), service.latest_slot() == 3)

	var home2 = HomeScene.instantiate()
	root.add_child(home2)
	await _frames(3)
	var resumed: Dictionary = home2.latest_continue()
	_check("有存档时快捷继续（槽 %d）" % int(resumed.get("slot", 0)),
		bool(resumed.get("ok", false)) and int(resumed.get("slot", 0)) == 3)
	_check("目标是战场（%s）" % str(resumed.get("scene", "")),
		str(resumed.get("scene", "")).ends_with("battle.tscn"))
	_check("BattleRequest 已带最近一档", BattleRequestClass.has_pending())
	var req: Dictionary = BattleRequestClass.take()
	_check("请求里是 3 号档的快照（章节 %s）" % str((req.get("snapshot", {}) as Dictionary).get("chapter", "")),
		str((req.get("snapshot", {}) as Dictionary).get("chapter", "")) == "wave_2")
	home2.queue_free()
	await _frames(2)

	# ③ 清掉最新那档，最近存档应回到 1 号
	store.delete_slot(3)
	service.boot(1, _dir)
	_check("删掉 3 号档后最近存档变成 1（%d）" % service.latest_slot(), service.latest_slot() == 1)

	# 清测试目录
	var folder: DirAccess = DirAccess.open(_dir)
	if folder != null:
		folder.list_dir_begin()
		var n: String = folder.get_next()
		while n != "":
			if not folder.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [_dir, n]))
			n = folder.get_next()
		folder.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
