class_name StoryVideoPlayer
extends CanvasLayer
## 剧本 video 动作的**唯一播放层**：全屏播放预渲染视频（Godot 核心只支持 Ogg Theora）。
## 用法：BattleScene 创建 → 连接 finished → add_child → play(path, skippable)。
## 跳过：skippable=true 时任意键 / 鼠标按下 / 手柄键都会跳过（0.2 秒保护，防止连接对话的连点瞬间跳过）。
## 结算：无论播完、跳过、加载失败还是 headless 环境，都**恰好发一次** finished(skipped: bool)，并写 last_error。
## 不静默：加载失败 push_error + Reject.warn；headless 跳过会打印一行日志。

signal finished(skipped: bool)

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var last_error: String = ""
var _player: VideoStreamPlayer = null
var _skippable: bool = true
var _done: bool = false
var _emitted: bool = false
var _started_ms: int = 0
## 视频结束后保留黑幕（盖住剧本背景，直到场景切换 / 由场景释放）——防止最后一张 CG 闪回。
var _cover_held: bool = false
## 台词字幕（中英双语，按视频开始时刻同步；数据来自剧本 video 动作的 subtitles 数组）。
var _subtitles: Array = []
var _subtitle_overlay: MvSubtitleOverlay = null
## 结尾报幕（外挂字幕式：卡片不压进视频；数据来自剧本 video 动作 ending 字段）
var _ending: Dictionary = {}
var _ending_overlay: MvEndingOverlay = null
## 可选「SKIP ▶▶」按钮：默认关闭（战斗内 MV 维持任意键/鼠标点击跳过）；第四章通关后的重放CG 传 true 显示可点按钮。
var _show_skip_button: bool = false
var _skip_button: Button = null
var _elapsed: float = 0.0
const SKIP_GUARD_MS: int = 200


## 播放。连接好 finished 之后再调用；无论成败都会异步发 finished。
## subtitles = [{from,to,cn,en}]（秒，距视频开始）；非空时在视频之上同步叠加字幕条。
## ending = {start, fade_in, fade_out, cards:[{texture,in,out}]}：结尾报幕外挂层（视频结尾段为纯黑）。
func play(path: String, skippable: bool = true, subtitles: Array = [], ending: Dictionary = {},
		show_skip_button: bool = false) -> bool:
	_skippable = skippable
	_show_skip_button = show_skip_button
	_subtitles = subtitles.duplicate(true)
	_ending = ending.duplicate(true)
	_started_ms = Time.get_ticks_msec()
	layer = 120
	name = "StoryVideoPlayer"
	var background: ColorRect = ColorRect.new()
	background.name = "Background"
	background.color = Color(0, 0, 0, 1)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)
	if _show_skip_button and _skippable:
		_build_skip_button()
	var stream: VideoStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as VideoStream
	if stream == null:
		last_error = "load_failed"
		push_error("StoryVideoPlayer: 视频资源无法加载 %s" % path)
		Reject.warn("视频", "视频资源无法加载", path)
		call_deferred("_emit_finished", true)
		return false
	if DisplayServer.get_name() == "headless":
		# 无头测试环境不实时播放几分钟视频：显式记录并立即完成（不是静默跳过）
		print("[剧本] video：headless 环境不实际播放：%s" % path)
		last_error = "headless_skip"
		call_deferred("_emit_finished", true)
		return true
	_player = VideoStreamPlayer.new()
	_player.name = "VideoPlayer"
	_player.stream = stream
	_player.expand = true
	_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.finished.connect(_on_stream_finished)
	add_child(_player)
	_player.play()
	if not _subtitles.is_empty():
		_subtitle_overlay = MvSubtitleOverlay.new()
		_subtitle_overlay.name = "SubtitleOverlay"
		add_child(_subtitle_overlay)
		_subtitle_overlay.setup(_subtitles)
	if not _ending.is_empty():
		_ending_overlay = MvEndingOverlay.new()
		_ending_overlay.name = "EndingOverlay"
		add_child(_ending_overlay)
		_ending_overlay.setup(_ending)
	# 跳过按钮必须在视频/字幕/结尾卡之上（最后添加），否则会被视频画面盖住点不到。
	if _skip_button != null:
		move_child(_skip_button, get_child_count() - 1)
	if _subtitle_overlay != null or _ending_overlay != null:
		_elapsed = 0.0
		set_process(true)
	return true


## 重放CG 等场景可显示可点击的 SKIP 按钮；点击等价于跳过一次（仍受 _skippable 约束）。
func _build_skip_button() -> void:
	_skip_button = Button.new()
	_skip_button.name = "SkipButton"
	_skip_button.text = "SKIP ▶▶"
	_skip_button.anchor_left = 1.0
	_skip_button.anchor_right = 1.0
	_skip_button.offset_left = -140.0
	_skip_button.offset_right = -24.0
	_skip_button.offset_top = 18.0
	_skip_button.offset_bottom = 56.0
	BattleStyleClass.apply_story_skip_button(_skip_button)
	_skip_button.pressed.connect(request_skip)
	add_child(_skip_button)


## 显式请求跳过（SKIP 按钮/测试用）：未完成且允许跳过时立即结束并隐藏叠加层。
func request_skip() -> void:
	if _done or not _skippable:
		return
	_finish(true)


## 字幕时钟 = 视频开始（play）后的真实经过秒数；与视频同一时刻起算。
func subtitles_elapsed() -> float:
	return _elapsed


func subtitle_overlay() -> MvSubtitleOverlay:
	return _subtitle_overlay


func ending_overlay() -> MvEndingOverlay:
	return _ending_overlay


func _process(delta: float) -> void:
	if _done:
		return
	if _subtitle_overlay == null and _ending_overlay == null:
		return
	_elapsed += delta
	if _subtitle_overlay != null:
		_subtitle_overlay.update_time(_elapsed)
	if _ending_overlay != null:
		_ending_overlay.update_time(_elapsed)


## 结束后保持黑幕覆盖（隐藏播放器画面、继续吃掉输入）：
## 视频播完/跳过时由 BattleScene 调用；黑幕节点不释放，等场景切换或超时兜底。
func hold_cover() -> void:
	_cover_held = true
	if _subtitle_overlay != null and is_instance_valid(_subtitle_overlay):
		_subtitle_overlay.visible = false
	if _ending_overlay != null and is_instance_valid(_ending_overlay):
		_ending_overlay.visible = false
	if _skip_button != null and is_instance_valid(_skip_button):
		_skip_button.visible = false
	set_process(false)
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.visible = false


func is_cover_held() -> bool:
	return _cover_held


func _input(event: InputEvent) -> void:
	if _done:
		if _cover_held:
			get_viewport().set_input_as_handled()
		return
	var pressed: bool = false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pressed = true
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		pressed = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		pressed = true
	if not pressed:
		return
	# 视频播放期间：输入一律被这一层吃掉（不让点击穿透到棋盘/对话）
	get_viewport().set_input_as_handled()
	if not _skippable:
		return
	if Time.get_ticks_msec() - _started_ms < SKIP_GUARD_MS:
		return
	_finish(true)


func _on_stream_finished() -> void:
	_finish(false)


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _subtitle_overlay != null and is_instance_valid(_subtitle_overlay):
		_subtitle_overlay.visible = false
	if _ending_overlay != null and is_instance_valid(_ending_overlay):
		_ending_overlay.visible = false
	if _skip_button != null and is_instance_valid(_skip_button):
		_skip_button.visible = false
	set_process(false)
	if _player != null and is_instance_valid(_player):
		_player.stop()
	_emit_finished(skipped)


func _emit_finished(skipped: bool) -> void:
	if _emitted:
		return
	_emitted = true
	_done = true
	finished.emit(skipped)
