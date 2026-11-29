extends Control
## 尾声场景（薇斯纳家）：背景 + StoryView + 纯对话剧本；播完回选关。
## 依赖方向：ui → systems/script（Definition/Runner）+ ScriptWorld 接口（DialogueWorld），无反向边。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const LEVEL_DATA: String = "res://data/story/fairy_village_epilogue.json"
const BACKGROUND: String = "res://assets/ui/story/Fairy_Village_2.png"
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"

var view: StoryView = null
var runner: StoryRunner = null
var world: DialogueWorld = null
var definition: ScriptDefinition = null
var finished: bool = false
## 测试可关掉真正的换场景
var return_on_finish: bool = true


func _process(delta: float) -> void:
	if runner != null:
		runner.tick(delta)


func _ready() -> void:
	name = "HouseScene"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_view()
	_start()


func _build_background() -> void:
	var background: TextureRect = TextureRect.new()
	background.name = "Background"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var texture: Texture2D = load(BACKGROUND) as Texture2D
	if texture == null:
		push_error("HouseScene: 背景加载失败 %s" % BACKGROUND)
		return
	background.texture = texture
	add_child(background)


func _build_view() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "StoryLayer"
	layer.layer = 20
	add_child(layer)
	view = StoryView.new()
	layer.add_child(view)


func _start() -> void:
	var data: Dictionary = ConfigLoader.read_json(LEVEL_DATA)
	definition = ScriptDefinition.from_dict(data)
	if not definition.is_valid():
		push_error("HouseScene: 尾声剧本非法 %s" % str(definition.errors))
		return
	world = DialogueWorld.new()
	world.setup(view)
	runner = StoryRunner.new()
	if not runner.setup(definition, world):
		push_error("HouseScene: 剧本运行时装配失败")
		return
	runner.action_requested.connect(_on_action)
	runner.finished.connect(_on_story_finished)
	runner.start()


## 尾声只有台词：其余动作一律显式拒绝（不静默）
func _on_action(action: Dictionary) -> void:
	var op: String = str(action.get("op", ""))
	match op:
		"say":
			view.show_line(str(action.get("speaker", "")), str(action.get("text", "")), str(action.get("portrait", "")))
		"narrate":
			view.show_line("", str(action.get("text", "")))
		"chapter_done", "level_clear", "battle_start", "objective_clear":
			pass
		_:
			push_warning("HouseScene: 尾声不支持的动作 %s" % op)


func _on_story_finished() -> void:
	finished = true
	print("[HouseScene] 尾声播完，回选关")
	if return_on_finish:
		get_tree().change_scene_to_file(LEVEL_SELECT)
