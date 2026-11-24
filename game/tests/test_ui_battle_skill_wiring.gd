extends SceneTree
## UI-08 验收：把技能栏的 7 个技能接到真正的行动上。
##
## 每个用例用**独立**的 scenario/session，避免相互污染。
## 覆盖：换弹（1 AP 不结束回合，R-39）、监视（全 AP + 结束回合，R-32）、
##      等待（0 AP 推到轴末，R-28）、结束回合（行动轴前进）。
## 开火/近战已在 UI-06 的测试里覆盖（AttackCommit），这里只验「技能栏用的就是同一条链」。

const SCENARIO_PATH: String = "res://data/battles/skirmish_3v3_arena.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _registry: WeaponRegistry = null


func _initialize() -> void:
	print("=== 技能接线（UI-08）===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_test_reload()
	_test_overwatch()
	_test_wait()
	_test_end_turn()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_reload() -> void:
	var ctx: Dictionary = _make_context()
	if ctx.is_empty():
		return
	var session: BattleSession = ctx["session"]
	var scenario: BattleScenario = ctx["scenario"]
	var unit: UnitState = session.current_unit()
	var weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)
	_check("当前单位有远程主武器", weapon != null and not weapon.definition.is_melee())
	if weapon == null:
		return
	_check("这把武器有弹匣", not weapon.has_infinite_ammo())
	weapon.spend(1)
	var ammo_before: int = weapon.ammo
	var ap_before: int = unit.get_ap()

	var action: BattleAction = SkillCommit.build_reload(unit, weapon, session.event_sink())
	_check("换弹行动构造成功", action != null)
	_check("提交被接受", session.submit(action))
	_advance_once(session)
	_check("弹匣回满（%d -> %d）" % [ammo_before, weapon.ammo],
		weapon.ammo == weapon.definition.ammo_cap)
	_check("换弹只花 1 AP（%d -> %d）" % [ap_before, unit.get_ap()],
		unit.get_ap() == ap_before - 1)
	_check("换弹不结束回合（仍轮到它）",
		session.current_unit() == unit)


func _test_overwatch() -> void:
	var ctx: Dictionary = _make_context()
	if ctx.is_empty():
		return
	var session: BattleSession = ctx["session"]
	var scenario: BattleScenario = ctx["scenario"]
	var unit: UnitState = session.current_unit()
	var weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)

	var action: BattleAction = SkillCommit.build_overwatch(
		unit, weapon, scenario.grid, _balance, session.rng,
		scenario.lookup(), session.register_reaction, session.event_sink(),
		scenario.reaction_registry())
	_check("监视行动构造成功", action != null)
	_check("提交被接受", session.submit(action))
	_advance_once(session)
	_check("单位进入监视状态", unit.is_on_overwatch())
	_check("监视付清全部 AP（归零）", unit.get_ap() == 0)


func _test_wait() -> void:
	var ctx: Dictionary = _make_context()
	if ctx.is_empty():
		return
	var session: BattleSession = ctx["session"]
	var first: UnitState = session.current_unit()
	_check("等待前轮到我方 u%d" % first.unit_id, first != null)
	_check("wait_current 返回 true", session.wait_current())
	_advance_once(session)
	var after: UnitState = session.current_unit()
	_check("等待后行动轴前进（不再停在 u%d）" % first.unit_id,
		after == null or after.unit_id != first.unit_id \
			or session.round_number() > 1)
	_check("等待不花 AP 的额度（原单位 AP 未被清成负）", first.get_ap() >= 0)


func _test_end_turn() -> void:
	var ctx: Dictionary = _make_context()
	if ctx.is_empty():
		return
	var session: BattleSession = ctx["session"]
	var first: UnitState = session.current_unit()
	session.end_turn()
	_advance_once(session)
	var after: UnitState = session.current_unit()
	_check("结束回合后不再停在 u%d" % first.unit_id,
		after == null or after.unit_id != first.unit_id \
			or session.round_number() > 1)


# ---------------------------------------------------------------- 工具

func _make_context() -> Dictionary:
	var scenario: BattleScenario = BattleScenario.from_json(SCENARIO_PATH, _balance, _registry)
	if scenario == null or scenario.has_errors():
		_check("场景装配成功", false)
		return {}
	var session: BattleSession = scenario.make_session()
	_advance_to_input(session)
	if session.current_unit() == null \
			or session.current_unit().side != UnitState.Side.PLAYER:
		_check("轮到某个我方单位", false)
		return {}
	return {"scenario": scenario, "session": session}


## 推进到「**我方**单位等输入」为止。
## 注意：行动轴现在完全由 MOTIVE 决定，开局第一个可能是敌方（例如狙击 MOTIVE 150），
## 所以碰到敌方 WAITING_INPUT 要主动结束它的回合继续推进，否则会误判成「轮到我方」。
func _advance_to_input(session: BattleSession) -> bool:
	for _i: int in 400:
		var state: int = session.advance()
		session.drain_events()
		if state == BattleSession.State.BATTLE_OVER:
			return false
		if state != BattleSession.State.WAITING_INPUT:
			continue
		var unit: UnitState = session.current_unit()
		if unit == null:
			return false
		if unit.side == UnitState.Side.PLAYER:
			return true
		session.end_turn()   # 敌方回合：交给 AI 的场合这里直接跳过
	return false


## 推进一步（并清掉事件），让提交的行动真的结算。
func _advance_once(session: BattleSession) -> void:
	session.advance()
	session.drain_events()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
