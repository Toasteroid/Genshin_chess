extends SceneTree
## vol4 MV 结尾报幕（2026-12-27 用户口径）：
##   · 不再压进视频（视频结尾段已剪成纯黑并由运行时 MvEndingOverlay 盖黑 + 叠卡）；
##   · 结尾两屏卡 = 1920×1080 透明底，白金色大理石纹路填充字，纹路必须清晰可辨（旧版被洗成近纯白）；
##   · 时间轴：start=104.252，card1 105.352~111.552、card2 113.052~121.152（与旧 MV 结尾段逐帧一致）。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const MvEndingOverlay = preload("res://scripts/ui/battle/mv_ending_overlay.gd")
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"
const CARD1: String = "res://assets/video/ending/card1.png"
const CARD2: String = "res://assets/video/ending/card2.png"
const START: float = 104.252
const C1_IN: float = 105.352
const C1_OUT: float = 111.552
const C2_IN: float = 113.052
const C2_OUT: float = 121.152

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 MV 结尾报幕（外挂层 / 大理石纹路 / 时间轴）===")
	_test_map_data()
	_test_cards()
	await _test_overlay()
	await _test_real_scene_ending_request()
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
		if str((ch_raw as Dictionary).get("id", "")) != "vol4_8_epilogue":
			continue
		for st_raw: Variant in (ch_raw as Dictionary).get("steps", []) as Array:
			var st: Dictionary = st_raw as Dictionary
			if str(st.get("op", "")) == "video":
				return st
	return {}


func _test_map_data() -> void:
	var video: Dictionary = _epilogue_video_step()
	var ending: Dictionary = video.get("ending", {}) as Dictionary
	var cards: Array = ending.get("cards", []) as Array
	_check("video 动作带外挂结尾报幕 ending（start=%.3f / 2 张卡）" % float(ending.get("start", -1.0)),
		absf(float(ending.get("start", -1.0)) - START) < 0.001 and cards.size() == 2)
	if cards.size() == 2:
		var c1: Dictionary = cards[0] as Dictionary
		var c2: Dictionary = cards[1] as Dictionary
		_check("结尾卡 1：card1.png 105.352~111.552（Welcome to Snezhnaya）",
			str(c1.get("texture", "")) == CARD1 and absf(float(c1.get("in", -1.0)) - C1_IN) < 0.001 and absf(float(c1.get("out", -1.0)) - C1_OUT) < 0.001)
		_check("结尾卡 2：card2.png 113.052~121.152（Lunar-Flare Studios Presents）",
			str(c2.get("texture", "")) == CARD2 and absf(float(c2.get("in", -1.0)) - C2_IN) < 0.001 and absf(float(c2.get("out", -1.0)) - C2_OUT) < 0.001)
		_check("淡入/淡出时长沿用旧 MV 结尾（0.9s / 0.7s）",
			absf(float(ending.get("fade_in", -1.0)) - 0.9) < 0.001 and absf(float(ending.get("fade_out", -1.0)) - 0.7) < 0.001)
	_check("结尾卡路径指向运行时 assets/video/ending/（card1/card2）",
		cards.size() == 2
		and str((cards[0] as Dictionary).get("texture", "")).ends_with("assets/video/ending/card1.png")
		and str((cards[1] as Dictionary).get("texture", "")).ends_with("assets/video/ending/card2.png"))


func _card_stats(path: String) -> Dictionary:
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return {"ok": false}
	var img: Image = tex.get_image()
	if img == null:
		return {"ok": false}
	var opaque: int = 0
	var sat_px: int = 0
	var dark_px: int = 0
	var lum_sum: float = 0.0
	var lum_sq: float = 0.0
	var step: int = 2
	for y: int in range(0, img.get_height(), step):
		for x: int in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.9:
				continue
			opaque += 1
			var lum: float = (c.r + c.g + c.b) / 3.0
			lum_sum += lum
			lum_sq += lum * lum
			var sat: float = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			if sat > 0.16:
				sat_px += 1
			if lum < 0.86:
				dark_px += 1
	var n: float = maxf(1.0, float(opaque))
	var mean: float = lum_sum / n
	var std: float = sqrt(maxf(0.0, lum_sq / n - mean * mean))
	return {"ok": true, "size": Vector2i(img.get_width(), img.get_height()), "opaque": opaque,
		"sat_ratio": float(sat_px) / n, "dark_ratio": float(dark_px) / n, "mean": mean, "std": std}


func _test_cards() -> void:
	for path: String in [CARD1, CARD2]:
		_check("结尾卡存在：%s" % path.get_file(), ResourceLoader.exists(path))
		var st: Dictionary = _card_stats(path)
		_check("%s 为 1920×1080 透明底卡（尺寸=%s）" % [path.get_file(), str(st.get("size", Vector2i.ZERO))],
			bool(st.get("ok", false)) and st.get("size", Vector2i.ZERO) == Vector2i(1920, 1080) and int(st.get("opaque", 0)) > 5000)
		# 旧版被洗成近纯白（中心 255,255,254）：均亮过高且几乎没有有色/偏暗纹理像素。这里守住「大理石纹看得见」。
		_check("%s 字面大理石纹清晰（均值 %.3f < 0.99；有色像素>16%% 占 %.1f%%；暗纹占 %.1f%%；亮度标准差 %.3f）" % [
			path.get_file(), float(st.get("mean", 1.0)), float(st.get("sat_ratio", 0.0)) * 100.0,
			float(st.get("dark_ratio", 0.0)) * 100.0, float(st.get("std", 0.0))],
			bool(st.get("ok", false)) and float(st.get("mean", 1.0)) < 0.99
			and float(st.get("sat_ratio", 0.0)) > 0.04 and float(st.get("dark_ratio", 0.0)) > 0.015
			and float(st.get("std", 0.0)) > 0.03)


func _test_overlay() -> void:
	var ending: Dictionary = _epilogue_video_step().get("ending", {}) as Dictionary
	var overlay = MvEndingOverlay.new()
	root.add_child(overlay)
	await _frames(2)
	overlay.setup(ending)
	_check("结尾外挂层加载 2 张报幕卡", overlay.card_count() == 2)
	var s0: Dictionary = overlay.state_at(103.0)
	_check("开场剪影阶段（103s）报幕层不激活（不盖视频）", not bool(s0.get("active", true)))
	overlay.update_time(103.0)
	var s_before: Dictionary = overlay.state_at(START - 0.001)
	_check("结尾段开始前（104.251s）不激活", not bool(s_before.get("active", true)))
	overlay.update_time(106.5)
	_check("106.5s：黑底激活 + 第 1 张卡全亮、第 2 张卡未出（a1=%.2f a2=%.2f）" % [overlay.card_alpha(0), overlay.card_alpha(1)],
		overlay.is_active() and absf(overlay.card_alpha(0) - 1.0) < 0.001 and overlay.card_alpha(1) < 0.001)
	overlay.update_time(C1_OUT + 0.2)
	_check("card1 淡出后 / card2 淡入前（111.75s）：黑底仍在、两张卡均不可见",
		overlay.is_active() and overlay.card_alpha(0) < 0.001 and overlay.card_alpha(1) < 0.001)
	overlay.update_time(114.5)
	_check("114.5s：第 2 张卡全亮（a2=%.2f）" % overlay.card_alpha(1),
		overlay.is_active() and absf(overlay.card_alpha(1) - 1.0) < 0.001)
	var fade_mid: Dictionary = overlay.state_at(C2_OUT - 0.35)
	var mid_a: float = float((fade_mid.get("alphas", [0.0, 0.0]) as Array)[1])
	_check("card2 淡出中点（out-0.35s）：alpha≈0.5（%.2f）" % mid_a, absf(mid_a - 0.5) < 0.03)
	overlay.update_time(122.0)
	_check("122s：黑底保持、卡片已全部淡出（黑场收尾到场景切换）",
		overlay.is_active() and overlay.card_alpha(0) < 0.001 and overlay.card_alpha(1) < 0.001)
	overlay.queue_free()
	await _frames(2)


func _test_real_scene_ending_request() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground_2"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(6)
	for _i: int in 10:
		if battle.story_runner.current_chapter() == "vol4_8_epilogue":
			break
		battle.story_runner.skip_chapter()
		await _frames(3)
	var captured: Array = []
	battle.story_host.port.video_requested.connect(func(path: String, skippable: bool, flag: String, subtitles: Array, ending: Dictionary) -> void:
		captured.append({"path": path, "subtitles": subtitles, "ending": ending}))
	await _frames(4)
	if battle.story_runner.current_chapter() == "vol4_8_epilogue":
		# 真实点掉尾声对白直到 video 动作发出（headless 下视频会立刻跳过并写 flag）
		for _i: int in 120:
			if not captured.is_empty():
				break
			if battle.story_view != null and battle.story_view.is_busy():
				battle.story_view.advance()
			await process_frame
	_check("真实尾声 video 动作携带 ending 数据（捕获 %d 次）" % captured.size(),
		captured.size() >= 1 and absf(float(((captured[0] as Dictionary).get("ending", {}) as Dictionary).get("start", -1.0)) - START) < 0.001
		and (((captured[0] as Dictionary).get("ending", {}) as Dictionary).get("cards", []) as Array).size() == 2)
	battle.queue_free()
	await _frames(2)
