class_name TurnStartAction
extends BattleAction
## 逻辑层：一个单位回合的「开始」阶段。
##
## 从 TurnManager 搬过来的三条规则（B 方案重构的一部分）：
##   ① Hediff 结算（先扣血、再递减、归零移除）
##   ② 倒地倒计时递减
##   ③ WILL 崩溃后的强制撤退判定
##
## 搬进来的理由：它们发生在「回合开始时」，只有在行动栈上才能获得 TURN_START 插入点，
## 反应模块（监视 / 借机攻击 / 各种回合外技能）才能挂到这个时机上。
##
## 原子步拆两步：
##   step 1 —— 开 TURN_START 插入点（不改状态，让反应技能先响应）
##   step 2 —— 结算上面三条规则，然后完成


var unit: UnitState
var balance: CombatBalance
var rng: DeterministicRng
var turn_manager: TurnManager
var events: Array

var result: TurnManager.TurnResult = null
var _opened: bool = false


func _init(
	p_unit: UnitState,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_turn_manager: TurnManager,
	p_events: Array
) -> void:
	unit = p_unit
	balance = p_balance
	rng = p_rng
	turn_manager = p_turn_manager
	events = p_events


func step() -> InterruptContext:
	# 第一步：只开插入点，不改任何状态
	if not _opened:
		_opened = true
		_emit(BattleEvent.Kind.TURN_START, unit.unit_id)
		return InterruptContext.make(InterruptContext.Point.TURN_START, unit.unit_id)

	# 第二步：结算回合开始的持续效果
	_settle_turn_start()
	complete()
	return null


func _settle_turn_start() -> void:
	result = TurnManager.TurnResult.new()
	result.unit_id = unit.unit_id

	if unit.is_dead() or unit.is_retreating():
		result.skipped = true
		return

	# ① 自己的回合开始，先清掉上一轮的监视状态（监视只持续一个敌方回合）
	if not unit.is_downed():
		unit.set_on_overwatch(false)

	# ② Hediff 结算
	var was_downed_before: bool = unit.is_downed()
	result.hediff_damage = unit.advance_hediff_turns_by_one()
	if result.hediff_damage > 0:
		_emit(BattleEvent.Kind.DAMAGE_DEALT, unit.unit_id, -1, float(result.hediff_damage), "hediff")
	if unit.is_dead():
		result.died = true
		_on_died()
		return

	# ② 倒地倒计时（倒地者不行动，也不做撤退判定）
	if unit.is_downed():
		# 两种情况下倒计时还没写过，必须在这里补 roll：
		#   1) 本回合刚被 Hediff 打倒（倒地发生在 Hediff 结算内部，那里拿不到随机流）
		#   2) 历史状态里倒计时就是 0（旧存档 / 早期版本留下的倒地者）
		# 而且「倒地那一回合不递减倒计时」（RULE §11.2）——补 roll 的这一回合也不减。
		if not was_downed_before or unit.get_downed_turns_left() <= 0:
			DownedTimer.enter_downed_with_roll(unit, rng, balance)
			unit.set_ap(0)
			return
		result.downed_ticked = true
		if unit.advance_downed_turn():
			result.died = true
			_on_died()
		else:
			unit.set_ap(0)
		return

	# ③ 意志崩溃 -> 强制撤退
	if CombatWill.is_broken(unit.get_will()):
		var chance: float = CombatWill.retreat_chance(
			unit.get_will_max(),
			balance.retreat_base,
			balance.retreat_per_point,
			balance.retreat_min
		)
		if rng != null and rng.roll_chance(chance):
			unit.begin_retreat()
			unit.set_ap(0)
			result.forced_retreat = true
			_emit(BattleEvent.Kind.FORCED_RETREAT, unit.unit_id)
			if turn_manager != null:
				turn_manager.remove_unit(unit.unit_id)


func _on_died() -> void:
	_emit(BattleEvent.Kind.UNIT_DIED, unit.unit_id)
	if turn_manager != null:
		turn_manager.remove_unit(unit.unit_id)


func _emit(kind: int, unit_id: int, other_id: int = -1, amount: float = 0.0, text: String = "") -> void:
	if events != null:
		events.append(BattleEvent.make(kind, unit_id, other_id, amount, text))


func interrupt_unit_id() -> int:
	return unit.unit_id


func interrupt_motive() -> float:
	return unit.attributes.get_final(AttributeSet.MOTIVE)


func label() -> String:
	return "turn_start(u%d)" % unit.unit_id
