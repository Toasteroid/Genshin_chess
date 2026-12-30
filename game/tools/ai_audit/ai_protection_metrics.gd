extends RefCounted
## P0 保护/高价值目标（HVT）指标：纯静态离线诊断 helper（不进入游戏逻辑、不写游戏状态）。
## 口径与 ai_behavior_report.gd 原实现逐项一致；抽出供报告工具与夹具守卫共用。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const MetricsClass = preload("res://tools/ai_audit/ai_behavior_metrics.gd")
const HVT_TAG: String = "fragile_high_value"
const HVT_REASON: String = "no fragile_high_value tactical tags in current roster (placeholder until P1/P3)"


## 当前敌方名单里带 fragile_high_value tactical 标签的 config_id（去重排序，缺配置跳过）。
static func hvt_config_ids(scenario: BattleScenario) -> Array[String]:
	var found: Dictionary = {}
	if scenario == null:
		return []
	for unit: UnitState in scenario.units:
		if unit.side != UnitState.Side.ENEMY or found.has(unit.config_id):
			continue
		var cfg_path: String = "res://data/units/%s.json" % unit.config_id
		if not FileAccess.file_exists(cfg_path):
			continue
		var cfg: Dictionary = ConfigLoader.read_json(cfg_path)
		var tactical: Variant = cfg.get("tactical", null)
		if not (tactical is Dictionary):
			continue
		var tags: Variant = (tactical as Dictionary).get("tags", [])
		if tags is Array and (tags as Array).has(HVT_TAG):
			found[unit.config_id] = true
	var out: Array[String] = []
	for key: Variant in found.keys():
		out.append(str(key))
	out.sort()
	return out


static func new_protection(hvt_configs: Array[String]) -> Dictionary:
	var protection: Dictionary = {
		"available": not hvt_configs.is_empty(),
		"hvt_config_ids": hvt_configs.duplicate(),
		"hvt_present_decisions": 0,
		"ally_decisions_while_hvt": 0,
		"ally_near_hvt_count": 0,
		"ally_hvt_distance_sum": 0.0,
	}
	if hvt_configs.is_empty():
		protection["reason"] = HVT_REASON
	return protection


## 记录一次敌方决策（与报告工具原逻辑一致：HVT 存活时统计在场决策与友军距离/近卫）。
static func record_enemy_decision(protection: Dictionary, scenario: BattleScenario, actor: UnitState,
		actor_cell: Vector2i, hvt_configs: Array[String]) -> void:
	if protection.is_empty() or scenario == null or actor == null or hvt_configs.is_empty():
		return
	var alive_hvt: Array[UnitState] = _alive_hvt_units(scenario, hvt_configs)
	if alive_hvt.is_empty():
		return
	_bump(protection, "hvt_present_decisions")
	var is_hvt: bool = hvt_configs.has(actor.config_id)
	if not is_hvt:
		_bump(protection, "ally_decisions_while_hvt")
		var dist: int = _nearest_unit_distance(actor_cell, alive_hvt, scenario)
		if dist >= 0:
			_bump_float(protection, "ally_hvt_distance_sum", float(dist))
			if dist <= 4:
				_bump(protection, "ally_near_hvt_count")


static func finalize_protection(protection: Dictionary) -> void:
	if protection.is_empty():
		return
	if int(protection.get("ally_decisions_while_hvt", 0)) > 0:
		protection["ally_near_hvt_ratio"] = MetricsClass.round3(float(protection.get("ally_near_hvt_count", 0)) / float(protection.get("ally_decisions_while_hvt", 1)))
		protection["ally_avg_distance_to_hvt"] = MetricsClass.round3(float(protection.get("ally_hvt_distance_sum", 0.0)) / float(protection.get("ally_decisions_while_hvt", 1)))
	else:
		protection["ally_near_hvt_ratio"] = 0.0
		protection["ally_avg_distance_to_hvt"] = 0.0
	protection.erase("ally_hvt_distance_sum")


static func _alive_hvt_units(scenario: BattleScenario, hvt_configs: Array[String]) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for unit: UnitState in scenario.units:
		if unit.side != UnitState.Side.ENEMY or unit.is_gone() or unit.is_dead():
			continue
		if hvt_configs.has(unit.config_id):
			out.append(unit)
	return out


static func _nearest_unit_distance(origin: Vector2i, units: Array[UnitState], scenario: BattleScenario) -> int:
	var best: int = -1
	for unit: UnitState in units:
		var cell: Vector2i = scenario.grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var dist: int = maxi(absi(cell.x - origin.x), absi(cell.y - origin.y))
		if best < 0 or dist < best:
			best = dist
	return best


static func _bump(d: Dictionary, key: String) -> void:
	d[key] = int(d.get(key, 0)) + 1


static func _bump_float(d: Dictionary, key: String, amount: float) -> void:
	d[key] = float(d.get(key, 0.0)) + amount
