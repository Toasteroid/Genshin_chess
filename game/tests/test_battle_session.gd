extends SceneTree
## BattleSession 端到端自测（B 方案：表现层驱动、逻辑层不 await）。
## 运行：godot --headless --path game -s res://tests/test_battle_session.gd
##
## 覆盖：
##   1. 大回合推进 + 三阶段栈动作（TurnStart / UnitTurn / TurnEnd）
##   2. advance() 在 UnitTurnAction 处阻塞并返回 WAITING_INPUT
##   3. 提交开火 -> 伤害 + AP 归零 + 自动结束回合 + 轮到下一位
##   4. 监视插队：敌人移动进入 LoS 时，我方在敌方回合内开火
##   5. 等待技能改变行动轴
##   6. 敌方全灭 -> BATTLE_OVER(victory)
##   7. 阵地事件流（ROUND_START / TURN_START / DAMAGE / TURN_END）

const Session = preload("res://scripts/core/battle_session.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const AttackAction = preload("res://scripts/core/attack_action.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const WillBroadcaster = preload("res://scripts/core/will_broadcaster.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const Event = preload("res://scripts/core/battle_event.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== Genshin_Chess BattleSession 端到端自测 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_check("武器表加载", _weapons.load_all())

	_test_basic_flow()
	_test_attack_and_turn_advance()
	_test_wait_skill()
	_test_overwatch_interrupt()
	_test_victory()
	_test_will_broadcast()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_motive: float, p_hp: int, p_shoot: float = 0.99, p_will: float = 40.0) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {
			"HP": p_hp, "MOTIVE": p_motive, "WILL": p_will,
			"SHOOT": p_shoot, "STRIKE": 0.5, "SPEED": 5,
		},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
		"reactions": ["overwatch"],
	})
	return unit


func _lookup(units: Array) -> Callable:
	return func(id: int) -> UnitState:
		for u: UnitState in units:
			if u.unit_id == id:
				return u
		return null


func _make_session(units: Array, seed_value: int = 20240601) -> Session:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	for u: UnitState in units:
		grid.place_unit(u.unit_id, grid.get_cell_of(u.unit_id))

	var session: Session = Session.new()
	session.setup(grid, units, _balance, Rng.new(seed_value))
	# 结束条件是关卡数据的一部分（clear 段）；裸会话要显式给一份，否则不会自动结束
	session.set_clear(LevelClearRule.from_data({"type": "annihilation"}))
	return session


func _event_kinds(events: Array) -> Array:
	var out: Array = []
	for event: BattleEvent in events:
		out.append(BattleEvent.kind_name(event.kind))
	return out


# ---------------------------------------------------------------- 基本流程

func _test_basic_flow() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0, 50)
	var e1: UnitState = _unit(3, UnitState.Side.ENEMY, 110.0, 40)
	var e2: UnitState = _unit(4, UnitState.Side.ENEMY, 90.0, 40)

	var units: Array = [a, b, e1, e2]
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(2, Vector2i(1, 8))
	grid.place_unit(3, Vector2i(10, 5))
	grid.place_unit(4, Vector2i(10, 8))

	var session: Session = Session.new()
	session.setup(grid, units, _balance, Rng.new(20240601))
	session.begin()

	var state: int = session.advance()
	_check("推进后在单位回合处阻塞", state == Session.State.WAITING_INPUT)
	_check("当前行动者是最快的人（u1, MOTIVE 120）", session.current_unit().unit_id == 1)

	var kinds: Array = _event_kinds(session.peek_events())
	_check("发出了 ROUND_START：%s" % str(kinds), kinds.has("ROUND_START"))
	_check("发出了 TURN_START", kinds.has("TURN_START"))

	# 结束回合 -> 轮到 MOTIVE 110 的 u3
	session.end_turn()
	var s2: int = session.advance()
	_check("推进后再次阻塞", s2 == Session.State.WAITING_INPUT)
	_check("轮到敌方 u3（MOTIVE 110）", session.current_unit().unit_id == 3)


# ---------------------------------------------------------------- 开火 + 自动结束回合

func _test_attack_and_turn_advance() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60)
	var e1: UnitState = _unit(3, UnitState.Side.ENEMY, 110.0, 40)

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(3, Vector2i(5, 5))

	var session: Session = Session.new()
	session.setup(grid, [a, e1], _balance, Rng.new(777))
	session.begin()
	session.advance()

	_check("开火前 A 有 2 AP", a.get_ap() == 2)
	var weapon: WeaponState = _weapons.create_state("bow_01")
	var attack: AttackAction = AttackAction.new(
		a, e1, weapon,
		Vector2i(1, 5), Vector2i(5, 5), false,
		Callable(grid, "cell_kind_at"), _balance, session.rng, session.event_sink()
	)
	attack.on_damage = session.broadcast_damage_will
	_check("提交开火成功", session.submit(attack))

	session.advance()

	_check("敌人受到了伤害（HP < 40）", e1.get_hp() < 40)
	_check("A 的 AP 已耗尽", a.get_ap() == 0)
	_check("弹药已消耗", weapon.ammo == weapon.definition.ammo_cap - 1)
	# R-10：弓带连击特效、且弹匣还有子弹 -> 打中后欠一次免费射击，**回合不结束**
	_check("A 欠一次连击", a.has_combo_shot())
	_check("有欠账时回合不结束（仍在等 A 行动）", session.current_unit().unit_id == 1)

	# 把欠下的那一枪打掉（0 AP、不结束回合），之后才轮到敌方
	var combo: ComboShotAction = ComboShotAction.build(
		a, e1, weapon, Vector2i(1, 5), Vector2i(5, 5), false,
		Callable(grid, "cell_kind_at"), _balance, session.rng, session.event_sink())
	combo.set_on_damage(session.broadcast_damage_will)
	_check("提交连击射击成功", session.submit(combo))
	session.advance()
	_check("连击用掉后欠账清零（不循环）", not a.has_combo_shot())
	_check("连击之后 A 的回合才结束，轮到敌方", session.current_unit().unit_id == 3)

	var kinds: Array = _event_kinds(session.peek_events())
	_check("事件流含 DAMAGE：%s" % str(kinds), kinds.has("DAMAGE"))
	_check("事件流含 TURN_END", kinds.has("TURN_END"))


# ---------------------------------------------------------------- 等待

func _test_wait_skill() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0, 50)
	# 必须有一个敌人，否则开局立刻满足「敌方全灭」判定
	var e: UnitState = _unit(3, UnitState.Side.ENEMY, 10.0, 50)

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(2, Vector2i(1, 8))
	grid.place_unit(3, Vector2i(15, 15))

	var session: Session = Session.new()
	session.setup(grid, [a, b, e], _balance, Rng.new(3))
	session.begin()
	session.advance()
	_check("先轮到 u1", session.current_unit().unit_id == 1)

	_check("u1 使用等待", session.wait_current())
	_check("等待不花 AP", a.get_ap() == 2)
	session.advance()
	_check("等待后轮到 u2", session.current_unit().unit_id == 2)

	session.end_turn()
	session.advance()
	_check("随后轮到敌方 u3", session.current_unit().unit_id == 3)

	session.end_turn()
	session.advance()
	_check("u1 在本大回合内被再次轮到", session.current_unit().unit_id == 1)
	_check("u1 的 AP 没有被刷新（等待不白赚 AP）", a.get_ap() == 2)


# ---------------------------------------------------------------- 监视插队

func _test_overwatch_interrupt() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60, 0.99)
	var e1: UnitState = _unit(3, UnitState.Side.ENEMY, 110.0, 40)

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(3, Vector2i(12, 5))

	var units: Array = [a, e1]
	var session: Session = Session.new()
	session.setup(grid, units, _balance, Rng.new(4242))
	var lookup: Callable = _lookup(units)
	session.begin()
	session.advance()
	_check("先轮到 A", session.current_unit().unit_id == 1)

	# A 开启监视（消耗全部 AP、结束回合）
	var bow: WeaponState = _weapons.create_state("bow_01")
	var reactions: ReactionRegistry = ReactionRegistry.new().setup(grid, _balance, session.rng, lookup)
	_check("反应表加载", reactions.load_all())
	var overwatch_action = OverwatchModule.OverwatchAction.new(
		a, bow, grid, _balance, session.rng, lookup,
		session.register_reaction, session.event_sink(), reactions
	)
	_check("提交监视成功", session.submit(overwatch_action))
	session.advance()

	_check("A 已进入监视状态", a.is_on_overwatch())
	_check("A 的 AP 已耗尽", a.get_ap() == 0)
	_check("轮到敌方 E1", session.current_unit().unit_id == 3)
	_check("A 的监视并非在拦路之前的空档", bow.ammo == bow.definition.ammo_cap)

	# E1 朝 A 移动，进入射程 -> 触发监视
	var path: Array[Vector2i] = [Vector2i(10, 5), Vector2i(8, 5), Vector2i(6, 5)]
	var on_enter: Callable = func(u: int, c: Vector2i) -> void:
		grid.place_unit(u, c)
	var is_alive: Callable = func(u: int) -> bool:
		return (lookup.call(u) as UnitState).is_active()

	var move: MoveAction = MoveAction.new(3, path, on_enter, is_alive, 110.0)
	_check("提交移动成功", session.submit(move))
	session.advance()

	_check("监视在敌方回合内触发了开火（监视状态已清除）", not a.is_on_overwatch())
	_check("监视开火消耗了弹药：剩余 %d" % bow.ammo, bow.ammo == bow.definition.ammo_cap - 1)
	_check("弹药与 AP 是两套资源，A 的 AP 仍未回涨", a.get_ap() == 0)
	print("    [监视] 敌人剩余 HP = %d，位置 = %s" % [e1.get_hp(), str(grid.get_cell_of(3))])


# ---------------------------------------------------------------- 胜负

func _test_victory() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60)
	var e1: UnitState = _unit(3, UnitState.Side.ENEMY, 110.0, 5)

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(3, Vector2i(4, 5))

	var session: Session = Session.new()
	session.setup(grid, [a, e1], _balance, Rng.new(555))
	session.set_clear(LevelClearRule.from_data({"type": "annihilation"}))
	session.begin()
	session.advance()

	var weapon: WeaponState = _weapons.create_state("sniper_01")
	var attack: AttackAction = AttackAction.new(
		a, e1, weapon,
		Vector2i(1, 5), Vector2i(4, 5), false,
		Callable(grid, "cell_kind_at"), _balance, session.rng, session.event_sink()
	)
	session.submit(attack)
	var state: int = session.advance()

	_check("敌人已阵亡", e1.is_dead())
	_check("战斗结束", session.is_over())
	_check("结果是胜利", session.over_text() == "victory")
	var kinds: Array = _event_kinds(session.peek_events())
	_check("事件流含 DIED", kinds.has("DIED"))
	_check("事件流含 BATTLE_OVER", kinds.has("BATTLE_OVER"))

	# 波次待刷时不许判胜（妖精村第 1 波要等进入战斗流程，开局场上可能没有敌人）
	var gated: Session = Session.new()
	var p1: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60)
	gated.setup(grid.duplicate_state(), [p1], _balance, Rng.new(777))
	gated.set_clear(LevelClearRule.from_data({"type": "annihilation"}))
	gated.set_pending_spawns(3)
	gated.begin()
	gated.advance()
	_check("有 3 波待刷时：没有敌人也不判胜（state=%d）" % gated.state(), not gated.is_over())
	gated.set_pending_spawns(0)
	gated.advance()
	_check("待刷清零且无敌人 → 判胜", gated.is_over() and gated.over_text() == "victory")
	gated.set_pending_spawns(-5)
	_check("待刷数被夹到 0（负数不生效）", gated.get_pending_spawns() == 0)


# ---------------------------------------------------------------- 士气广播

func _test_will_broadcast() -> void:
	var a: UnitState = _unit(1, UnitState.Side.PLAYER, 120.0, 60, 0.99, 40.0)
	var b: UnitState = _unit(2, UnitState.Side.PLAYER, 100.0, 50, 0.99, 40.0)
	var e1: UnitState = _unit(3, UnitState.Side.ENEMY, 110.0, 40)

	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 20))
	grid.place_unit(1, Vector2i(1, 5))
	grid.place_unit(2, Vector2i(1, 7))
	grid.place_unit(3, Vector2i(6, 5))

	var units: Array = [a, b, e1]

	# A 受伤 -> 有视线的队友 B 掉 1 点意志
	var witnesses: Array = WillBroadcaster.witnesses_of(a, units, grid, _balance.will_witness_range)
	_check("A 受伤时的目击者是 B", witnesses.size() == 1 and (witnesses[0] as UnitState).unit_id == 2)

	var before: float = b.get_will()
	var changes: Array = WillBroadcaster.broadcast(
		a, units, grid, -1.0, _balance.will_witness_range
	)
	_check("B 的意志 -1", is_equal_approx(b.get_will(), before - 1.0) and changes.size() == 1)

	# 目击者自己不会因为自己受伤掉意志
	var self_witness: Array = WillBroadcaster.witnesses_of(b, units, grid, _balance.will_witness_range)
	var contains_self: bool = false
	for w: UnitState in self_witness:
		if w.unit_id == b.unit_id:
			contains_self = true
	_check("自己不是自己的目击者", not contains_self)

	# 视线被墙挡住 -> 不是目击者
	var walled: GridState = GridState.new()
	walled.set_grid_size(Vector2i(20, 20))
	walled.place_unit(1, Vector2i(1, 5))
	walled.place_unit(2, Vector2i(1, 7))
	walled.set_cell_kind(Vector2i(1, 6), CellKind.Type.IMPASSABLE_COVER)
	var blocked: Array = WillBroadcaster.witnesses_of(a, units, walled, _balance.will_witness_range)
	_check("视线被挡时 B 不是目击者", blocked.is_empty())

	# 超出 15 格 -> 不是目击者
	var far: GridState = GridState.new()
	far.set_grid_size(Vector2i(30, 30))
	far.place_unit(1, Vector2i(0, 0))
	far.place_unit(2, Vector2i(0, 20))
	var out_of_range: Array = WillBroadcaster.witnesses_of(a, units, far, _balance.will_witness_range)
	_check("超出 15 格时 B 不是目击者", out_of_range.is_empty())


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
