class_name AuraField
extends RefCounted
## 「在场光环」的唯一同步入口（vol5 指挥官【指挥】等）。
## 规则：光环源活着在场 → 同阵营单位（含自己）带光环 Hediff；光环源不在场 → 摘掉。
## 光环的数值全在 data/hediffs/*.json（普通 Hediff），本模块只管「该不该在身上」。
## 调用点：BattleSession 在每个回合开始时同步一次（最迟一个回合内生效/失效）。


## units: 场上全部 UnitState；lookup: hediff id → HediffDefinition（BattleSession.hediff_lookup）。
## 返回本次发生变化的 (unit_id, hediff_id) 列表（日志/测试用）。
static func sync(units: Array, lookup: Callable, events: Array = []) -> Array:
	var changed: Array = []
	if units.is_empty():
		return changed
	# 1) 场上的光环源：阵营 → { hediff_id → 源 unit_id }
	var sources: Dictionary = {}
	for raw: Variant in units:
		var source: UnitState = raw as UnitState
		if source == null or not source.is_active():
			continue
		var aura_id: String = source.aura_hediff_id()
		if aura_id.is_empty():
			continue
		if not sources.has(source.side):
			sources[source.side] = {}
		(sources[source.side] as Dictionary)[aura_id] = source.unit_id
	# 2) 逐个单位对齐「该有的」与「已经挂着的」
	for raw2: Variant in units:
		var unit: UnitState = raw2 as UnitState
		if unit == null or not unit.is_active():
			continue
		var wanted: Dictionary = sources.get(unit.side, {})
		# 2a) 摘掉不该再有的
		for aura_id: String in unit.aura_hediff_ids():
			if wanted.has(aura_id):
				continue
			unit.remove_hediff(aura_id)
			unit.forget_aura_hediff(aura_id)
			changed.append({"unit_id": unit.unit_id, "hediff": aura_id, "applied": false})
		# 2b) 补上该有的
		for aura_id2: String in wanted.keys():
			if unit.has_hediff(aura_id2) and unit.aura_hediff_ids().has(aura_id2):
				continue
			var definition: HediffDefinition = null
			if lookup.is_valid():
				definition = lookup.call(aura_id2) as HediffDefinition
			if definition == null:
				push_warning("[光环] 找不到 Hediff 定义 %s（源 u%s），跳过" % [aura_id2, str(wanted[aura_id2])])
				continue
			unit.apply_hediff(definition)
			unit.note_aura_hediff(aura_id2)
			changed.append({"unit_id": unit.unit_id, "hediff": aura_id2, "applied": true})
	return changed
