extends SceneTree
## SKIP（跳过章节）对后续章节/关卡判定的影响 —— 全链路守卫。
##
## 用户 2026-12-05 报障：
##   ① 跳过「主副武器射击」-> 后面的「行进间射击」判定异常；
##   ② 跳过「行进间射击」-> 后面完全不刷怪。
## 根因：章节靠**上一章留下的世界状态**当前提（练习靶要清掉、battle_start 要跑过、前一波要算清空），
## 而 SKIP 原来只是「算本章完成」，副作用全丢。
##
## 本套件按不同 SKIP 次序验证：每种次序结束后，世界必须处于「后面的章节还能正常判定」的状态。
## 运行：godot --headless --path game -s res://tests/test_story_skip_orders.gd

const LEVEL: String = "fairy_village_01"
const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

## 教学二（主副武器射击）留在场上的 4 个练习靶
const PRACTICE_TARGETS: Array = [[44, 47], [47, 47], [50, 47], [53, 47]]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== SKIP 次序守卫 ===")
	_run.call_deferred()


func _run() -> void:
	# 0 次跳过：基线
	await _plan("基线（不跳过）", 0, "tutorial_1", 8, false)
	# 跳过 1 章：练习靶必须被清掉（行进间射击的 targets_remaining 才有意义）
	await _plan("跳过教学一（出村）", 1, "tutorial_2", 8, false)
	# 跳过 2 章：练习靶清掉 + 进入行进间射击
	await _plan("跳过前两章", 2, "tutorial_3", 4, false)
	# 跳过 3 章：battle_start 必须补上 -> 第一波要刷出来
	await _plan("跳过三章教学（含 battle_start）", 3, "wave_1", 0, true)
	# 跳过 4 章：wave_1 被跳过 -> 它的敌人撤场 + 第二波照常刷
	await _plan("跳过第一波", 4, "wave_2", 0, true)
	# 跳到底：只剩最后一章
	await _plan("跳过到第三波", 5, "wave_3", 0, true)
	await _plan("跳过全部章节", 6, "wave_3", 0, true)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 起一个真场景 -> 连跳 skip_count 章 -> 断言「后续还能正常判定」。
func _plan(label: String, skip_count: int, expect_chapter: String, expect_targets: int,
		expect_wave_spawned: bool) -> void:
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)

	for i: int in skip_count:
		scene.story_runner.skip_chapter()
		await _frames(4)

	var chapter: String = scene.story_runner.current_chapter()
	_check("[%s] 章节推进到 %s（实际 %s）" % [label, expect_chapter, chapter],
		chapter == expect_chapter)
	# 跳过时「该清的靶」也要清掉：教学二清 4 个练习靶、教学三清 4 个野外靶
	_check("[%s] 剩余靶数 = %d（实际 %d）" % [
		label, expect_targets, scene.scenario.targets.remaining()],
		scene.scenario.targets.remaining() == expect_targets)
	if expect_wave_spawned:
		_check("[%s] 第一波已刷出（battle_start 被补上）" % label,
			scene.wave_director.spawned.has(1))
		_check("[%s] 场上真的有敌人（%d）" % [label, _alive_enemies(scene)],
			_alive_enemies(scene) > 0)
	# 跳过战斗章节时，被跳过的波必须撤场（不留残兵干扰后续波次）
	if skip_count >= 4:
		_check("[%s] 被跳过的第一波已算清空" % label, scene.wave_director.cleared.has(1))
		_check("[%s] 第二波照常刷出（%s）" % [label, str(scene.wave_director.spawned)],
			scene.wave_director.spawned.has(2))
	# 被跳过的波次：撤场后不能再出现在行动轴 / 行动轴面板上（用户 2026-12-05 报障）
	for wave_id: int in [1, 2, 3]:
		if not scene.wave_director.spawned.has(wave_id):
			continue
		if skip_count < 3 + wave_id - 0:
			continue
		pass
	var axis: Array = scene.session.turn_manager.action_axis()
	var bar_ids: Array = []
	for raw_entry: Variant in scene.hud.turn_order_bar.entries():
		bar_ids.append(int((raw_entry as Dictionary).get("unit_id", -1)))
	var leaked: Array = []
	for raw: Variant in scene.wave_spawner.unit_ids_of(1):
		var id: int = int(raw)
		if axis.has(id) or bar_ids.has(id):
			leaked.append(id)
	_check("[%s] 被跳过的第一波不在行动轴里（漏出：%s）" % [label, str(leaked)],
		skip_count < 4 or leaked.is_empty())

	# 跳过的章节里如果已经 spawn 过友军，补跑不能造出第二个
	var visage_count: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.config_id == "visage" and not unit.is_gone():
			visage_count += 1
	_check("[%s] 友军没有重复入场（visage=%d）" % [label, visage_count], visage_count <= 1)
	# 跳过最后一章也不能把"进尾声"吞掉
	if skip_count >= 6:
		_check("[%s] 跳过最后一章仍请求切到尾声（%s）" % [label, scene.last_story_scene_change],
			scene.last_story_scene_change == "res://scenes/battle/house.tscn")
	# 剧本必须还活着（没被跳过卡死）
	_check("[%s] 剧本仍在推进（%s）" % [label, scene.story_runner.current_chapter()],
		scene.story_runner.current_chapter() != "")

	scene.queue_free()
	await _frames(1)


func _alive_enemies(scene) -> int:
	var count: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead() and not unit.is_gone():
			count += 1
	return count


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
