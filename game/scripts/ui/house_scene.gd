extends Control
## 尾声场景（薇斯纳家）：背景 + StoryView + 纯对话剧本；播完回选关。
## 依赖方向：ui → systems/script（Definition/Runner）+ ScriptWorld 接口（DialogueWorld），无反向边。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const LEVEL_DATA: String = "res://data/story/fairy_village_epilogue.json"
const BACKGROUND: String = "res://assets/ui/story/Fairy_Village_2.png"
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")

var view: StoryView = null
var runner: StoryRunner = null
var world: DialogueWorld = null
var definition: ScriptDefinition = null
var finished: bool = false
## 测试可关掉真正的换场景
var return_on_finish: bool = true
## 通关记录（数据驱动：来自尾声数据里的 level_id / unlocks）
var level_id: String = ""
var unlocks: Array = []
var progress: CampaignProgress = null
## 尾声（薇斯纳家里的 CG）BGM：曲目由尾声数据里的 bgm 动作决定
var bgm_player: BgmPlayer = null


func _process(delta: float) -> void:
	if runner != null:
		runner.tick(delta)


func _ready() -> void:
	name = "HouseScene"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_bgm()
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


## BGM：尾声是独立场景（不经过 BattleScene），所以自己持有一个播放器，
## 曲目仍然写在数据里（尾声 JSON 的 bgm 动作），不在代码里硬编码。
func _build_bgm() -> void:
	# 与战斗场景共用同一个常驻播放器：从战场走到家门口时 village 接着播，不会重头播
	bgm_player = BgmPlayerClass.acquire(get_tree())
	if bgm_player != null:
		bgm_player.bind_warn(func(text: String) -> void: push_warning("HouseScene: " + text))


func _build_view() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "StoryLayer"
	layer.layer = 20
	add_child(layer)
	view = StoryView.new()
	layer.add_child(view)


func _start() -> void:
	var data: Dictionary = ConfigLoader.read_json(LEVEL_DATA)
	level_id = str(data.get("level_id", ""))
	unlocks = data.get("unlocks", []) as Array
	progress = CampaignProgressClass.new()
	progress.setup(null, 1)
	progress.load_progress()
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


## 尾声只有台词 + 音乐：其余动作一律显式拒绝（不静默）
func _on_action(action: Dictionary) -> void:
	var op: String = str(action.get("op", ""))
	match op:
		"bgm":
			if bgm_player == null:
				push_error("HouseScene: 没有 BGM 播放器，无法播放 %s" % str(action.get("path", "")))
				return
			var result: Dictionary = bgm_player.play_spec(action)
			if not bool(result["ok"]):
				push_error("HouseScene: bgm 失败：%s" % str(result.get("reason", "")))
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
	# 记通关 + 解锁下一关（数据驱动；失败必须报错，不静默）
	if not level_id.is_empty() and progress != null:
		var result: Dictionary = progress.mark_cleared(level_id, unlocks)
		if bool(result.get("ok", false)):
			print("[HouseScene] 已记录通关：%s（解锁 %s）" % [level_id, str(unlocks)])
		else:
			push_error("HouseScene: 通关记录失败：%s" % str(result.get("reason", "")))
	print("[HouseScene] 尾声播完，回选关")
	if return_on_finish:
		get_tree().change_scene_to_file(LEVEL_SELECT)
