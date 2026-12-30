extends SceneTree
## 欠账清零：P0 保护/HVT 指标 helper 守卫（真实 fatui_blizzard_artillery 数据 + 真实护卫配置）。
## 运行：godot --headless --path game -s res://tests/test_ai_protection_metrics.gd

const Protection = preload("res://tools/ai_audit/ai_protection_metrics.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	print("=== P0 保护/HVT 指标 helper 与夹具守卫 ===")
	_test_hvt_metric_flow()
	_test_no_hvt_roster()
	_test_report_uses_helper()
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


func _make(units: Array) -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict({"id": "protection_fixture", "grid_size": [22, 16], "seed": 3, "units": units}, _balance, _weapons)
	if s == null or s.has_errors():
		push_error("保护指标夹具装配失败：%s" % str(s.errors if s != null else []))
		return null
	return s


func _test_hvt_metric_flow() -> void:
	var s: BattleScenario = _make([
		{"unit_id": 1, "config": "fatui_blizzard_artillery", "side": "ENEMY", "cell": [5, 5]},
		{"unit_id": 2, "config": "fatui_commander", "side": "ENEMY", "cell": [5, 7]},
		{"unit_id": 3, "config": "fatui_towerguard", "side": "ENEMY", "cell": [18, 1]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [15, 10], "level1_override": {"HP": 999}},
	])
	_check("真实 HVT 夹具装配成功", s != null)
	if s == null:
		return
	var hvts: Array[String] = Protection.hvt_config_ids(s)
	_check("从真实 tactical.tags 识别唯一 HVT：fatui_blizzard_artillery（%s）" % str(hvts),
		hvts == ["fatui_blizzard_artillery"])
	var p: Dictionary = Protection.new_protection(hvts)
	_check("保护指标可用且初始为零", bool(p.get("available", false)) and not p.has("reason") and int(p.get("hvt_present_decisions", -1)) == 0 and int(p.get("ally_decisions_while_hvt", -1)) == 0)
	var hvt: UnitState = s.unit_by_id(1)
	var near_ally: UnitState = s.unit_by_id(2)
	var far_ally: UnitState = s.unit_by_id(3)
	Protection.record_enemy_decision(p, s, hvt, s.grid.get_cell_of(1), hvts)
	_check("HVT 自身决策计入在场决策但不计入友军决策", int(p.get("hvt_present_decisions", 0)) == 1 and int(p.get("ally_decisions_while_hvt", 0)) == 0)
	Protection.record_enemy_decision(p, s, near_ally, s.grid.get_cell_of(2), hvts)
	_check("近卫（切比雪夫距离 2 ≤4）计入 ally_near 与距离和", int(p.get("hvt_present_decisions", 0)) == 2 and int(p.get("ally_decisions_while_hvt", 0)) == 1 and int(p.get("ally_near_hvt_count", 0)) == 1 and is_equal_approx(float(p.get("ally_hvt_distance_sum", 0.0)), 2.0))
	Protection.record_enemy_decision(p, s, far_ally, s.grid.get_cell_of(3), hvts)
	_check("远距离友军只计距离不记近卫（距离 13）", int(p.get("ally_decisions_while_hvt", 0)) == 2 and int(p.get("ally_near_hvt_count", 0)) == 1 and is_equal_approx(float(p.get("ally_hvt_distance_sum", 0.0)), 15.0))
	Protection.finalize_protection(p)
	_check("finalize 计算比例与平均距离并移除临时距离和", is_equal_approx(float(p.get("ally_near_hvt_ratio", -1.0)), 0.5) and is_equal_approx(float(p.get("ally_avg_distance_to_hvt", -1.0)), 7.5) and not p.has("ally_hvt_distance_sum"))
	# HVT 阵亡后不再累计在场/友军指标
	hvt.apply_damage(9999.0)
	_check("前置：HVT 已阵亡", hvt.is_dead())
	Protection.record_enemy_decision(p, s, near_ally, s.grid.get_cell_of(2), hvts)
	_check("HVT 阵亡后不再累计保护指标且已定稿值不被记录改写", int(p.get("hvt_present_decisions", 0)) == 3 and int(p.get("ally_decisions_while_hvt", 0)) == 2 and is_equal_approx(float(p.get("ally_near_hvt_ratio", -1.0)), 0.5) and is_equal_approx(float(p.get("ally_avg_distance_to_hvt", -1.0)), 7.5))


func _test_no_hvt_roster() -> void:
	var s: BattleScenario = _make([
		{"unit_id": 2, "config": "fatui_commander", "side": "ENEMY", "cell": [5, 7]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [15, 10], "level1_override": {"HP": 999}},
	])
	_check("无 HVT 夹具装配成功", s != null)
	if s == null:
		return
	var hvts: Array[String] = Protection.hvt_config_ids(s)
	_check("无 fragile_high_value 名单时 HVT 列表为空", hvts.is_empty())
	var p: Dictionary = Protection.new_protection(hvts)
	_check("无 HVT 时 available=false 且保留原因", not bool(p.get("available", true)) and str(p.get("reason", "")) == Protection.HVT_REASON)
	Protection.record_enemy_decision(p, s, s.unit_by_id(2), s.grid.get_cell_of(2), hvts)
	Protection.finalize_protection(p)
	_check("无 HVT 时记录/finalize 不改变零值", int(p.get("hvt_present_decisions", 0)) == 0 and int(p.get("ally_decisions_while_hvt", 0)) == 0 and is_equal_approx(float(p.get("ally_near_hvt_ratio", -1.0)), 0.0) and is_equal_approx(float(p.get("ally_avg_distance_to_hvt", -1.0)), 0.0))


func _test_report_uses_helper() -> void:
	var src: String = FileAccess.get_file_as_string("res://tools/ai_audit/ai_behavior_report.gd")
	_check("体检报告走共享保护指标 helper", src.contains("ProtectionClass.hvt_config_ids(scenario)") and src.contains("ProtectionClass.new_protection(hvt_configs)") and src.contains("ProtectionClass.record_enemy_decision(") and src.contains("ProtectionClass.finalize_protection(protection)"))
	_check("体检报告不再保留重复的旧保护判定函数", not src.contains("func _hvt_config_ids(") and not src.contains("func _alive_hvt_units(") and not src.contains("func _nearest_unit_distance("))
