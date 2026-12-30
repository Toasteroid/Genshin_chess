class_name AreaStrikeAction
extends BattleAction
## 延迟区域轰炸的落弹动作（公用，被 BattleSession 在施法者的下一个自己回合开始前压栈）。
## 只做：读施法者待落弹状态 → 清除 → 对范围内所有「活跃且可被攻击」的单位结算必中伤害。
## 规则：范围伤害走 AreaStrikeFormula（必中，正常过减伤/护甲）；不可被攻击（幽灵隐现）不受影响；
##       施法者自己/友军若在范围内也吃伤（数据口径：所有单位）；每个被命中者发 DAMAGE_DEALT；
##       先在事件里发一条 AREA_STRIKE（带 cells）供表现层在整片区域播爆炸特效。

const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")

var source: UnitState
var units: Array = []
var grid: GridState
var events: Array = []
var balance: CombatBalance
var hit_results: Array[Dictionary] = []
var rejected_reason: String = ""
var strike_cells: Array = []
var strike_label: String = ""


func _init(
	p_source: UnitState,
	p_units: Array,
	p_grid: GridState,
	p_events: Array = [],
	p_balance: CombatBalance = null
) -> void:
	source = p_source
	units = p_units
	grid = p_grid
	events = p_events
	balance = p_balance


func step() -> InterruptContext:
	if source == null or grid == null or balance == null:
		_reject("no_rule_context")
		return null
	if not source.has_area_strike():
		_reject("no_area_strike")
		return null
	var zones: Array = source.area_strikes()
	source.clear_area_strikes()
	strike_cells = []
	if zones.is_empty():
		_reject("no_rule_data")
		return null
	var dmg_mul: float = source.attributes.get_final(AttributeSet.DMGMUL)
	var dmg_plus: float = source.attributes.get_final(AttributeSet.DMGPLUS)
	# 每个落弹区各自结算（火力支援 = 3 个 3×3，各发一条 AREA_STRIKE 特效事件、各吃各的 12 点）。
	for raw_zone: Variant in zones:
		var zone: Dictionary = raw_zone as Dictionary
		var cells: Array = zone.get("cells", []) as Array
		var base: float = float(zone.get("damage", 0.0))
		var zone_label: String = str(zone.get("label", "area_strike"))
		if base <= 0.0 or cells.is_empty():
			continue
		strike_label = zone_label
		strike_cells.append_array(cells)
		events.append(BattleEvent.make(
			BattleEvent.Kind.AREA_STRIKE, source.unit_id, -1, base, zone_label, cells))
		var area: Dictionary = {}
		for raw: Variant in cells:
			if raw is Vector2i:
				area[raw] = true
		for raw_unit: Variant in units:
			var unit: UnitState = raw_unit as UnitState
			if unit == null or not unit.is_active():
				continue
			if unit.is_untargetable():
				continue   # 幽灵隐现：任何伤害都影响不到它
			# 多格预留（ARCHITECTURE.md §9.3）：判定口径 = 落弹格集合 ∩ 单位 footprint（1×1 时就是锚点那格）；
			# 每个单位在每个落弹区里只结算一次（循环本身就是按单位走的，多格不会重复扣血）。
			var hit: bool = false
			for unit_cell: Vector2i in grid.get_cells_of(unit.unit_id):
				if area.has(unit_cell):
					hit = true
					break
			if not hit:
				continue
			var shoot_dim: float = unit.attributes.get_final(AttributeSet.SHOOT_DIM)
			var armor_value: float = unit.attributes.get_final(AttributeSet.ARMOR)
			var damage: float = AreaStrikeFormulaClass.damage(
				base, dmg_mul, dmg_plus, shoot_dim, armor_value, balance.damage_floor)
			if damage <= 0.0:
				# 命中但护甲完全吸收：BLOCK 反馈（仍不走盾/HP）
				if CombatDamage.fully_absorbed_by_armor(base, dmg_mul, dmg_plus, shoot_dim, armor_value, balance.damage_floor):
					events.append(BattleEvent.make(
						BattleEvent.Kind.ARMOR_BLOCKED, source.unit_id, unit.unit_id, 0.0, zone_label))
				continue
			var shield_before: float = unit.get_shield()
			var outcome: UnitState.DamageOutcome = unit.apply_damage(damage)
			var shield_damage: float = maxf(0.0, shield_before - outcome.shield_after)
			hit_results.append({"unit_id": unit.unit_id, "damage": damage,
				"hp_damage": outcome.hp_damage, "shield_damage": shield_damage})
			# 护盾反馈与普通开火同口径：先盾伤（银灰 -X）/破盾，再按实际 HP 伤害发 DAMAGE_DEALT。
			if shield_damage > 0.0:
				events.append(BattleEvent.make(
					BattleEvent.Kind.SHIELD_DAMAGED, source.unit_id, unit.unit_id, shield_damage, zone_label))
				if shield_before > 0.0 and outcome.shield_after <= 0.0:
					events.append(BattleEvent.make(
						BattleEvent.Kind.SHIELD_BROKEN, source.unit_id, unit.unit_id, 0.0, zone_label))
			if outcome.hp_damage > 0:
				events.append(BattleEvent.make(
					BattleEvent.Kind.DAMAGE_DEALT, source.unit_id, unit.unit_id, float(outcome.hp_damage), zone_label))
	if strike_cells.is_empty():
		_reject("no_rule_data")
		return null
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, source.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("AreaStrikeAction rejected: %s（source=%s）" % [reason, str(source)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, source.unit_id if source != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return source.unit_id if source != null else -1


func label() -> String:
	return "area_strike(u%d %s)" % [source.unit_id if source != null else -1, strike_label]
