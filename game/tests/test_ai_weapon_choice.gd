extends SceneTree
## P2.1 守卫：主/副武器数据化选择（删除 ai_style/charge_pull 近战副武器特例；melee_bias 权重生效）。
## 运行：godot --headless --path game -s res://tests/test_ai_weapon_choice.gd

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const WeaponChoice = preload("res://scripts/core/ai/ai_weapon_choice.gd")
const RoleRegistryClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const ResolverClass = preload("res://scripts/systems/ai/ai_tactical_resolver.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeightsClass.load_from()
	print("=== P2.1 武器选择数据化（melee_bias 替代旧特例）===")
	_test_commissar_bias()
	_test_ranged_units_keep_main()
	_test_schema_and_defaults()
	_test_old_special_case_removed()
	_test_deterministic()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _scenario(enemy_id: String, enemy_cell: Vector2i, player_cell: Vector2i) -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": enemy_id, "side": "ENEMY", "cell": [enemy_cell.x, enemy_cell.y]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [player_cell.x, player_cell.y],
			"level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "weapon_choice_case", "grid_size": [32, 18], "seed": 7, "units": units,
	}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		push_error("场景装配失败 %s" % str(s.errors if s != null else []))
		return null
	s.make_session()
	return s


func _targets_of(s: BattleScenario, actor: UnitState) -> Array:
	var out: Array = []
	for u: UnitState in s.units:
		if u.side != actor.side and u.can_be_targeted():
			out.append(u)
	return out


func _test_commissar_bias() -> void:
	var s: BattleScenario = _scenario("fatui_commissar", Vector2i(3, 8), Vector2i(28, 8))
	if s == null:
		_check("政委场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var cell: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var targets: Array = _targets_of(s, actor)
	var tactical: Dictionary = s.tactical_of(actor.unit_id).get("values", {}) as Dictionary
	var chosen: WeaponState = WeaponChoice.choose(s, actor, cell, targets, s.grid,
		Callable(s.grid, "cell_kind_at"), _balance, _weights, tactical)
	_check("政委（melee_bias=0.9、主武器射程外）选择近战副武器 longsword", chosen != null and chosen.definition != null and chosen.definition.id == &"longsword")
	var zero: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	zero.melee_bias_bonus = 0.0
	var plain: WeaponState = WeaponChoice.choose(s, actor, cell, targets, s.grid,
		Callable(s.grid, "cell_kind_at"), _balance, zero, tactical)
	_check("melee_bias_bonus=0 时同场景回落主武器 heavysmg（证明偏好由数据/权重驱动）", plain != null and plain.definition != null and plain.definition.id == &"heavysmg")
	var detail: Dictionary = WeaponChoice.choose_detail(s, actor, cell, targets, s.grid,
		Callable(s.grid, "cell_kind_at"), _balance, _weights, tactical)
	var breakdown: Dictionary = detail.get("breakdown", {}) as Dictionary
	_check("选择明细包含 melee_bias 偏好分解（preference=%.2f）" % float(breakdown.get("preference", 0.0)),
		is_equal_approx(float(breakdown.get("preference", 0.0)), 0.9 * _weights.melee_bias_bonus))


func _test_ranged_units_keep_main() -> void:
	for pair: Array in [["fatui_line_infantry", "fatui_rifle"], ["fatui_commander", "heavysmg"], ["Vesna_alter", "fatui_inscribed_lasergun"]]:
		var s: BattleScenario = _scenario(pair[0], Vector2i(3, 8), Vector2i(28, 8))
		if s == null:
			_check("场景装配 %s" % pair[0], false)
			continue
		var actor: UnitState = s.unit_by_id(1)
		var chosen: WeaponState = WeaponChoice.choose(s, actor, s.grid.get_cell_of(actor.unit_id),
			_targets_of(s, actor), s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights,
			s.tactical_of(actor.unit_id).get("values", {}) as Dictionary)
		_check("%s 远距离优先主武器 %s（实际 %s）" % [pair[0], pair[1], str(chosen.definition.id if chosen != null and chosen.definition != null else "null")],
			chosen != null and chosen.definition != null and chosen.definition.id == StringName(pair[1]))


func _test_schema_and_defaults() -> void:
	var reg: AiRoleRegistry = RoleRegistryClass.new()
	_check("角色注册表加载成功", reg.load_default() and reg.errors.is_empty())
	var bad: Array[String] = ResolverClass.validate_layer({"behaviors": {"melee_bias": 1.5}}, "test_bad", reg)
	_check("melee_bias 超出 [0,1] 被校验拒绝并报错（%d 条）" % bad.size(), not bad.is_empty())
	var good: Array[String] = ResolverClass.validate_layer({"behaviors": {"melee_bias": 0.5}}, "test_good", reg)
	_check("melee_bias 合法值校验通过", good.is_empty())
	var resolved: Dictionary = ResolverClass.resolve({}, null, null, reg)
	var behaviors: Dictionary = (resolved.get("values", {}) as Dictionary).get("behaviors", {}) as Dictionary
	_check("缺省 behaviors.melee_bias 默认 0.0", resolved.get("ok", false) and is_equal_approx(float(behaviors.get("melee_bias", -1.0)), 0.0))
	var s: BattleScenario = _scenario("fatui_commissar", Vector2i(3, 8), Vector2i(28, 8))
	if s != null:
		var tv: Dictionary = s.tactical_of(1).get("values", {}) as Dictionary
		var b: Dictionary = tv.get("behaviors", {}) as Dictionary
		_check("政委数据读取 behaviors.melee_bias=0.9", is_equal_approx(float(b.get("melee_bias", -1.0)), 0.9))


func _test_old_special_case_removed() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/core/ai/ai_driver.gd")
	_check("AiDriver 不再包含 charge_pull >= 0.65 近战副武器特例", not src.contains("charge_pull >= 0.65") and src.contains("WeaponChoice.choose"))
	_check("weights.json 新键 melee_bias_bonus 已读入", is_equal_approx(_weights.melee_bias_bonus, 18.0))


func _test_deterministic() -> void:
	var s: BattleScenario = _scenario("fatui_commissar", Vector2i(3, 8), Vector2i(28, 8))
	if s == null:
		return
	var actor: UnitState = s.unit_by_id(1)
	var cell: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var targets: Array = _targets_of(s, actor)
	var tactical: Dictionary = s.tactical_of(actor.unit_id).get("values", {}) as Dictionary
	var a: Dictionary = WeaponChoice.choose_detail(s, actor, cell, targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights, tactical)
	var b: Dictionary = WeaponChoice.choose_detail(s, actor, cell, targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, _weights, tactical)
	_check("同一输入两次武器选择明细一致（确定性）", a.get("weapon") == b.get("weapon") and a.get("breakdown") == b.get("breakdown"))
