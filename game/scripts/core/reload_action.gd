class_name ReloadAction
extends BattleAction
## 逻辑层：换弹。技能栏里的**通用技能**（模块化，不属于任何角色，A-02/A-04）。
##
## 依据 R-27 / RULE §14：
##   换弹消耗 **1 AP**，**不结束回合**。
## AP 上限恒为 2，所以「换弹后还剩 1 AP 可以开火/移动」正是这条规则的用意。
##
## 备弹默认无限（R-37），因此换弹 = 把弹匣补满，不消耗资源。
## 不是「所有武器都能换」：无限弹药武器（近战）与满弹匣都不需要换。


var unit: UnitState
var weapon: WeaponState
## 事件出口。不传时用一个本地空数组接住（GDScript 的 Array 不能是 null）
var events: Array = []
var cost: ApEconomy.Cost

## 本次是否真的换了弹（被拒绝时为 false）
var reloaded: bool = false
## 被拒绝的原因：no_ap / no_weapon / no_reload_needed
var rejected_reason: String = ""


func _init(
	p_unit: UnitState,
	p_weapon: WeaponState,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	unit = p_unit
	weapon = p_weapon
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.reload_cost()


func step() -> InterruptContext:
	# 先校验后扣减（AGENTS.md §3.4）
	if unit == null or weapon == null or weapon.definition == null:
		_reject("no_weapon")
		return null
	if not ApEconomy.can_purchase(unit.get_ap(), cost):
		_reject("no_ap")
		return null
	# 无限弹药的近战、或者弹匣本来就满 -> 无事可做，不白花 1 AP
	if weapon.has_infinite_ammo() or not weapon.needs_reload():
		_reject("no_reload_needed")
		return null

	unit.spend_ap(cost)
	reloaded = weapon.reload()
	_emit_event()
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)


func _emit_event() -> void:
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, float(weapon.ammo), "reload"
	))


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0, "rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func interrupt_motive() -> float:
	if unit == null:
		return 0.0
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "reload(u%d)" % (unit.unit_id if unit != null else -1)
