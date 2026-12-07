extends SceneTree
## 主页「继续游戏」的口径（用户 2026-12-06）：
##   点「继续游戏」**永远进存档页面**，由玩家自己挑档；
##   禁止「有存档就直接读最近一次」（那是未经确认的越权行为，已撤销）。
## 运行：godot --headless --path game -s res://tests/test_home_continue.gd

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
	print("=== 主页「继续游戏」= 存档页 ===")
	var service = root.get_node_or_null("Save")
	if service == null:
		service = SaveServiceClass.new()
		service.name = "Save"
		root.add_child(service)
		await process_frame
	service.boot(1, _dir)
	service.store.clear_all_for_tests()

	# 写两个档（槽 1 较旧、槽 3 较新）：用来证明「有存档也不会直接读」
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

	var home = HomeScene.instantiate()
	root.add_child(home)
	await _frames(3)
	_check("主页配置了存档页（%s）" % str(home._config.get("continue_scene", "")),
		str(home._config.get("continue_scene", "")).ends_with("saves.tscn"))
	_check("主页不再持有「快捷继续」入口（latest_continue 已删除）", not home.has_method("latest_continue"))
	_check("存档服务不再提供 resume_latest（已删除）", not service.has_method("resume_latest"))

	# 真实入口：点「继续游戏」→ 必须进存档页，不许带任何战斗请求
	var drained: Dictionary = BattleRequestClass.take()   # 先排空（没有就是 {}）
	home._on_menu_pressed("continue")
	await _frames(4)
	var scene_now: Node = current_scene
	var scene_path: String = ""
	if scene_now != null:
		scene_path = str(scene_now.scene_file_path)
	_check("点继续游戏后进入存档页（当前场景=%s）" % scene_path, scene_path.ends_with("saves.tscn"))
	_check("没有偷偷设置战斗请求（pending=%s）" % str(BattleRequestClass.has_pending()),
		not BattleRequestClass.has_pending())

	# 两个档都在存档页可列（玩家自己挑）
	var rows: Array = service.list_slots()
	_check("存档页能列出两个档（%d）" % rows.size(), rows.size() >= 2)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
