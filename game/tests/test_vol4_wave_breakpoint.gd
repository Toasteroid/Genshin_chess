extends SceneTree
## vol4 战斗：用「现有 SKIP 按钮」逐波跳过（一次 SKIP = 只跳当前等待的这一波）。
## 契约：开发者模式下 SKIP 可见；第 1 波战斗中按 SKIP → 第 2 波入场、当前章节仍是 vol4_7_battle；
## 再按一次 SKIP → 第 3 波入场（含 2 只幽灵），不会一次把整场战斗跳完。未开开发者模式被拒绝并留痕。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"
const DEV_CFG: String = "user://dev_cfg_wave_breakpoint_test.cfg"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 战斗：现有 SKIP 按钮一次跳一波（第 1 波→第 2 波→第 3 波带幽灵） ===")
	await _test_wave_skip()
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


func _wait_ready(battle: Node, max_frames: int = 500) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			return true
	return false


func _wave_units(battle: Node, wave_id: int) -> Array:
	var out: Array = []
	for raw_id: Variant in battle.wave_spawner.unit_ids_of(wave_id):
		var unit: UnitState = battle.scenario.unit_by_id(int(raw_id))
		if unit != null:
			out.append(unit)
	return out


func _alive_configs(battle: Node, wave_id: int) -> Array[String]:
	var out: Array[String] = []
	for unit: UnitState in _wave_units(battle, wave_id):
		if unit.is_active() and not unit.is_gone():
			out.append(unit.config_id)
	return out


func _test_wave_skip() -> void:
	DevModeClass.use_storage_for_tests(DEV_CFG)
	DevModeClass.set_enabled(false)
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	var guard: int = 0
	while battle.story_runner.current_chapter() != "vol4_6_prebattle" and guard < 12:
		guard += 1
		battle.story_runner.skip_chapter()
		await _frames(6)
	_check("到达 vol4_6_prebattle（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_6_prebattle")
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(12)
	for _i: int in 240:
		if battle.story_runner.current_chapter() == "vol4_7_battle" \
				and battle.wave_director != null and battle.wave_director.current_wave_id() >= 1:
			break
		await process_frame
	_check("对白推进到 battle_start → vol4_7_battle 第 1 波入场（chapter=%s / wave=%d）" % [
		battle.story_runner.current_chapter(),
		battle.wave_director.current_wave_id() if battle.wave_director != null else -1],
		adv and battle.story_runner.current_chapter() == "vol4_7_battle"
		and battle.wave_director.current_wave_id() == 1 and _alive_configs(battle, 1).size() == 7)
	await _wait_ready(battle)
	var skip_button: Button = battle.story_view.get_node_or_null("SkipButton")
	_check("现有 SKIP 按钮存在（未开开发者模式时隐藏）", skip_button != null and not skip_button.visible)
	# 未开开发者模式：强行触发被拒绝且不跳波
	var rejects_before: int = Reject.recent().size()
	battle.story_host.skip()
	await _frames(6)
	_check("未开启开发者模式：SKIP 被拒绝并留痕（Reject +%d，仍第 1 波/仍在战斗章）" % (Reject.recent().size() - rejects_before),
		battle.wave_director.current_wave_id() == 1 and _alive_configs(battle, 1).size() == 7
		and battle.story_runner.current_chapter() == "vol4_7_battle"
		and Reject.recent().size() > rejects_before)
	# 开启开发者模式：SKIP 可见；真实点击一次只跳第 1 波
	DevModeClass.set_enabled(true)
	battle.story_view.refresh_skip_visibility()
	await _frames(2)
	_check("开启开发者模式：SKIP 可见（%s）" % str(skip_button.visible), skip_button.visible)
	await driver._click_control(skip_button)
	await _frames(14)
	var wait_after_1: Dictionary = battle.story_runner.current_wait()
	var wave2_alive: Array[String] = _alive_configs(battle, 2)
	_check("真实点击 SKIP 一次：只跳第 1 波 → 第 2 波入场，仍在 vol4_7_battle（wave=%d，存活 %s，wait=%s）" % [
		battle.wave_director.current_wave_id(), str(wave2_alive), str(wait_after_1)],
		battle.story_runner.current_chapter() == "vol4_7_battle"
		and battle.wave_director.current_wave_id() == 2 and _alive_configs(battle, 1).is_empty()
		and wave2_alive.size() == 5 and battle.wave_director.cleared.has(1)
		and str(wait_after_1.get("type", "")) == "wave_cleared" and int(wait_after_1.get("wave", 0)) == 2)
	# 再真实点击一次 SKIP：只跳第 2 波 → 第 3 波入场（含 2 只幽灵），不会直接跳过整场战斗
	await driver._click_control(skip_button)
	await _frames(16)
	var wave3_alive: Array[String] = _alive_configs(battle, 3)
	_check("再真实点击 SKIP 一次：只跳第 1 波之后这一波 → 第 3 波入场且带 2 只幽灵，仍在 vol4_7_battle（wave=%d，存活 %s）" % [
		battle.wave_director.current_wave_id(), str(wave3_alive)],
		battle.story_runner.current_chapter() == "vol4_7_battle"
		and battle.wave_director.current_wave_id() == 3 and _alive_configs(battle, 2).is_empty()
		and wave3_alive.size() == 4 and wave3_alive.count("fatui_ghost") == 2
		and wave3_alive.has("fatui_towerguard") and wave3_alive.has("fatui_blizzard_artillery"))
	# 两次 SKIP 后游戏必须仍可操作（不是卡死）：当前我方可以选中
	var cur: UnitState = battle.session.current_unit()
	var sel: bool = cur != null and await driver._select_actor(cur.unit_id)
	_check("两次 SKIP 后仍可操作：当前我方 u%d 可选中（driver_running=%s）" % [
		cur.unit_id if cur != null else -1, str(battle.driver.is_running())],
		sel and battle.driver != null and not battle.driver.is_running())
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
	DevModeClass.set_enabled(false)
	DevModeClass.reset_storage_for_tests()
