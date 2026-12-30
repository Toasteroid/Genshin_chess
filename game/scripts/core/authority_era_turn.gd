class_name AuthorityEraTurn
extends RefCounted
## 【威权时代】（vol5 巴格拉米扬元帅被动，data/skills/fatui_marshal_authority_era.json）：
##   自身 HP 每次下降时，立刻在本次其他单位行动后获得自己的 1 个回合，且该回合的 2 点 AP 全部用于移动。
##
## 本类是「额外回合调度」状态的所有者；被 BattleSession（回合唯一所有者）在 advance() 中调用：
##   · 不经过 turn_manager —— 额外回合不占行动轴；
##   · 把被插队单位的回合上下文（_current_unit / _unit_turn / _phase）保存起来，额外回合结束后原样还回；
##   · 额外回合 AP 由数据面 ap（=2）；只能移动由 UnitState.move_only_turn 标记，BattleSession.submit 拒绝其他动作。

const AP: int = 2

var active: bool = false
var _saved_current: UnitState = null
var _saved_unit_turn: UnitTurnAction = null
var _saved_phase: int = 0


## 有单位攒着「HP 下降 → 额外回合」就立刻插队。session 由 BattleSession 传入（读写它的回合字段）。
func begin_if_pending(session) -> bool:
	if active or session._over:
		return false
	for unit: UnitState in session.units:
		if unit == null or not unit.is_active():
			continue
		if unit.authority_era_turns() <= 0:
			continue
		if unit == session._current_unit:
			continue   # 自己回合里掉的血不给自己插队：等下一个「其他单位行动」之后再兑现
		unit.consume_authority_era_turn()
		_saved_current = session._current_unit
		_saved_unit_turn = session._unit_turn
		_saved_phase = session._phase
		active = true
		session._current_unit = unit
		unit.begin_turn(AP)
		unit.set_ap(AP)
		unit.set_move_only_turn(true)
		session._unit_turn = UnitTurnAction.new(unit)
		session.director.push(session._unit_turn)
		session._events.append(BattleEvent.make(
			BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0, "authority_era:extra_turn"))
		return true
	return false


## 额外回合结束（它的 UnitTurnAction 已完成）：清掉「只能移动」标记，把被插队的回合状态原样还回去。
func finish_if_done(session) -> bool:
	if not active:
		return false
	if session._unit_turn != null and not session._unit_turn.is_finished():
		return false
	if session._current_unit != null:
		session._current_unit.set_move_only_turn(false)
		session._current_unit.set_ap(0)
	session._current_unit = _saved_current
	session._unit_turn = _saved_unit_turn
	session._phase = _saved_phase
	_saved_current = null
	_saved_unit_turn = null
	active = false
	return true
