class_name CrouchAction
extends BattleAction
## 逻辑层：蹲伏（UI-20 / R-26）。
##
## 规则（RULE §13.3 + §14）：
##   · 消耗**全部剩余 AP 并结束回合**（AP=1 时也可发起，只扣 1）；
##   · 本质是一个 Hediff：持盾用 `crouch_shield`（DEF +40），否则 `crouch_other`（DEF +10）；
##   · 持续到**自己下一个回合开始**（Hediff 的 duration 负责）；
##   · 蹲伏立刻清除燃烧类 Hediff（`cleared_by_crouch`）；
##   · 期间不能攻击/监视/移动 —— 由 `UnitState.is_crouched()` 与回合结束共同保证。
##
## 本类**不含数值**：DEF 加成写在 `data/hediffs/*.json` 里，这里只负责挑选与施加。


var unit: UnitState
## 由调用方按 `hediff_id_for()` 选好并传入（本类不依赖 HediffRegistry）
var definition: HediffDefinition
var events: Array = []
var cost: ApEconomy.Cost

## 是否真的蹲下了（被拒绝时为 false）
var crouched: bool = false
## 被拒绝的原因：no_ap / no_unit / already_crouched / no_definition
var rejected_reason: String = ""
## 蹲伏顺手清掉的燃烧类 Hediff id
var cleared: Array[String] = []


## 按武器挑蹲伏 Hediff：主武器带 `shield` 特效 -> 持盾版，否则普通版。
## 数据驱动（A-01）：不在这里写任何数值，只决定用哪份定义。
static func hediff_id_for(main_weapon: WeaponState) -> String:
	if main_weapon != null and main_weapon.definition != null \
			and main_weapon.definition.has_effect("shield"):
		return "crouch_shield"
	return "crouch_other"


func _init(
	p_unit: UnitState,
	p_definition: HediffDefinition,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	unit = p_unit
	definition = p_definition
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.all_remaining()


func step() -> InterruptContext:
	if unit == null:
		_reject("no_unit")
		return null
	if definition == null:
		_reject("no_definition")
		return null
	# 先校验后扣减（AGENTS.md §3.4）
	if not ApEconomy.can_purchase(unit.get_ap(), cost):
		_reject("no_ap")
		return null
	# 已经蹲着了：不白花 AP
	if unit.is_crouched():
		_reject("already_crouched")
		return null

	unit.spend_ap(cost)
	unit.apply_hediff(definition)
	# 蹲伏立刻扑灭燃烧（D4）
	cleared = unit.clear_hediffs_by_crouch()
	crouched = true
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0, "crouch:" + definition.id))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, unit.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		unit.unit_id if unit != null else -1, -1, 0.0, "rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return unit.unit_id if unit != null else -1


func interrupt_motive() -> float:
	if unit == null:
		return 0.0
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "crouch(u%d, %s)" % [unit.unit_id if unit != null else -1,
		definition.id if definition != null else "?"]
