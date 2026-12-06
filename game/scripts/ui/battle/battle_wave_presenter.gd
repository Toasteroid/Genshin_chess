class_name BattleWavePresenter
extends RefCounted
## 表现层：波次的表现侧（从 BattleScene 拆出的模块 4）。
##
## 只做三件事：波次 HUD 文案、生成失败的双通道提示、刷波后刷新视图/技能栏。
## 「第一波什么时候允许刷」是流程闸门（剧本 battle_start 决定），仍由场景持有 ——
## 本模块只在被通知时干活，不判断该不该刷（那是 StoryRunner / BattleSession 的事）。
##
## 依赖方向：ui/battle（表现）→ systems/campaign（WaveDirector/WaveSpawner 只读接口）。

var _hud: BattleHud = null
var _session: BattleSession = null
var _scenario: BattleScenario = null
var _director: WaveDirector = null
var _spawner: WaveSpawner = null
var _unit_views: BattleUnitViews = null
## 场景提供的动作：set_hud / sync_view / refresh_skill_bar（都带 door 信息）
var _set_hud: Callable = Callable()
var _sync_view: Callable = Callable()
var _refresh_skill_bar: Callable = Callable()


func setup(hud: BattleHud, session: BattleSession, scenario: BattleScenario,
		director: WaveDirector, spawner: WaveSpawner, unit_views: BattleUnitViews,
		set_hud: Callable, sync_view: Callable, refresh_skill_bar: Callable) -> void:
	_hud = hud
	_session = session
	_scenario = scenario
	_director = director
	_spawner = spawner
	_unit_views = unit_views
	_set_hud = set_hud
	_sync_view = sync_view
	_refresh_skill_bar = refresh_skill_bar


## 战斗流程真正开始（第一个我方回合 / 剧本 battle_start）：通知波次系统。
func notify_started() -> void:
	if _spawner == null or _session == null:
		return
	_spawner.notify_flow_started(_session.round_number())
	refresh_hud()


## 波次 HUD：第 N / M 波 · 本波剩几个 · 全场剩几个（数据全部来自 director/spawner 的只读接口）
func refresh_hud() -> void:
	if _hud == null or _director == null or _session == null:
		return
	var current: int = _director.current_wave_id()
	var total: int = _director.waves.size()
	var in_wave: int = _spawner.alive_in_wave(current) if _spawner != null else 0
	var total_alive: int = 0
	for unit: UnitState in _session.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead() and not unit.is_retreating():
			total_alive += 1
	_hud.set_wave_info(current, total, in_wave, total_alive)


## 波次生成失败：控制台（Reject）+ HUD 双通道，波次不推进（A-39 / §11）
func on_failed(message: String) -> void:
	Reject.warn("波次", message)
	if _set_hud.is_valid():
		_set_hud.call("[波次] " + message)


## 波次刷了新人：更新待刷数、HUD、单位视图、技能栏（技能栏必须走带「门」信息的包装）。
func on_units_changed() -> void:
	if _session != null and _director != null:
		_session.set_pending_spawns(_director.remaining_wave_count())
	refresh_hud()
	if _unit_views != null and _scenario != null:
		for unit: UnitState in _scenario.units:
			_unit_views.spawn_unit(unit)
	if _sync_view.is_valid():
		_sync_view.call()
	if _refresh_skill_bar.is_valid() and _session != null:
		# 必须走带「门」信息的包装：直接调 hud.refresh_skill_bar(actor) 会把
		# door_adjacent 默认成 false，于是**刷波次之后开门按钮就消失了**
		# （真机 2026-12-05：u1 明明贴着 (48,44) 的闭门，door 槽却 visible=false）。
		_refresh_skill_bar.call(_session.current_unit())
