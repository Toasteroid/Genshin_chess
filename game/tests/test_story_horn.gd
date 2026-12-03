extends SceneTree
## 衔接守卫：剧本关开局不刷第一波；剧本 battle_start（号角）后第一波入场；
## 剧本跑完把常规「清空波次 = 胜利」交还。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 号角 → 第一波 衔接 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(4)

	_check("剧本关有流程闸门", scene._story_flow_gate)
	_check("开局没有刷第一波（spawned=%s）" % str(scene.wave_director.spawned if scene.wave_director != null else []),
		scene.wave_director != null and scene.wave_director.spawned.is_empty())
	var enemies_before: int = scene.scenario.units_of_side(UnitState.Side.ENEMY).size()
	_check("开局场上没有敌人（%d）" % enemies_before, enemies_before == 0)

	# 模拟「教学二跑完 → battle_start」
	scene._story_battle_start()
	await _frames(6)
	_check("号角后第一波入场（spawned=%s）" % str(scene.wave_director.spawned), scene.wave_director.spawned.has(1))
	var enemies_after: int = scene.scenario.units_of_side(UnitState.Side.ENEMY).size()
	_check("场上出现敌人（%d）" % enemies_after, enemies_after > 0)
	_check("波次 HUD 出现", scene.hud.wave_bar != null and scene.hud.wave_bar.visible)
	_check("闸门已放行", scene._story_flow_allowed)
	# 幂等：再调一次不会重复刷
	scene._story_battle_start()
	await _frames(2)
	_check("重复 battle_start 不会重复刷波（%d）" % scene.wave_director.spawned.size(), scene.wave_director.spawned.size() == 1)

	# 剧本跑完 → 常规胜负交还
	scene._on_story_finished()
	_check("剧本结束后允许常规判胜", scene.session.victory_enabled)

	scene.queue_free()
	await _frames(1)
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
