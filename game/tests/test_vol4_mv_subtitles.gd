extends SceneTree
## vol4 结尾 MV 台词字幕：时间轴数据 / 字幕条贴图 / 字幕叠加层状态机 / 特效 shader 守卫。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const MvSubtitleOverlay = preload("res://scripts/ui/battle/mv_subtitle_overlay.gd")
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"
const SHADER_PATH: String = "res://shaders/mv_subtitle_fx.gdshader"
const CARD_DIR: String = "res://assets/video/subtitles/"
const VIDEO_END: float = 122.252
const EXPECTED_FROM: Array[float] = [16.652, 24.378, 32.518, 40.432, 52.514, 60.449, 68.537, 76.451, 84.549, 92.496]
const EXPECTED_TO: Array[float] = [24.378, 32.518, 40.432, 52.514, 60.449, 68.537, 76.451, 84.549, 92.496, 104.252]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 MV 台词字幕（时间轴 / 字幕条 / 叠加层 / 特效）===")
	_test_timeline_data()
	_test_overlay()
	await _test_real_scene_request()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _epilogue_video_step() -> Dictionary:
	var map: Dictionary = ConfigLoader.read_json(MAP_PATH)
	for ch_raw: Variant in (map.get("script", {}) as Dictionary).get("chapters", []) as Array:
		var ch: Dictionary = ch_raw as Dictionary
		if str(ch.get("id", "")) != "vol4_8_epilogue":
			continue
		for st_raw: Variant in ch.get("steps", []) as Array:
			var st: Dictionary = st_raw as Dictionary
			if str(st.get("op", "")) == "video":
				return st
	return {}


func _test_timeline_data() -> void:
	var video: Dictionary = _epilogue_video_step()
	var subs: Array = video.get("subtitles", []) as Array
	_check("video 动作带 subtitles 数组（10 条）", subs.size() == 10)
	var times_ok: bool = subs.size() == 10
	var texts_ok: bool = subs.size() == 10
	var ordered: bool = true
	for i: int in mini(subs.size(), 10):
		var item: Dictionary = subs[i] as Dictionary
		var from_t: float = float(item.get("from", -1.0))
		var to_t: float = float(item.get("to", -1.0))
		if absf(from_t - EXPECTED_FROM[i]) > 0.001 or absf(to_t - EXPECTED_TO[i]) > 0.001:
			times_ok = false
		if str(item.get("cn", "")).is_empty() or str(item.get("en", "")).is_empty():
			texts_ok = false
		if from_t < 0.0 or to_t <= from_t or to_t > VIDEO_END + 0.001:
			ordered = false
		if i > 0 and from_t < float((subs[i - 1] as Dictionary).get("from", 0.0)):
			ordered = false
	_check("台词时间轴与 MV台词.md 一致（从 16.652 开始，到 104.252 结束）", times_ok)
	_check("每条台词都有中英双语文本且时间递增、不超出视频结尾（%.3fs）" % VIDEO_END, texts_ok and ordered)
	# 首末条关键文本抽查
	if subs.size() == 10:
		var first: Dictionary = subs[0] as Dictionary
		var last: Dictionary = subs[9] as Dictionary
		_check("首条 = 起来吧，啃食黑麦的人！/ 末条 = 你是谁，█████？",
			str(first.get("cn", "")).begins_with("起来吧") and str(first.get("en", "")).begins_with("Rise, you")
			and str(last.get("cn", "")).begins_with("你是谁") and str(last.get("en", "")).begins_with("Who are you"))
		_check("第 5/10 条保留 █████ 红名占位（不是缺字）",
			str((subs[4] as Dictionary).get("cn", "")).contains("█████")
			and str((subs[9] as Dictionary).get("en", "")).contains("█████"))
	# 字幕条贴图 10 张 + 1600×230
	var bad_cards: Array[String] = []
	for i: int in 10:
		var path: String = CARD_DIR + "sub_%02d.png" % (i + 1)
		if not ResourceLoader.exists(path):
			bad_cards.append("%d:missing" % (i + 1))
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or tex.get_width() != 1600 or tex.get_height() != 230:
			bad_cards.append("%d:%s" % [i + 1, str(tex.get_size()) if tex != null else "null"])
	_check("字幕条贴图 sub_01..sub_10 全部存在且为 1600×230（异常 %s）" % str(bad_cards), bad_cards.is_empty())
	# 2026-12-27 用户口径：底版叠在字幕文字本身上（不是下面铺一条背景带）
	#   → 卡片背景透明（四边无底板），字形内部呈现底版纹理的色差/饱和度；涂黑条仍是暗红黑。
	var card5: Texture2D = load(CARD_DIR + "sub_05.png") as Texture2D
	if card5 != null:
		var img: Image = card5.get_image()
		var dark_px: int = 0
		var variety_px: int = 0
		var opaque_px: int = 0
		var lum_sum: float = 0.0
		var lum_sq: float = 0.0
		for y: int in range(36, 136, 2):
			for x: int in range(120, 1480, 2):
				var c: Color = img.get_pixel(x, y)
				if c.a <= 0.8:
					continue
				opaque_px += 1
				var lum: float = (c.r + c.g + c.b) / 3.0
				lum_sum += lum
				lum_sq += lum * lum
				var sat: float = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
				if sat > 0.12:
					variety_px += 1
				if c.r < 0.22 and c.g < 0.14 and c.b < 0.13:
					dark_px += 1
		var lum_mean: float = lum_sum / maxf(1.0, float(opaque_px))
		var lum_std: float = sqrt(maxf(0.0, lum_sq / maxf(1.0, float(opaque_px)) - lum_mean * lum_mean))
		var top_clear: bool = true
		for x: int in range(0, 1600, 20):
			if img.get_pixel(x, 1).a > 0.02 or img.get_pixel(x, 228).a > 0.02:
				top_clear = false
				break
		var corner_clear: bool = img.get_pixel(2, 2).a < 0.02 and img.get_pixel(1597, 2).a < 0.02 \
			and img.get_pixel(2, 227).a < 0.02 and img.get_pixel(1597, 227).a < 0.02
		_check("第 5 条字幕无底版横幅（上下边/四角透明）且字形内部由底版纹理填充（色差像素 %d，亮度标准差 %.3f）" % [variety_px, lum_std],
			top_clear and corner_clear and opaque_px > 2000 and variety_px > 300 and lum_std > 0.08)
		_check("第 5 条含暗红黑涂黑条（dark=%d）" % dark_px, dark_px > 80)
		_check("第 5 条不透明像素只占卡片小部分（无整条背景，%d px）" % opaque_px, opaque_px < 1600 * 230 / 2)
	# 特效 shader 存在且可加载
	var shader: Shader = load(SHADER_PATH) as Shader
	_check("字幕特效 shader 存在（reveal/burn/fbm）",
		shader != null and shader.code.contains("uniform float reveal") and shader.code.contains("uniform float burn")
		and shader.code.contains("fbm"))


func _test_overlay() -> void:
	var video: Dictionary = _epilogue_video_step()
	var subs: Array = video.get("subtitles", []) as Array
	var overlay = MvSubtitleOverlay.new()
	root.add_child(overlay)
	await _frames(2)
	overlay.setup(subs)
	_check("字幕叠加层绑定 10 条台词", overlay.line_count() == 10)
	var s_before: Dictionary = overlay.state_at(10.0)
	_check("片头阶段（10s）无字幕", not bool(s_before.get("visible", true)) and int(s_before.get("index", 0)) == -1)
	var s_mid: Dictionary = overlay.state_at(20.0)
	_check("分镜1（20s）：显示第 1 条，入场完成、未燃尽（reveal=%.2f burn=%.2f）" % [
		float(s_mid.get("reveal", -1.0)), float(s_mid.get("burn", -1.0))],
		bool(s_mid.get("visible", false)) and int(s_mid.get("index", -1)) == 0
		and absf(float(s_mid.get("reveal", 0.0)) - 1.0) < 0.001 and float(s_mid.get("burn", 1.0)) == 0.0
		and str(s_mid.get("texture", "")).ends_with("sub_01.png"))
	var s_enter: Dictionary = overlay.state_at(16.652 + 0.225)
	_check("第 1 条入场中点（+0.225s）：reveal≈0.5", absf(float(s_enter.get("reveal", 0.0)) - 0.5) < 0.02)
	var s_burn: Dictionary = overlay.state_at(24.378 - 0.275)
	_check("第 1 条退场中点（to-0.275s）：burn≈0.5", absf(float(s_burn.get("burn", 0.0)) - 0.5) < 0.02)
	var s_next: Dictionary = overlay.state_at(24.6)
	_check("第 1 条结束即无缝切到第 2 条（24.6s → index=1 / sub_02.png）",
		int(s_next.get("index", -1)) == 1 and str(s_next.get("texture", "")).ends_with("sub_02.png"))
	var s_tail: Dictionary = overlay.state_at(105.0)
	_check("最后一条（104.252 结束）之后不再显示字幕（105s 隐藏）", not bool(s_tail.get("visible", true)))
	# 逐帧驱动 update_time：可见性 / 贴图 / shader uniform 真的生效
	overlay.update_time(20.0)
	var card: TextureRect = overlay.get_node_or_null("SubtitleCard") as TextureRect
	var mat: ShaderMaterial = card.material as ShaderMaterial if card != null else null
	_check("update_time(20s)：字幕卡可见且贴 sub_01（path=%s）" % (str(card.texture.resource_path) if card != null and card.texture != null else "null"),
		card != null and card.visible and card.texture != null
		and card.texture.resource_path.ends_with("sub_01.png") and overlay.active_index() == 0)
	_check("shader uniform：reveal=1 / burn=0 / time_sec=20",
		mat != null and absf(float(mat.get_shader_parameter("reveal")) - 1.0) < 0.001
		and absf(float(mat.get_shader_parameter("burn"))) < 0.001
		and absf(float(mat.get_shader_parameter("time_sec")) - 20.0) < 0.001)
	overlay.update_time(24.2)
	_check("update_time(24.2s)：字幕卡仍显示且 burn≈0.32（烧尽中）",
		card != null and card.visible and float(overlay.burn_progress()) > 0.2 and float(overlay.burn_progress()) < 0.7)
	overlay.update_time(25.0)
	_check("update_time(25s) 切到第 2 条（active=%d）" % overlay.active_index(), overlay.active_index() == 1)
	overlay.queue_free()
	await _frames(2)


func _test_real_scene_request() -> void:
	# 真实场景：跳到尾声并逐帧点击对白，捕获 video_requested 携带的 subtitles（与视频同一时刻起算的时间轴）
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground_2"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var captured: Array = []
	battle.story_host.port.video_requested.connect(func(path: String, skippable: bool, flag: String, subtitles: Array, ending: Dictionary) -> void:
		captured.append({"path": path, "skippable": skippable, "flag": flag, "subtitles": subtitles, "ending": ending}))
	var guard: int = 0
	while battle.story_runner.current_chapter() != "vol4_8_epilogue" and guard < 12:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(6)
	guard = 0
	while guard < 900 and captured.is_empty():
		guard += 1
		if battle.story_view != null and battle.story_view.is_busy():
			var vp: Viewport = battle.get_viewport()
			for pressed: bool in [true, false]:
				var ev: InputEventMouseButton = InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = pressed
				ev.position = Vector2(960, 1000)
				ev.global_position = ev.position
				vp.push_input(ev, true)
				await process_frame
		await process_frame
	_check("真实场景尾声：video_requested 捕获 1 次并携带 10 条字幕（%s）" % str(captured.size()),
		captured.size() == 1 and ((captured[0] as Dictionary).get("subtitles", []) as Array).size() == 10)
	if captured.size() == 1:
		var subs: Array = (captured[0] as Dictionary).get("subtitles", []) as Array
		var last: Dictionary = subs[subs.size() - 1] as Dictionary
		_check("真实场景字幕时间轴：首条从 16.652s 起、末条到 104.252s 止（与视频开始同一时刻）",
			absf(float((subs[0] as Dictionary).get("from", -1.0)) - 16.652) < 0.001
			and absf(float(last.get("to", -1.0)) - 104.252) < 0.001)
	battle.queue_free()
	await _frames(2)
