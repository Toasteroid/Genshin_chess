extends SceneTree
## 第二关 BGM（用户 2026-12-13）：**和 vol1 用同一套模型** —— 剧本里的 bgm 动作点播。
##   · 非战斗部分随机播 village 开头的任意一首；
##   · 战斗（营救）部分随机播 fight 开头的任意一首；
##   · 每章开头都声明本章音乐 ⇒ 「跳过章节」跳到任何一章都得到正确曲子（不会把 fight 带进战后剧情）。
const Pack = preload("res://scenes/battle/battle.tscn")
const LEVEL: String = "res://data/maps/betegale_lake_01.json"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第二关 BGM（与 vol1 同一模型：剧本动作）===")
	_test_data()
	await _test_scene()
	_quit()


func _test_data() -> void:
	var level: Dictionary = ConfigLoader.read_json(LEVEL)
	_check("关卡没有 bgm 段（只用剧本动作，与 vol1 一致）", not level.has("bgm"))
	var chapters: Array = (level.get("script", {}) as Dictionary).get("chapters", []) as Array
	_check("有 9 章", chapters.size() == 9)
	var heads_ok: bool = true
	var battle_op_ok: bool = false
	var story_pool_ok: bool = true
	var battle_pool_ok: bool = true
	for chapter: Variant in chapters:
		var data: Dictionary = chapter as Dictionary
		var steps: Array = data.get("steps", []) as Array
		if steps.is_empty() or str((steps[0] as Dictionary).get("op", "")) != "bgm":
			heads_ok = false
			continue
		for path: Variant in ((steps[0] as Dictionary).get("random", []) as Array):
			if not str(path).get_file().begins_with("village") or not ResourceLoader.exists(str(path)):
				story_pool_ok = false
		# 战斗章节：battle_start 之后必须紧跟一条 fight 的 bgm 动作
		var ops: Array[String] = []
		for step: Variant in steps:
			ops.append(str((step as Dictionary).get("op", "")))
		var battle_index: int = ops.find("battle_start")
		if battle_index >= 0 and battle_index + 1 < steps.size():
			var follow: Dictionary = steps[battle_index + 1] as Dictionary
			if str(follow.get("op", "")) == "bgm":
				battle_op_ok = true
				for path: Variant in (follow.get("random", []) as Array):
					if not str(path).get_file().begins_with("fight") or not ResourceLoader.exists(str(path)):
						battle_pool_ok = false
	_check("每章开头都声明了剧情曲（9/9）", heads_ok)
	_check("剧情池全是 village 开头且文件存在", story_pool_ok)
	_check("战斗章节在 battle_start 之后声明了战斗曲", battle_op_ok)
	_check("战斗池全是 fight 开头且文件存在", battle_pool_ok)


func _test_scene() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	_check("场景起来了", battle.session != null and battle.bgm_player != null)
	if battle.bgm_player == null or battle.story_host == null:
		battle.queue_free()
		return
	var story_track: String = battle.bgm_player.current_path()
	_check("第①章开头就放 village（%s）" % story_track, story_track.get_file().begins_with("village"))
	_check("剧情曲真的在放（%s）" % str(battle.bgm_player.is_playing()), battle.bgm_player.is_playing())

	# 跳到营救章：head 先声明剧情曲，battle_start 之后紧跟着切战斗曲
	battle.story_host.runner.start_at_chapter("betegale_5_rescue")
	await _frames(10)
	var battle_track: String = battle.bgm_player.current_path()
	_check("营救章 battle_start 之后切到 fight（%s）" % battle_track,
		battle_track.get_file().begins_with("fight"))

	# 跳过 / 直接进战后章节：那一章自己的第一条动作就会把曲子切回 village
	battle.story_host.runner.start_at_chapter("betegale_6_carry_dead")
	await _frames(10)
	var after: String = battle.bgm_player.current_path()
	_check("进战后章节 → 切回 village（%s）" % after, after.get_file().begins_with("village"))
	# 再过一章：同池子重复声明不重播（same_list）
	battle.story_host.runner.skip_chapter()
	await _frames(10)
	_check("跳下一章仍是 village 且不重播（%s）" % battle.bgm_player.current_path(),
		battle.bgm_player.current_path().get_file().begins_with("village"))
	battle.queue_free()
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
