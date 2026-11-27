extends SceneTree
## UI-06 验收：开火提交（AttackCommit）。
##
## 分两层，避免「单发可能打空」这种伪失败：
##  A. **受控局面**（人工搭棋盘 + DEF=0 的目标 + SHOOT=1）：命中率 100%，可断言必然掉血、必然出事件；
##  B. **3v3 场景**（真实数据）：只断言「能构造、能提交、AP 归零、结算结果与 HP 变化自洽」，
##     不强制要求掉血 —— 一发子弹打空是合法结果（R-08 每发独立判定）。

const EPS: float = 0.0001
var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry = null
var _balance: CombatBalance = null


func _initialize() -> void:
	print("=== 开火提交（UI-06）===")
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_balance = CombatBalance.load_from()
	_test_null_guards()
	_test_controlled_hit()
	_test_scenario_submit()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 0. 参数防护

## 半成品行动绝不许进栈：缺任何必要参数都返回 null。
func _test_null_guards() -> void:
	var grid: GridState = GridState.new()
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, 1.0, 3)
	var target: UnitState = _make_unit(2, UnitState.Side.ENEMY, 1.0, 0)
	var weapon: WeaponState = _registry.create_state("bow_01")
	var rng: DeterministicRng = DeterministicRng.new()
	var events: Array = []
	_check("缺 attacker -> null",
		AttackCommit.build(null, target, weapon, grid, _balance, rng, events) == null)
	_check("缺 defender -> null",
		AttackCommit.build(attacker, null, weapon, grid, _balance, rng, events) == null)
	_check("缺 weapon -> null",
		AttackCommit.build(attacker, target, null, grid, _balance, rng, events) == null)
	_check("缺 grid -> null",
		AttackCommit.build(attacker, target, weapon, null, _balance, rng, events) == null)
	_check("缺 rng -> null（R-34 必须用 session.rng）",
		AttackCommit.build(attacker, target, weapon, grid, _balance, null, events) == null)
	_check("缺 balance -> null",
		AttackCommit.build(attacker, target, weapon, grid, null, rng, events) == null)


# ---------------------------------------------------------------- A. 受控局面

func _test_controlled_hit() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(8, 8))
	for y: int in 8:
		for x: int in 8:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	# 目标 DEF=0 -> 闪避 0 -> 距离 2（<= 4 格必中区）-> 命中率 100%
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, 1.0, 3)
	var target: UnitState = _make_unit(2, UnitState.Side.ENEMY, 1.0, 0)
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(2, Vector2i(3, 1))
	attacker.set_ap(2)
	var weapon: WeaponState = _registry.create_state("bow_01")
	var rng: DeterministicRng = DeterministicRng.new()
	rng.set_seed(2026)
	var events: Array = []

	# 先确认预判确实 100% 命中（否则下面的断言前提不成立）
	var preview: AttackPreview = AttackPreview.compute(attacker, target, weapon, grid, _balance)
	_check("受控局面预判合法", preview.legal)
	_check("受控局面命中率 100%", absf(preview.hit_chance - 1.0) < EPS)

	var attack: AttackAction = AttackCommit.build(
		attacker, target, weapon, grid, _balance, rng, events)
	_check("构造出 AttackAction", attack != null)
	if attack == null:
		return
	_check("代价是「耗尽全部 AP 并结束回合」（R-27）",
		attack.cost.consumes_all and attack.cost.ends_turn)
	_check("普通开火允许结算连击（allow_combo=true，R-10）", attack.allow_combo == true)

	var hp_before: int = target.get_hp()
	attack.step()   # 一次开火 = 一个原子步（R-09）
	_check("结算出结果", attack.result != null)
	_check("目标掉血（%d -> %d）" % [hp_before, target.get_hp()], target.get_hp() < hp_before)
	_check("攻击者 AP 归零（2 -> %d）" % attacker.get_ap(), attacker.get_ap() == 0)
	_check("事件流里有受伤事件", _has_event(events, BattleEvent.Kind.DAMAGE_DEALT))


# ---------------------------------------------------------------- B. 3v3 场景

func _test_scenario_submit() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json("res://data/battles/skirmish_3v3.json", _balance, registry)
	_check("3v3 场景装配成功", scenario != null and not scenario.has_errors())
	if scenario == null or scenario.has_errors():
		return
	var session: BattleSession = scenario.make_session()
	_advance_to_input(session)
	var actor: UnitState = session.current_unit()
	_check("轮到我方单位", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		return
	var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
	var target: UnitState = null
	for candidate: UnitState in scenario.units_of_side(UnitState.Side.ENEMY):
		if AttackPreview.compute(actor, candidate, weapon, scenario.grid, _balance).legal:
			target = candidate
			break
	if target == null:
		# 武器平衡改动后原场景可能没有目标进入射程；把一名敌人移到攻击者相邻空格再测提交链路
		var enemies: Array = scenario.units_of_side(UnitState.Side.ENEMY)
		if not enemies.is_empty():
			var actor_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id)
			var candidates: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			for offset: Vector2i in candidates:
				var cell: Vector2i = actor_cell + offset
				if scenario.grid.is_inside(cell) and scenario.grid.is_terrain_walkable(cell) and scenario.grid.get_occupant(cell) == -1:
					scenario.grid.place_unit(enemies[0].unit_id, cell)
					target = enemies[0]
					break
	_check("本回合至少有一个可开火目标", target != null)
	if target == null:
		return

	var hp_before: int = target.get_hp()
	var attack: AttackAction = AttackCommit.build(
		actor, target, weapon, scenario.grid, _balance,
		session.rng, session.event_sink(), Callable(session, "broadcast_damage_will"))
	_check("场景内构造成功", attack != null)
	if attack == null:
		return
	_check("士气广播已挂上", attack.on_damage.is_valid())
	_check("提交被接受", session.submit(attack))

	var saw_damage: bool = false
	for _i: int in 200:
		var state: int = session.advance()
		for event: BattleEvent in session.drain_events():
			if event.kind == BattleEvent.Kind.DAMAGE_DEALT:
				saw_damage = true
		if state == BattleSession.State.WAITING_INPUT \
				or state == BattleSession.State.BATTLE_OVER:
			break

	_check("结算出结果", attack.result != null)
	_check("攻击者 AP 归零", actor.get_ap() == 0)
	if attack.result != null:
		_check("发数与结果自洽", attack.result.shots_fired >= 1)
		# 命中就掉血 + 有事件；打空就都不发生（R-05：0 伤害不算受伤事件）
		if attack.result.any_hit:
			_check("命中时目标掉血", target.get_hp() < hp_before or not target.is_active())
			_check("命中时有受伤事件", saw_damage)
		else:
			_check("打空时目标血量不变", target.get_hp() == hp_before)
			_check("打空时没有受伤事件", not saw_damage)


# ---------------------------------------------------------------- 工具

func _make_unit(unit_id: int, side: int, shoot: float, defense: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, {
		"level1": {"HP": 90, "SPEED": 5, "SHOOT": shoot, "STRIKE": 0.6, "WILL": 40, "MOTIVE": 100},
		"level2": {"DEF": defense, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0, "ARMOR": 0,
			"SHIELD": 0, "DMGMUL": 0.0, "DMGPLUS": 0},
	})
	return unit


func _has_event(events: Array, kind: int) -> bool:
	for event: BattleEvent in events:
		if event.kind == kind:
			return true
	return false


func _advance_to_input(session: BattleSession) -> bool:
	for _i: int in 400:
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.WAITING_INPUT:
			return true
		if state == BattleSession.State.BATTLE_OVER:
			return false
	return false


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
