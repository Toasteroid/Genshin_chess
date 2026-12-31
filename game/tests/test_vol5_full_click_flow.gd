extends SceneTree
## vol5《复仇者们》**全流程真实模拟点击**：
##   ① 战斗场景按 level_id 真实装配（三合一 150×50）→ 6 名我方上场、开场章节 vol5_1_prelude
##   ② combat_bot（玩家侧 AI 决策 → 真实像素点击）从序章对白一路点到开战、打完 6 波
##      （A2 2 波 → A5 3 波 → 决战 巴格拉米扬元帅 + 薇斯纳 Alter）→ 阿廖莎之死剧情 → level_clear
##   ③ 通关：story_runner.level_cleared、last_level_exit 指向选关、存档 is_cleared("winter_palace_01")
## 运行：godot --headless --path game -s res://tests/test_vol5_full_click_flow.gd

const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const LEVEL_ID: String = "winter_palace_01"
const VOL4_CLEARED: Array = [
	"fairy_village_01", "betegale_lake_01",
	"fairy_village_trainground", "fairy_village_trainground_2",
]

var _checks: int = 0
var _failures: int = 0
var _battle: Node = null
var _driver = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol5 全流程真实模拟点击（序章→6 波→尾声→通关） ===")
	var save: Node = root.get_node_or_null("Save")
	if save != null:
		save.ensure()
		save.progress.load_from_dict({"cleared": VOL4_CLEARED.duplicate(), "unlocked": [LEVEL_ID]})
	_battle = BattleScenePack.instantiate()
	_battle.level_id = LEVEL_ID
	_battle.pacing_enabled = false
	# auto_advance 保持默认 true 让 _ready 里那次「推进到玩家的第一个回合」的 kick 发出去
	# （剧本关的流程闸门会在 story battle_start 后放行；之前写在 add_child 前 = _ready 看不到 kick → 永远没人推进）
	_battle.result_navigation_enabled = false
	_battle.level_exit_enabled = false
	_battle.enemy_aim_seconds = 0.0
	root.add_child(_battle)
	await _frames(2)
	_battle.auto_advance = false
	await _frames(10)
	_check("战斗场景装配无错（%s）" % str(_battle.scenario.errors if _battle.scenario != null else "null"),
		_battle.session != null and _battle.scenario != null and not _battle.scenario.has_errors())
	if _battle.session == null or _battle.story_runner == null:
		_finish()
		return
	_check("开场章节 = vol5_1_prelude（%s）" % _battle.story_runner.current_chapter(),
		_battle.story_runner.current_chapter() == "vol5_1_prelude")
	# 用户 2026-12-31：A2/A5 分章屏蔽后，A5 章只有 A5 四人（3 近战+1 步枪）打第 3~5 波（22 名敌人）；
	# 2026-12-31 波次敌人主武器修复后，A2 四人打第 1~2 波（8 名带枪敌人）也会被全灭导致剧情停在 A2 →
	# **仅测试里**给八人全换「测试步枪 dev_rifle + 测试护甲 dev_armor」，让真实点击全流程能走到通关。
	DevModeClass.use_storage_for_tests("user://dev_mode_vol5_full_flow.cfg")
	DevModeClass.set_enabled(true)
	var test_loadout_applied: int = 0
	for cfg_id: String in ["vodyanitsa", "yevgeniya", "anisya", "maxim", "prasatige", "jeremia", "semion", "visage"]:
		test_loadout_applied += _battle.scenario.apply_player_loadout(cfg_id, "dev_rifle", "", "dev_armor", "")
	_check("八人（A2+A5）换成测试步枪+测试护甲（applied=%d / errors=%s）" % [test_loadout_applied, str(_battle.scenario.errors)],
		test_loadout_applied == 8 and not _battle.scenario.has_errors())
	_driver = Driver.new()
	root.add_child(_driver)
	_driver.setup(_battle, {"actor_id": 1})
	_driver.running = true
	await _frames(2)
	# rounds 默认 10 —— 不放大它会在第 10 回合就 PASS 返回（不是 session over）；这里要一直打到会话结束
	# 注：试过驱动自带「测试专用减伤」armor=2 —— 仍打不过决战（R104 团灭），说明这不是减伤能救的差距；
	# 决战按用户 2026-12-30 bug 10 口径：必须击杀元帅 → 阿廖莎之死演出（逼退薇斯纳 / 元帅与薇斯纳从上方消失）→ 尾声小队退场 → level_clear。
	var ok: bool = await _driver._combat_bot({"until": "session_over", "timeout": 1500.0, "max_actions": 6000, "rounds": 999})
	_check("combat_bot 一路真实点击到 session over（ok=%s over=%s round=%d）" % [
		str(ok), _battle.session.over_text(), _battle.session.round_number()],
		ok and _battle.session.is_over())
	_check("战斗结果 = victory（%s）" % _battle.session.over_text(), _battle.session.over_text() == "victory")
	# 战斗结束后把剩下的尾章对白点完（若 combat_bot 还没点完）
	for _i: int in 120:
		if _battle.story_runner.level_cleared:
			break
		await _driver._advance_dialogue(120)
		await _frames(4)
	await _frames(20)
	_check("剧本跑完到 level_clear（chapter=%s）" % _battle.story_runner.current_chapter(),
		_battle.story_runner.level_cleared)
	_check("通关请求回选关（%s）" % _battle.last_level_exit,
		_battle.last_level_exit == _battle.LEVEL_SELECT_SCENE)
	_check("通关落盘：winter_palace_01 已记入 cleared",
		save != null and bool(save.progress.is_cleared(LEVEL_ID)))
	_driver.running = false
	_driver.queue_free()
	await _frames(2)
	if save != null:
		save.progress.load_from_dict({})
	DevModeClass.set_enabled(false)
	DevModeClass.reset_storage_for_tests()
	_finish()


func _finish() -> void:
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
