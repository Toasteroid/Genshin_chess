extends SceneTree
## BGM 契约（用户 2026-12-06）：第一章 妖精村
##   ① 章节开始 → village；② 第一波敌人刷新（battle_start）→ 从 fight_1/2/3 随机一首；
##   ③ 战斗结束（显示「去薇斯纳家里」）→ 回到 village。
##
## 三层断言：
##   A 播放器本身（同一首不重播 / 文件缺失不静默 / 随机清单兜底 / 循环打开）；
##   B 关卡剧本数据（bgm 动作确实在正确的位置，且音频文件存在）；
##   C 真实流程（真场景跑剧本，看 current_path 真的从 village 切到 fight）。

const LEVEL_PATH: String = "res://data/maps/fairy_village_01.json"
const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const VILLAGE: String = "res://assets/audio/village.ogg"
const FIGHTS: Array[String] = [
	"res://assets/audio/fight_1.ogg",
	"res://assets/audio/fight_2.ogg",
	"res://assets/audio/fight_3.ogg",
]

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== BGM：章节开始 village / 战斗开始随机 fight / 战斗结束回 village ===")
	_test_player()
	_test_level_data()
	await _test_real_flow()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- A 播放器
func _test_player() -> void:
	var player: BgmPlayer = BgmPlayer.new()
	root.add_child(player)
	await _frames(2)
	var r1: Dictionary = player.play(VILLAGE)
	_check("播放 village 成功（%s）" % str(r1), bool(r1["ok"]))
	_check("current_path 就是 village", player.current_path() == VILLAGE)
	var r2: Dictionary = player.play(VILLAGE)
	_check("同一首不重播（reason=%s）" % str(r2["reason"]),
		bool(r2["ok"]) and str(r2["reason"]) == "already_playing")
	_check("history 里只记一次", player.history().count(VILLAGE) == 1)
	var ogg: AudioStreamOggVorbis = load(VILLAGE) as AudioStreamOggVorbis
	_check("BGM 打开了循环（loop=%s）" % str(ogg.loop if ogg != null else "无资源"),
		ogg != null and ogg.loop)
	# 随机清单
	var picked: Dictionary = player.play_spec({"random": FIGHTS})
	_check("random 清单能选出一首（%s）" % str(picked["path"]), bool(picked["ok"]) and FIGHTS.has(str(picked["path"])))
	# 坏文件：直接播 = 拒绝 + 留痕（确定性，不靠随机）
	Reject.clear()
	var broken: Dictionary = player.play("res://assets/audio/__nope__.ogg")
	_check("播不存在的文件会被拒绝（%s）" % str(broken["reason"]),
		not bool(broken["ok"]) and str(broken["reason"]).contains("找不到"))
	_check("坏文件留了拒绝记录（不静默）", Reject.contains("BGM"))
	# 同一张随机清单且还在播 = 不重播（连打三波不会每波重新随机）
	var first_combat: Dictionary = player.play_spec({"random": FIGHTS})
	var again_combat: Dictionary = player.play_spec({"random": FIGHTS})
	_check("同一张清单不重播（reason=%s）" % str(again_combat["reason"]),
		str(again_combat["reason"]) == "same_list" and str(again_combat["path"]) == str(first_combat["path"]))
	var other_single: Dictionary = player.play(VILLAGE)
	_check("显式换曲仍然生效（%s）" % player.current_path(), bool(other_single["ok"]) and player.current_path() == VILLAGE)
	# 随机清单里混了坏文件：每次都必须能播成（坏的那个会被跳过）
	var broken_pool: Array[String] = ["res://assets/audio/__nope__.ogg", "fight_2.ogg"]
	var all_ok: bool = true
	for i: int in 12:
		var attempt: Dictionary = player.play_spec({"random": broken_pool})
		if not bool(attempt["ok"]):
			all_ok = false
			break
	_check("随机清单混坏文件也能兜底播成", all_ok)
	var only_broken: Dictionary = player.play_spec({"random": ["res://assets/audio/__nope__.ogg"]})
	_check("清单全是坏文件 = 明确失败（%s）" % str(only_broken["reason"]), not bool(only_broken["ok"]))
	var empty: Dictionary = player.play_spec({})
	_check("没写 path/random 会被拒绝（%s）" % str(empty["reason"]),
		not bool(empty["ok"]) and str(empty["reason"]).contains("path"))
	# 一次性曲目（loop=false，仅 MV 段数据声明）：不循环、每次重新起播、不吃 same_list 短路
	var once1: Dictionary = player.play(VILLAGE, false)
	_check("loop=false 播放：is_looping=false 且 ogg.loop=false",
		bool(once1["ok"]) and not player.is_looping() and ogg != null and not ogg.loop)
	var once2: Dictionary = player.play(VILLAGE, false)
	_check("loop=false 同一首再次请求会重新起播（reason=%s）" % str(once2.get("reason", "")),
		bool(once2["ok"]) and str(once2.get("reason", "")) != "already_playing")
	var once_spec1: Dictionary = player.play_spec({"random": FIGHTS, "loop": false})
	var once_spec2: Dictionary = player.play_spec({"random": FIGHTS, "loop": false})
	_check("play_spec loop=false 不吃 same_list 短路（reason=%s）" % str(once_spec2.get("reason", "")),
		bool(once_spec1["ok"]) and bool(once_spec2["ok"]) and str(once_spec2.get("reason", "")) != "same_list")
	var back_loop: Dictionary = player.play(VILLAGE)
	_check("默认播放恢复循环（loop=true）",
		bool(back_loop["ok"]) and player.is_looping() and ogg != null and ogg.loop)
	player.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- B 关卡数据
func _test_level_data() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEVEL_PATH))
	_check("关卡 JSON 读出来了", data is Dictionary and not (data as Dictionary).is_empty())
	var chapters: Array = (data.get("script", {}) as Dictionary).get("chapters", []) as Array
	_check("剧本有章节", chapters.size() > 0)
	if chapters.is_empty():
		return
	# ① 开头 CG 不放音乐：章节里的音必须出现在 CG 段（前 11 步）之后
	var first: Dictionary = chapters[0] as Dictionary
	var first_bgm_index: int = -1
	var all_steps: Array = first.get("steps", []) as Array
	for i_b: int in all_steps.size():
		if str((all_steps[i_b] as Dictionary).get("op", "")) == "bgm":
			first_bgm_index = i_b
			break
	_check("第一章节（%s）的音乐在 CG 段之后（index=%d）" % [str(first.get("id")), first_bgm_index],
		first_bgm_index >= 11)
	# ①a2 CG 结束 = 第一个走位目标（走到沃雅妮莎身边）之前必须起 village
	var first_obj: int = -1
	for i0: int in (first.get("steps", []) as Array).size():
		var step_a: Dictionary = (first.get("steps", []) as Array)[i0] as Dictionary
		if str(step_a.get("text", "")).contains("走到沃雅妮莎身边"):
			first_obj = i0
			break
	_check("第一章节里有「走到沃雅妮莎身边」目标", first_obj > 0)
	var bgm_before_obj: bool = false
	var bgm_in_cg: bool = false
	if first_obj > 0:
		for i1: int in first_obj:
			if str(((first.get("steps", []) as Array)[i1] as Dictionary).get("op", "")) == "bgm":
				bgm_before_obj = true
		for i2: int in (first.get("steps", []) as Array).size():
			if i2 >= first_obj:
				break
			var step_b: Dictionary = (first.get("steps", []) as Array)[i2] as Dictionary
			if str(step_b.get("op", "")) == "bgm" and i2 < 11:
				bgm_in_cg = true
	_check("CG 那段（前 11 步）没有音乐", not bgm_in_cg)
	_check("CG 结束后立刻起 village（第一个走位目标之前）", bgm_before_obj)
	# ①b CG 之后的章节（实际玩法）第一步 = village
	var after_cg: Dictionary = {}
	for chapter0: Dictionary in chapters:
		var steps0: Array = chapter0.get("steps", []) as Array
		var head0: Dictionary = (steps0[0] as Dictionary) if not steps0.is_empty() else {}
		if str(head0.get("op", "")) == "bgm" and str(head0.get("path", "")) == VILLAGE:
			after_cg = chapter0
			break
	_check("CG 之后的章节第一步是 village（%s）" % str(after_cg.get("id", "")), not after_cg.is_empty())
	# ② battle_start 之后紧跟「随机 fight」
	var battle_idx: int = -1
	var battle_chapter: Dictionary = {}
	for chapter: Dictionary in chapters:
		var steps: Array = chapter.get("steps", []) as Array
		for i: int in steps.size():
			if str((steps[i] as Dictionary).get("op", "")) == "battle_start":
				battle_idx = i
				battle_chapter = chapter
				break
		if battle_idx >= 0:
			break
	_check("剧本里有 battle_start", battle_idx >= 0)
	if battle_idx >= 0:
		var steps2: Array = battle_chapter.get("steps", []) as Array
		var next_step: Dictionary = {}
		if battle_idx + 1 < steps2.size():
			next_step = steps2[battle_idx + 1] as Dictionary
		var pool: Array = next_step.get("random", []) as Array
		_check("battle_start 之后立刻随机 fight（章节 %s）" % str(battle_chapter.get("id")),
			str(next_step.get("op", "")) == "bgm" and pool.size() == FIGHTS.size())
		var all_known: bool = true
		for raw: Variant in pool:
			if not FIGHTS.has(str(raw)):
				all_known = false
		_check("随机清单正好是 fight_1/2/3（%s）" % str(pool), all_known)
	# ②b 每一波章节开头都有 combat bgm（读档续到该波时也能补上音乐）
	var wave_missing: Array[String] = []
	for chapter3: Dictionary in chapters:
		var cid: String = str(chapter3.get("id", ""))
		if not cid.begins_with("wave_"):
			continue
		var steps5: Array = chapter3.get("steps", []) as Array
		var head: Dictionary = (steps5[0] as Dictionary) if not steps5.is_empty() else {}
		var head_pool: Array = head.get("random", []) as Array
		if str(head.get("op", "")) != "bgm" or head_pool.size() != FIGHTS.size():
			wave_missing.append(cid)
	_check("每波章节开头都是随机 fight（缺 %s）" % str(wave_missing), wave_missing.is_empty())
	# ③ 「去薇斯纳家里」之前回到 village
	var objective_idx: int = -1
	var objective_chapter: Dictionary = {}
	for chapter2: Dictionary in chapters:
		var steps3: Array = chapter2.get("steps", []) as Array
		for i2: int in steps3.size():
			var step: Dictionary = steps3[i2] as Dictionary
			if str(step.get("op", "")) == "objective_set" \
					and str(step.get("text", "")).contains("薇斯纳家门口"):
				objective_idx = i2
				objective_chapter = chapter2
				break
		if objective_idx >= 0:
			break
	_check("剧本里有「去薇斯纳家里」的目标文案", objective_idx >= 0)
	if objective_idx >= 0:
		var steps4: Array = objective_chapter.get("steps", []) as Array
		var bgm_before: bool = false
		for i3: int in objective_idx:
			var before_step: Dictionary = steps4[i3] as Dictionary
			if str(before_step.get("op", "")) == "bgm" and str(before_step.get("path", "")) == VILLAGE:
				bgm_before = true
		_check("目标文案之前已经切回 village（章节 %s）" % str(objective_chapter.get("id")), bgm_before)
	# ①c 尾声（薇斯纳家里的 CG）放 village
	var epi: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/fairy_village_epilogue.json"))
	var epi_steps: Array = ((epi.get("chapters", []) as Array)[0] as Dictionary).get("steps", []) as Array
	var epi_first: Dictionary = (epi_steps[0] as Dictionary) if not epi_steps.is_empty() else {}
	_check("尾声 CG 第一步就是 village（%s）" % str(epi_first),
		str(epi_first.get("op", "")) == "bgm" and str(epi_first.get("path", "")) == VILLAGE)
	# 所有引用的音频都存在
	var missing: Array[String] = []
	for path: String in ([VILLAGE] + FIGHTS):
		if not ResourceLoader.exists(path):
			missing.append(path)
	_check("四个音频文件都在项目里（缺 %s）" % str(missing), missing.is_empty())


# ---------------------------------------------------------------- C 真实流程
func _test_real_flow() -> void:
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(8)
	var player: BgmPlayer = _scene.bgm_player
	_check("场景建了 BgmPlayer", player != null)
	if player == null:
		return
	# ① 开头 CG：不该有音乐
	_check("开头 CG 没有音乐（实际 %s）" % player.current_path(), player.current_path() == "")
	# ② CG 之后（实际玩法）开始播 village；bgm 是幂等状态，跳过章节也要补上（skip_planner=REPLAY）
	_scene.story_runner.skip_chapter()
	await _frames(4)
	_check("CG 之后播 village（实际 %s）" % player.current_path(), player.current_path() == VILLAGE)
	# ③ 继续跳到战斗开始：换成 fight 之一
	_scene.story_runner.skip_chapter()
	await _frames(3)
	_scene.story_runner.skip_chapter()
	await _frames(3)
	_scene._story_battle_start()
	await _frames(6)
	var at_battle: String = player.current_path()
	_check("战斗开始后换成 fight 之一（实际 %s）" % at_battle, FIGHTS.has(at_battle))
	_check("history 顺序：village 在前、fight 在后（%s）" % str(player.history()),
		player.history().size() >= 2 and player.history()[0] == VILLAGE)
	# ③ 战斗结束：剧本动作真的能把音乐切回 village
	var switched: Dictionary = _scene.story_port.play_bgm({"path": VILLAGE})
	await _frames(2)
	_check("战斗结束后能切回 village（%s）" % player.current_path(),
		bool(switched["ok"]) and player.current_path() == VILLAGE)
	_scene.queue_free()
	await _frames(2)
	await _test_queue_before_ready()
	await _test_no_bleed_into_battle()
	await _test_level_select_is_silent()
	await _test_cross_scene_continue()
	await _test_house_scene()


## 尾声（薇斯纳家里的 CG）是独立场景，且**和战斗场景共用同一个常驻播放器**：
## 从战场走到家门口时 village 必须「接着播」，不能重头播。
func _test_house_scene() -> void:
	var before: BgmPlayer = BgmPlayer.acquire(self)
	var path_before: String = before.current_path()
	var history_before: int = before.history().size()
	var house = load("res://scenes/battle/house.tscn").instantiate()
	house.return_on_finish = false
	root.add_child(house)
	await _frames(6)
	var player: BgmPlayer = house.bgm_player
	_check("尾声场景拿到同一个常驻播放器（同一个实例）", player != null and player == before)
	if player != null:
		_check("尾声 CG 播 village（实际 %s）" % player.current_path(), player.current_path() == VILLAGE)
		_check("同一首跨场景不重播（history %d → %d）" % [history_before, player.history().size()],
			player.history().size() == history_before and player.current_path() == path_before)
	_check("全局只有一个 BgmPlayer（%d 个）" % _bgm_count(), _bgm_count() == 1)
	house.queue_free()
	await _frames(2)


## 同一首在「换场景」后必须接着播：卸掉当前场景、再造一个新场景，播放器实例与曲目都不能变。
func _test_cross_scene_continue() -> void:
	var player: BgmPlayer = BgmPlayer.acquire(self)
	player.play_spec({"path": VILLAGE})
	# 先确保它在播（上一个用例可能刚 stop 过），再记基准次数
	var plays: int = player.history().count(VILLAGE)
	var position_before: float = player.playback_seconds()
	_check("跨场景测试：先放 village", player.current_path() == VILLAGE)
	# 模拟换场景：新场景的玩法会再请求同一首 —— 必须「已经在播」，不能重启
	var replayed: Dictionary = player.play_spec({"path": VILLAGE})
	# already_playing / same_list 都表示「没有重新起播」；headless 没有音频设备，测不了播放头，
	# 所以用「没有新增 history 条目 + 同一个实例」来证明确实是接着播。
	var no_restart: bool = str(replayed["reason"]) in ["already_playing", "same_list"]
	_check("换场景后同一首不重新起播（reason=%s）" % str(replayed["reason"]), no_restart)
	_check("同一首再请求不重播（history 里 village 仍是 %d 次）" % player.history().count(VILLAGE),
		player.history().count(VILLAGE) == plays)
	await _frames(6)
	_check("播放位置没有回到 0（%.3fs → %.3fs）" % [position_before, player.playback_seconds()],
		player.playback_seconds() >= position_before)
	_check("跨场景后仍是同一个实例", BgmPlayer.acquire(self) == player)
	_check("全局只有一个 BgmPlayer（%d 个）" % _bgm_count(), _bgm_count() == 1)


## 常驻播放器是「延迟挂载」的（root 装配期不能直接 add_child），所以首帧请求必须能排队补播。
func _test_queue_before_ready() -> void:
	var fresh: BgmPlayer = BgmPlayer.new()
	var queued: Dictionary = fresh.play_spec({"path": VILLAGE})
	_check("未挂树时请求排队而不是报错（reason=%s）" % str(queued["reason"]),
		bool(queued["ok"]) and str(queued["reason"]) == "queued")
	root.add_child(fresh)
	await _frames(4)
	_check("挂上树后自动补播（%s）" % fresh.current_path(), fresh.current_path() == VILLAGE)
	fresh.queue_free()
	await _frames(2)


## 页面的音乐不能带进关卡（用户 2026-12-06 报障：首页 BGM 一直延续到关卡里，导致关卡 BGM 不播）。
## 口径：进关卡的**开头 CG 必须静音**，等剧本的 bgm 动作（CG 结束后）再起关卡曲。
func _test_no_bleed_into_battle() -> void:
	var bus: BgmPlayer = BgmPlayer.acquire(self)
	bus.play_spec({"path": "res://assets/audio/home.ogg"})
	_check("模拟离开首页时在播首页音乐（%s）" % bus.current_path(),
		bus.current_path() == "res://assets/audio/home.ogg")
	for i: int in 30:
		await process_frame
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(10)
	var player: BgmPlayer = scene.bgm_player
	_check("关卡拿到的是同一个播放器", player != null and player == bus)
	if player == null:
		return
	_check("进关卡后不再播首页音乐（实际 %s）" % player.current_path(),
		player.current_path() != "res://assets/audio/home.ogg")
	_check("开头 CG 静音（实际 %s）" % player.current_path(), player.current_path() == "")
	# 自然推进 CG（都是 advance=click 的 say），推到剧本开始等玩家走位的那一刻
	var guard: int = 0
	while guard < 80 and scene.story_view != null and scene.story_view.is_busy():
		scene.story_view.advance()
		guard += 1
		await _frames(2)
	_check("CG 点完、进地图后就有 village（实际 %s）" % player.current_path(),
		player.current_path() == VILLAGE)
	scene.queue_free()
	await _frames(3)


## 选关界面没有自己的 BGM：从战斗回到选关时不能继续响着上一关的曲子。
func _test_level_select_is_silent() -> void:
	var bus: BgmPlayer = BgmPlayer.acquire(self)
	bus.play_spec({"path": VILLAGE})
	await _frames(4)
	var page = load("res://scenes/ui/level_select.tscn").instantiate()
	root.add_child(page)
	await _frames(6)
	_check("选关界面静音（实际 %s）" % bus.current_path(), bus.current_path() == "")
	page.queue_free()
	await _frames(3)


func _bgm_count() -> int:
	return get_nodes_in_group(BgmPlayer.GROUP).size()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
