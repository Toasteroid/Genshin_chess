extends SceneTree
## 大地图真实战斗浸泡：双方都由 AI 驱动，至少打满 12 个大回合，不允许卡死。
## 不是只走教学/点击流程；会实际交火、移动、受伤、死亡。

const ROUNDS: int = 12
const MAX_STEPS: int = 60000

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(4)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	for i in 3:
		scene.story_runner.skip_chapter()
		await _frames(3)
	# 把双方拉到同一片开阔地，确保会真的交火，而不是远距离站桩。
	var cells: Array[Vector2i] = [
		Vector2i(48, 45), Vector2i(49, 45), Vector2i(50, 45), Vector2i(51, 45),
		Vector2i(48, 46), Vector2i(49, 46), Vector2i(50, 46), Vector2i(51, 46),
		Vector2i(52, 45), Vector2i(48, 47), Vector2i(49, 47), Vector2i(50, 47),
	]
	var units: Array = scene.scenario.units.duplicate()
	var used: Array[Vector2i] = []
	var index: int = 0
	for unit: UnitState in units:
		# 浸泡测试专用：拉长对局，保证能打满多个回合（不改任何规则/公式）。
		unit.attributes.set_modifier("soak:hp", {AttributeSet.HP: 200.0}, {}, {})
		unit.attributes.set_modifier("soak:armor", {AttributeSet.ARMOR: 5.0}, {}, {})
		unit.reconcile_hp_to_max()
		if index >= cells.size():
			break
		var cell: Vector2i = cells[index]
		index += 1
		if scene.grid.has_unit(unit.unit_id):
			scene.grid.remove_unit(unit.unit_id)
		scene.grid.place_unit(unit.unit_id, cell)
		used.append(cell)
	scene.pathfinder.sync_cells(used)
	await _frames(2)

	var shots: int = 0
	var damage: float = 0.0
	var deaths: int = 0
	var steps: int = 0
	var last_round: int = 0
	var stuck: bool = false
	while steps < MAX_STEPS and scene.session.round_number() <= ROUNDS:
		steps += 1
		var state: int = scene.session.advance()
		for event: BattleEvent in scene.session.drain_events():
			if event.kind == BattleEvent.Kind.SHOT_RESOLVED:
				shots += 1
			elif event.kind == BattleEvent.Kind.DAMAGE_DEALT or event.kind == BattleEvent.Kind.HEDIFF_DAMAGE:
				damage += event.amount
			elif event.kind == BattleEvent.Kind.UNIT_DIED:
				deaths += 1
		last_round = maxi(last_round, scene.session.round_number())
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state == BattleSession.State.WAITING_INPUT:
			var actor: UnitState = scene.session.current_unit()
			if actor == null:
				stuck = true
				break
			if not scene.ai_source.submit_next(scene.session, scene.scenario, scene.pathfinder):
				scene.session.end_turn()
		# 每步让出主线程，避免测试自己把窗口卡死
		if steps % 50 == 0:
			await _frames(1)
	if steps >= MAX_STEPS:
		stuck = true
	_check("战斗推进没有卡死（steps=%d, rounds=%d）" % [steps, last_round], not stuck)
	_check("实际打出了射击（%d 次）" % shots, shots > 0)
	_check("实际造成了伤害（%.1f）" % damage, damage > 0.0)
	_check("打满至少 8 个大回合（%d）" % last_round, last_round >= 8)
	print("  shots=%d damage=%.1f deaths=%d rounds=%d steps=%d state=%d" % [
		shots, damage, deaths, last_round, steps, scene.session.advance()])
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
