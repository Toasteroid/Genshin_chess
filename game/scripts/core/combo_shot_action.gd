class_name ComboShotAction
extends BattleAction
## R-10：连击特效给的**一次额外主武器射击**（不耗 AP、不结束回合、不能循环触发）。
##
## 三条约束落在本类：
##   ① 必须先有欠账（UnitState.has_combo_shot()）—— 状态归单位，本类只消费；
##   ② 0 AP（内层 AttackAction 用 ApEconomy.free_action()）；
##   ③ 不能循环（内层 allow_combo = false），所以打完这一枪不会再欠一枪。
##
## 结算链路**完全复用 AttackAction**（A-21：命中链只有一份），本类只加前置校验与欠账消费。
## 内层 action 会把 SHOT_RESOLVED / DAMAGE_DEALT 插入点原样返回，反应模块照常工作。

var unit: UnitState
var inner: AttackAction
var events: Array
var _started: bool = false


func _init(p_unit: UnitState, p_inner: AttackAction, p_events: Array = []) -> void:
	unit = p_unit
	inner = p_inner
	events = p_events


## 构造：代价固定 0 AP、并关掉连击（不能循环）。
static func build(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable,
	balance: CombatBalance,
	rng: DeterministicRng,
	events: Array
) -> ComboShotAction:
	if attacker == null or defender == null or weapon == null:
		return null
	var attack: AttackAction = AttackAction.new(
		attacker, defender, weapon, attacker_cell, defender_cell, defender_is_exposed,
		cell_kind_of, balance, rng, events, ApEconomy.free_action(), false
	)
	return ComboShotAction.new(attacker, attack, events)


## 士气广播等回调：转发给内层开火，调用方不必关心内层结构。
func set_on_damage(callback: Callable) -> void:
	if inner != null:
		inner.on_damage = callback


func step() -> InterruptContext:
	if is_finished():
		return null
	if not _started:
		_started = true
		if unit == null or inner == null or not unit.has_combo_shot():
			_reject("no_combo_shot")
			return null
		unit.consume_combo_shot()
	var context: InterruptContext = inner.step()
	if inner.is_finished():
		complete()
	return context


func _reject(reason: String) -> void:
	# AGENTS §11：连击打不出去必须留痕，否则就是「点了没反应」
	push_warning("[连击] u%s 连击射击被拒：%s" % [
		str(unit.unit_id) if unit != null else "-", reason])
	if events != null:
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED,
			unit.unit_id if unit != null else -1, -1, 0.0, "rejected:" + reason
		))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func interrupt_motive() -> float:
	if unit == null:
		return 0.0
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "combo_shot(u%d)" % (unit.unit_id if unit != null else -1)
