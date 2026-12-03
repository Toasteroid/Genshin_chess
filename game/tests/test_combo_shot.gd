extends SceneTree
## T-106（后半）：连击（R-10）的完整验收。
##
## 规则原文：命中后**立刻**获得 1 次不耗 AP 的主武器射击机会，玩家**手动选目标**，
## 消耗弹药、不结束回合、**不能循环触发**；监视射击不触发；**弹药耗尽时不触发**。
##
## 覆盖：
##   ① R-10「弹药耗尽时不触发」（打完这一枪弹匣空了就不欠）
##   ② 命中且还有弹药 -> AttackAction 给单位记一次欠账（状态归 UnitState）
##   ③ ComboShotAction：0 AP、不结束回合、消耗弹药、用掉欠账、**不能再引发一次连击**
##   ④ 没有欠账时连击行动被拒绝，且不产生任何副作用
##   ⑤ 有欠账时 UnitTurnAction 不结束回合（AP=0 也继续等玩家）；结束回合会清掉欠账
##   ⑥ AI 在 AP=0 但有欠账时优先打连击（先于 AP 检查）
##   ⑦ 欠账进存档（to_dict / load_from_dict 往返）

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const ComboShotAction = preload("res://scripts/core/combo_shot_action.gd")
const UnitTurnAction = preload("res://scripts/core/unit_turn_action.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== T-106 连击（R-10）===")
	_balance = CombatBalance.load_from()
	_check("平衡参数加载", _balance != null)
	_weapons = WeaponRegistry.new()
	_check("武器表加载", _weapons.load_all())
	_test_ammo_exhausted_no_combo()
	_test_combo_granted()
	_test_combo_shot()
	_test_no_pending_rejected()
	_test_skill_bar_hint()
	_test_combo_fire_at_zero_ap()
	await _test_scene_combo_fire()
	_test_turn_stays_open()
	_test_ai_prioritises_combo()
	_test_serialization()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① R-10 弹药
func _test_ammo_exhausted_no_combo() -> void:
	var world: Dictionary = _world(1)
	var action: AttackAction = world["action"] as AttackAction
	_run(action)
	_check("弹匣只剩 1 发时打完 -> 弹匣空", (world["weapon"] as WeaponState).available_shots() == 0)
	_check("R-10：弹药耗尽时不触发连击", not action.result.combo_available)
	_check("没有欠账", not (world["attacker"] as UnitState).has_combo_shot())


# ---------------------------------------------------------------- ② 批准欠账
func _test_combo_granted() -> void:
	var world: Dictionary = _world(2)
	var action: AttackAction = world["action"] as AttackAction
	_run(action)
	var attacker: UnitState = world["attacker"] as UnitState
	_check("命中 + 有剩余弹药 + 武器带连击特效 -> combo_available", action.result.combo_available)
	_check("单位被记一次欠账", attacker.has_combo_shot() and attacker.pending_combo_shots() == 1)
	_check("主武器开火仍然耗光 AP（R-27）", attacker.get_ap() == 0)


# ---------------------------------------------------------------- ③ 连击射击
func _test_combo_shot() -> void:
	var world: Dictionary = _world(2)
	var action: AttackAction = world["action"] as AttackAction
	_run(action)
	var attacker: UnitState = world["attacker"] as UnitState
	var defender: UnitState = world["defender"] as UnitState
	var weapon: WeaponState = world["weapon"] as WeaponState
	var grid: GridState = world["grid"] as GridState
	var hp_before: int = defender.get_hp()
	var ammo_before: int = weapon.ammo   # 注意：available_shots() 是「一次齐射能打几发」，不是剩余弹药
	_check("前置：欠一次连击", attacker.has_combo_shot())
	
	var combo_events: Array = []
	var combo: ComboShotAction = ComboShotAction.build(
		attacker, defender, weapon,
		grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id),
		false, Callable(grid, "cell_kind_at"), _balance, Rng.new(99), combo_events)
	_check("连击行动构造成功", combo != null)
	_check("内层代价是 0 AP、不结束回合、不收全部 AP",
		combo.inner.cost.ap == 0 and not combo.inner.cost.ends_turn \
		and not combo.inner.cost.consumes_all)
	_run(combo)
	_check("连击打出去了（目标掉血 / 失能）", defender.get_hp() < hp_before or not defender.is_active())
	_check("AP 仍然是 0（连击不耗 AP）", attacker.get_ap() == 0)
	_check("弹药按发消耗（%d -> %d）" % [ammo_before, weapon.available_shots()],
		weapon.available_shots() == ammo_before - 1)
	_check("欠账用掉了", not attacker.has_combo_shot())
	_check("不能循环触发：这一枪打完不再欠", attacker.pending_combo_shots() == 0)
	var shot_events: int = 0
	for event: BattleEvent in combo_events:
		if event.kind == BattleEvent.Kind.SHOT_RESOLVED:
			shot_events += 1
	_check("连击也按发发事件（逐发跳字同样生效，实际 %d 条）" % shot_events, shot_events >= 1)


# ---------------------------------------------------------------- ④ 无欠账被拒
func _test_no_pending_rejected() -> void:
	var world: Dictionary = _world(2)
	var attacker: UnitState = world["attacker"] as UnitState
	var defender: UnitState = world["defender"] as UnitState
	var weapon: WeaponState = world["weapon"] as WeaponState
	var grid: GridState = world["grid"] as GridState
	var events: Array = []
	var combo: ComboShotAction = ComboShotAction.build(
		attacker, defender, weapon,
		grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id),
		false, Callable(grid, "cell_kind_at"), _balance, Rng.new(7), events)
	var hp_before: int = defender.get_hp()
	var ammo_before: int = weapon.available_shots()
	_run(combo)
	_check("没有欠账时连击被拒绝", combo.is_finished())
	_check("拒绝原因写清楚了", _has_reject(events, "no_combo_shot"))
	_check("拒绝了就不会掉血", defender.get_hp() == hp_before)
	_check("拒绝了就不会消耗弹药", weapon.available_shots() == ammo_before)


# ---------------------------------------------------------------- ④.5 技能栏
func _test_skill_bar_hint() -> void:
	var world: Dictionary = _world(2)
	var attacker: UnitState = world["attacker"] as UnitState
	var weapon: WeaponState = world["weapon"] as WeaponState
	attacker.set_ap(0)
	var without: Dictionary = SkillCatalog.availability(SkillCatalog.MAIN_FIRE, attacker, weapon, null)
	_check("AP=0 且没有欠账 -> 主武器射击置灰（%s）" % without.reason, not bool(without.enabled))
	attacker.grant_combo_shot()
	var with_combo: Dictionary = SkillCatalog.availability(SkillCatalog.MAIN_FIRE, attacker, weapon, null)
	_check("AP=0 但有欠账 -> 主武器射击可点", bool(with_combo.enabled))
	_check("并且说明原因（%s）" % with_combo.reason, String(with_combo.reason).contains("可连击"))


# ---------------------------------------------------------------- ⑤ 回合不结束
func _test_turn_stays_open() -> void:
	var world: Dictionary = _world(2)
	var attacker: UnitState = world["attacker"] as UnitState
	attacker.set_ap(0)
	var turn: UnitTurnAction = UnitTurnAction.new(attacker)
	_check("AP=0 且没有欠账 -> 不阻塞（自动结束回合）", not turn.needs_external_input())
	attacker.grant_combo_shot()
	_check("AP=0 但有欠账 -> 继续等玩家（R-10 不结束回合）", turn.needs_external_input())
	var context: InterruptContext = turn.step()
	_check("有欠账时 step 不完成任务", context == null and not turn.is_finished())
	attacker.consume_combo_shot()
	turn.step()
	_check("欠账用掉且 AP=0 -> 回合结束", turn.is_finished())

	# 玩家主动结束回合：欠账作废，不能攒到下回合
	var second: UnitState = (world["plain"] as UnitState)
	second.grant_combo_shot()
	var turn2: UnitTurnAction = UnitTurnAction.new(second)
	turn2.request_end_turn()
	turn2.step()
	_check("结束回合后任务完成", turn2.is_finished())
	_check("结束回合把欠账清掉（不能攒）", not second.has_combo_shot())


# ---------------------------------------------------------------- ⑥ AI 优先连击
func _test_ai_prioritises_combo() -> void:
	var world: Dictionary = _world(2)
	var attacker: UnitState = world["attacker"] as UnitState
	var defender: UnitState = world["defender"] as UnitState
	var weapon: WeaponState = world["weapon"] as WeaponState
	var grid: GridState = world["grid"] as GridState
	attacker.set_ap(0)
	attacker.grant_combo_shot()
	var pathfinder: BattlePathfinder = BattlePathfinder.new()
	pathfinder.setup(grid, func(_unit_id: int) -> bool: return true)
	var weights: AiWeights = AiWeights.load_from()
	var decision: AiDecision = AiBrain.decide(
		attacker, grid.get_cell_of(attacker.unit_id), weapon, pathfinder, [defender],
		grid, Callable(grid, "cell_kind_at"), _balance, weights)
	_check("AP=0 但有欠账 -> AI 决定连击（%s）" % AiDecision.kind_name(decision.kind),
		decision.kind == AiDecision.Kind.COMBO)
	_check("连击目标是那个敌人", decision.target_unit_id == defender.unit_id)
	_check("决策原因可读（%s）" % decision.reason, decision.reason == "combo_shot")


# ---------------------------------------------------------------- ⑦ 存档往返
func _test_serialization() -> void:
	var unit: UnitState = _unit(31, UnitState.Side.PLAYER, 40)
	unit.grant_combo_shot()
	var data: Dictionary = unit.to_dict()
	_check("欠账写进存档（%s）" % str(data.get("pending_combo_shots")),
		int(data.get("pending_combo_shots", 0)) == 1)
	var restored: UnitState = _unit(31, UnitState.Side.PLAYER, 40)
	var ok: bool = restored.load_from_dict(data, func(_id: String) -> HediffDefinition: return null)
	_check("存档读回成功", ok)
	_check("读回后仍然欠一次连击", restored.has_combo_shot())


# ---------------------------------------------------------------- 辅助
func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 1.0, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


## 一个「攻击方必中、弹匣给 ammo 发」的最小世界。弓带 combo 特效（bow_01）。
func _world(ammo: int) -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 8))
	for y: int in 8:
		for x: int in 12:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	var attacker: UnitState = _unit(41, UnitState.Side.PLAYER, 40)
	var defender: UnitState = _unit(42, UnitState.Side.ENEMY, 40)
	var plain: UnitState = _unit(43, UnitState.Side.PLAYER, 40)
	var atk_cell: Vector2i = Vector2i(2, 2)
	var def_cell: Vector2i = Vector2i(4, 2)
	grid.place_unit(attacker.unit_id, atk_cell)
	grid.place_unit(defender.unit_id, def_cell)
	var weapon: WeaponState = _weapons.create_state("bow_01")
	weapon.ammo = ammo
	var events: Array = []
	var action: AttackAction = AttackAction.new(
		attacker, defender, weapon, atk_cell, def_cell, false,
		Callable(grid, "cell_kind_at"), _balance, Rng.new(4242), events
	)
	return {
		"action": action, "attacker": attacker, "defender": defender, "plain": plain,
		"weapon": weapon, "grid": grid, "events": events,
	}


func _run(action: BattleAction) -> void:
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		action.step()
		guard += 1


func _has_reject(events: Array, reason: String) -> bool:
	for event: BattleEvent in events:
		if event.text == "rejected:" + reason:
			return true
	return false




## 用户 2026-11-24 报的真 bug：AP 0 + 有连击时，点主武器开火提示「AP 不足」。
## 根因：预览按 ApEconomy.all_remaining()（consumes_all：要求 AP>=1）算代价，
## 而连击那一枪是 0 AP（free_action）。两者不一致 -> 连击永远发不出去。
func _test_combo_fire_at_zero_ap() -> void:
	var world: Dictionary = _world(6)
	var attacker: UnitState = world["attacker"] as UnitState
	var defender: UnitState = world["defender"] as UnitState
	var weapon: WeaponState = world["weapon"] as WeaponState
	var grid: GridState = world["grid"] as GridState
	attacker.set_ap(0)
	attacker.grant_combo_shot()
	var normal: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("AP 0 按普通开火代价 -> 判 AP 不足（%s）" % normal.reject_reason,
		not normal.legal and normal.reject_reason == "no_ap")
	var with_combo: AttackPreview = AttackPreview.compute(
		attacker, defender, weapon, grid, _balance, ApEconomy.free_action())
	_check("AP 0 + 连击代价 -> 预览必须合法（legal=%s reason=%s）" % [
		str(with_combo.legal), with_combo.reject_reason], with_combo.legal)
	_check("预览文本标出这是连击射击", "\n".join(with_combo.describe()).contains("连击"))




## 集成级（真场景）：AP 0 + 欠连击时点主武器开火，**必须真的打出去**。
## 这是用户 2026-11-24 报的那条路径：修前 intents 用 all_remaining() 算代价 -> 判 AP 不足 -> 连击发不出去。
func _test_scene_combo_fire() -> void:
	var packed: PackedScene = load("res://scenes/tests/battle_3v3.tscn")
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	await process_frame
	await process_frame
	# 本用例只测连击开火；薇斯纳的飞行被动会改命中率/AI 决策，开场先落地（飞行另测）
	for unit: UnitState in scene.scenario.units:
		unit.land()
	await scene._advance_until_player_turn()
	var actor: UnitState = scene.session.current_unit()
	_check("场景停在我方回合", actor != null)
	if actor == null:
		scene.queue_free()
		return
	# 造出「AP 0 + 欠一枪」的状态（与主武器打完一枪后的真实状态一致）
	actor.set_ap(0)
	actor.grant_combo_shot()
	scene.selection.pick_unit(actor)
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	# 这里要测的是 **AP 门禁**，几何必须合法：把行动者挪到离敌人 2 格、且无遮挡的位置。
	var enemy: UnitState = null
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var best_dist: int = 9999
	for unit: UnitState in scene.scenario.units:
		if unit.side == actor.side or not unit.is_active():
			continue
		var d: int = BoardMetrics.chebyshev(actor_cell, scene.grid.get_cell_of(unit.unit_id))
		if d < best_dist:
			best_dist = d
			enemy = unit
	_check("找到一个敌人作为目标", enemy != null)
	if enemy == null:
		scene.queue_free()
		return
	# 找一个「站上去之后这一枪几何合法」的空格（覆盖格/掩体会挡视线，所以逐格试）
	var original_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var moved_to: Vector2i = Vector2i(-1, -1)
	var size: Vector2i = scene.grid.get_grid_size()
	for y: int in size.y:
		if moved_to.x >= 0:
			break
		for x: int in size.x:
			var c: Vector2i = Vector2i(x, y)
			if scene.grid.get_occupant(c) >= 0:
				continue
			if scene.grid.cell_kind_at(c) != CellKind.Type.OPEN:
				continue
			if not scene.grid.place_unit(actor.unit_id, c):
				continue
			var probe: AttackPreview = AttackPreview.compute(
				actor, enemy, weapon, scene.grid, scene.balance, ApEconomy.free_action())
			if probe.legal:
				moved_to = c
				break
		scene.grid.place_unit(actor.unit_id, original_cell)
	_check("找到一个能让这一枪几何合法的站位（%s）" % str(moved_to), moved_to.x >= 0)
	if moved_to.x < 0:
		scene.queue_free()
		return
	scene.grid.place_unit(actor.unit_id, moved_to)
	var ap_free_preview: AttackPreview = AttackPreview.compute(
		actor, enemy, weapon, scene.grid, scene.balance, ApEconomy.free_action())
	_check("前提：0 AP 代价下这一枪合法（legal=%s reason=%s）" % [
		str(ap_free_preview.legal), ap_free_preview.reject_reason], ap_free_preview.legal)
	var hp_before: int = enemy.get_hp()
	# 兜底：波次可能在上面之后才把飞行单位放进场，开火前再落地一次
	for unit: UnitState in scene.session.units:
		unit.land()
	# 本用例只验「连击那一枪真的发出去了」：把命中率拉满，避免依赖 RNG 序列
	actor.attributes.set_modifier("test:combo_hit", {"SHOOT": 10.0}, {}, {})
	scene.intents.try_attack(enemy, weapon)
	for i: int in 200:
		await process_frame
		if not scene.advance_busy:
			break
	_check("AP 0 + 欠连击：这一枪真的打出去了（目标 HP %d -> %d）" % [hp_before, enemy.get_hp()],
		enemy.get_hp() < hp_before or not enemy.is_active())
	_check("连击欠账被用掉", not actor.has_combo_shot())
	scene.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
