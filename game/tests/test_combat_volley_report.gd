extends SceneTree
## 验收：开火诊断日志（VolleyReport）。
##
## 用户 2026-11-21 的要求：「至少能在控制台告诉我，武器有没有成功发射、有没有命中、
## 为什么没掉血、具体在哪一层（闪避？护甲？）没过」。
## 所以日志本身必须有断言 —— 否则它坏了也没人发现。

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 开火诊断日志（VolleyReport）===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_guaranteed_hit_report()
	_test_rejection_report()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_guaranteed_hit_report() -> void:
	# 受控局面：DEF=0 + 距离 2（<= free_range）-> 命中率 100%，不进赌骰分支
	var grid: GridState = _make_grid(Vector2i(10, 6))
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, 1.0, 3)
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, 1.0, 0)
	grid.place_unit(1, Vector2i(2, 2))
	grid.place_unit(2, Vector2i(4, 2))
	var weapon: WeaponState = _registry.create_state("bow_01")
	var rng: DeterministicRng = DeterministicRng.new()
	rng.set_seed(2026)

	var result: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		attacker, defender, weapon, Vector2i(2, 2), Vector2i(4, 2), false,
		Callable(grid, "cell_kind_at"), _balance, rng, false)
	_check("结算成功", result.rejected_reason.is_empty())
	_check("结果里带上了判定链（日志要解释为什么掉血）", result.chain != null)
	_check("100% 命中时确实没投骰（roll = -1）",
		result.shots.size() > 0 and result.shots[0].roll < 0.0)

	var lines: PackedStringArray = VolleyReport.format_volley(
		result.chain, result, attacker, defender)
	var text: String = "\n".join(lines)
	_check("日志有多行（总览 + 每发 + 结果）", lines.size() >= 3)
	_check("总览写了距离", text.contains("距离 2 格"))
	_check("总览写了命中率", text.contains("命中"))
	_check("每发写了免投骰", text.contains("免投骰"))
	_check("每发写了伤害与 HP 变化", text.contains("HP -"))
	_check("结果行写了命中数与总伤害", text.contains("结果：命中 1/1"))
	_check("结果行写了目标 HP 前后", text.contains("目标 HP") and text.contains("→"))
	#print(text)


func _test_rejection_report() -> void:
	var grid: GridState = _make_grid(Vector2i(10, 6))
	var attacker: UnitState = _make_unit(3, UnitState.Side.PLAYER, 1.0, 3)
	var defender: UnitState = _make_unit(4, UnitState.Side.ENEMY, 1.0, 0)
	grid.place_unit(3, Vector2i(0, 0))
	grid.place_unit(4, Vector2i(9, 5))
	var weapon: WeaponState = _registry.create_state("sword_01")
	var rng: DeterministicRng = DeterministicRng.new()
	rng.set_seed(7)
	var result: AttackResolver.VolleyResult = AttackResolver.resolve_volley(
		attacker, defender, weapon, Vector2i(0, 0), Vector2i(9, 5), false,
		Callable(grid, "cell_kind_at"), _balance, rng, false)
	_check("短剑打远处被拒", not result.rejected_reason.is_empty())
	var line: String = VolleyReport.format_rejection(
		result.rejected_reason, attacker, defender, weapon)
	_check("拒绝日志写了原因", line.contains(result.rejected_reason))
	_check("拒绝日志写了武器名", line.contains("剑"))
	_check("拒绝日志写了双方", line.contains("u3") and line.contains("u4"))


# ---------------------------------------------------------------- 工具

func _make_grid(size: Vector2i) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	for y: int in size.y:
		for x: int in size.x:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	return grid


func _make_unit(unit_id: int, side: int, shoot: float, defense: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, {
		"level1": {"HP": 90, "SPEED": 5, "SHOOT": shoot, "STRIKE": 0.6, "WILL": 40, "MOTIVE": 100},
		"level2": {"DEF": defense, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0, "ARMOR": 0,
			"SHIELD": 0, "DMGMUL": 0.0, "DMGPLUS": 0},
	})
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
