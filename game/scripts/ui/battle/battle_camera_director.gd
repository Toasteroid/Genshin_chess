class_name BattleCameraDirector
extends RefCounted
## 表现层：战斗镜头编排（从 BattleScene 拆出的模块 3）。
##
## 管三件事，都在这里收口：
##   ① 回合切换的镜头延迟（我方行动完之后停 1 秒再切，用户 2026-12-06 口径）；
##   ② 回合开始对焦当前行动者（可延迟；延迟期间换人就放弃，避免镜头来回跳）；
##   ③ 开场取景：第一次我方回合前先把全部我方单位框住。
##
## 依赖方向：ui/battle（表现）→ core（UnitState/GridState 只读）+ 同层 camera_controller。

## 我方行动完之后，镜头先停这么久再切到下一个人（用户 2026-12-06）
const TURN_DELAY: float = 1.0

## 上一手结束的阵营（TURN_END 记录；-1 = 未知）
var last_turn_end_side: int = -1
## 开场是否已经框住全部我方单位
var initial_framed: bool = false
## 是否已经进入第一次我方回合
var first_player_turn_started: bool = false

var _camera: BattleCameraController = null
var _grid: GridState = null
var _scenario: BattleScenario = null
var _session: BattleSession = null
## 取延迟用的「现在还在不在树上 / 有没有暂停/节奏」由场景提供
var _pacing_enabled: Callable = Callable()
var _alive: Callable = Callable()


func setup(camera: BattleCameraController, grid: GridState, scenario: BattleScenario,
		session: BattleSession, pacing_enabled: Callable = Callable(),
		alive: Callable = Callable()) -> void:
	_camera = camera
	_grid = grid
	_scenario = scenario
	_session = session
	_pacing_enabled = pacing_enabled
	_alive = alive


## 下一个 TURN_START 的镜头延迟：上一手是我方 -> 1 秒，否则立即
func delay_for_next_turn() -> float:
	return TURN_DELAY if last_turn_end_side == UnitState.Side.PLAYER else 0.0


## 回合开始：玩家/敌人统一平滑对焦到当前行动者（可按延迟延后）。
func focus_on_turn(actor: UnitState, delay: float = 0.0) -> void:
	if _camera == null or _grid == null or actor == null:
		return
	var pacing: bool = true if not _pacing_enabled.is_valid() else bool(_pacing_enabled.call())
	if delay <= 0.0 or not pacing:
		focus_now(actor)
		return
	focus_later(actor, delay)


func focus_now(actor: UnitState) -> void:
	if _grid != null and _grid.has_unit(actor.unit_id):
		_camera.focus_on_smooth(_grid.get_cell_of(actor.unit_id))


## 延迟对焦：期间如果又换人了就放弃（交给新的一次对焦），避免镜头来回跳
func focus_later(actor: UnitState, delay: float) -> void:
	if _alive.is_valid():
		await _alive.call(delay)
	else:
		return
	if _session == null or _camera == null:
		return
	if _session.turn_manager.current_id() != actor.unit_id:
		return
	focus_now(actor)


## 开场取景：把全部我方单位框进画面（>=2 人才做，1 人交给普通对焦）。
func frame_initial() -> void:
	if _camera == null or _grid == null:
		return
	var player_cells: Array[Vector2i] = []
	if _scenario != null:
		for unit: UnitState in _scenario.units:
			if unit.side == UnitState.Side.PLAYER and _grid.has_unit(unit.unit_id):
				player_cells.append(_grid.get_cell_of(unit.unit_id))
	if player_cells.size() >= 2:
		_camera.focus_on_cells(player_cells)
		initial_framed = true


## 第一次我方回合：先开场取景（若还没做），再平滑移到当前操作单位。
func begin_player_turn(actor: UnitState) -> void:
	if _camera == null or _grid == null or actor == null:
		return
	if not first_player_turn_started:
		first_player_turn_started = true
		if not initial_framed:
			frame_initial()
	_camera.focus_on_smooth(_grid.get_cell_of(actor.unit_id))
