class_name AiTacticalStore
extends RefCounted
## P1：BattleScenario 的 tactical 解析结果/角色注册表助手（把装配器从 AI 数据解析细节中拆出）。
## 纯数据解析结果只读缓存；真正持久状态归 BattleScenario.ai_state（AiTacticalState）；不参与旧 AI 决策。
## 依赖方向：core/ai → systems/ai（纯数据 schema/注册表/resolver），无反向依赖、无 UI 依赖。

const ResolverClass = preload("res://scripts/systems/ai/ai_tactical_resolver.gd")
const RoleRegistryClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")

var roles: AiRoleRegistry = null
var _resolved: Dictionary = {}
var _ai_weights_cache: Dictionary = {}


func prepare(errors: Array[String]) -> void:
	_resolved.clear()
	_ai_weights_cache.clear()
	roles = RoleRegistryClass.new()
	if not roles.load_default():
		for message: String in roles.errors:
			errors.append("AI 角色注册失败：%s" % message)


## P1：保留既有 AI profile 权重/风格解析行为，只是把实现从 BattleScenario 移出以守住 800 行红线。
func ai_weights_of(unit_id: int, profile_ids: Dictionary) -> AiWeights:
	if _ai_weights_cache.has(unit_id):
		return _ai_weights_cache[unit_id] as AiWeights
	var profile_id: String = str(profile_ids.get(unit_id, "default"))
	var data: Dictionary = ContentRegistryClass.load_ai_profile(profile_id)
	if data.is_empty():
		return null
	var weights: AiWeights = AiWeights.from_dict(data)
	_ai_weights_cache[unit_id] = weights
	return weights


func ai_style_of(unit_id: int, style_ids: Dictionary, profile_ids: Dictionary) -> StringName:
	var explicit: StringName = StringName(str(style_ids.get(unit_id, &"")))
	if explicit != &"":
		return explicit
	var weights: AiWeights = ai_weights_of(unit_id, profile_ids)
	if weights == null:
		return &""
	return weights.style


func resolve_unit_from_config(unit_id: int, config_name: String, config: Dictionary, entry: Dictionary,
		profile_id: String, errors: Array[String]) -> void:
	var profile_data: Dictionary = ContentRegistryClass.load_ai_profile(profile_id)
	var profile_tactical: Variant = profile_data.get("tactical", null) if not profile_data.is_empty() else null
	resolve_unit(unit_id, config_name, config.get("tactical", null), profile_tactical,
		entry.get("tactical", null), errors)


func resolve_unit(unit_id: int, config_name: String, unit_layer: Variant, profile_layer: Variant,
		entry_layer: Variant, errors: Array[String]) -> void:
	var resolved: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, entry_layer, roles)
	if not bool(resolved.get("ok", false)):
		for message: Variant in (resolved.get("errors", []) as Array):
			errors.append("单位 %d（%s）tactical：%s" % [unit_id, config_name, str(message)])
	_resolved[unit_id] = {
		"values": (resolved.get("values", {}) as Dictionary).duplicate(true),
		"sources": (resolved.get("sources", {}) as Dictionary).duplicate(true),
	}


func has_unit(unit_id: int) -> bool:
	return _resolved.has(unit_id)


func tactical_of(unit_id: int) -> Dictionary:
	var raw: Variant = _resolved.get(unit_id, null)
	if not (raw is Dictionary):
		push_error("BattleScenario.tactical_of: 未知单位 %d" % unit_id)
		return {"values": {}, "sources": {}}
	var data: Dictionary = raw as Dictionary
	return {
		"values": (data.get("values", {}) as Dictionary).duplicate(true),
		"sources": (data.get("sources", {}) as Dictionary).duplicate(true),
	}


func sources_of(unit_id: int) -> Dictionary:
	var raw: Variant = _resolved.get(unit_id, null)
	if raw is Dictionary:
		return ((raw as Dictionary).get("sources", {}) as Dictionary).duplicate(true)
	return {}


func erase(unit_id: int) -> void:
	_resolved.erase(unit_id)


func forget_unit(unit_id: int, ai_state: AiTacticalState, units: Array) -> void:
	erase(unit_id)
	sync_provenance(ai_state, units)


func role_registry() -> AiRoleRegistry:
	return roles


## 按当前 units 重建/清理 provenance（剪枝 + 写入缓存 sources）。
func sync_provenance(ai_state: AiTacticalState, units: Array) -> void:
	if ai_state == null:
		return
	var valid_ids: Array[int] = []
	for raw_unit: Variant in units:
		if raw_unit is UnitState:
			valid_ids.append((raw_unit as UnitState).unit_id)
	ai_state.prune(valid_ids)
	for raw_unit: Variant in units:
		if not (raw_unit is UnitState):
			continue
		var unit: UnitState = raw_unit as UnitState
		var raw: Variant = _resolved.get(unit.unit_id, null)
		if raw is Dictionary:
			ai_state.set_tactical_provenance(unit.unit_id, (raw as Dictionary).get("sources", {}) as Dictionary)
