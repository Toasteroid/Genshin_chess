class_name AreaStrikeCastAction
extends BattleAction
## 延迟区域轰炸的施放：登记 N 个落弹区（centers），到施法者下个自己回合开始前由 AreaStrikeAction 落弹。
## 单落点（燃烧羽翼：centers = [目标格]）与多落点（火力支援：3 个 3×3）走同一条路径，不再有并集特例。
## 落弹形状（radius / skip_corners）由技能数据给：5×5 去四角 = 21 格（燃烧羽翼）；3×3 实心 = 9 格（火力支援）。

const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")

var caster: UnitState
## 每个落弹区一个中心格（登记顺序 = 施放顺序）；center = 第一个中心（日志/显示用）。
var centers: Array[Vector2i] = []
var center: Vector2i = Vector2i(-1, -1)
var grid: GridState
var units: Array = []
var events: Array = []
var cost: ApEconomy.Cost
var skill_label: String = "area_strike"
var damage: int = 12
var radius: int = 2
var cooldown: int = 0
var skip_corners: bool = true
## 显式形状（模块清单 §3.3）：每个元素是一个 zone 的 cells 数组（绝对格）。
## 非空时走「形状策略给的格」路径：不走 radius、不要求中心有敌人（翔风剑行列带 / 视差双 9×9 / 偏差打击 45° 射线）。
var explicit_zones: Array = []
var cells: Array = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_centers: Array,
	p_grid: GridState,
	p_units: Array,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_label: String = "area_strike",
	p_damage: int = 12,
	p_radius: int = 2,
	p_cooldown: int = 0,
	p_skip_corners: bool = true,
	p_explicit_zones: Array = []
) -> void:
	caster = p_caster
	for raw_center: Variant in p_centers:
		if raw_center is Vector2i:
			centers.append(raw_center)
	center = centers[0] if not centers.is_empty() else Vector2i(-1, -1)
	grid = p_grid
	units = p_units
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.fixed_cost(2, true)
	skill_label = p_label
	damage = p_damage
	radius = p_radius
	cooldown = p_cooldown
	skip_corners = p_skip_corners
	explicit_zones = p_explicit_zones.duplicate()


func step() -> InterruptContext:
	if caster == null or grid == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if caster.has_area_strike():
		_reject("already_pending")
		return null
	if centers.is_empty() and explicit_zones.is_empty():
		_reject("no_target_center")
		return null
	var any_enemy: bool = false
	var zones: Array = []
	var pending_cells: Array = []
	# 显式形状（ARCHITECTURE / 模块清单 §3.3）：翔风剑的行列带、视差的双 9×9、偏差打击的 45° 射线 ——
	# cells 由形状策略给定，不再走「中心 + radius」；也不要求中心格有敌人（整条带/整片区域都可能为空）。
	for raw_explicit: Variant in explicit_zones:
		var explicit_cells: Array = []
		for raw_cell: Variant in (raw_explicit as Array):
			if raw_cell is Vector2i and grid.is_inside(raw_cell):
				explicit_cells.append(raw_cell)
		if explicit_cells.is_empty():
			continue
		zones.append({"center": explicit_cells[0] as Vector2i, "cells": explicit_cells})
		pending_cells.append_array(explicit_cells)
		any_enemy = true
	# 用户 2026-12-30 bug 9：显式形状（翔风剑/视差/偏差打击）已给出全部落弹格 —— 不能再走
	# 「centers + radius」旧路径；旧代码两段都跑：除 5040 格剑带外还在 aim 格多登记了一个 radius=1 的 5 格落弹区
	# （二次伤害 + 落弹时冒出一个推不出行列的 AREA_STRIKE 让灵剑特效报 lines_fail）。
	if explicit_zones.is_empty():
		for zone_center: Vector2i in centers:
			if not grid.is_inside(zone_center):
				_reject("no_target_center")
				return null
			if _center_has_enemy_unit(zone_center):
				any_enemy = true
			var zone_cells: Array = []
			for raw: Variant in AreaStrikeFormulaClass.cells_for(zone_center, radius, skip_corners):
				if raw is Vector2i and grid.is_inside(raw):
					zone_cells.append(raw)
			if zone_cells.is_empty():
				continue
			zones.append({"center": zone_center, "cells": zone_cells})
			pending_cells.append_array(zone_cells)
	if not any_enemy:
		_reject("no_target_center")
		return null
	if zones.is_empty():
		_reject("no_cells")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	# 每个落弹区各自登记（各自有中心 / 格 / 伤害），不是把三个区并成一份
	for raw_zone: Variant in zones:
		var zone: Dictionary = raw_zone as Dictionary
		caster.add_area_strike(zone["center"] as Vector2i, zone["cells"] as Array, damage, skill_label)
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	cells = pending_cells
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(pending_cells.size()),
		"area_strike_cast", [], str(skill_label)))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _center_has_enemy_unit(p_center: Vector2i) -> bool:
	var occupant_id: int = grid.get_occupant(p_center)
	if occupant_id < 0:
		return false
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.is_active():
			continue
		if unit.unit_id == occupant_id and unit.side != caster.side:
			return true
	return false


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("AreaStrikeCastAction rejected: %s（caster=%s center=%s）" % [reason, str(caster), str(center)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "area_strike_cast(%s @%d 区)" % [skill_label, centers.size()]
