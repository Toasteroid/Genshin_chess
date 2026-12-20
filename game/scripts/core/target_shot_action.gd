class_name TargetShotAction
extends BattleAction
## 逻辑层：射击靶子（可破坏道具）。
##
## 靶子不是单位，不能直接走 AttackAction；但开火规则不能因此分叉。
## 本类只是行动栈适配器：射程/LoS/AP/弹药/伤害全部转调 CombatFireService。
## 训练靶的「必中」是 PropTarget 的策略，不是这里另写一条命中链。

const CombatFireServiceClass = preload("res://scripts/core/combat_fire_service.gd")

var attacker: UnitState
var cell: Vector2i
var targets: TargetState
var events: Array = []
var cost: ApEconomy.Cost
## "main" / "secondary"：只用于事件/剧本统计（weapon_fired），不影响伤害
var slot: String = "main"
var fired: bool = false
var destroyed_now: bool = false
var rejected_reason: String = ""
## 实际使用的武器（靶场第二枪/弹药显示用；旧测试可不传）
var weapon: WeaponState = null
## 靶场也是开火：LoS 的唯一判定入口在这里，和 3v3 共用 CombatTargeting。
var attacker_cell: Vector2i = Vector2i(-1, -1)
var cell_kind_of: Callable = Callable()


func _init(
	p_attacker: UnitState,
	p_cell: Vector2i,
	p_targets: TargetState,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_slot: String = "main",
	p_weapon: WeaponState = null,
	p_attacker_cell: Vector2i = Vector2i(-1, -1),
	p_cell_kind_of: Callable = Callable()
) -> void:
	attacker = p_attacker
	cell = p_cell
	targets = p_targets
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.all_remaining()
	slot = p_slot if p_slot in ["secondary", "melee"] else "main"
	weapon = p_weapon
	attacker_cell = p_attacker_cell
	cell_kind_of = p_cell_kind_of


## 纯校验：只转调 CombatFireService，动作本身不再拥有规则。
func validate() -> String:
	return CombatFireServiceClass.validate_prop(
		attacker, cell, targets, cost, weapon, attacker_cell, cell_kind_of)


## 只读预判：探身判定位置/命中链与真实结算一致，供靶场瞄准线使用。
func preview() -> AttackResolver.VolleyPreview:
	return CombatFireServiceClass.preview_prop(
		attacker, cell, targets, weapon, attacker_cell, cell_kind_of)


func step() -> InterruptContext:
	# 规则/扣减/伤害全部在 CombatFireService；这里只保留行动栈事件。
	var outcome: Dictionary = CombatFireServiceClass.resolve_prop(
		attacker, cell, targets, cost, weapon, attacker_cell, cell_kind_of)
	if not bool(outcome.get("ok", false)):
		_reject(str(outcome.get("reason", "no_target")))
		return null
	fired = true
	destroyed_now = bool(outcome.get("destroyed_now", false))
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id, -1, float(attacker.get_ap()), "target_shot"
	))
	if destroyed_now:
		# 事件只是日志；「靶子没了」的权威通道是 TargetState.destroyed(cell) 信号（不把坐标压进 float）
		events.append(BattleEvent.make(
			BattleEvent.Kind.TARGET_DESTROYED, attacker.unit_id, -1, 0.0,
			"target@%d,%d" % [cell.x, cell.y], [], slot
		))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, attacker.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		attacker.unit_id if attacker != null else -1, -1, 0.0, "rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return attacker.unit_id if attacker != null else -1


func interrupt_motive() -> float:
	if attacker == null:
		return 0.0
	return attacker.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "target_shot(%d)" % (attacker.unit_id if attacker != null else -1)
