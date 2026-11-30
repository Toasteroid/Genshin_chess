class_name ControlAction
extends BattleAction
## 沃雅妮莎【伴尔共沦】：控制最多 3 名敌人使其为自己战斗。
## 语义（用户 2026-11-29 拍板）：成功率 = 115% - WILL；被控敌人**由玩家手动操作**、**无限持续**（直到死亡）；
## 控制成功一次性补满 HP 并加 DMGPLUS+3；自身获得「每名控制体 +1 易伤」。
## 本动作只改 UnitState 的受控状态与 Hediff，不改棋盘/回合外系统。

var caster: UnitState
var targets: Array = []
var balance: CombatBalance
var rng: DeterministicRng
var events: Array = []
var cost: ApEconomy.Cost
var servant_hediff: HediffDefinition
var crown_hediff: HediffDefinition

var controlled_ids: Array[int] = []
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_targets: Array,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_servant_hediff: HediffDefinition = null,
	p_crown_hediff: HediffDefinition = null,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null
) -> void:
	caster = p_caster
	targets = p_targets
	balance = p_balance
	rng = p_rng
	servant_hediff = p_servant_hediff
	crown_hediff = p_crown_hediff
	events = p_events
	cost = p_cost


func step() -> InterruptContext:
	if caster == null or caster.is_gone() or targets.is_empty():
		_reject("no_target")
		return null
	var effective_cost: ApEconomy.Cost = cost
	if effective_cost == null:
		effective_cost = ApEconomy.fixed_cost(mini(caster.get_ap(), 2), true)
	if not ApEconomy.can_purchase(caster.get_ap(), effective_cost):
		_reject("no_ap")
		return null
	caster.spend_ap(effective_cost)

	controlled_ids.clear()
	for raw: Variant in targets:
		var target: UnitState = raw as UnitState
		if target == null or target.is_gone() or target.is_controlled():
			continue
		if target.has_passive("control_immune"):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, 0.0, "control:immune"
			))
			continue
		if not ControlFormula.can_control(target.rank):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, 0.0, "control:immune"
			))
			continue
		var chance: float = ControlFormula.success_chance(target.attributes.get_final(AttributeSet.WILL))
		if not rng.roll_chance(chance):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance, "control:fail"
			))
			continue
		target.set_controlled_by(caster.unit_id)
		target.heal(target.get_max_hp())
		if servant_hediff != null:
			target.apply_hediff(servant_hediff)
		controlled_ids.append(target.unit_id)
		caster.add_controlled_id(target.unit_id)
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance, "control:ok"
		))

	# 加冕：自身易伤层数 = 当前控制数（同时记下定义，回合开始重算）
	if crown_hediff != null:
		caster.set_crown_definition(crown_hediff)
		var count: int = caster.controlled_ids().size()
		if count > 0:
			caster.apply_hediff_stacks(crown_hediff, count)
		else:
			caster.remove_hediff(str(crown_hediff.id))

	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func interrupt_motive() -> float:
	if caster == null:
		return 0.0
	return caster.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "control(u%d x%d)" % [caster.unit_id if caster != null else -1, controlled_ids.size()]
