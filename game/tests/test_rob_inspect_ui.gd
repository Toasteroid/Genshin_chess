extends SceneTree
## 真实入口回归（用户 2026-12-27 报障）：萨拉对假人 105 真实点击施放【劫越】成功（假人手持主武器→偷副武器），
## 再真实点击【查看单位】查看假人 → INFO 中副武器显示「已失窃，该武器不可用」，不再显示可用弹药/射程。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 真实点击：劫越偷副武器 → 查看模式 INFO 显示已失窃 ===")
	await _test_real_rob_and_inspect()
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


func _click_at(viewport: Viewport, pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		viewport.push_input(ev, true)
		await process_frame
	await _frames(2)


func _click_control(control: Control) -> void:
	if control == null:
		return
	await _click_at(control.get_viewport(), control.get_global_rect().get_center())


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _label_texts(root: Node) -> String:
	var out: PackedStringArray = PackedStringArray()
	for node: Node in root.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label != null:
			out.append(label.text)
	return "\n".join(out)


func _test_real_rob_and_inspect() -> void:
	var battle = BattleScenePack.instantiate()
	battle.level_id = LEVEL_ID
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 4})
	driver.running = true
	await _frames(2)
	for _i: int in 4:
		battle.story_runner.skip_chapter()
		await _frames(6)
	_check("到达萨拉特训章 vol4_5_yevgeniya（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_5_yevgeniya")
	var dummy: UnitState = battle.scenario.unit_by_id(105)
	_check("假人 105 入场（config=%s，默认手持 main）" % (str(dummy.config_id) if dummy != null else "null"),
		dummy != null and dummy.config_id == "vol4_training_dummy_sara"
		and dummy.has_method("held_weapon_slot") and dummy.held_weapon_slot() == "main")
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("对白推进到萨拉回合要求（%s）" % str(adv), adv)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 4)
	_check("轮到萨拉（input=u%d）" % battle.input_unit_id, battle.input_unit_id == 4)
	var moved: Dictionary = battle.story_host.port.move_unit(4, Vector2i(20, 82))
	await _frames(8)
	_check("萨拉就位到假人身旁 (20,82)（%s）" % str(moved.get("ok", false)),
		bool(moved.get("ok", false)) and battle.grid.get_cell_of(4) == Vector2i(20, 82))
	# 选择必然成功的一发 RNG 种子（真实点击仍通过完整的技能/命中判定链）；避免测试因 66% 命中失败而偶发红
	var success_seed: int = -1
	for seed_value: int in range(1, 80):
		if DeterministicRng.new(seed_value).roll_chance(0.66):
			success_seed = seed_value
			break
	_check("找到 66%% 命中成功的 RNG 种子（%d）" % success_seed, success_seed > 0)
	battle.session.rng = DeterministicRng.new(success_seed)
	# 真实点击选中萨拉 → 点【劫越】→ 点假人 105
	var selected: bool = await driver._select_actor(4)
	var armed: bool = await driver._click_skill_button("yevgeniya_rob")
	await _frames(4)
	_check("真实点击【劫越】进入选目标（selected=%s armed=%s）" % [str(selected), str(armed)],
		selected and armed and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"yevgeniya_rob")
	await driver._click_world(Vector2i(19, 82))
	await _frames(20)
	var rob_ok: int = battle.story_host.adapter.event_count({"kind": "ACTION", "unit": 4, "text": "rob_ok"})
	var main_w: WeaponState = battle.scenario.main_weapon_of(105)
	var side_w: WeaponState = battle.scenario.side_weapon_of(105)
	_check("真实点击假人施放【劫越】成功（rob_ok=%d）：假人手持 main → 副武器被偷并本场禁用、主武器仍可用" % rob_ok,
		rob_ok >= 1 and side_w != null and side_w.disabled and main_w != null and not main_w.disabled
		and dummy.held_weapon_slot() == "main")
	# 劫越成功后剧情对白会立刻出现（对话中 HUD 输入被拦截）；按真实玩家流程点完对白、让假人脚本开火演出结束
	await driver._advance_dialogue(150)
	await _frames(12)
	await driver._advance_dialogue(150)
	await _frames(12)
	_check("劫越后对白/假人脚本开火演出结束，输入解锁（input_lock=%s）" % str(battle.input_locked),
		not battle.input_locked)
	# 真实点击【查看单位】→ 点击假人 105 → 展开武器段 → 断言 INFO 文本与卡片 Label
	var hud = battle.hud
	await _click_control(hud.inspect_button)
	await _frames(3)
	await driver._click_world(Vector2i(19, 82))
	await _frames(5)
	_check("真实点击【查看单位】并点击假人 → 查看模式选中 105 且 INFO 可见",
		battle.is_inspect_mode_active() and battle.inspect_mode.inspected_unit_id() == 105
		and hud.is_info_panel_visible())
	if hud.info_panel.is_collapsed("weapon"):
		hud.info_panel.toggle_section("weapon")
	await _frames(3)
	var panel_lines: PackedStringArray = hud.info_panel.lines()
	var side_line: String = ""
	var main_line: String = ""
	for line: String in panel_lines:
		if line.contains("副武器："):
			side_line = line.strip_edges()
		elif line.contains("主武器："):
			main_line = line.strip_edges()
	var labels_text: String = _label_texts(hud.info_panel)
	_check("INFO 查看单位（lines）：副武器标注「已失窃，该武器不可用」、无可用弹药/射程（行：%s）" % side_line,
		side_line == "副武器：冬契军制式手枪（已失窃，该武器不可用）")
	_check("INFO 查看单位（lines）：主武器仍显示可用弹药/射程（行：%s）" % main_line,
		main_line.begins_with("主武器：连发步枪（8 格，弹药 "))
	_check("INFO 查看单位（实际渲染 Label）：含已失窃文案，且不再出现副武器的可用弹药/射程",
		labels_text.contains("副武器：冬契军制式手枪（已失窃，该武器不可用）")
		and labels_text.contains("主武器：连发步枪（8 格，弹药 ")
		and not labels_text.contains("副武器：冬契军制式手枪（6 格")
		and not labels_text.contains("弹药 2/2"))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
