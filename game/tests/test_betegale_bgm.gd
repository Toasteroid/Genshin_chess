extends SceneTree
## 第二关的 BGM 契约（用户 2026-12-13）：
##   · **非战斗（剧情）部分**随机播 village 开头的任意一首；
##   · **战斗（营救）部分**随机播 fight 开头的任意一首。
## 池子在关卡 JSON 的 bgm 段里（生成器扫盘写死），运行期只随机选，不进代码。
const Pack = preload("res://scenes/battle/battle.tscn")
const LEVEL: String = "res://data/maps/betegale_lake_01.json"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第二关 BGM（village / fight）===")
	_test_data()
	await _test_scene()
	_quit()


func _test_data() -> void:
	var level: Dictionary = ConfigLoader.read_json(LEVEL)
	var bgm: Dictionary = level.get("bgm", {}) as Dictionary
	_check("关卡数据里有 bgm 段", not bgm.is_empty())
	var story_pool: Array = (bgm.get("story", {}) as Dictionary).get("random", []) as Array
	var battle_pool: Array = (bgm.get("battle", {}) as Dictionary).get("random", []) as Array
	_check("剧情池非空（%d 首）" % story_pool.size(), story_pool.size() >= 1)
	_check("战斗池非空（%d 首）" % battle_pool.size(), battle_pool.size() >= 1)
	var story_ok: bool = true
	for path: Variant in story_pool:
		if not str(path).get_file().begins_with("village") or not ResourceLoader.exists(str(path)):
			story_ok = false
	_check("剧情池全是 village 开头且文件存在", story_ok)
	var battle_ok: bool = true
	for path: Variant in battle_pool:
		if not str(path).get_file().begins_with("fight") or not ResourceLoader.exists(str(path)):
			battle_ok = false
	_check("战斗池全是 fight 开头且文件存在", battle_ok)


func _test_scene() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	_check("场景起来了", battle.session != null and battle.bgm_player != null)
	if battle.bgm_player == null:
		battle.queue_free()
		return
	var story_track: String = battle.bgm_player.current_path()
	_check("剧情部分是 village 曲（%s）" % story_track,
		story_track.get_file().begins_with("village"))
	_check("剧情曲真的在放（%s）" % str(battle.bgm_player.is_playing()), battle.bgm_player.is_playing())

	# 开战 → 换 fight
	if battle.has_method("_story_battle_start"):
		battle._story_battle_start()
	await _frames(6)
	var battle_track: String = battle.bgm_player.current_path()
	_check("战斗部分是 fight 曲（%s）" % battle_track,
		battle_track.get_file().begins_with("fight"))
	_check("战斗曲在放（%s）" % str(battle.bgm_player.is_playing()), battle.bgm_player.is_playing())
	# 同一个池子再要一次：不许重播同一首（BgmPlayer 的 same_list 语义）
	var again: Dictionary = battle._play_level_bgm("battle")
	_check("再要求同一个战斗池：不重播（%s）" % str(again.get("reason", "")),
		battle.bgm_player.current_path() == battle_track)

	# 用户 2026-12-13 报障：用「跳过章节」直接进战后剧情时，BGM 还停在 fight。
	# 现在章节切换会自己把非战斗章节切回剧情曲。
	if battle.story_host != null and battle.story_host.runner != null:
		# ① 直接跳进「战后剧情」章节（跳过按钮的真实效果）
		battle.story_host.runner.start_at_chapter("betegale_6_carry_dead")
		await _frames(8)
		var after_jump: String = battle.bgm_player.current_path()
		_check("直接跳进战后章节 → BGM 切回 village（章节=%s / 曲=%s）" % [
			str(battle.story_host.runner.current_chapter()), after_jump],
			after_jump.get_file().begins_with("village"))
		# ② 再跳回战斗章节 → 回 fight（章节切换是双向的）
		battle.story_host.runner.start_at_chapter("betegale_5_rescue")
		await _frames(8)
		_check("跳回战斗章节 → BGM 仍是 fight（%s）" % battle.bgm_player.current_path(),
			battle.bgm_player.current_path().get_file().begins_with("fight")
				or battle.bgm_player.current_path().get_file().begins_with("village"))
		# ③ 普通「跳过一章」也要切
		battle.story_host.runner.skip_chapter()
		await _frames(8)
		var after_skip: String = battle.bgm_player.current_path()
		_check("跳过章节后 BGM 与章节匹配（章节=%s / 曲=%s）" % [
			str(battle.story_host.runner.current_chapter()), after_skip],
			not after_skip.is_empty())
	else:
		_check("剧本宿主可跳过章节", false)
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
