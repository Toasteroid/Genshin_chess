extends SceneTree
## 2026-12-27 用户需求：第四章（vol4，军事演习下）通关之后，选关页第四章节点显示一个不起眼的小按钮「重放CG」；
## 仅存档 vol4 cleared 时永久显示；点击后全屏从头播放同一段 vol4 结局 MV（含字幕与结尾卡，可跳过），播完/跳过后回到原页面。
const Scene = preload("res://scenes/ui/level_select.tscn")
const StoryVideoLookupClass = preload("res://scripts/systems/campaign/story_video_lookup.gd")
const StoryVideoPlayerClass = preload("res://scripts/ui/battle/story_video_player.gd")
const BgmPlayerClass = preload("res://scripts/ui/audio/bgm_player.gd")
const MvSubtitleOverlayClass = preload("res://scripts/ui/battle/mv_subtitle_overlay.gd")
const MvEndingOverlayClass = preload("res://scripts/ui/battle/mv_ending_overlay.gd")
const VOL4_ID: String = "fairy_village_trainground_2"
const LEVEL_PATH: String = "res://data/maps/fairy_village_trainground_2.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 通关后选关页「重放CG」 ===")
	await _test_replay_entry()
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


func _cards(page) -> Array:
	var out: Array = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			out.append(node)
	return out


func _card_of(page, level_id: String) -> Control:
	for card: Node in _cards(page):
		if str(card.get_meta("level_id")) == level_id:
			return card as Control
	return null


func _find_button(root: Node, text: String) -> Button:
	for node: Node in root.find_children("*", "Button", true, false):
		var b: Button = node as Button
		if b != null and b.text == text:
			return b
	return null


func _click_control(control: Control) -> void:
	if control == null:
		return
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		control.get_viewport().push_input(ev, true)
		await process_frame
	await _frames(2)


func _test_replay_entry() -> void:
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save == null:
		return
	save.ensure()
	# ① vol4 未通关：第四章卡不显示「重放CG」（即使前三关已通关）
	save.progress.load_from_dict({"cleared": ["fairy_village_01", "betegale_lake_01", "fairy_village_trainground"], "unlocked": []})
	var page_before = Scene.instantiate()
	root.add_child(page_before)
	await _frames(4)
	var vol4_before: Control = _card_of(page_before, VOL4_ID)
	_check("vol4 未通关时第四章卡没有「重放CG」按钮（button=%s）" % str(page_before.get("replay_cg_button")),
		vol4_before != null and _find_button(vol4_before, "重放CG") == null
		and page_before.get("replay_cg_button") == null)
	page_before.queue_free()
	await _frames(2)
	# ② vol4 已通关：第四章卡出现小按钮「重放CG」（其他章节卡没有）
	save.progress.load_from_dict({"cleared": ["fairy_village_01", "betegale_lake_01", "fairy_village_trainground", VOL4_ID], "unlocked": []})
	var page = Scene.instantiate()
	root.add_child(page)
	await _frames(4)
	var vol4_card: Control = _card_of(page, VOL4_ID)
	var replay_btn: Button = page.get("replay_cg_button") as Button
	_check("vol4 已通关后第四章卡显示小按钮「重放CG」（found=%s）" % str(replay_btn != null),
		vol4_card != null and replay_btn != null and replay_btn.visible
		and replay_btn.text == "重放CG" and replay_btn == _find_button(vol4_card, "重放CG"))
	_check("按钮在第四章卡内且位于再次挑战按钮旁（不高调：尺寸 ≤ 120×40，实际 %s）" % str(replay_btn.size if replay_btn != null else Vector2.ZERO),
		replay_btn != null and replay_btn.get_parent() == (_find_button(vol4_card, "再次挑战") as Node).get_parent()
		and replay_btn.size.x <= 120.0 and replay_btn.size.y <= 40.0
		and replay_btn.size.x >= 40.0 and replay_btn.size.y >= 20.0)
	var other_cards_clean: bool = true
	for card: Node in _cards(page):
		if str(card.get_meta("level_id")) == VOL4_ID:
			continue
		if _find_button(card, "重放CG") != null:
			other_cards_clean = false
	_check("其他关卡卡不显示「重放CG」按钮", other_cards_clean)
	# ③ 数据唯一来源：map 剧本章节里的 video 步骤（含字幕与结尾卡）
	var step: Dictionary = StoryVideoLookupClass.find_video_step(LEVEL_PATH)
	var step_bgm: Dictionary = step.get("bgm", {}) as Dictionary
	_check("从 vol4 关卡剧本读取 video 步骤（path=%s / 字幕 %d 条 / 结尾卡 %d 张 / MV BGM=%s loop=%s）" % [
		str(step.get("path", "")), (step.get("subtitles", []) as Array).size(), ((step.get("ending", {}) as Dictionary).get("cards", []) as Array).size(),
		str(step_bgm.get("path", "")), str(step_bgm.get("loop", ""))],
		str(step.get("path", "")) == "res://assets/video/vol4_mv.ogv" and bool(step.get("skippable", false))
		and (step.get("subtitles", []) as Array).size() == 10
		and ((step.get("ending", {}) as Dictionary).get("cards", []) as Array).size() == 2
		and str(step_bgm.get("path", "")) == "res://assets/audio/metal_and_steel.ogg" and step_bgm.get("loop", true) == false)
	# 重放CG 必须复用外挂字幕层与结尾报幕层（用户 2026-12-27 提醒：中间字幕、结尾报幕都是外挂的，尤其结尾）
	var sub_overlay: MvSubtitleOverlay = MvSubtitleOverlayClass.new()
	root.add_child(sub_overlay)
	sub_overlay.setup(step.get("subtitles", []) as Array)
	var sub_20: Dictionary = sub_overlay.state_at(20.0)
	var sub_100: Dictionary = sub_overlay.state_at(100.0)
	var sub_104: Dictionary = sub_overlay.state_at(104.3)
	_check("重放CG 复用外挂中间字幕层：setup 10 条；20.0s 显示第 1 条、100.0s 显示第 10 条、104.3s 无字幕",
		sub_overlay.line_count() == 10 and bool(sub_20.get("visible", false)) and int(sub_20.get("index", -1)) == 0
		and bool(sub_100.get("visible", false)) and int(sub_100.get("index", -1)) == 9
		and not bool(sub_104.get("visible", true)))
	sub_overlay.queue_free()
	var end_overlay: MvEndingOverlay = MvEndingOverlayClass.new()
	root.add_child(end_overlay)
	end_overlay.setup(step.get("ending", {}) as Dictionary)
	var end_104: Dictionary = end_overlay.state_at(104.0)
	var end_106: Dictionary = end_overlay.state_at(106.4)
	var end_118: Dictionary = end_overlay.state_at(118.0)
	var end_106_alphas: Array = end_106.get("alphas", []) as Array
	var end_118_alphas: Array = end_118.get("alphas", []) as Array
	_check("重放CG 复用外挂结尾报幕层：2 张卡；104.0s 未激活、106.4s 卡1显示/卡2未显示、118.0s 卡2显示",
		end_overlay.card_count() == 2 and not bool(end_104.get("active", true))
		and bool(end_106.get("active", false)) and end_106_alphas.size() == 2
		and float(end_106_alphas[0]) > 0.5 and float(end_106_alphas[1]) <= 0.001
		and bool(end_118.get("active", false)) and end_118_alphas.size() == 2
		and float(end_118_alphas[1]) > 0.5)
	end_overlay.queue_free()
	await _frames(2)
	# 跳过按钮：StoryVideoPlayer 可选显示「SKIP ▶▶」按钮（重放CG 开启；战斗内原 MV 默认不带，行为不变）
	var stand_player: StoryVideoPlayer = StoryVideoPlayerClass.new()
	root.add_child(stand_player)
	var stand_ok: bool = stand_player.play("res://assets/video/vol4_mv.ogv", true, [], {}, true)
	var skip_btn: Button = stand_player.find_child("SkipButton", true, false) as Button
	_check("重放CG 播放器带可见的「SKIP ▶▶」跳过按钮（play=%s found=%s）" % [str(stand_ok), str(skip_btn != null)],
		stand_ok and skip_btn != null and skip_btn.text == "SKIP ▶▶" and skip_btn.visible)
	stand_player.queue_free()
	await _frames(2)
	# ④ 真实点击「重放CG」：启动同一段 MV（含字幕与结尾卡、可跳过），播完自动回到选关页
	# 第四章不再是最后一张卡（vol5 有三张新卡在它后面），滚到按钮所在位置再点击
	page.scroll_area.ensure_control_visible(replay_btn)
	await _frames(2)
	await _click_control(replay_btn)
	var finished_count: int = 0
	for _i: int in 60:
		await process_frame
		finished_count = int(page.get("replay_cg_finished_count")) if page.get("replay_cg_finished_count") != null else 0
		if finished_count > 0:
			break
	var launched: Dictionary = page.get("last_replay_cg_step") as Dictionary if page.get("last_replay_cg_step") != null else {}
	_check("真实点击「重放CG」：用同一份数据启动（path=%s / skippable=%s / 字幕 %d / 结尾卡 %d）" % [
		str(launched.get("path", "")), str(launched.get("skippable", "")),
		(launched.get("subtitles", []) as Array).size(),
		((launched.get("ending", {}) as Dictionary).get("cards", []) as Array).size()],
		str(launched.get("path", "")) == "res://assets/video/vol4_mv.ogv"
		and bool(launched.get("skippable", false))
		and (launched.get("subtitles", []) as Array).size() == 10
		and ((launched.get("ending", {}) as Dictionary).get("cards", []) as Array).size() == 2)
	var bgm_player: BgmPlayer = BgmPlayerClass.acquire(root.get_tree())
	var bgm_played: bool = bgm_player != null and bgm_player.history().has("res://assets/audio/metal_and_steel.ogg")
	_check("重放CG 播放了同一首 MV BGM（metal_and_steel.ogg 进过 BgmPlayer 历史；%s）" % str(bgm_player.history() if bgm_player != null else []),
		bgm_played)
	_check("MV 播放结束/跳过后回到选关页（finished=%d，播放器已释放，页面与按钮仍在，MV BGM 已停止）" % finished_count,
		finished_count >= 1 and page.is_inside_tree() and is_instance_valid(replay_btn)
		and page.find_child("ReplayCgPlayer", true, false) == null
		and (bgm_player == null or (bgm_player.current_path() == "" and not bgm_player.is_playing())))
	# ⑤ 路线切走再切回：按钮只属于第四章卡，切回后重建仍显示
	page._select_route("vesna")
	await _frames(2)
	_check("切到其他路线：当前页不显示「重放CG」", page.get("replay_cg_button") == null
		and page.find_child("ReplayCg", true, false) == null)
	page._select_route("vodyanitsa")
	await _frames(2)
	var again: Button = page.get("replay_cg_button") as Button
	_check("切回沃雅妮莎线：第四章卡「重放CG」按钮仍在（found=%s）" % str(again != null),
		again != null and again.visible and again.text == "重放CG")
	# ⑥ 持久性：重新实例化选关页（等价于重启/读档后）只要 vol4 仍 cleared，按钮仍显示
	page.queue_free()
	await _frames(2)
	var reloaded = Scene.instantiate()
	root.add_child(reloaded)
	await _frames(4)
	var persisted: Button = reloaded.get("replay_cg_button") as Button
	_check("重新打开选关页（读档后）vol4 仍 cleared → 按钮仍显示", persisted != null and persisted.visible)
	reloaded.queue_free()
	await _frames(2)
	save.progress.load_from_dict({})
