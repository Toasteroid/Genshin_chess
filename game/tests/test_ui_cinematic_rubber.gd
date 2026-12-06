extends SceneTree
## 演出「跳过」守卫：章节被跳过/重试时，演出必须收干净。
## 运行：godot --headless --path game -s res://tests/test_ui_cinematic_rubber.gd
##
## 为什么必须有这条：演出会锁玩家输入。如果 SKIP 之后不取消演出、不解锁，
## 玩家就会卡在「演出中不能操作」——比演出没播完严重得多。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 演出跳过守卫 ===")
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	for i: int in 3:
		await process_frame
	scene._story_battle_start()
	for i: int in 4:
		await process_frame

	# 上锁 + 起一段演出（用 wait 长一点，模拟「演出还在跑」）
	scene.set_input_locked(true)
	_check("上锁生效", scene.input_locked)
	var runner: CinematicRunner = CinematicRunner.new()
	runner.setup(scene, scene.grid, scene.scenario, scene._unit_views, scene.pathfinder,
		null, scene.story_host.adapter if scene.story_host != null else null)
	scene.set_running_cinematic(runner)
	runner.run("probe", [{"do": "wait", "seconds": 30.0}])
	await process_frame

	# 跳过章节 -> 场景必须取消演出 + 解锁 + 清撤退区域
	scene.story_runner.skip_chapter()
	for i: int in 6:
		await process_frame
	_check("跳过章节后演出被取消", runner.cancelled)
	_check("跳过章节后输入锁已解除", not scene.input_locked)
	_check("跳过章节后撤退区域被收起", scene.exit_region_cells().is_empty())

	scene.queue_free()
	await process_frame
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
