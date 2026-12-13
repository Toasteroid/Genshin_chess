extends SceneTree
## BGM 的两条数据面（DECISIONS 九十九）：
##   A. 关卡 JSON 的 **bgm 段** = 阶段默认（进关卡 / battle_start / 换章节 自动切）—— vol2 用这条；
##   B. 剧本里的 **bgm 动作** = 章节内显式点播（谁后执行谁生效）—— vol1 用这条。
## 两者最终都走 BgmPlayer.play_spec（一套播放机制），本套件守的是「两条面不会互相打脸」。
const Pack = preload("res://scenes/battle/battle.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== BGM 两条数据面（阶段默认 vs 剧本点播）===")
	await _test_vol1_ops_only()
	await _test_vol2_section_only()
	await _test_both_sources()
	_quit()


## vol1：没有 bgm 段 → 阶段机制必须**完全不动**（不能把剧本点播的曲子抢掉）。
func _test_vol1_ops_only() -> void:
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	_check("vol1 没有 bgm 段（只用剧本 bgm 动作）", not level.has("bgm"))
	var battle = Pack.instantiate()
	battle.level_id = "fairy_village_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	_check("vol1 场景起来了", battle.session != null and battle.bgm_player != null)
	if battle.bgm_player == null:
		battle.queue_free()
		return
	# 阶段机制在 vol1 上必须是空操作：返回 not ok，且不改变当前曲目
	var before: String = battle.bgm_player.current_path()
	var result: Dictionary = battle._play_level_bgm("story")
	_check("vol1 的阶段默认是空操作（%s）" % str(result.get("reason", "")),
		not bool(result.get("ok", false)))
	_check("空操作不改变当前曲目（%s → %s）" % [before, battle.bgm_player.current_path()],
		before == battle.bgm_player.current_path())
	# 剧本点播仍然有效：先点一首 fight，确认动作路径能切
	battle.bgm_player.play("res://assets/audio/fight_1.ogg")
	_check("剧本 bgm 动作那条路径能切歌（%s）" % battle.bgm_player.current_path(),
		battle.bgm_player.current_path().get_file().begins_with("fight"))
	battle.queue_free()
	await _frames(2)


## vol2：只有 bgm 段 → 阶段机制接管（进关卡 story、battle_start 切 battle、跳章节切回 story）。
func _test_vol2_section_only() -> void:
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/betegale_lake_01.json")
	_check("vol2 有 bgm 段", level.has("bgm"))
	var chapters: Array = (level.get("script", {}) as Dictionary).get("chapters", []) as Array
	var op_count: int = 0
	for chapter: Variant in chapters:
		for step: Variant in ((chapter as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "bgm":
				op_count += 1
	_check("vol2 的剧本里没有 bgm 动作（只靠段）", op_count == 0)
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	_check("vol2 进关卡就放 story 池（%s）" % battle.bgm_player.current_path(),
		battle.bgm_player.current_path().get_file().begins_with("village"))
	battle.queue_free()
	await _frames(2)


## 两套同时存在：段是默认、动作是点播，且作者会收到一次提示（不静默）。
func _test_both_sources() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "fairy_village_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	if battle.bgm_player == null or battle._level_meta == null:
		_check("两套并存用例可装配", false)
		battle.queue_free()
		return
	# 给 vol1 强行补一个 bgm 段（模拟「作者两套都写」），再走一次阶段切换
	(battle._level_meta as Dictionary)["bgm"] = {
		"story": {"path": "res://assets/audio/village.ogg"},
		"battle": {"random": ["res://assets/audio/fight_1.ogg"]},
	}
	battle._bgm_dual_warned = false
	var played: Dictionary = battle._play_level_bgm("story")
	_check("两套并存时阶段默认照样生效（%s）" % str(played.get("path", "")),
		bool(played.get("ok", false)))
	_check("并存时给出一次作者提示（书面契约）", battle._bgm_dual_warned)
	# 动作后执行 → 动作生效（点播覆盖默认）
	battle.bgm_player.play("res://assets/audio/fight_2.ogg")
	_check("剧本点播后动作生效（%s）" % battle.bgm_player.current_path(),
		battle.bgm_player.current_path().get_file() == "fight_2.ogg")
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
