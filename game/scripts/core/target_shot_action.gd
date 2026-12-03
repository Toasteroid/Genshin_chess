class_name TargetShotAction
extends BattleAction
## 逻辑层：射击靶子（可破坏道具）。
##
## 为什么单独成动作：靶子不是单位，走不了 AttackAction（那套是 volley/闪避/掩体/监视）。
## 教学靶只考「瞄准 + 消耗 AP」：必中、每次 1 点耐久；AP 规则与主武器一致（消耗全部剩余 AP、结束回合）。
## 伤害/命中公式一行不写：本动作只扣 AP + 调 TargetState.damage，符合 AGENTS §3.2 公式集中化。

const TARGET_SHOT_DAMAGE: int = 1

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


func _init(
	p_attacker: UnitState,
	p_cell: Vector2i,
	p_targets: TargetState,
	p_events: Array = [],
	p_cost: ApEconomy.Cost = null,
	p_slot: String = "main",
	p_weapon: WeaponState = null
) -> void:
	attacker = p_attacker
	cell = p_cell
	targets = p_targets
	events = p_events
	cost = p_cost if p_cost != null else ApEconomy.all_remaining()
	slot = p_slot if p_slot == "secondary" else "main"
	weapon = p_weapon


func step() -> InterruptContext:
	# 先校验后扣减（AGENTS §3.4）
	if attacker == null or targets == null:
		_reject("no_attacker")
		return null
	if not targets.has(cell):
		_reject("no_target")
		return null
	if not ApEconomy.can_purchase(attacker.get_ap(), cost):
		_reject("no_ap")
		return null
	if weapon != null and not weapon.has_infinite_ammo() and weapon.ammo <= 0:
		_reject("no_ammo")
		return null
	if weapon != null:
		weapon.spend(1)
	attacker.spend_ap(cost)
	# 靶场同样算一次开火：飞行（居高临下）在这里也必须扣次数。
	if attacker.is_flying():
		attacker.consume_flying_shot()
	fired = true
	destroyed_now = targets.damage(cell, TARGET_SHOT_DAMAGE)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, attacker.unit_id, -1, float(attacker.get_ap()), "target_shot"
	))
	if destroyed_now:
		# 事件只是日志；「靶子没了」的权威通道是 TargetState.destroyed(cell) 信号（不把坐标压进 float）
		events.append(BattleEvent.make(
			BattleEvent.Kind.TARGET_DESTROYED, attacker.unit_id, -1, 0.0, "target@%d,%d" % [cell.x, cell.y]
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
