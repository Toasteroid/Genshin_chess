extends SceneTree
## Splash 启动流：Godot 启动图设置 → Lunar-Flare Studios 第二张 → 开场诗场景。
## 真实输入跳过、最小展示保护、无 BGM、黑边背景、旧 welcome 页退役。

const SPLASH_PATH: String = "res://scenes/ui/studio_splash.tscn"
const POEM_PATH: String = "res://scenes/ui/opening_poem.tscn"
const SPLASH_SCRIPT_PATH: String = "res://scripts/ui/studio_splash.gd"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Splash 启动流 ===")
	_check("project.godot 主场景是 Studio Splash", str(ProjectSettings.get_setting("application/run/main_scene", "")) == SPLASH_PATH)
	_check("第一张 Splash：使用官方默认启动图文件，并按窗口大小 keep 等比适配",
		bool(ProjectSettings.get_setting("application/boot_splash/show_image", false))
		and str(ProjectSettings.get_setting("application/boot_splash/image", "")) == "res://assets/ui/splash/godot_default_splash.png"
		and bool(ProjectSettings.get_setting("application/boot_splash/use_filter", false))
		and int(ProjectSettings.get_setting("application/boot_splash/stretch_mode", -1)) == 1)
	_check("第一张 Splash：黑底、最短 1500ms",
		(ProjectSettings.get_setting("application/boot_splash/bg_color", Color.WHITE) as Color) == Color(0, 0, 0, 1)
		and int(ProjectSettings.get_setting("application/boot_splash/minimum_display_time", 0)) == 1500)
	var welcome_files: Array[String] = [
		"res://scenes/ui/welcome.tscn",
		"res://scripts/ui/welcome_page.gd",
		"res://data/ui/welcome.json",
		"res://assets/audio/welcome.ogg",
		"res://assets/ui/welcome_bg.jpg",
	]
	var remaining: Array[String] = []
	for path: String in welcome_files:
		if FileAccess.file_exists(path):
			remaining.append(path)
	_check("旧 welcome 场景/脚本/配置/BGM/背景已退役（残留 %s）" % str(remaining), remaining.is_empty())

	var error: int = change_scene_to_file(SPLASH_PATH)
	_check("Studio Splash 可切换为当前场景", error == OK)
	await _frames(4)
	var splash: Control = current_scene as Control
	_check("当前场景是 studio_splash.tscn", splash != null and splash.scene_file_path == SPLASH_PATH)
	if splash == null:
		_finish()
		return
	_check("Splash 自身没有 AudioStreamPlayer 节点", not _has_audio_node(splash))
	_check("启动首屏没有 BgmPlayer 节点", get_nodes_in_group(BgmPlayer.GROUP).is_empty())
	var script_text: String = FileAccess.get_file_as_string(SPLASH_SCRIPT_PATH)
	_check("Splash 脚本不请求 BgmPlayer、不播放音频",
		not script_text.contains("BgmPlayer.acquire") and not script_text.contains("BgmPlayer.new")
		and not script_text.contains("AudioStreamPlayer") and not script_text.contains("play_spec("))

	var background: TextureRect = splash.background_node()
	var logo: TextureRect = splash.logo_node()
	var wordmark: Label = splash.wordmark_node()
	var backdrop: ColorRect = splash.get_node("Backdrop") as ColorRect
	_check("第二张背景使用黑边背景（U65）且 keep-aspect contain",
		background != null and background.texture != null
		and background.texture.resource_path.ends_with("lunar_flare_splash_bg.png")
		and background.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_check("第二张使用 Lunar-Flare Studios 图形标志（U64）与准确字标",
		logo != null and logo.texture != null
		and logo.texture.resource_path.ends_with("lunar_flare_studios_logo.png")
		and wordmark != null and wordmark.text == "Lunar-Flare Studios")
	_check("根背景为纯黑（任意比例空余处补黑）", backdrop != null and backdrop.color == Color(0, 0, 0, 1))
	var viewport_rect: Rect2 = splash.get_viewport_rect()
	_check("标志与字标完整落在视口内（不裁切）",
		logo != null and wordmark != null
		and viewport_rect.encloses(logo.get_global_rect())
		and viewport_rect.encloses(wordmark.get_global_rect()))

	# 0.45s 前输入不跳过；之后真实按键可跳过。
	await _wait(0.12)
	_send_key_press(KEY_SPACE)
	await _frames(2)
	_check("0.45s 前的按键不会跳过首屏",
		current_scene == splash and not splash.is_leaving())

	# 不输入：自动 2.6s（淡入 0.30 + 停留 2.00 + 淡出 0.30）后进入开场诗场景。
	await _wait(3.0)
	_check("无输入时约 2.6s 后自动进入开场诗场景",
		current_scene != null and current_scene.scene_file_path == POEM_PATH)
	_check("进入开场诗后仍没有 BgmPlayer（整个开场静音）",
		not _any_bgm_playing() and get_nodes_in_group(BgmPlayer.GROUP).is_empty())

	error = change_scene_to_file(SPLASH_PATH)
	await _frames(4)
	splash = current_scene as Control
	_check("第二次进入 Studio Splash，且没有正在播放的 BGM",
		splash != null and splash.scene_file_path == SPLASH_PATH and not _any_bgm_playing())
	if splash == null:
		_finish()
		return
	await _wait(0.55)
	_check("等待超过 0.45s 后仍在 Splash", current_scene == splash and not splash.is_leaving())
	_send_key_press(KEY_ESCAPE)
	await _wait(0.05)
	_check("真实按键触发跳过并进入离开段", current_scene == splash and splash.is_leaving())
	_check("跳过淡出段没有开始播放 BGM", not _any_bgm_playing())
	await _wait(0.32)
	_check("跳过淡出结束后进入开场诗场景",
		current_scene != null and current_scene.scene_file_path == POEM_PATH)

	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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


func _send_key_press(keycode: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	root.push_input(event, true)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
