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
## 原子步（A-15 粒度：Hediff 按个）：
##   step 1        —— 开 TURN_START 插入点（不改状态，让反应技能先响应）
##   step 2..N+1   —— 每隔一个 Hediff 结算一次，每次结算完开 HEDIFF_TICK 插入点
##   step N+2      —— 倒地倒计时 / WILL 撤退判定，然后完成


var unit: UnitState
var balance: CombatBalance
var rng: DeterministicRng
var turn_manager: TurnManager
var events: Array

var result: TurnManager.TurnResult = null
var _opened: bool = false
var _hediffs_done: bool = false
var _overwatch_cleared: bool = false
## 下一个要结算的 Hediff 下标。被移除时**不前进**（后一个会顶到同一位置），
## 否则会跳过或重复结算同一个 Hediff。
var _hediff_cursor: int = 0
## 「本回合开始前是否已经倒地」——必须在结算 Hediff **之前**取，
## 否则被 Hediff 打倒的那一回合会被误判成「早就倒地」，从而跳过补 roll（R-40 的坑）。
var _was_downed_before: bool = false
## 本回合的 AP 上限修正只在回合开始时生效一次（之后 Hediff 正常递减/清除）。
var _ap_capped: bool = false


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
		result = TurnManager.TurnResult.new()
		result.unit_id = unit.unit_id
		_was_downed_before = unit.is_downed()
		_emit(BattleEvent.Kind.TURN_START, unit.unit_id)
		return InterruptContext.make(InterruptContext.Point.TURN_START, unit.unit_id)

	# 第二步起：Hediff 一个一个结算，每个结算完都开一次 HEDIFF_TICK
	if not _hediffs_done:
		if unit.is_dead() or unit.is_retreating():
			result.skipped = true
			_hediffs_done = true
			return null
		# ① 自己的回合开始：先读取 Hediff 对 AP 上限的修正（迷茫等），再清上一轮的监视状态
		if not _ap_capped:
			_ap_capped = true
			var ap_delta: int = unit.hediff_ap_max_delta()
			if ap_delta != 0 and balance != null:
				unit.apply_turn_ap_cap(maxi(0, balance.ap_max + ap_delta))
			# 网困：整回合用于解开渔网（本回合 AP 压到 0），随后移除 Hediff
			var spent_turn_ids: Array[String] = unit.consume_turn_skip_hediffs()
			if not spent_turn_ids.is_empty():
				unit.apply_turn_ap_cap(0)
				unit.set_ap(0)
				result.turn_spent = true
				_emit(BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0,
					"turn_spent:" + ",".join(spent_turn_ids))
			# 脚底抹油：上一大回合结束触发的 SPEED+5 在本回合生效（回合结束由 TurnEndAction 收掉）
			if unit.is_slip_active() and not unit.attributes.has_modifier("passive:jeremia_slip_speed"):
				unit.attributes.set_modifier("passive:jeremia_slip_speed", {AttributeSet.SPEED: 5.0}, {}, {})
		if not _overwatch_cleared:
			_overwatch_cleared = true
			if not unit.is_downed():
				unit.set_on_overwatch(false)
		return _step_one_hediff()

	_finish_turn_start()
	complete()
	return null


## 结算一个 Hediff，返回 HEDIFF_TICK 插入点；没有可结算的 Hediff 时返回 null（进入下一阶段）。
## 这里每次只动**一个** Hediff，是因为插入点的粒度就是「每个 Hediff」（A-15）。
func _step_one_hediff() -> InterruptContext:
	var count_before: int = unit.hediff_count()
	if _hediff_cursor >= count_before:
		_hediffs_done = true
		return null
	var hediff_id: StringName = unit.hediff_id_at(_hediff_cursor)
	var damage: int = unit.settle_hediff_at(_hediff_cursor)
	result.hediff_damage += damage
	if unit.hediff_count() == count_before:
		_hediff_cursor += 1
	if damage > 0:
		# 事件 text 写具体 Hediff id（如 burning）：战斗日志/剧本 wait 才能区分"为什么掉血"。
		_emit(BattleEvent.Kind.HEDIFF_DAMAGE, unit.unit_id, -1, float(damage), String(hediff_id))
	if unit.is_dead():
		result.died = true
		_on_died()
		_hediffs_done = true
		return null
	return InterruptContext.make(
		InterruptContext.Point.HEDIFF_TICK,
		unit.unit_id, Vector2i(-1, -1), Vector2i(-1, -1), unit.unit_id, String(hediff_id)
	)


## Hediff 全部结算完之后的三条规则：倒地倒计时 / WILL 撤退判定。
func _finish_turn_start() -> void:
	if unit.is_dead() or unit.is_retreating():
		result.skipped = true
		return
	var was_downed_before: bool = _was_downed_before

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

	# ③ 意志崩溃 -> 强制撤退（敌人没有 WILL，永不参与溃退判定）
	if unit.has_will() and CombatWill.is_broken(unit.get_will()):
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
