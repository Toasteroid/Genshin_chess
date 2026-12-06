extends SceneTree
## AI 站位评估的性能守卫（用户 2026-12-05：敌人一行动游戏就特别卡）。
##
## 事故根因：评估 stage-2 对**每个**「可达格 × 目标」都跑完整弹道预判
## （AttackResolver.preview_volley ≈ 2ms），真机实测 71 格 × 3 目标 = 213 次里
## 0 次在射程内 —— 全是白算，单次评估 475ms，于是每个敌人行动都卡一下。
## 修法：先用射程粗筛。本套件把上限钉住，防止回退。
##
## 运行：godot --headless --path game -s res://tests/test_ai_eval_perf.gd

const EVAL_BUDGET_MS: int = 150
const DECIDE_BUDGET_MS: int = 300

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== AI 评估性能守卫 ===")
	_run.call_deferred()


func _run() -> void:
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	scene.auto_advance = false
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(6)
	while scene.story_runner.current_chapter() != "wave_1":
		scene.story_runner.skip_chapter()
		await _frames(1)
	await _frames(4)
	scene.session.turn_manager.begin_round()
	await _frames(1)

	var unit: UnitState = null
	for u: UnitState in scene.scenario.units:
		if u.side == UnitState.Side.ENEMY and u.is_active():
			unit = u
			break
	_check("拿到一个敌人用于计时", unit != null)
	if unit == null:
		_finish(scene)
		return
	var cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
	var weapon: WeaponState = scene.scenario.main_weapon_of(unit.unit_id)
	var weights: AiWeights = scene.scenario.ai_weights_of(unit.unit_id)
	var targets: Array = []
	var allies: Array = []
	for u: UnitState in scene.scenario.units:
		if not u.is_active():
			continue
		if u.side == unit.side:
			allies.append(u)
		else:
			targets.append(u)

	var slots: Array = TacticalPosition.gather(unit, cell, scene.pathfinder, scene.grid,
		unit.attributes.get_final_int(AttributeSet.SPEED))
	var ctx: AiEvalContext = AiEvalContext.make(unit, cell, weapon, targets, scene.grid,
		Callable(scene.grid, "cell_kind_at"), scene.balance, weights)
	var t: int = Time.get_ticks_usec()
	TacticalPosition.evaluate(slots, ctx)
	var evaluate_ms: int = (Time.get_ticks_usec() - t) / 1000
	_check("evaluate 一次 %d ms ≤ %d（不可达格 %d 个）" % [evaluate_ms, EVAL_BUDGET_MS, slots.size()],
		evaluate_ms <= EVAL_BUDGET_MS)

	t = Time.get_ticks_usec()
	TacticalAi.decide(unit, cell, weapon, scene.pathfinder, targets, scene.grid,
		Callable(scene.grid, "cell_kind_at"), scene.balance, weights, allies)
	var decide_ms: int = (Time.get_ticks_usec() - t) / 1000
	_check("decide 一次 %d ms ≤ %d" % [decide_ms, DECIDE_BUDGET_MS], decide_ms <= DECIDE_BUDGET_MS)

	# 意图图标（每回合给所有敌人算一次）也不能爆：一次就是一次 decide
	t = Time.get_ticks_usec()
	EnemyIntent.of_unit(unit, scene.scenario, scene.session, scene.pathfinder, scene.balance,
		scene._preview_inputs_of(unit))
	var icon_ms: int = (Time.get_ticks_usec() - t) / 1000
	_check("意图图标一次 %d ms ≤ %d" % [icon_ms, DECIDE_BUDGET_MS], icon_ms <= DECIDE_BUDGET_MS)

	_finish(scene)


func _finish(scene) -> void:
	scene.queue_free()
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
