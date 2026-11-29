class_name BattleStoryHost
extends RefCounted
## 剧本在战斗场景里的**唯一宿主**：装配 runner/adapter/view，转发剧本动作，处理 SKIP 与 F 交互。
##
## 为什么单独成类：BattleScene 的职责是「装配与转发」（AGENTS §8.6 脚本 >300 行或两类职责就要拆）。
## 之前剧本的构造、动作分发、F 交互都写在场景里，场景同时管棋盘/输入/剧本，是最容易被继续塞东西的地方。
## 依赖方向：ui/battle（本类）→ systems/script（接口/逻辑）+ core（只读）——方向不变，没有新增反向边。
## 本类不改战斗状态，除了 session.set_victory_enabled（胜负开关，所有者是 BattleSession，通过公开 setter）。

var view: StoryView = null
var runner: StoryRunner = null
var adapter: StoryWorldAdapter = null
var definition: ScriptDefinition = null

var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null

var _layer: CanvasLayer = null
var _unit_config: Dictionary = {}
var _hud: Callable = Callable()

## 是否已经装好（没剧本的关卡为 false）
var active: bool = false


## 返回是否成功启动；失败必须已在控制台报错（不静默，AGENTS §11）。
func start(
	level_data: Dictionary,
	p_session: BattleSession,
	p_scenario: BattleScenario,
	p_grid: GridState,
	director: WaveDirector,
	parent: Node,
	hud: Callable
) -> bool:
	var raw: Variant = level_data.get("script", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return false
	if parent == null:
		push_error("BattleStoryHost: 缺少父节点")
		return false
	session = p_session
	scenario = p_scenario
	grid = p_grid
	_hud = hud

	definition = ScriptDefinition.from_dict(raw)
	if not definition.is_valid():
		push_error("BattleStoryHost: 剧本配置非法 %s" % str(definition.errors))
		Reject.warn("剧本", "配置非法：%s" % str(definition.errors))
		return false

	adapter = StoryWorldAdapter.new()
	if not adapter.setup(session, scenario, grid, director):
		push_error("BattleStoryHost: 剧本世界接口装配失败")
		return false

	view = StoryView.new()
	_layer = CanvasLayer.new()
	_layer.name = "StoryLayer"
	_layer.layer = 20
	parent.add_child(_layer)
	_layer.add_child(view)
	view.busy_changed.connect(func(busy: bool) -> void: adapter.set_dialogue_busy(busy))
	view.skip_requested.connect(skip)

	# 剧本关：只有 script.victory == "script" 才关掉「全灭即胜」（教学第一章没有敌人）
	if str((raw as Dictionary).get("victory", "")) == "script":
		session.set_victory_enabled(false)

	_unit_config.clear()
	for unit: Dictionary in (level_data.get("units", []) as Array):
		_unit_config[int(unit.get("unit_id", 0))] = str(unit.get("config", ""))

	runner = StoryRunner.new()
	if not runner.setup(definition, adapter):
		push_error("BattleStoryHost: 剧本运行时装配失败")
		return false
	runner.action_requested.connect(_on_action)
	runner.chapter_started.connect(_on_chapter_started)
	runner.finished.connect(func() -> void: _say("剧本结束"))
	runner.stopped.connect(func(reason: String) -> void:
		push_error("StoryRunner: " + reason)
		_say("[剧本] " + reason))
	active = true
	runner.start()
	return true


func tick(delta: float) -> void:
	if not active:
		return
	adapter.tick(delta)
	runner.tick(delta)


## 对话进行中：场景应吃掉棋盘输入（避免台词期间误点移动）
func blocks_input() -> bool:
	return view != null and view.is_busy()


func skip() -> void:
	if runner == null:
		return
	runner.skip_chapter()


## F 交互：把按键转成剧本能查询的「某单位与某目标的交互请求」
func press_interact() -> void:
	if adapter == null or session == null or grid == null:
		return
	for from_unit: UnitState in session.units:
		if from_unit.side != UnitState.Side.PLAYER or from_unit.is_dead():
			continue
		var from_cell: Vector2i = grid.get_cell_of(from_unit.unit_id)
		for to_unit: UnitState in session.units:
			if to_unit.unit_id == from_unit.unit_id or to_unit.is_dead():
				continue
			var to_cell: Vector2i = grid.get_cell_of(to_unit.unit_id)
			if maxi(absi(from_cell.x - to_cell.x), absi(from_cell.y - to_cell.y)) > 2:
				continue
			adapter.note_interact(from_unit.unit_id, str(_unit_config.get(to_unit.unit_id, "")), "F")


func _on_chapter_started(chapter_id: String) -> void:
	adapter.reset_chapter()
	_say("章节：%s" % chapter_id)


func _on_action(action: Dictionary) -> void:
	var op: String = str(action.get("op", ""))
	match op:
		"say":
			view.show_line(str(action.get("speaker", "")), str(action.get("text", "")))
		"narrate":
			view.show_line("", str(action.get("text", "")))
		"objective_set":
			view.show_objective(str(action.get("text", "")))
		"objective_clear":
			view.hide_objective()
		"set_background":
			view.show_background(str(action.get("image", "")))
		"chapter_restart":
			view.hide_all()
		_:
			# 尚未实现的剧本动作：绝不静默（AGENTS §11）
			push_warning("BattleStoryHost: 剧本动作未实现 %s" % op)
			Reject.warn("剧本", "动作未实现：%s" % op)
			_say("[剧本] 动作未实现：%s" % op)


func _say(text: String) -> void:
	if _hud.is_valid():
		_hud.call(text)
