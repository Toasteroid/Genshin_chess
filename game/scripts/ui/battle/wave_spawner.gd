class_name WaveSpawner
extends RefCounted
## P0-3 适配器：WaveDirector（纯状态机）→ BattleScenario / GridState / BattleSession。
## 职责边界：只做「找空格 + 调装配 + 登记 + 报告」，不自己算战斗规则，不引用具体 UI 节点。

var director: WaveDirector = null
var scenario: BattleScenario = null
var grid: GridState = null
var session: BattleSession = null
var errors: Array[String] = []
var on_units_changed: Callable = Callable()
## 生成失败回调 (message: String) -> void：场景用它做「控制台 + HUD」双通道，绝不静默
var on_failed: Callable = Callable()
## wave_id -> Array[int]（本波已生成单位 id）
var _wave_units: Dictionary = {}


func setup(p_director: WaveDirector, p_scenario: BattleScenario, p_grid: GridState,
		p_session: BattleSession = null) -> bool:
	director = p_director
	scenario = p_scenario
	grid = p_grid
	session = p_session
	if director == null or scenario == null or grid == null:
		errors.append("WaveSpawner: director/scenario/grid 不能为空")
		return false
	if not director.wave_spawn_requested.is_connected(_on_wave_requested):
		director.wave_spawn_requested.connect(_on_wave_requested)
	return true


func bind_session(p_session: BattleSession) -> void:
	session = p_session


## 开局：刷 start 波次（调用时 session 可以为空，单位会进 scenario.units 供 setup）。
func start() -> void:
	director.start()


## 进入战斗流程（由 BattleScene 在第一个我方回合开始时调用）：放 trigger=flow_start 的波次。
func notify_flow_started(current_turn: int = 1) -> void:
	if director == null:
		return
	director.mark_flow_started()
	director.drain_ready(current_turn)


func tick(current_turn: int = 1) -> void:
	if director == null:
		return
	for wave_id: int in _wave_units.keys():
		var alive: bool = false
		for unit_id: int in _wave_units[wave_id]:
			var unit: UnitState = scenario.unit_by_id(unit_id)
			# 被玩家心控的敌人 side 变 PLAYER（成为我方），不再算「这一波还有敌人存活」——
			# 否则波次永远清不掉，章节 wait wave_cleared 卡死（用户 2026-12-30 bug 2）。
			if unit != null and unit.side == UnitState.Side.ENEMY \
					and not unit.is_dead() and not unit.is_retreating() and grid.has_unit(unit_id):
				alive = true
				break
		if not alive:
			director.notify_wave_cleared(wave_id)
	director.drain_ready(current_turn)


## 某波还活着几个（波次 HUD 用；不参与任何判定）。
## 章节快照：每波登记的单位 id（重试时恢复，避免重复刷同一波）
func to_snapshot() -> Dictionary:
	return {"wave_units": _wave_units.duplicate(true)}


func restore_snapshot(data: Dictionary) -> void:
	# 存档是 JSON：字典的键会变成字符串，这里必须转回 int。
	# 不转的话 tick() 里 `for wave_id: int in _wave_units.keys()` 会直接报类型错误
	# （真机读档时踩到过：Trying to assign value of type 'String' to a variable of type 'int'）
	_wave_units.clear()
	var raw: Dictionary = data.get("wave_units", {}) as Dictionary
	for key: Variant in raw.keys():
		var wave_id: int = int(str(key))
		var ids: Array = []
		for unit_id: Variant in (raw[key] as Array):
			ids.append(int(unit_id))
		_wave_units[wave_id] = ids


## 某波登记过的单位 id（剧本跳过该波时用来撤场）。
func unit_ids_of(wave_id: int) -> Array:
	return ((_wave_units.get(wave_id, []) as Array) as Array).duplicate()


## 剧本跳过该波：直接算已清空（不重复上报）。
func mark_cleared(wave_id: int) -> void:
	if director != null:
		director.notify_wave_cleared(wave_id)


func alive_in_wave(wave_id: int) -> int:
	var ids: Array = _wave_units.get(wave_id, [])
	if ids.is_empty() or scenario == null:
		return 0
	var alive: int = 0
	for unit_id: int in ids:
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit != null and unit.side == UnitState.Side.ENEMY and not unit.is_dead() and not unit.is_retreating():
			alive += 1
	return alive


## 8 邻域一圈一圈向外找空格；找不到返回 (-1,-1)。
## blocked：额外禁用的格子（尸体格、同一波已规划的格子）。
## 为什么要禁尸体格：尸体层画在小人上面（保证尸体不被挡住），
## 一旦新单位刷在尸体格上，红叉就会盖在活人身上（用户 2026-12-05 边界情况）。
static func find_spawn_cell(p_grid: GridState, origin: Vector2i,
		blocked: Array[Vector2i] = []) -> Vector2i:
	if p_grid == null:
		return Vector2i(-1, -1)
	var max_radius: int = maxi(p_grid.get_grid_size().x, p_grid.get_grid_size().y)
	for radius: int in range(1, max_radius + 1):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = origin + Vector2i(dx, dy)
				if not p_grid.is_inside(cell):
					continue
				if p_grid.is_prop(cell) or p_grid.get_occupant(cell) != -1:
					continue
				if not p_grid.is_terrain_walkable(cell):
					continue
				if blocked.has(cell):
					continue
				return cell
	return Vector2i(-1, -1)


func _on_wave_requested(wave_id: int, units: Array) -> void:
	if scenario == null or grid == null:
		_fail(wave_id, "scenario/grid 为空")
		return
	# 先给整波找齐落点；任何一个找不到都不生成，避免半波 + 重试重复
	# 规划期格子还没被占，所以「本波已经挑走的格子」也必须进 blocklist，否则整波会挤在同一格
	var blocked: Array[Vector2i] = []
	if session != null:
		for raw_corpse: Variant in session.corpses.cells():
			blocked.append(raw_corpse as Vector2i)
	var planned: Array[Dictionary] = []
	for entry: Variant in units:
		if not (entry is Dictionary):
			_fail(wave_id, "单位条目不是对象")
			return
		var raw_cell: Variant = (entry as Dictionary).get("cell", [])
		var origin: Vector2i = Vector2i(-1, -1)
		if raw_cell is Array and (raw_cell as Array).size() == 2:
			origin = Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1]))
		var cell: Vector2i = find_spawn_cell(grid, origin, blocked)
		if cell.x < 0:
			_fail(wave_id, "出生格周围没有空格：%s" % str(origin))
			return
		blocked.append(cell)
		planned.append({"entry": entry, "cell": cell})
	var ids: Array[int] = []
	for plan: Dictionary in planned:
		var unit: UnitState = scenario.spawn_unit(plan["entry"] as Dictionary, plan["cell"] as Vector2i)
		if unit == null:
			# 半波失败回滚：本波已生成的单位全部回收，避免残留半波 + 下次重试重复/重复 id
			for done_id: int in ids:
				var done_unit: UnitState = scenario.unit_by_id(done_id)
				if session != null:
					if session.turn_manager != null:
						session.turn_manager.remove_unit(done_id)
					if done_unit != null:
						session.units.erase(done_unit)
					if session.has_method("unregister_reactions_of"):
						session.unregister_reactions_of(done_id)
				scenario.discard_unit(done_id)
			_fail(wave_id, "单位装配失败：" + ", ".join(scenario.errors))
			return
		ids.append(unit.unit_id)
		if session != null:
			session.turn_manager.add_unit_late(unit)
			if not session.units.has(unit):
				session.units.append(unit)
			# 波次刷出的敌人同样登记被动常驻反应（唯一入口：BattleScenario.register_passive_reactions）
			scenario.register_passive_reactions(session, unit)
	_wave_units[wave_id] = ids
	director.mark_spawned(wave_id)
	if on_units_changed.is_valid():
		on_units_changed.call()


func _fail(wave_id: int, reason: String) -> void:
	var message: String = "波次 %d 生成失败：%s" % [wave_id, reason]
	errors.append(message)
	push_error("WaveSpawner: " + message)
	if on_failed.is_valid():
		on_failed.call(message)
