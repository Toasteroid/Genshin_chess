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
## 技能参数（来自技能 JSON；缺省 = 沃雅妮莎【伴尔共沦】口径）：
##   chance_base    基础成功率（伴尔共沦 1.15 / 心灵的终结 0.90 / 心灵的终结·I 1.00）
##   will_penalty   目标每 1 点 WILL 扣减的成功率（默认 0.01）
##   duration_turns 控制持续的被控单位回合数（0 = 无限持续）
##   heal_to_full   控制成功是否补满目标 HP（伴尔共沦 true）
var params: Dictionary = {}
## vol5 军法（愚人众指挥官被动）：被心控的目标若其同阵营有带 `military_law` 被动的活跃单位 → 立刻处决。
## units = 场上全部单位（由调用方给；空 = 不做军法判定，不静默改行为）。
var units: Array = []


func _init(
	p_caster: UnitState,
	p_targets: Array,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_servant_hediff: HediffDefinition = null,
	p_crown_hediff: HediffDefinition = null,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_params: Dictionary = {},
	p_units: Array = []
) -> void:
	caster = p_caster
	targets = p_targets
	balance = p_balance
	rng = p_rng
	servant_hediff = p_servant_hediff
	crown_hediff = p_crown_hediff
	events = p_events
	cost = p_cost
	params = p_params
	units = p_units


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

	var chance_base: float = float(params.get("chance_base", ControlFormula.DEFAULT_BASE))
	var will_penalty: float = float(params.get("will_penalty", ControlFormula.DEFAULT_WILL_PENALTY))
	var duration_turns: int = maxi(0, int(params.get("duration_turns", 0)))
	var heal_to_full: bool = bool(params.get("heal_to_full", true))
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
		var chance: float = ControlFormula.success_chance(
			target.attributes.get_final(AttributeSet.WILL), chance_base, will_penalty)
		if not rng.roll_chance(chance):
			events.append(BattleEvent.make(
				BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance, "control:fail"
			))
			continue
		target.set_controlled_by(caster.unit_id, caster.side, duration_turns)
		if heal_to_full:
			target.heal(target.get_max_hp())
		if servant_hediff != null:
			target.apply_hediff(servant_hediff)
		controlled_ids.append(target.unit_id)
		caster.add_controlled_id(target.unit_id)
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, target.unit_id, chance, "control:ok"
		))
		_enforce_military_law(target)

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


## 军法（vol5 愚人众指挥官【军法】被动，模块清单 §3.8）：被心控的友方单位立刻被处决
## （真实伤害 = 当前生命值，绕盾/甲）。触发点唯一 = 控制成功；执行者 = 目标同阵营里带 military_law 被动的活跃单位。
## 不写死单位 id / 阵营：谁带被动谁执行。
func _enforce_military_law(target: UnitState) -> void:
	for raw: Variant in units:
		var officer: UnitState = raw as UnitState
		if officer == null or not officer.is_active() or officer.unit_id == target.unit_id:
			continue
		# 被心控目标的 side 已改成控制者阵营（set_controlled_by）→ 用「不是控制者阵营」判它的原阵营
		if officer.side == caster.side or not officer.has_passive("military_law"):
			continue
		var hp_now: int = target.get_hp()
		if hp_now <= 0:
			return
		target.apply_direct_hp_loss(hp_now)
		events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, officer.unit_id, target.unit_id, float(hp_now),
			"military_law_execute"))
		return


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
