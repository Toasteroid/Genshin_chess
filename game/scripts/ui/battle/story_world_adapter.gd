class_name StoryWorldAdapter
extends ScriptWorld
## 剧本世界接口的**场景适配器**（唯一实现，住在 ui/battle）。
##
## 职责：把 BattleSession / GridState / WaveDirector 的只读状态翻译成剧本能问的问题；
## 由 BattleScene 在事件发生时上报（开火 / 按键 / 对话播完），自身不改战斗状态。
## 依赖方向：ui/battle → systems/script（接口）+ core/systems（只读查询），不反向。

var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
var wave_director: WaveDirector = null

var _flags: Dictionary = {}
var _interacts: Dictionary = {}
var _weapons: Dictionary = {}
## "unit|slot" -> 该次开火前的 AP 快照（用于「AP=1 时开火」这种条件）
var _weapon_ap: Dictionary = {}
## "unit|slot" -> true：点选单位后按过主/副武器开火按钮（进入目标选择）
var _aims: Dictionary = {}
var _moved: Dictionary = {}
var _reloaded: Dictionary = {}
var _dialogue_busy: bool = false
var _seconds: float = 0.0
## 本章起点在 session 事件账本（drain 历史）里的下标：reset_chapter 时对齐；
## event_count 只看这之后的事件（换章/重试不把上一章的事件算进来）。
var _chapter_event_from: int = 0


func setup(p_session: BattleSession, p_scenario: BattleScenario, p_grid: GridState, p_director: WaveDirector) -> bool:
	if p_session == null or p_grid == null:
		return false
	session = p_session
	scenario = p_scenario
	grid = p_grid
	wave_director = p_director
	_chapter_event_from = 0
	return true


## 每帧推进（章节计时用）。
func tick(delta: float) -> void:
	_seconds += delta


## 章节开始/重试/跳过时清掉本章的临时记录（场景在 chapter_started / chapter_restart 里调）。
func reset_chapter() -> void:
	_flags.clear()
	_interacts.clear()
	_weapons.clear()
	_weapon_ap.clear()
	_aims.clear()
	_moved.clear()
	_reloaded.clear()
	_seconds = 0.0
	# 起点 = 已入账历史 + 尚未 drain 的上一章事件：换章时它们随后入账也不算进新章。
	_chapter_event_from = (session.event_history_size() + session.pending_event_count()) if session != null else 0


# ---------------------------------------------------------------- 场景上报（表现层调用）

func note_interact(unit_id: int, target: String, key: String = "F") -> void:
	_interacts["%d|%s|%s" % [unit_id, target, key.to_upper()]] = true


func note_weapon_fired(unit_id: int, slot: String) -> void:
	var key: String = "%d|%s" % [unit_id, slot]
	_weapons[key] = true
	# on_shot_fired 在行动推进前调用：此刻的 AP 就是开火前 AP。
	var unit: UnitState = _unit(unit_id)
	_weapon_ap[key] = unit.get_ap() if unit != null else -1


func note_aim_armed(unit_id: int, slot: String) -> void:
	_aims["%d|%s" % [unit_id, slot]] = true


func set_dialogue_busy(busy: bool) -> void:
	_dialogue_busy = busy


func note_move(unit_id: int, ap_cost: int) -> void:
	_moved[unit_id] = maxi(0, ap_cost)


func note_reload(unit_id: int) -> void:
	_reloaded[unit_id] = true


# ---------------------------------------------------------------- ScriptWorld

## 单位当前格（剧本 wait cell_reached 的相对锚点：如「阿廖莎走到薇斯纳正下方 2 格」）。
## 说明：死亡单位只要仍在棋盘格上（vol5 元帅 death_visual=stand 走位）也返回其格；
## 已撤场/回收（grid 不再登记）返回 (-1,-1)。
func unit_cell(unit_id: int) -> Vector2i:
	if grid == null or not grid.has_unit(unit_id):
		return Vector2i(-1, -1)
	if _unit(unit_id) == null:
		return Vector2i(-1, -1)
	return grid.get_cell_of(unit_id)


func unit_at(unit_id: int, cell: Vector2i, radius: int = 0) -> bool:
	if grid == null:
		return false
	var unit: UnitState = _unit(unit_id)
	if unit == null or unit.is_gone():
		return false
	var at: Vector2i = grid.get_cell_of(unit_id)
	if at == Vector2i(-1, -1):
		return false
	return maxi(absi(at.x - cell.x), absi(at.y - cell.y)) <= radius


func unit_alive(unit_id: int) -> bool:
	var unit: UnitState = _unit(unit_id)
	return unit != null and not unit.is_gone()


func alive_count(side: int) -> int:
	var n: int = 0
	for unit: UnitState in _units():
		if unit.side == side and not unit.is_gone():
			n += 1
	return n


func wave_cleared(wave_id: int) -> bool:
	if wave_director == null:
		return false
	return wave_director.cleared.has(wave_id)


func targets_remaining() -> int:
	if scenario == null or scenario.targets == null:
		return 0
	return scenario.targets.remaining()


func kill_count(side: int) -> int:
	var n: int = 0
	for unit: UnitState in _units():
		if unit.side == side and unit.is_dead():
			n += 1
	return n


## 本章内匹配 filters 的已入账战斗事件条数（event_count 触发器）。
## 事件账本由 BattleSession.drain_events 追加；本方法只读，不改任何状态。
## kind 使用 BattleEvent.kind_name（"SKILL" / "ACTION" / "DAMAGE" / "TARGET_DESTROYED" / "EVACUATED" …）。
func event_count(filters: Dictionary) -> int:
	if session == null:
		return 0
	var total: int = 0
	for raw: Variant in session.event_history_from(_chapter_event_from):
		var event: BattleEvent = raw as BattleEvent
		if event != null and _event_matches(event, filters):
			total += 1
	return total


func _event_matches(event: BattleEvent, filters: Dictionary) -> bool:
	if filters.has("kind"):
		var want_kind: Variant = filters["kind"]
		var actual_kind: String = BattleEvent.kind_name(event.kind)
		if want_kind is Array:
			if not (want_kind as Array).has(actual_kind):
				return false
		elif str(want_kind) != actual_kind:
			return false
	if filters.has("unit") and event.unit_id != int(filters["unit"]):
		return false
	if filters.has("other") and event.other_id != int(filters["other"]):
		return false
	if filters.has("text") and event.text != str(filters["text"]):
		return false
	if filters.has("text_prefix") and not event.text.begins_with(str(filters["text_prefix"])):
		return false
	if filters.has("tag") and event.tag != str(filters["tag"]):
		return false
	return true


## 某个单位配置是否有已阵亡单位（unit_dead 等待；vol5 决战：必须击杀巴格拉米扬元帅才进入下一章）。
func unit_dead(config_id: String) -> bool:
	if scenario == null or config_id.is_empty():
		return false
	for unit: UnitState in scenario.units:
		if unit != null and unit.config_id == config_id and unit.is_dead():
			return true
	return false


func ap_spent(unit_id: int) -> int:
	var unit: UnitState = _unit(unit_id)
	if unit == null:
		return 0
	return maxi(0, unit.get_max_ap() - unit.get_ap())


func weapon_fired(unit_id: int, slot: String) -> bool:
	return bool(_weapons.get("%d|%s" % [unit_id, slot], false))


func weapon_fired_ap(unit_id: int, slot: String) -> int:
	return int(_weapon_ap.get("%d|%s" % [unit_id, slot], -1))


func aim_armed(unit_id: int, slot: String) -> bool:
	return bool(_aims.get("%d|%s" % [unit_id, slot], false))


func flag(name: String) -> bool:
	return bool(_flags.get(name, false))


func set_flag(name: String) -> void:
	_flags[name] = true


func interact_pressed(unit_id: int, target: String, key: String = "F") -> bool:
	return bool(_interacts.get("%d|%s|%s" % [unit_id, target, key.to_upper()], false))


func dialogue_busy() -> bool:
	return _dialogue_busy


func moved_ap(unit_id: int) -> int:
	return int(_moved.get(unit_id, 0))


## 演出撤退判定：委托给棋盘（由场景注入的查询函数），不在这里重复实现格子逻辑。
var region_query: Callable = Callable()


func region_entered(cells: Array, units: Array) -> bool:
	if not region_query.is_valid():
		return false
	return bool(region_query.call(units, cells))


func reloaded(unit_id: int) -> bool:
	return bool(_reloaded.get(unit_id, false))


func chapter_seconds() -> float:
	return _seconds


# ---------------------------------------------------------------- 内部

func _units() -> Array:
	return session.units if session != null else []


func _unit(unit_id: int) -> UnitState:
	for unit: UnitState in _units():
		if unit.unit_id == unit_id:
			return unit
	return null
