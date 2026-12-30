extends SceneTree
## 回归守卫（用户 2026-12-30 报障）：先点「开火」再点「伴尔共沦」→ 瞄准态的绿框和「X% 命中率」预览还挂着，
## 点敌人显示的是命中率而不是心控数字。口径：开火瞄准态 ↔ 技能选择态互斥（进技能先 disarm；进瞄准先清技能选择）。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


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


func _run() -> void:
	print("=== 开火瞄准态 ↔ 技能选择态 互斥（真实点击）===")
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/charm_ui_click.json"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	for _i: int in 240:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == 1:
			break
	_check("真实场景轮到 u1 沃雅妮莎（input=%d）" % battle.input_unit_id, battle.input_unit_id == 1)
	var target_intents: BattleTargetIntents = battle.intents.target_intents

	# ① 先点「开火」→ 进入瞄准态
	var armed: bool = await driver._click_skill_button("main_weapon_fire")
	_check("点「开火」→ 进入瞄准态（armed=%s slot=%s）" % [str(target_intents.is_armed()), target_intents.armed_slot],
		armed and target_intents.is_armed())

	# ② 再点「伴尔共沦」→ 进入 SKILL_TARGET，且瞄准态被取消（不再有命中率预览）
	var opened: bool = await driver._click_skill_button("vodyanitsa_charm")
	_check("点「伴尔共沦」→ SKILL_TARGET（mode=%s pending=%s）" % [battle.selection.mode_name(), str(battle.selection.pending_skill_id)],
		opened and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"vodyanitsa_charm")
	_check("瞄准态已取消（armed=%s locked=%d）" % [str(target_intents.is_armed()), target_intents.locked_unit_id],
		not target_intents.is_armed() and target_intents.locked_unit_id == -1)

	# ③ 点敌人 (6,3)=u11 → 心控数字 1 出现（不是命中率 UI）
	await driver._click_world(Vector2i(6, 3))
	await _frames(5)
	var view11: UnitView = battle.unit_views.view_of(11)
	var lbl: Label = view11.selection_number_label() if view11 != null else null
	_check("点敌人 → 心控选择生效 pending=[11]（实际 %s），头顶数字=1（实际 %s）" % [
		str(battle.selection.pending_targets), lbl.text if lbl != null else "缺"],
		battle.selection.pending_targets == [11] and lbl != null and lbl.visible and lbl.text == "1")
	_check("HUD 是心控提示（实际「%s」）" % str(battle.hud_label.text), str(battle.hud_label.text).contains("已选 1/3 名敌人"))

	# ④ 反向：心控选择中再点「开火」→ 技能选择态被清掉，进入瞄准态
	var rearm: bool = await driver._click_skill_button("main_weapon_fire")
	_check("心控选择中再点「开火」→ 技能选择态被清（mode=%s pending=%s），进入瞄准态（armed=%s）" % [
		battle.selection.mode_name(), str(battle.selection.pending_targets), str(target_intents.is_armed())],
		rearm and target_intents.is_armed() and battle.selection.mode != SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_targets.is_empty())
	var lbl2: Label = battle.unit_views.view_of(11).selection_number_label()
	_check("清掉技能选择后数字 1 隐藏", lbl2 != null and not lbl2.visible)

	battle.queue_free()
	await _frames(2)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
