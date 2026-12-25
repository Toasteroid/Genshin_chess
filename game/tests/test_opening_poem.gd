extends SceneTree
## 第三段开场：十四行诗滚动（黑底白字，英文 HF-Poet 在上 / 中文艺术字在下，逐句对照）。
## 验证字体、逐句配对、自动滚动、SKIP 按钮真实点击、无 BGM、自动进入主页。

const POEM_PATH: String = "res://scenes/ui/opening_poem.tscn"
const HOME_PATH: String = "res://scenes/ui/home.tscn"
const POEM_SCRIPT_PATH: String = "res://scripts/ui/opening_poem.gd"
const ENGLISH_FONT_NAME: String = "HFPoet.ttf"
const CHINESE_FONT_NAME: String = "LXGWWenKaiLite-Regular.ttf"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 开场诗滚动 ===")
	var config: Dictionary = ConfigLoader.read_json("res://data/ui/opening_poem.json")
	var lines: Array = config.get("lines", []) as Array
	_check("开场诗配置共 14 对中英诗句", lines.size() == 14)
	_check("开场诗配置：HF-Poet 英文 / 霞鹜文楷中文 / 纯白字",
		str(config.get("english_font", "")).ends_with(ENGLISH_FONT_NAME)
		and str(config.get("chinese_font", "")).ends_with(CHINESE_FONT_NAME)
		and str(config.get("text_color", "")).to_lower() == "#ffffff")
	_check("开场诗覆盖 4 个诗节（十四行诗 4+4+4+2）",
		_stanza_count(lines) == 4 and _stanza_sizes(lines) == [4, 4, 4, 2])
	_check("中文缺行按语义拆为两行：我被囚于无形之锁， / 既不开放也不收紧；",
		_pair_text(lines, 4, "zh") == "我被囚于无形之锁，"
		and _pair_text(lines, 5, "zh") == "既不开放也不收紧；")
	_check("英文第 5–6 行分别对应中文拆分的第 5–6 行，最后一行保留 ■■■■■",
		_pair_text(lines, 4, "en") == "Prisoner of one who deigns not to detain,"
		and _pair_text(lines, 5, "en") == "I am not made his own, nor given release;"
		and _pair_text(lines, 13, "en").contains("■■■■■")
		and _pair_text(lines, 13, "zh").contains("■■■■■"))

	var script_text: String = FileAccess.get_file_as_string(POEM_SCRIPT_PATH)
	_check("开场诗脚本不请求 BgmPlayer、不播放音频",
		not script_text.contains("BgmPlayer.acquire") and not script_text.contains("BgmPlayer.new")
		and not script_text.contains("AudioStreamPlayer") and not script_text.contains("play_spec("))

	var error: int = change_scene_to_file(POEM_PATH)
	_check("开场诗场景可切换为当前场景", error == OK)
	await _frames(4)
	var poem: Control = current_scene as Control
	_check("当前场景是 opening_poem.tscn", poem != null and poem.scene_file_path == POEM_PATH)
	if poem == null:
		_finish()
		return
	_check("开场诗无 AudioStreamPlayer 节点、无 BgmPlayer",
		not _has_audio_node(poem) and get_nodes_in_group(BgmPlayer.GROUP).is_empty())
	var backdrop: ColorRect = poem.get_node("Backdrop") as ColorRect
	_check("开场诗背景为纯黑", backdrop != null and backdrop.color == Color(0, 0, 0, 1))
	var english_labels: Array[Label] = poem.english_labels()
	var chinese_labels: Array[Label] = poem.chinese_labels()
	_check("渲染出 14 对英文/中文 Label", english_labels.size() == 14 and chinese_labels.size() == 14)
	var font_ok: bool = true
	var text_ok: bool = true
	for index: int in english_labels.size():
		var en_label: Label = english_labels[index]
		var zh_label: Label = chinese_labels[index]
		font_ok = font_ok and _font_path(en_label).ends_with(ENGLISH_FONT_NAME) \
			and _font_path(zh_label).ends_with(CHINESE_FONT_NAME)
		text_ok = text_ok and en_label.text == _pair_text(lines, index, "en") \
			and zh_label.text == _pair_text(lines, index, "zh")
	_check("英文全部用 HF-Poet、中文全部用霞鹜文楷，且每对文字与配置一致",
		font_ok and text_ok)
	var color_ok: bool = true
	for label: Label in english_labels + chinese_labels:
		if label.get_theme_color("font_color") != Color(1, 1, 1, 1):
			color_ok = false
	_check("全部诗句为白字", color_ok)
	var skip_button: Button = poem.skip_button()
	_check("SKIP 按钮可见、固定右下角、文字 SKIP >>",
		skip_button != null and skip_button.visible and skip_button.text == "SKIP >>")

	# 滚动确实在向上进行（不是静态页）。
	await _wait_real(0.8)
	var column: VBoxContainer = poem.column_node()
	var after_scroll_y: float = column.position.y
	await _wait_real(0.25)
	_check("诗句列在开场中连续向上滚动（%.1f → %.1f）" % [after_scroll_y, column.position.y],
		column.position.y < after_scroll_y - 5.0)

	# 真实点击 SKIP 按钮：先进入离开段，再进主页。
	await _click_control(skip_button)
	await _wait_real(0.05)
	_check("真实点击 SKIP 后立即离开开场诗", current_scene == poem and poem.is_leaving())
	_check("离开段进入主页前没有开始播放 BGM", not _any_bgm_playing())
	await _wait_real(0.4)
	_check("SKIP 淡出结束后进入主页",
		current_scene != null and current_scene.scene_file_path == HOME_PATH)

	# 回测自动结束：把主页 BGM 停掉，再用时间缩放让 42s 的滚动在测试内走完。
	for node: Node in get_nodes_in_group(BgmPlayer.GROUP):
		if node is BgmPlayer:
			(node as BgmPlayer).stop()
	Engine.time_scale = 20.0
	error = change_scene_to_file(POEM_PATH)
	await _frames(4)
	poem = current_scene as Control
	_check("第二次进入开场诗", poem != null and poem.scene_file_path == POEM_PATH)
	if poem != null:
		await _wait_real(2.8)
		_check("自动滚动结束后进入主页（42s 时间线可走完）",
			current_scene != null and current_scene.scene_file_path == HOME_PATH)
	Engine.time_scale = 1.0
	_finish()


func _stanza_count(lines: Array) -> int:
	var stanzas: Array = []
	for raw_line: Variant in lines:
		if raw_line is Dictionary:
			var stanza: int = int((raw_line as Dictionary).get("stanza", -1))
			if not stanzas.has(stanza):
				stanzas.append(stanza)
	return stanzas.size()


func _stanza_sizes(lines: Array) -> Array[int]:
	var counts: Array[int] = []
	var last_stanza: int = -999
	for raw_line: Variant in lines:
		if not (raw_line is Dictionary):
			continue
		var stanza: int = int((raw_line as Dictionary).get("stanza", -1))
		if stanza != last_stanza:
			counts.append(1)
			last_stanza = stanza
		else:
			counts[counts.size() - 1] += 1
	return counts


func _pair_text(lines: Array, index: int, language: String) -> String:
	if index < 0 or index >= lines.size() or not (lines[index] is Dictionary):
		return ""
	return str((lines[index] as Dictionary).get(language, ""))


func _font_path(label: Label) -> String:
	var font: Font = label.get_theme_font("font")
	return font.resource_path if font != null else ""


func _has_audio_node(node: Node) -> bool:
	for child: Node in node.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer2D or child is AudioStreamPlayer3D:
			return true
		if _has_audio_node(child):
			return true
	return false


func _any_bgm_playing() -> bool:
	for node: Node in get_nodes_in_group(BgmPlayer.GROUP):
		if node is BgmPlayer and (node as BgmPlayer).is_playing():
			return true
	return false


func _click_control(control: Control) -> void:
	if control == null:
		return
	await _frames(2)
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
		await process_frame
	await _frames(3)


func _wait_real(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _finish() -> void:
	Engine.time_scale = 1.0
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
