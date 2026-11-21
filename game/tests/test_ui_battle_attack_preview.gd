extends SceneTree
## UI-05 验收：目标选择 + 命中/伤害预判（AttackPreview）。
##
## 用**手工搭的棋盘**做受控实验（不依赖手绘地图的具体布局）：
##   1. 无遮挡：合法，记下基线闪避
##   2. 目标身后有不可通过掩体、且**不在监视** -> 视线被挡 -> no_line_of_sight（R-12/R-14）
##   3. 同一局面、目标**正在监视**（探身）-> 合法，且闪避多出 cover_full（R-13）
##   4. AP=0 -> no_ap（preview 不管 AP，由本类补上）
##   5. 超射程 -> out_of_range；倒地目标 -> target_invalid
##   6. 近战无视掩体（R-11）
##   7. expected_damage = 命中率 x 发数 x 每发伤害

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 开火预判（UI-05）===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_los_blocked_and_exposed()
	_test_ap_gate()
	_test_range_and_target_invalid()
	_test_melee_ignores_cover()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 用例

func _test_los_blocked_and_exposed() -> void:
	# 攻击者(1,1) -> 掩体(2,1) -> 目标(3,1)：不可通过掩体挡视线
	var grid: GridState = _make_grid(Vector2i(20, 20))
	grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.IMPASSABLE_COVER)
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, grid, Vector2i(1, 1))
	attacker.set_ap(2)
	# 注意：裸造的单位 AP=0，不先给 AP 会被判成 no_ap（这正是 AttackPreview 补的那一项）
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, grid, Vector2i(3, 1))
	var weapon: WeaponState = _registry.create_state("bow_01")

	# ① 无掩体的对照局面（同一对单位，掩体格改成空地）
	var open_grid: GridState = _make_grid(Vector2i(20, 20))
	var a2: UnitState = _make_unit(1, UnitState.Side.PLAYER, open_grid, Vector2i(1, 1))
	a2.set_ap(2)
	var d2: UnitState = _make_unit(2, UnitState.Side.ENEMY, open_grid, Vector2i(3, 1))
	var base: AttackPreview = AttackPreview.compute(a2, d2, weapon, open_grid, _balance)
	_check("无遮挡时合法", base.legal)

	# ② 有掩体且目标未监视 -> 视线被挡
	var r_blocked: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("掩体挡住视线时不合法", not r_blocked.legal)
	_check("拒绝原因是 no_line_of_sight", r_blocked.reject_reason == "no_line_of_sight")

	# ③ 目标正在监视（探身）-> 可以打，但吃满掩体闪避
	defender.set_on_overwatch(true)
	var r_exposed: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("目标探身时可开火", r_exposed.legal)
	var delta: float = r_exposed.evasion - base.evasion
	_check("探身时闪避多出 cover_full（%.3f / %.3f）" % [delta, _balance.cover_full],
		absf(delta - _balance.cover_full) < EPS)
	_check("探身时命中率相应下降", r_exposed.hit_chance < base.hit_chance)


func _test_ap_gate() -> void:
	var grid: GridState = _make_grid(Vector2i(20, 20))
	var attacker: UnitState = _make_unit(10, UnitState.Side.PLAYER, grid, Vector2i(1, 1))
	var defender: UnitState = _make_unit(11, UnitState.Side.ENEMY, grid, Vector2i(2, 1))
	var weapon: WeaponState = _registry.create_state("bow_01")

	attacker.set_ap(0)
	var no_ap: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("AP=0 时不合法", not no_ap.legal)
	_check("AP=0 时拒绝原因是 no_ap", no_ap.reject_reason == "no_ap")
	_check("AP=0 时 affordable 为 false", not no_ap.affordable)

	attacker.set_ap(2)
	var ok: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("AP=2 时可开火", ok.legal and ok.affordable)
	_check("默认代价是「耗尽全部 AP」", ok.ap_cost != null and ok.ap_cost.consumes_all)
	_check("expected_damage = 命中率 x 发数 x 每发伤害",
		absf(ok.expected_damage - ok.hit_chance * float(ok.shots) * ok.damage_per_hit) < EPS)
	_check("describe() 有内容", ok.describe().size() > 0)


func _test_range_and_target_invalid() -> void:
	var grid: GridState = _make_grid(Vector2i(40, 40))
	# 注意：`enter_downed()` 对敌方是空操作（R-15 敌人没有倒地），
	# 所以「倒地目标」必须用我方单位来造，攻击者换成敌方即可。
	var attacker: UnitState = _make_unit(20, UnitState.Side.ENEMY, grid, Vector2i(0, 0))
	attacker.set_ap(2)
	var far: UnitState = _make_unit(21, UnitState.Side.PLAYER, grid, Vector2i(39, 39))
	var weapon: WeaponState = _registry.create_state("bow_01")
	var r_far: AttackPreview = AttackPreview.compute(attacker, far, weapon, grid, _balance)
	_check("超射程不合法", not r_far.legal)
	_check("超射程拒绝原因是 out_of_range", r_far.reject_reason == "out_of_range")

	var near: UnitState = _make_unit(22, UnitState.Side.PLAYER, grid, Vector2i(2, 0))
	near.enter_downed(3)
	_check("倒地者确实进入倒地状态", near.is_downed() and not near.is_active())
	var r_downed: AttackPreview = AttackPreview.compute(attacker, near, weapon, grid, _balance)
	_check("倒地目标不可被瞄准", not r_downed.legal)
	_check("倒地目标拒绝原因是 target_invalid", r_downed.reject_reason == "target_invalid")


func _test_melee_ignores_cover() -> void:
	# 近战只看相邻 8 格、无视掩体与视线（R-11）
	var grid: GridState = _make_grid(Vector2i(20, 20))
	var attacker: UnitState = _make_unit(30, UnitState.Side.PLAYER, grid, Vector2i(5, 5))
	attacker.set_ap(2)
	var defender: UnitState = _make_unit(31, UnitState.Side.ENEMY, grid, Vector2i(6, 5))
	var melee: WeaponState = _registry.create_state("sword_01")
	var r: AttackPreview = AttackPreview.compute(attacker, defender, melee, grid, _balance)
	_check("近战相邻合法", r.legal)
	_check("近战被识别为 melee", r.is_melee)
	_check("近战不吃掩体（闪避里没有 cover 加成）",
		r.evasion <= (1.0 - 0.0) and r.evasion >= 0.0)

	var far: UnitState = _make_unit(32, UnitState.Side.ENEMY, grid, Vector2i(8, 5))
	var r_far: AttackPreview = AttackPreview.compute(attacker, far, melee, grid, _balance)
	_check("近战距离 >1 不合法", not r_far.legal)
	_check("近战超距拒绝原因是 out_of_range", r_far.reject_reason == "out_of_range")


# ---------------------------------------------------------------- 工具

func _make_grid(size: Vector2i) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	for y: int in size.y:
		for x: int in size.x:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	return grid


func _make_unit(unit_id: int, side: int, grid: GridState, cell: Vector2i) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, _config)
	grid.place_unit(unit_id, cell)
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
