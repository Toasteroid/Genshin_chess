extends SceneTree
## 倒地倒计时自测（G-4 缺口修复：R-15 的「随机 4~8 回合后死亡」此前从未 roll 过）。
## 运行：godot --headless --path game -s res://tests/test_downed_timer.gd
##
## 覆盖：
##   1. roll 范围来自配置（默认 4~8），且同种子可复现（R-34）
##   2. 敌方不会倒地（R-15），roll 入口对敌方不生效
##   3. 开火打倒我方单位时，倒计时**当场**写进状态（不再停在 0）
##   4. Hediff（燃烧）把我方打倒时，倒计时在回合开始补 roll，且倒地那一回合不递减
##   5. 倒计时递减到 0 -> 死亡 + UNIT_DIED 事件

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const TurnStartAction = preload("res://scripts/core/turn_start_action.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== Genshin_Chess 倒地倒计时自测 ===")
	_balance = CombatBalance.load_from()
	_check("平衡参数加载", _balance != null)
	_check("倒地时限来自配置（4~8）",
		_balance.downed_turns_min == 4 and _balance.downed_turns_max == 8)

	_test_roll_range()
	_test_roll_determinism()
	_test_roll_from_config()
	_test_enemy_never_downed()
	_test_enemy_never_retreats()
	_test_attack_downing_rolls()
	_test_hediff_downing_rolls()
	_test_countdown_death()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _unit(p_id: int, p_side: int, p_hp: int = 90) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.99, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _weapon(p_id: String) -> WeaponState:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	return registry.create_state(p_id)


## T-101 之后，一个单位回合的开始被拆成多步：
##   step 1 = TURN_START 插入点；之后每个 Hediff 一步（HEDIFF_TICK）；最后一步收尾。
## 所以这里驱动到完成为止（带上限，避免写出死循环的测试）。
func _run_turn_start(unit: UnitState, rng: DeterministicRng, events: Array) -> TurnStartAction:
	var action: TurnStartAction = TurnStartAction.new(unit, _balance, rng, null, events)
	var guard: int = 0
	while not action.is_finished() and guard < 32:
		action.step()
		guard += 1
	return action


func _has_event(events: Array, kind: int) -> bool:
	for event: BattleEvent in events:
		if event.kind == kind:
			return true
	return false


# ---------------------------------------------------------------- 1. 范围

func _test_roll_range() -> void:
	var rng: DeterministicRng = Rng.new(1234)
	var low: int = 999
	var high: int = -1
	for _i: int in 30:
		var turns: int = DownedTimer.roll_turns(rng, _balance)
		low = mini(low, turns)
		high = maxi(high, turns)
	_check("roll 落在 [4, 8]：实测 [%d, %d]" % [low, high], low >= 4 and high <= 8)
	_check("roll 不是恒定值（有随机性）：%d~%d" % [low, high], low != high)


func _test_roll_determinism() -> void:
	var a: int = DownedTimer.roll_turns(Rng.new(2026), _balance)
	var b: int = DownedTimer.roll_turns(Rng.new(2026), _balance)
	_check("同种子 -> 同一个倒地时限（R-34）", a == b)
	var c: int = DownedTimer.roll_turns(Rng.new(9999), _balance)
	_check("不同种子允许不同（不强制不等，只验证可复现）", c >= 4 and c <= 8)


func _test_roll_from_config() -> void:
	var custom: CombatBalance = CombatBalance.from_dict({
		"downed": {"turns_min": 2, "turns_max": 3}
	})
	_check("自定义配置被读入", custom.downed_turns_min == 2 and custom.downed_turns_max == 3)
	var rng: DeterministicRng = Rng.new(7)
	var ok: bool = true
	for _i: int in 20:
		var turns: int = DownedTimer.roll_turns(rng, custom)
		if turns < 2 or turns > 3:
			ok = false
	_check("倒地时限跟着配置走（2~3）", ok)
	_check("没有随机流时退化为最长时限（不会 1 回合就死）",
		DownedTimer.roll_turns(null, custom) == 3)


# ---------------------------------------------------------------- 2. 敌方

func _test_enemy_never_downed() -> void:
	var enemy: UnitState = _unit(11, UnitState.Side.ENEMY, 10)
	var turns: int = DownedTimer.enter_downed_with_roll(enemy, Rng.new(5), _balance)
	_check("敌方不会倒地（R-15）", turns == 0 and not enemy.is_downed())
	_check("敌方倒地倒计时仍为 0", enemy.get_downed_turns_left() == 0)


# ---------------------------------------------------------------- 3. 开火打倒

func _test_enemy_never_retreats() -> void:
	var enemy: UnitState = UnitState.new()
	enemy.setup(2, UnitState.Side.ENEMY, {
		"level1": {"HP": 8, "MOTIVE": 100.0, "WILL": 0.0, "SHOOT": 0.99, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	enemy.begin_turn(2)
	var events: Array = []
	_run_turn_start(enemy, Rng.new(1), events)
	_check("敌人 WILL=0 也不会溃退", not enemy.is_retreating())
	_check("敌人不会发 FORCED_RETREAT", not _has_event(events, BattleEvent.Kind.FORCED_RETREAT))


func _test_attack_downing_rolls() -> void:
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER)
	# 血量要 **低于一发弓的伤害** 才能一枪打倒：这里不写死数值，
	# 直接按武器数据取（用户会持续调平衡，写死就会假红）
	var bow_state: WeaponState = _weapon("bow_01")
	var victim: UnitState = _unit(2, UnitState.Side.PLAYER, maxi(1, int(bow_state.definition.attack) - 1))
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 8))
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(2, Vector2i(3, 1))

	# 距离 2（必中区间）、目标 DEF 0 -> 命中率 1.0，必中且不消耗随机数
	var result: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		shooter, victim, _weapon("bow_01"),
		Vector2i(1, 1), Vector2i(3, 1), false,
		Callable(grid, "cell_kind_at"), _balance, Rng.new(4242), true
	)
	_check("开火命中了（前置条件）", result.any_hit and result.defender_downed)
	_check("我方单位进入倒地", victim.is_downed() and not victim.is_dead())
	_check("倒地倒计时当场写入，不再是 0：%d" % victim.get_downed_turns_left(),
		victim.get_downed_turns_left() >= 4 and victim.get_downed_turns_left() <= 8)


# ---------------------------------------------------------------- 4. Hediff 打倒

func _test_hediff_downing_rolls() -> void:
	var registry: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", registry.load_all())

	var unit: UnitState = _unit(3, UnitState.Side.PLAYER, 2)
	var burning: HediffDefinition = registry.get_definition("burning")
	_check("拿到燃烧定义", burning != null)
	unit.apply_hediff(burning)
	_check("燃烧已挂上（前置条件）", unit.has_hediff("burning"))

	var events: Array = []
	var action: TurnStartAction = _run_turn_start(unit, Rng.new(31337), events)
	_check("燃烧把 2 HP 的我方打倒", unit.is_downed() and not unit.is_dead())
	_check("倒地倒计时在回合开始补 roll：%d" % unit.get_downed_turns_left(),
		unit.get_downed_turns_left() >= 4 and unit.get_downed_turns_left() <= 8)
	_check("被打倒的这一个回合不算递减", action.result != null and not action.result.downed_ticked)
	_check("发了 Hediff 伤害事件", _has_event(events, BattleEvent.Kind.HEDIFF_DAMAGE))

	# 下一个自己的回合才真正递减 1
	var before: int = unit.get_downed_turns_left()
	var events2: Array = []
	var action2: TurnStartAction = _run_turn_start(unit, Rng.new(31337), events2)
	_check("下一次回合开始递减 1：%d -> %d" % [before, unit.get_downed_turns_left()],
		unit.get_downed_turns_left() == before - 1 and action2.result.downed_ticked)
	_check("倒地者 AP 归零", unit.get_ap() == 0)
	_check("倒地者仍然存活（还没到时）", not unit.is_dead())


# ---------------------------------------------------------------- 5. 倒计时到 0

func _test_countdown_death() -> void:
	var unit: UnitState = _unit(4, UnitState.Side.PLAYER, 50)
	var rng: DeterministicRng = Rng.new(606)
	unit.enter_downed(1)
	_check("手动设为 1 回合后死亡", unit.get_downed_turns_left() == 1)

	var events: Array = []
	var action: TurnStartAction = _run_turn_start(unit, rng, events)
	_check("倒计时归零 -> 死亡", unit.is_dead() and action.result != null and action.result.died)
	_check("发出了 UNIT_DIED 事件", _has_event(events, BattleEvent.Kind.UNIT_DIED))
	_check("死亡后不再是倒地状态", not unit.is_downed())


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
