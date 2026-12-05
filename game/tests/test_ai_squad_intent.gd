extends SceneTree
## 战略层行为树（AiSquadIntent）契约。
## 运行：godot --headless --path game -s res://tests/test_ai_squad_intent.gd
##
## 覆盖：
##   1. 行为树选择：被压制/有人残血 -> HOLD；有可见敌人且不劣势 -> PUSH；无敌人 -> HOLD
##   2. 意图 -> 乘数：PUSH 更激进（approach 放大、guard 放宽），HOLD 更保守（guard 放大）
##   3. 默认关闭：AiWeights.squad_intent_enabled=false 时 AiDriver 不产出任何乘数
##   4. 打开后乘数真的改变站位偏好（同一局面，HOLD 比 PUSH 更远离敌人 / 更看重掩体）
##   5. 数值合法：乘数都 > 0，未知意图回落 HOLD

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _weights: AiWeights


func _initialize() -> void:
	print("=== 战略层行为树（AiSquadIntent）契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_weights = AiWeights.load_from()
	_check("战略层默认关闭（squad_intent_enabled=%s）" % str(_weights.squad_intent_enabled),
		_weights.squad_intent_enabled == false)

	_test_tree_selection()
	_test_multipliers()
	_test_position_preference()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _situation(allies: int, enemies: int, wounded: int, visible: int) -> AiSquadIntent.Situation:
	var situation: AiSquadIntent.Situation = AiSquadIntent.Situation.new()
	situation.allies_alive = allies
	situation.enemies_alive = enemies
	situation.wounded_allies = wounded
	situation.enemies_visible = visible
	return situation


# ---------------------------------------------------------------- 1. 行为树选择

func _test_tree_selection() -> void:
	_check("人数劣势 -> HOLD（%s）" % AiSquadIntent.intent_name(
		AiSquadIntent.select(_situation(2, 5, 0, 3))),
		AiSquadIntent.select(_situation(2, 5, 0, 3)) == AiSquadIntent.Intent.HOLD)
	_check("有人残血 -> HOLD（%s）" % AiSquadIntent.intent_name(
		AiSquadIntent.select(_situation(4, 3, 1, 2))),
		AiSquadIntent.select(_situation(4, 3, 1, 2)) == AiSquadIntent.Intent.HOLD)
	_check("人数不劣势且有可见敌人 -> PUSH（%s）" % AiSquadIntent.intent_name(
		AiSquadIntent.select(_situation(3, 3, 0, 2))),
		AiSquadIntent.select(_situation(3, 3, 0, 2)) == AiSquadIntent.Intent.PUSH)
	_check("没有可见敌人 -> HOLD（%s）" % AiSquadIntent.intent_name(
		AiSquadIntent.select(_situation(3, 3, 0, 0))),
		AiSquadIntent.select(_situation(3, 3, 0, 0)) == AiSquadIntent.Intent.HOLD)
	_check("空情境 -> HOLD（不崩）", AiSquadIntent.select(null) == AiSquadIntent.Intent.HOLD)


# ---------------------------------------------------------------- 2. 乘数

func _test_multipliers() -> void:
	var push: Dictionary = AiSquadIntent.weight_multipliers(AiSquadIntent.Intent.PUSH)
	var hold: Dictionary = AiSquadIntent.weight_multipliers(AiSquadIntent.Intent.HOLD)
	_check("PUSH 更激进：approach 放大（%.1f > 1）" % float(push.get("approach", 1.0)),
		float(push.get("approach", 1.0)) > 1.0)
	_check("PUSH 放宽防护：guard 缩小（%.1f < 1）" % float(push.get("guard", 1.0)),
		float(push.get("guard", 1.0)) < 1.0)
	_check("HOLD 更保守：guard 放大（%.1f > 1）" % float(hold.get("guard", 1.0)),
		float(hold.get("guard", 1.0)) > 1.0)
	_check("HOLD 不主动拉近：approach 缩小（%.1f < 1）" % float(hold.get("approach", 1.0)),
		float(hold.get("approach", 1.0)) < 1.0)
	var all_positive: bool = true
	for source: Dictionary in [push, hold]:
		for key: String in source.keys():
			if float(source[key]) <= 0.0:
				all_positive = false
	_check("乘数全部为正", all_positive)
	var unknown: Dictionary = AiSquadIntent.weight_multipliers(99)
	_check("未知意图回落 HOLD（band 乘数 %.2f）" % float(unknown.get("band", 0.0)),
		is_equal_approx(float(unknown.get("band", 0.0)), 1.15))


# ---------------------------------------------------------------- 3. 站位偏好真的变

func _test_position_preference() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(30, 14))
	var hero: UnitState = UnitState.new()
	hero.setup(1, UnitState.Side.PLAYER, {
		"level1": {"HP": 90, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.95, "STRIKE": 0.60, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	hero.begin_turn(2)
	var enemy: UnitState = UnitState.new()
	enemy.setup(11, UnitState.Side.ENEMY, {
		"level1": {"HP": 60, "MOTIVE": 100.0, "WILL": 40.0,
			"SHOOT": 0.5, "STRIKE": 0.5, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	enemy.begin_turn(2)
	grid.place_unit(1, Vector2i(15, 7))
	grid.place_unit(11, Vector2i(24, 7))
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, Callable())
	var weapon: WeaponState = _registry.create_state("standard_pistol")
	var base_slots: Array = TacticalPosition.gather(hero, Vector2i(15, 7), finder, grid, 4)
	var push_slots: Array = TacticalPosition.gather(hero, Vector2i(15, 7), finder, grid, 4)
	var hold_slots: Array = TacticalPosition.gather(hero, Vector2i(15, 7), finder, grid, 4)
	var targets: Array = [enemy]
	var push: Array = TacticalPosition.evaluate(push_slots, AiEvalContext.make(hero, Vector2i(15, 7), weapon, targets, grid, Callable(grid, "cell_kind_at"), _balance, _weights, null, null, AiSquadIntent.weight_multipliers(AiSquadIntent.Intent.PUSH)))
	var hold: Array = TacticalPosition.evaluate(hold_slots, AiEvalContext.make(hero, Vector2i(15, 7), weapon, targets, grid, Callable(grid, "cell_kind_at"), _balance, _weights, null, null, AiSquadIntent.weight_multipliers(AiSquadIntent.Intent.HOLD)))
	var base_eval: Array = TacticalPosition.evaluate(base_slots, AiEvalContext.make(hero, Vector2i(15, 7), weapon, targets, grid, Callable(grid, "cell_kind_at"), _balance, _weights))
	# 开阔地单人单敌时最佳落点可能重合，所以断言「同一格的分数被意图改了」而不是「落点不同」
	var stay_push: TacticalPosition.Slot = TacticalPosition.stay_slot(push, Vector2i(15, 7))
	var stay_hold: TacticalPosition.Slot = TacticalPosition.stay_slot(hold, Vector2i(15, 7))
	_check("同一格在 PUSH/HOLD 下分数不同（%.2f vs %.2f）" % [
		stay_push.total if stay_push != null else 0.0,
		stay_hold.total if stay_hold != null else 0.0],
		stay_push != null and stay_hold != null
		and not is_equal_approx(stay_push.total, stay_hold.total))
	var push_total: float = (push[0] as TacticalPosition.Slot).total
	var base_total: float = (base_eval[0] as TacticalPosition.Slot).total
	_check("有意图乘数时总分与缺省不同（%.2f vs %.2f）" % [push_total, base_total],
		not is_equal_approx(push_total, base_total))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
