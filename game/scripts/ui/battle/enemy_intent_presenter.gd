class_name EnemyIntentPresenter
extends RefCounted
## 表现层：敌人意图图标（用户 2026-12-06 极简口径，从 BattleScene 拆出来的第一个模块）。
##
## 只有四个图标（move / shoot / wait / other），只显示「下一手」，不再画蓝/黄/红虚线。
## 生命周期（用户拍板）：
##   · 大回合开始给所有敌人算一次；
##   · 玩家回合内**绝不变**（问的也是「轮到它之前它要做什么」）；
##   · 它自己行动时按「下一手」依次更新；
##   · 它这一回合结束就清空。
##
## 所有者：icons 字典只在这里读写；场景与测试通过方法访问（AGENTS §8.3）。
## 依赖方向：ui/battle（表现）→ core（EnemyIntent / UnitState / AiDriver），不反向。

## uid -> StringName（move / shoot / wait / other）
var icons: Dictionary = {}

var _scenario: BattleScenario = null
var _session: BattleSession = null
var _pathfinder: BattlePathfinder = null
var _balance: CombatBalance = null
var _unit_views: BattleUnitViews = null
var _driver: AiDriver = null
var _tick: int = 0


## 装配顺序不固定（driver / views 在后半段才建好），所以每次调用前重新绑定一次。
func bind(scenario: BattleScenario, session: BattleSession, pathfinder: BattlePathfinder,
		balance: CombatBalance, unit_views: BattleUnitViews, driver: AiDriver) -> void:
	_scenario = scenario
	_session = session
	_pathfinder = pathfinder
	_balance = balance
	_unit_views = unit_views
	_driver = driver


## 大回合开始：给所有能行动的敌人各算一个「下一手」图标。
func refresh_all() -> void:
	icons.clear()
	if _scenario == null:
		return
	for unit: UnitState in _scenario.units:
		# scripted_idle（训练假人/剧情待机单位）不占行动轴、不会行动：没有意图图标，直接不显示
		if unit.side != UnitState.Side.ENEMY or not unit.is_active() or unit.is_scripted_idle():
			continue
		update(unit.unit_id)


## 重算一个敌人的「下一手」图标并推给视图；算不出来就清空（不画错图）。
## 不在本大回合行动轴上的敌人（波次刚刷出来、排到下一轮）按**下一轮首次行动**预判：
## 临时按满 AP 算一次，算完立刻把 AP 还原（不改任何持久状态）。
func update(unit_id: int) -> void:
	if _scenario == null:
		return
	var unit: UnitState = _scenario.unit_by_id(unit_id)
	if unit == null or not unit.is_active() or unit.side != UnitState.Side.ENEMY \
			or unit.is_scripted_idle():
		clear(unit_id)
		return
	var inputs: Dictionary = preview_inputs_of(unit)
	if inputs.is_empty():
		clear(unit_id)
		return
	var icon: StringName = &""
	if in_round_axis(unit_id):
		icon = EnemyIntent.of_unit(unit, _scenario, _session, _pathfinder, _balance, inputs)
	else:
		var saved_ap: int = unit.get_ap()
		var ap_max: int = _balance.ap_max if _balance != null else saved_ap
		unit.set_ap(ap_max)
		icon = EnemyIntent.of_unit(unit, _scenario, _session, _pathfinder, _balance, inputs)
		unit.set_ap(saved_ap)
	if icon == &"":
		clear(unit_id)
		return
	icons[unit_id] = icon
	if _unit_views != null:
		_unit_views.set_intent_icon(unit_id, icon)


## 补全：场上任何能行动的敌人都应该有图标（波次刷出来的新敌人也能立刻看到预判）。
## 每 0.5 秒扫一次，**只补缺的**（已有图标的绝不改动 —— 用户口径：玩家回合内不变）。
func ensure_missing() -> void:
	if _scenario == null or _session == null:
		return
	for unit: UnitState in _scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active() or unit.is_scripted_idle():
			continue
		if icons.has(unit.unit_id):
			continue
		# 行动轴上但 AP 已经用完 = 这一轮回合已经结束了，不该再补（回合结束时已清空）
		if in_round_axis(unit.unit_id) and unit.get_ap() <= 0:
			continue
		update(unit.unit_id)


## 每帧调用：每 30 帧（约 0.5 秒）补一次缺的图标。
func tick() -> void:
	_tick += 1
	if _tick % 30 == 0:
		ensure_missing()


## 清掉一个敌人的意图图标（回合结束 / 死亡 / 离场 / 算不出来）。
func clear(unit_id: int) -> void:
	icons.erase(unit_id)
	if _unit_views != null:
		_unit_views.set_intent_icon(unit_id, &"")


## 这个单位在不在本大回合的行动轴上（不在 = 本回合不会行动，不该有图标）。
func in_round_axis(unit_id: int) -> bool:
	if _session == null or _session.turn_manager == null:
		return false
	return _session.turn_manager.action_axis_display().has(unit_id)


## 只读查询（测试 / 调试用）：这个单位现在的图标；空串 = 没有。
func icon_of(unit_id: int) -> StringName:
	return StringName(str(icons.get(unit_id, "")))


## 意图图标的输入：**和 AiDriver 执行时同一批**（目标/友军/威胁图/路线场/战略乘数）。
## 同源是硬约束：否则图标会和它真要做的事不一致。
func preview_inputs_of(unit: UnitState) -> Dictionary:
	if _driver == null or unit == null:
		return {}
	if _session == null or _scenario == null or _pathfinder == null:
		return {}
	return _driver.preview_inputs(_session, _scenario, unit, _pathfinder)
