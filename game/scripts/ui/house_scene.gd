extends Control
## 尾声场景（薇斯纳家）：背景 + StoryView + 纯对话剧本；播完回选关。
## 依赖方向：ui → systems/script（Definition/Runner）+ ScriptWorld 接口（DialogueWorld），无反向边。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"

## 本页的内容路径由**场景**声明（AGENTS §12.2：生产代码不写死具体剧情/资产）。
## 空 = 没配，启动时明确报错，不静默。
@export_file("*.json") var level_data_path: String = ""
@export_file("*.png") var background_path: String = ""
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")

var view: StoryView = null
var runner: StoryRunner = null
var world: DialogueWorld = null
var definition: ScriptDefinition = null
var finished: bool = false
## 测试可关掉真正的换场景
var return_on_finish: bool = true
## 通关记录：尾声只声明「我属于哪个关卡」（level_id）；
## 解锁谁由战役图 campaign.json 的 next/requires 决定（唯一来源，AGENTS §15.5 判例表「解锁关系」）
var level_id: String = ""
var progress: CampaignProgress = null
## 测试注入（与 level_select 的 progress_override 同口径）：
## 并行跑套件时尾声不要把通关写进别人的槽位目录，断言也要读同一份。
var progress_override: CampaignProgress = null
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
	if background_path.is_empty():
		push_error("HouseScene: 没有配置 background_path（在 house.tscn 上设置）")
		Reject.warn("尾声", "缺少背景配置", "")
		return
	var texture: Texture2D = load(background_path) as Texture2D
	if texture == null:
		push_error("HouseScene: 背景加载失败 %s" % background_path)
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
	if level_data_path.is_empty():
		push_error("HouseScene: 没有配置 level_data_path（在 house.tscn 上设置）")
		Reject.warn("尾声", "缺少剧情数据配置", "")
		return
	var data: Dictionary = ConfigLoader.read_json(level_data_path)
	level_id = str(data.get("level_id", ""))
	# 通关落盘的**唯一入口是 Save.mark_cleared**（AGENTS §15.5 判例表）。
	# 测试注入（progress_override）不是第二套写入口：把它塞进服务，服务仍是唯一写者。
	var service: Node = get_node_or_null("/root/Save")
	if service != null:
		service.ensure()
		if progress_override != null:
			service.progress = progress_override
		progress = service.progress
	elif progress_override != null:
		progress = progress_override
	else:
		push_error("HouseScene: 没有 /root/Save，尾声通关无法落盘")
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
			# 表现层统一出口（AGENTS §11.2）：只 push_warning 等于对开发者喊话，
			# 玩家/测试都看不到；Reject 会进控制台 + 环形缓冲，可被断言。
			Reject.warn("尾声", "动作未实现：%s" % op, "剧本数据里有它，但尾声场景不认识")


func _on_story_finished() -> void:
	finished = true
	# 记通关 + 解锁下一关（数据驱动；失败必须报错，不静默）
	var service_for_clear: Node = get_node_or_null("/root/Save")
	if not level_id.is_empty() and service_for_clear != null:
		# 解锁名单由 Save 按战役图推导（唯一来源），尾声剧本不再自带 unlocks
		var result: Dictionary = service_for_clear.mark_cleared(level_id)
		if bool(result.get("ok", false)):
			print("[HouseScene] 已记录通关：%s" % level_id)
		else:
			push_error("HouseScene: 通关记录失败：%s" % str(result.get("reason", "")))
	print("[HouseScene] 尾声播完，回选关")
	if return_on_finish:
		get_tree().change_scene_to_file(LEVEL_SELECT)
