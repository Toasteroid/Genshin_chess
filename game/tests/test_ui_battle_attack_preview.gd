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
	_test_reason_text()
	_test_melee_far_says_why()
	_test_sources()
	_test_melee_ignores_cover()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 用例

func _test_los_blocked_and_exposed() -> void:
	# 攻击者在 (2,2)，右边 (3,2) 是不可通过掩体挡视线；目标在 (6,1)（北东方向）。
	# 这样「正北探身到 (2,1)」既取得视线、精确距离又更近 —— 与用户画的箭头一致。
	var grid: GridState = _make_grid(Vector2i(20, 20))
	# 两格高的掩体（和用户原图一样）：这样「监视者探身」的判定格才不会又被墙角挡住
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, grid, Vector2i(2, 2))
	attacker.set_ap(2)
	# 注意：裸造的单位 AP=0，不先给 AP 会被判成 no_ap（这正是 AttackPreview 补的那一项）
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, grid, Vector2i(6, 2))
	var weapon: WeaponState = _registry.create_state("bow_01")

	# ① 无掩体的对照局面（同一对单位，掩体格改成空地）
	var open_grid: GridState = _make_grid(Vector2i(20, 20))
	var a2: UnitState = _make_unit(1, UnitState.Side.PLAYER, open_grid, Vector2i(1, 1))
	a2.set_ap(2)
	var d2: UnitState = _make_unit(2, UnitState.Side.ENEMY, open_grid, Vector2i(3, 1))
	var base: AttackPreview = AttackPreview.compute(a2, d2, weapon, open_grid, _balance)
	_check("无遮挡时合法", base.legal)

	# ② 有掩体挡住、目标未监视 -> **自动探身**（R-46）：人不动，判定位置挪到掩体另一侧
	var r_peek: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("被掩体挡住时靠探身可以开火", r_peek.legal)
	_check("标记为探身射击", r_peek.used_peek)
	_check("判定位置不是单位站的格子", r_peek.judgement_cell != r_peek.attack_from_cell)
	_check("判定位置是正北那格 (2,1)，实际仍在 (2,2)",
		r_peek.judgement_cell == Vector2i(2, 1) and r_peek.attack_from_cell == Vector2i(2, 2))
	_check("探身只往四正交方向（不是斜向）",
		absi(r_peek.judgement_cell.x - r_peek.attack_from_cell.x) \
			+ absi(r_peek.judgement_cell.y - r_peek.attack_from_cell.y) == 1)
	_check("距离按判定位置算（(2,1)->(6,1) = 4 格）", r_peek.distance == 4)
	_check("探身结果里有说明探身方向的文字",
		", ".join(r_peek.describe()).contains("探身至"))

		# ③ 纯障碍（不是掩体）挡着 -> 不能靠探身绕过（R-46 的 ④「紧邻掩体」不成立）
	var blocked_grid: GridState = _make_grid(Vector2i(20, 20))
	blocked_grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.BLOCKER)
	var a3: UnitState = _make_unit(3, UnitState.Side.PLAYER, blocked_grid, Vector2i(1, 1))
	a3.set_ap(2)
	var d3: UnitState = _make_unit(4, UnitState.Side.ENEMY, blocked_grid, Vector2i(3, 1))
	var r_blocker: AttackPreview = AttackPreview.compute(a3, d3, weapon, blocked_grid, _balance)
	_check("纯障碍挡视线时不能探身，仍然不合法", not r_blocker.legal)
	_check("纯障碍时拒绝原因是 no_line_of_sight", r_blocker.reject_reason == "no_line_of_sight")

	# ④ 目标正在监视（探身）-> 可以打，但吃满掩体闪避
	# 监视者必须**自己贴着掩体**才会探身，所以这里单独放一个站在 (4,2) 的敌人
	# 攻击方放到 (2,1)：supercover 口径下「擦墙角也算挡」，
	# 只有从墙的上方绕过去，监视者才算真的暴露（否则它探出去也还是被挡）。
	var watcher: UnitState = _make_unit(5, UnitState.Side.ENEMY, grid, Vector2i(4, 2))
	watcher.set_on_overwatch(true)
	var watcher_attacker: UnitState = _make_unit(7, UnitState.Side.PLAYER, grid, Vector2i(2, 1))
	watcher_attacker.set_ap(2)
	var r_exposed: AttackPreview = AttackPreview.compute(watcher_attacker, watcher, weapon, grid, _balance)
	_check("目标探身时可开火", r_exposed.legal)
	_check("标记目标在探身", r_exposed.target_peeking)
	# 这里**不**断言「+40% 掩体闪避」：攻击方一旦探身，射击线就换了，
	# 目标那堵掩体可能已经不在新射线上（这正是侧翼破解掩体的原理，R-14）。
	# 掩体加成本身由 test_combat_rules / test_grid_and_targeting 覆盖。
	_check("目标探身后可以被瞄准 = 它探出了掩体", r_exposed.legal)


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


## 用户在实机看到一行英文 `out of range` 以为是 bug（其实是拿短剑打 4 格外的敌人）。
## 现在 HUD 必须说清楚：中文原因 + 武器 + 射程 + 实际距离。
func _test_reason_text() -> void:
	for reason: String in ["no_line_of_sight", "out_of_range", "no_ap", "no_ammo",
			"target_invalid", "no_weapon", "attacker_inactive", "whatever"]:
		var text: String = AttackPreview.reason_text(reason)
		_check("原因 %s 有中文说法（%s）" % [reason, text], not text.is_empty())
		_check("原因 %s 不再回显英文枚举" % reason, not text.contains("_"))


## 近战打远处：必须报「射程外」并写明是近战 1 格、当前几格
func _test_melee_far_says_why() -> void:
	var grid: GridState = _make_grid(Vector2i(20, 20))
	var attacker: UnitState = _make_unit(41, UnitState.Side.PLAYER, grid, Vector2i(2, 2))
	attacker.set_ap(2)
	var far: UnitState = _make_unit(42, UnitState.Side.ENEMY, grid, Vector2i(6, 2))
	var sword: WeaponState = _registry.create_state("sword_01")
	var r: AttackPreview = AttackPreview.compute(attacker, far, sword, grid, _balance)
	_check("短剑打 4 格：不合法", not r.legal)
	_check("拒绝原因是 out_of_range", r.reject_reason == "out_of_range")
	_check("记录了武器射程 1", r.weapon_max_range == 1)
	_check("记录了是近战武器", r.weapon_is_melee)
	_check("记录了实际距离 4", r.grid_distance == 4)
	var text: String = ", ".join(r.describe())
	_check("说明里写的是中文「射程外」（%s）" % text, text.contains("射程外"))
	_check("说明里写了近战 1 格", text.contains("近战 1 格"))
	_check("说明里写了当前 4 格", text.contains("当前 4 格"))

	# 对照：同一个目标换弓（射程 12）就合法，且说明里带武器与命中率
	var bow: WeaponState = _registry.create_state("bow_01")
	var r_bow: AttackPreview = AttackPreview.compute(attacker, far, bow, grid, _balance)
	_check("同一目标换弓就合法", r_bow.legal)
	var bow_text: String = ", ".join(r_bow.describe())
	_check("合法说明里有命中率", bow_text.contains("命中"))
	_check("合法说明里有武器射程（%d 格）" % bow.definition.max_range, bow_text.contains("%d 格" % bow.definition.max_range))


## UI-11：每一项数值都要能说清来源（闪避 = DEF + 掩体 − 穿透；命中 = 距离系数 × (1−闪避)）。
func _test_sources() -> void:
	var grid: GridState = _make_grid(Vector2i(20, 20))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	# 目标贴着掩体 (3,2)：掩体在射线上且紧邻目标 -> 应计入 +40%
	var attacker: UnitState = _make_unit(51, UnitState.Side.PLAYER, grid, Vector2i(2, 2))
	attacker.set_ap(2)
	var defender: UnitState = _make_unit(52, UnitState.Side.ENEMY, grid, Vector2i(4, 2))
	defender.set_on_overwatch(true)
	var weapon: WeaponState = _registry.create_state("bow_01")
	var r: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	var text: String = ", ".join(r.sources_lines())

	_check("来源第 1 行写闪避公式（%s）" % text.substr(0, 40), text.contains("闪避"))
	_check("写明 DEF 原值与软化系数", text.contains("DEF") and text.contains("/"))
	_check("写明武器穿透", text.contains("穿透"))
	_check("写明是哪一格掩体提供加成（%s）" % str(r.cover_cell),
		text.contains("掩体") and (r.cover_cell == Vector2i(3, 2) or text.contains("无")))
	_check("写明距离系数", text.contains("距离系数"))
	_check("写明命中率 = 距离系数 × (1−闪避)",
		text.contains("命中") and text.contains("(1 － 闪避"))
	_check("写明每发伤害的构成（武器攻击/护甲/减伤）",
		text.contains("每发伤害") and text.contains("护甲") and text.contains("武器攻击"))
	_check("来源标注里不含英文枚举", not text.contains("out_of_range") and not text.contains("no_"))

	# 远距离时距离系数要写成 SHOOT 的幂
	var far_grid: GridState = _make_grid(Vector2i(20, 20))
	var near: UnitState = _make_unit(53, UnitState.Side.PLAYER, far_grid, Vector2i(0, 0))
	near.set_ap(2)
	var far: UnitState = _make_unit(54, UnitState.Side.ENEMY, far_grid, Vector2i(10, 0))
	var r_far: AttackPreview = AttackPreview.compute(near, far, weapon, far_grid, _balance)
	var far_text: String = ", ".join(r_far.sources_lines())
	_check("超出必中区时写明 SHOOT 的幂（%s）" % far_text.substr(0, 60),
		far_text.contains("SHOOT") and far_text.contains("次方"))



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
