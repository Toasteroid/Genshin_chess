class_name BattleRetryFlow
extends RefCounted
## 表现层：失败重试（从 BattleScene 拆出的模块 5）。
##
## 职责：① 每章开头抓一份快照（重试回到本章开头）；② 失败时弹「重试本章」；③ 点了就带快照重载战场；
## ④ 重试/读档回填后把「已打掉的靶子」贴图再擦一次。
##
## 依赖方向：ui/battle（表现）→ core（BattleSnapshot 只读捕获）。不改战斗状态。

var layer: CanvasLayer = null
var button: Button = null
## 最近一次抓到的「本章开头」快照（空 = 还没有可重试的章节）
var snapshot: Dictionary = {}

## 当前章节 id（抓快照用；自动存档也读它，所以是公开只读状态）
var last_chapter: String = ""
var _parent: Node = null
var _level_id: Callable = Callable()

var _session: BattleSession = null
var _scenario: BattleScenario = null
var _grid: GridState = null
var _director: WaveDirector = null
var _spawner: WaveSpawner = null
var _story_runner: StoryRunner = null
var _story_host: BattleStoryHost = null
var _target_presenter: TargetPresenter = null


func setup(parent: Node, level_id: Callable) -> void:
	_parent = parent
	_level_id = level_id


## 依赖在场景后半段才齐；每次用之前重新绑一次（装配顺序不固定）。
func bind(session: BattleSession, scenario: BattleScenario, grid: GridState,
		director: WaveDirector, spawner: WaveSpawner, story_runner: StoryRunner,
		story_host: BattleStoryHost, target_presenter: TargetPresenter) -> void:
	_session = session
	_scenario = scenario
	_grid = grid
	_director = director
	_spawner = spawner
	_story_runner = story_runner
	_story_host = story_host
	_target_presenter = target_presenter


## 建「战斗失败 / 重试本章」浮层（幂等）。
func build_ui() -> void:
	if layer != null and is_instance_valid(layer):
		return
	if _parent == null:
		return
	layer = CanvasLayer.new()
	layer.name = "RetryLayer"
	layer.layer = 30
	_parent.add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 120)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title: Label = Label.new()
	title.text = "战斗失败"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	button = Button.new()
	button.text = "重试本章"
	button.custom_minimum_size = Vector2(200, 44)
	button.pressed.connect(request_retry)
	column.add_child(button)
	layer.add_child(panel)
	layer.visible = false


## 章节切换时抓一份「本章开头」快照（延迟一拍，让本章开头的 spawn/旁白先跑完）。
func track_chapter() -> void:
	if _story_runner == null or _story_host == null or not _story_host.active or _session == null:
		return
	var chapter: String = _story_runner.current_chapter()
	if chapter.is_empty() or chapter == last_chapter:
		return
	last_chapter = chapter
	capture_chapter.call_deferred(chapter)


func capture_chapter(chapter: String) -> void:
	if _session == null or _session.is_over() or _scenario == null or _grid == null:
		return
	snapshot = BattleSnapshot.capture(_scenario, _grid, _director, _spawner, chapter, _session)


## 失败时才显示重试浮层（要有可回退的章节快照）。
func maybe_show() -> void:
	if layer == null:
		return
	var defeat: bool = _session != null and _session.is_over() and _session.over_text() == "defeat"
	layer.visible = defeat and not snapshot.is_empty()


## 点「重试本章」：把快照交给下一次场景加载（BattleScene 的静态交接字段）。
## 失败重试（关卡**从头再来**）：保留 level / 队伍 / 地图，但清空战斗进度，回到第 1 回合。
## 与「结算页重玩」的区别（用户 2026-12-13 明确：两者功能不同、都可接受）：
##   · 这里（retry_level / retry_snapshot） = 战败后重开这一关（进度不保留）；
##   · 结算页「重玩」（_on_result_retry → BattleRequest） = 打完一次再挑战，走选人请求链路。
## 两条通道语义不同、**不是一个开关的两种写法**，但都必须在换场景前把状态清干净。
func request_retry() -> void:
	if snapshot.is_empty():
		Reject.warn("重试", "本章没有可用快照", "")
		return
	BattleScene.retry_snapshot = snapshot.duplicate(true)
	BattleScene.retry_chapter = str(snapshot.get("chapter", ""))
	BattleScene.retry_level = str(_level_id.call()) if _level_id.is_valid() else ""
	if _parent != null and _parent.get_tree() != null:
		_parent.get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


## 重试/读档回填后：把「快照里已经打掉」的靶子贴图再擦一次（场景是新建的，贴图已恢复）。
func restore_target_visuals(level_meta: Dictionary) -> void:
	if _target_presenter == null or _scenario == null or _scenario.targets == null:
		return
	var remaining: Dictionary = {}
	for cell: Vector2i in _scenario.targets.cells():
		remaining[cell] = true
	for entry: Dictionary in (level_meta.get("props", []) as Array):
		if not str(entry.get("item", "")).contains("target"):
			continue
		var cell: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		if not remaining.has(cell):
			_target_presenter.on_destroyed(cell)
