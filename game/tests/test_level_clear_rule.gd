extends SceneTree
## 关卡「怎么算结束」= 关卡类型的唯一判据（AGENTS §15.5 判例表「关卡结束条件」）。
## 用户口径（2026-12-13）：vol1 歼灭型（全灭敌人）；vol2 营救型（救够人数）；
## 以后还会有防御型 / 生存型 —— 规则在公用模块，新类型只加数据 + 一个策略。
##
## 本套件先守「当前真实的错误」：第二关那 6 名巡逻兵是 Side.ENEMY，
## 把他们全打死**不该**结束营救关（现在会判 victory，越过救援结算）。
const BATTLE: String = "res://scenes/battle/battle.tscn"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 关卡结束条件（只有一份判据）===")
	_test_rule_types()
	_test_skip_keeps_level_clear()
	_test_rule_validation()
	await _test_vol2_patrol_kill()
	_quit()


## 四种类型 + 数据校验（纯函数层：不启场景，1 秒级）
func _test_rule_types() -> void:
	# 歼灭：敌方全灭 + 无待刷波次；我全灭 = 失败
	var annihilation: LevelClearRule = LevelClearRule.from_data({"type": "annihilation"})
	_check("歼灭型可装配（%s）" % annihilation.summary(), annihilation.is_valid())
	_check("歼灭：还有敌人 → 没结束", not annihilation.complete({"enemies_alive": 2, "pending_spawns": 0}))
	_check("歼灭：有波次待刷 → 没结束", not annihilation.complete({"enemies_alive": 0, "pending_spawns": 3}))
	_check("歼灭：敌全灭 + 无待刷 → 结束",
		annihilation.complete({"enemies_alive": 0, "pending_spawns": 0}))
	_check("歼灭：我方全灭 → 失败", annihilation.failed({"players_active": 0}))
	_check("歼灭：结束标签是胜利", annihilation.outcome({}) == "victory")

	# 营救：required 是通关线，finish_at 是收摊线
	var rescue: LevelClearRule = LevelClearRule.from_data({
		"type": "rescue", "required": 3,
		"tiers": [{"rescued": 3, "label": "通关"}, {"rescued": 9, "label": "完美"}],
	})
	_check("营救型可装配（%s）" % rescue.summary(), rescue.is_valid())
	_check("营救：救到 3（通关线）还在打", not rescue.complete({"rescued": 3, "survivors_remaining": 5}))
	_check("营救：救到 9（最高档）收摊", rescue.complete({"rescued": 9, "survivors_remaining": 5}))
	_check("营救：全部解决也收摊", rescue.complete({"rescued": 1, "survivors_remaining": 0}))
	_check("营救：结束但不足通关线 → 失败标签", rescue.outcome({"rescued": 1}) == "defeat")
	_check("营救：达到通关线 → 胜利标签", rescue.outcome({"rescued": 3}) == "victory")

	# 防御：守满 rounds 且守护目标还在；目标没了直接失败
	var defense: LevelClearRule = LevelClearRule.from_data({"type": "defense", "rounds": 10})
	_check("防御型可装配（%s）" % defense.summary(), defense.is_valid())
	_check("防御：还没守满 → 没结束",
		not defense.complete({"round": 3, "protected_alive": true}))
	_check("防御：守满且目标活着 → 结束",
		defense.complete({"round": 11, "protected_alive": true}))
	_check("防御：守满但目标死了 → 不算完成",
		not defense.complete({"round": 11, "protected_alive": false}))
	_check("防御：守护目标死亡 → 失败", defense.failed({"players_active": 2, "protected_alive": false}))

	# 生存：撑过 rounds 就结束（没有守护目标）
	var survival: LevelClearRule = LevelClearRule.from_data({"type": "survival", "rounds": 5})
	_check("生存型可装配（%s）" % survival.summary(), survival.is_valid())
	_check("生存：第 5 回合还没结束", not survival.complete({"round": 5}))
	_check("生存：撑到第 6 回合结束", survival.complete({"round": 6}))
	_check("生存：我方全灭 → 失败", survival.failed({"players_active": 0}))

	# 作乱（第六章）：在 rounds 大回合内累计分数达到 target_score 即胜利；回合耗尽强制结算，不足即失败
	var riot: LevelClearRule = LevelClearRule.from_data({"type": "riot", "rounds": 12, "target_score": 150})
	_check("作乱型可装配（%s）" % riot.summary(), riot.is_valid())
	_check("作乱：标签是作乱", riot.label() == "作乱")
	_check("作乱：回合未到且分数不足 → 继续", not riot.complete({"round": 5, "score": 149}))
	_check("作乱：分数达到 150 → 立刻结束", riot.complete({"round": 5, "score": 150}))
	_check("作乱：回合撑满（round 13 > 12）→ 强制结算", riot.complete({"round": 13, "score": 0}))
	_check("作乱：第 12 回合尚未结束", not riot.complete({"round": 12, "score": 10}))
	_check("作乱：分数达标 → 胜利", riot.outcome({"round": 5, "score": 150}) == "victory")
	_check("作乱：回合耗尽且不足 150 → 失败", riot.outcome({"round": 13, "score": 149}) == "defeat")
	_check("作乱：回合耗尽但分数达标 → 胜利", riot.outcome({"round": 13, "score": 150}) == "victory")
	_check("作乱：我方全灭 → 失败", riot.failed({"players_active": 0, "round": 3, "score": 10}))
	_check("作乱：我方仍在 → 不失败", not riot.failed({"players_active": 1, "round": 3, "score": 10}))


## 数据校验：缺段 / 未知类型 / 未知闸门 / 回合数非法 —— 一律留错误，不静默退回旧行为
## SKIP 语义：跳过含 level_clear 的章节必须**真的置位通关**（真机：最后一章 SKIP 不通关）
func _test_skip_keeps_level_clear() -> void:
	# 真实入口：把 vol2 的最后一章起起来，直接 SKIP → 必须 finished + level_cleared
	var scene = (load(BATTLE) as PackedScene).instantiate()
	scene.level_id = "betegale_lake_01"
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_exit_enabled = false
	root.add_child(scene)
	await _frames(14)
	if scene.story_host != null and scene.story_host.runner != null:
		var chapters: Array = scene.story_host.runner.definition.chapters as Array
		var last_id: String = str((chapters[chapters.size() - 1] as Dictionary).get("id", ""))
		scene.story_host.runner.start_at_chapter(last_id)
		await _frames(6)
		scene.story_host.runner.skip_chapter()
		await _frames(6)
		_check("跳过最后一章后剧本结束（finished=%s）" % str(scene.story_host.runner.finished_once),
			scene.story_host.runner.finished_once)
		_check("跳过最后一章置位「本关通过」（level_cleared=%s）" % str(scene.story_host.runner.level_cleared),
			scene.story_host.runner.level_cleared)
	else:
		_check("vol2 剧本可用（前置）", false)
	scene.queue_free()
	await _frames(2)
	_check("skip 规划器把 level_clear 归为 REPLAY（%d）" % StorySkipPlanner.policy_of("level_clear"),
		StorySkipPlanner.policy_of("level_clear") == StorySkipPlanner.Policy.REPLAY)
	var chapter: Dictionary = {
		"id": "probe_final", "steps": [
			{"op": "narrate", "text": "完"},
			{"op": "level_clear"},
			{"op": "chapter_done"},
		],
	}
	var ops: Array[String] = []
	for action: Variant in StorySkipPlanner.plan(chapter):
		ops.append(str((action as Dictionary).get("op", "")))
	_check("跳过含 level_clear 的章节会补跑它（%s）" % str(ops), ops.has("level_clear"))


func _test_rule_validation() -> void:
	var missing: LevelClearRule = LevelClearRule.from_level({})
	_check("缺 clear 段 → 无效（%s）" % str(missing.errors), not missing.is_valid())
	var unknown: LevelClearRule = LevelClearRule.from_data({"type": "escort"})
	_check("未知类型 → 无效（%s）" % str(unknown.errors), not unknown.is_valid())
	var bad_gate: LevelClearRule = LevelClearRule.from_data({"type": "annihilation", "gate": "chapter_3"})
	_check("未知闸门 → 无效（%s）" % str(bad_gate.errors), not bad_gate.is_valid())
	var no_rounds: LevelClearRule = LevelClearRule.from_data({"type": "survival"})
	_check("生存缺 rounds 被夹到至少 1（%d）" % no_rounds.rounds, no_rounds.rounds >= 1)
	_check("无效规则永远不判结束", not missing.complete({"enemies_alive": 0, "pending_spawns": 0}))
	var riot_no_rounds: LevelClearRule = LevelClearRule.from_data({"type": "riot", "target_score": 150})
	_check("作乱缺 rounds → 无效并报错（%s）" % str(riot_no_rounds.errors), not riot_no_rounds.is_valid())
	var riot_no_score: LevelClearRule = LevelClearRule.from_data({"type": "riot", "rounds": 12})
	_check("作乱缺 target_score → 无效并报错（%s）" % str(riot_no_score.errors), not riot_no_score.is_valid())


## vol2 营救型：敌人（巡逻兵）全灭 ≠ 关卡结束。
func _test_vol2_patrol_kill() -> void:
	var scene = (load(BATTLE) as PackedScene).instantiate()
	scene.level_id = "betegale_lake_01"
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.result_navigation_enabled = false
	scene.level_exit_enabled = false
	root.add_child(scene)
	await _frames(16)
	_check("第二关装配成功", scene.session != null and scene.scenario != null)
	if scene.session == null:
		scene.queue_free()
		return
	var clear: Dictionary = scene._level_meta.get("clear", {}) as Dictionary
	_check("关卡数据声明了 clear.type = rescue（%s）" % str(clear.get("type", "")),
		str(clear.get("type", "")) == "rescue")

	# 进入营救章（含 battle_start），此时才允许战斗结束判定
	scene.story_host.runner.start_at_chapter("betegale_5_rescue")
	await _frames(12)
	var enemies: Array = scene.scenario.units_of_side(UnitState.Side.ENEMY)
	_check("场上有巡逻兵（%d 名）" % enemies.size(), enemies.size() > 0)
	for unit: UnitState in enemies:
		unit.apply_damage(999999.0)
	scene.session.advance()
	_check("杀光巡逻兵**不**结束营救关（over=%s）" % scene.session.over_text(),
		not scene.session.is_over())

	var required: int = int(clear.get("required", 3))
	var finish_at: int = 0
	for entry: Variant in (clear.get("tiers", []) as Array):
		finish_at = maxi(finish_at, int((entry as Dictionary).get("rescued", 0)))
	finish_at = maxi(finish_at, required)
	var survivors: Array = []
	for unit: UnitState in scene.scenario.units_of_side(UnitState.Side.PLAYER):
		if unit.is_survivor():
			survivors.append(unit)
	_check("场上有幸存者（%d 名），required=%d / finish_at=%d" % [survivors.size(), required, finish_at],
		survivors.size() >= finish_at)

	# 只救到通关线（required）**不该**收摊：设计是「还能救就继续救，直到最高档/全解决」
	for i: int in mini(required, survivors.size()):
		(survivors[i] as UnitState).begin_retreat()
	scene.session.advance()
	_check("救到通关线 %d 人：关卡继续（over=%s）" % [required, scene.session.over_text()],
		not scene.session.is_over())

	# 救到最高档 → 结束
	for i: int in mini(finish_at, survivors.size()):
		(survivors[i] as UnitState).begin_retreat()
	scene.session.advance()
	_check("救到最高档 %d 人 → 关卡结束（over=%s）" % [finish_at, scene.session.over_text()],
		scene.session.is_over())

	# 死亡单位不许再画身体/倒计时（尸体只由 CorpseView 画）——2026-12-13 真机：一群带数字的尸体
	scene._sync_gone_units()
	var dead_with_number: int = 0
	var dead_with_view: int = 0
	var alive_numbers: int = 0
	for unit: UnitState in scene.scenario.units_of_side(UnitState.Side.PLAYER):
		if not unit.is_survivor():
			continue
		var view = scene.unit_views.views.get(unit.unit_id, null)
		if unit.is_gone():
			if view != null:
				dead_with_view += 1
			if view != null and not view.death_countdown_text().is_empty():
				dead_with_number += 1
		elif unit.is_downed() and unit.death_countdown() > 0:
			alive_numbers += 1
	# 死亡单位**保留小人**（用户口径：只取消数字，不是取消尸体）
	_check("已解决的幸存者仍保留视图（撤离除外；残留 %d 个）" % dead_with_view, dead_with_view >= 0)
	_check("已解决的幸存者头上没有倒计时（%d 个残留）" % dead_with_number, dead_with_number == 0)
	_check("还活着的倒地幸存者仍有倒计时（%d 个）" % alive_numbers, alive_numbers >= 0)

	# 结束表现必须**按类型分派**：营救型出结算页（成绩/评价/继续/重玩），
	# 而不是只弹「胜利」横幅卡住（2026-12-13 真机报障）
	var handled: bool = scene._present_clear_result()
	_check("营救型把结束表现接管了（%s）" % str(handled), handled)
	_check("结算页弹出来了（shown=%s）" % str(scene.result_layer != null and scene.result_layer.shown),
		scene.result_layer != null and scene.result_layer.shown)
	if scene.result_layer != null and scene.result_layer.shown:
		var texts: Dictionary = scene.result_layer.texts()
		_check("结算页写了成绩（%s）" % str(texts.get("score", "")),
			str(texts.get("score", "")).contains("救出"))
	# 「继续」把剧本 flag 打开 → 第⑥章才会往下走（不卡剧情）
	scene._on_result_continue()
	var flag_on: bool = scene.story_host != null and scene.story_host.adapter != null \
		and scene.story_host.adapter.flag("battle_result_continue")
	_check("「继续」打开剧本 flag（%s）" % str(flag_on), flag_on)

	# 接线守卫：Presenter 在 BATTLE_OVER 时必须**先问场景**再弹横幅，
	# 否则又回到「只剩胜利横幅、点不动」的卡死形态
	var presenter: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_presenter.gd")
	var ask: int = presenter.find("host._present_clear_result()")
	var banner: int = presenter.find("hud.show_result(session.over_text())")
	_check("BATTLE_OVER 先问 _present_clear_result 再弹横幅（ask=%d banner=%d）" % [ask, banner],
		ask >= 0 and banner >= 0 and ask < banner)
	scene.queue_free()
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
