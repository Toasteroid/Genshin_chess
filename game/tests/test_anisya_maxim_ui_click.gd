extends SceneTree
## T7 真实点击：安妮西娅（大风车终点选择 / 翔坠自施）与马克西姆（撬棍打击选敌 / 竖中指选友军→下回合强制移动）。
## 走 battle.tscn 真场景：面板按钮 pressed → 选择模式 → on_click 坐标 → 动作提交 → 冷却/结果。

const SelectionState = preload("res://scripts/ui/battle/selection_state.gd")
const CharacterSkillPanel = preload("res://scripts/ui/battle/character_skill_panel.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T7 安妮西娅 / 马克西姆 真实点击 ===")
	await _test_anisya_whirlwind()
	await _test_anisya_slam()
	await _test_maxim_crowbar()
	await _test_maxim_middle_finger()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _open(scene_path: String):
	var scene = load(scene_path).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(5)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	return scene


func _close(scene) -> void:
	scene.queue_free()
	await _frames(1)


func _panel_button(scene, actor: UnitState, skill_id: StringName) -> Button:
	scene.hud.refresh_skill_bar(actor)
	await _frames(2)
	var panel: CharacterSkillPanel = scene.hud.character_skill_panel
	return panel.button_of(skill_id) if panel != null else null


func _test_anisya_whirlwind() -> void:
	var scene = await _open("res://scenes/tests/battle_anisya_ui.tscn")
	var actor: UnitState = scene.session.current_unit()
	_check("第一回合是安妮西娅（u%d）" % (actor.unit_id if actor != null else -1), actor != null and actor.unit_id == 1)
	var button: Button = await _panel_button(scene, actor, &"anisya_whirlwind")
	_check("角色面板有【大风车】按钮", button != null)
	_check("角色面板有【翔坠】按钮", scene.hud.character_skill_panel.button_of(&"anisya_slam") != null)
	var targets: Callable = func() -> int: return scene.scenario.targets.remaining()
	_check("初始 8 个靶标（%d）" % targets.call(), targets.call() == 8)
	if button != null:
		button.pressed.emit()
		await _frames(3)
		_check("点技能按钮进入终点选择模式（%s）" % scene.selection.mode_name(),
			scene.selection.mode == SelectionState.Mode.SKILL_ENDPOINT)
		var candidates: Array = scene.board_view.skill_candidate_cells()
		_check("棋盘高亮可用终点 (53,45)（%d 格），不含起点 (48,45)" % candidates.size(),
			candidates.has(Vector2i(53, 45)) and not candidates.has(Vector2i(48, 45)))
		scene.intents.on_click(Vector2i(48, 45))
		await _frames(2)
		_check("把起点当终点被拒（不静默）：AP 仍 2 / CD 0 / 仍在终点选择",
			actor.get_ap() == 2 and actor.get_skill_cd(&"anisya_whirlwind") == 0
			and scene.selection.mode == SelectionState.Mode.SKILL_ENDPOINT)
		scene.intents.on_click(Vector2i(53, 45))
		await _frames(24)
		_check("大风车施放后：冷却 4（%d）" % actor.get_skill_cd(&"anisya_whirlwind"),
			actor.get_skill_cd(&"anisya_whirlwind") == 4)
		_check("安妮西娅移动到终点 (53,45)（%s）" % str(scene.grid.get_cell_of(1)),
			scene.grid.get_cell_of(1) == Vector2i(53, 45))
		_check("8 个靶标被一次技能全部打碎（剩 %d）" % targets.call(), targets.call() == 0)
		var destroyed_tagged: int = 0
		for e: BattleEvent in scene.session.event_history_from(0):
			if e.kind == BattleEvent.Kind.TARGET_DESTROYED and e.tag == "anisya_whirlwind" and e.unit_id == 1:
				destroyed_tagged += 1
		_check("事件账本有 8 条 TARGET_DESTROYED tag=anisya_whirlwind（实际 %d）" % destroyed_tagged, destroyed_tagged == 8)
	await _close(scene)


func _test_anisya_slam() -> void:
	var scene = await _open("res://scenes/tests/battle_anisya_slam_ui.tscn")
	var actor: UnitState = scene.session.current_unit()
	_check("第一回合是安妮西娅（u%d）" % (actor.unit_id if actor != null else -1), actor != null and actor.unit_id == 1)
	var target_count: Callable = func() -> int: return scene.scenario.targets.remaining()
	var button: Button = await _panel_button(scene, actor, &"anisya_slam")
	_check("角色面板有【翔坠】按钮", button != null)
	_check("初始有 1 个靶标（%d）" % target_count.call(), target_count.call() == 1)
	if button != null:
		button.pressed.emit()
		await _frames(28)
		_check("翔坠施放后：冷却 4（%d）" % actor.get_skill_cd(&"anisya_slam"), actor.get_skill_cd(&"anisya_slam") == 4)
		_check("下个自己回合开始前落击打碎最近靶标（剩 %d）" % target_count.call(), target_count.call() == 0)
		_check("落地后不再飞行（is_flying=%s）" % str(actor.is_flying()), not actor.is_flying())
	await _close(scene)


func _test_maxim_crowbar() -> void:
	var scene = await _open("res://scenes/tests/battle_maxim_crowbar_ui.tscn")
	var actor: UnitState = scene.session.current_unit()
	_check("第一回合是马克西姆（u%d）" % (actor.unit_id if actor != null else -1), actor != null and actor.unit_id == 1)
	var enemy: UnitState = scene.scenario.unit_by_id(2)
	var hp_before: int = enemy.get_hp()
	var button: Button = await _panel_button(scene, actor, &"maxim_crowbar")
	_check("角色面板有【撬棍打击】按钮", button != null)
	if button != null:
		button.pressed.emit()
		await _frames(3)
		_check("撬棍打击进入目标选择（%s）" % scene.selection.mode_name(),
			scene.selection.mode == SelectionState.Mode.SKILL_TARGET)
		var candidates: Array = scene.board_view.skill_candidate_cells()
		_check("高亮正交相邻敌人格 (49,45)", candidates.has(Vector2i(49, 45)))
		scene.intents.on_click(Vector2i(49, 45))
		await _frames(24)
		_check("撬棍打击冷却 2（%d）" % actor.get_skill_cd(&"maxim_crowbar"), actor.get_skill_cd(&"maxim_crowbar") == 2)
		_check("敌人受伤（HP %d → %d）" % [hp_before, enemy.get_hp()], enemy.get_hp() == hp_before - 4)
		var saw_push: bool = false
		var saw_moved: bool = false
		for e: BattleEvent in scene.session.event_history_from(0):
			if e.kind == BattleEvent.Kind.ACTION_PERFORMED and e.text == "crowbar_push" and e.other_id == 2 and e.tag == "maxim_crowbar":
				saw_push = true
			if e.kind == BattleEvent.Kind.MOVED and e.unit_id == 2:
				saw_moved = true
		_check("事件留痕：crowbar_push + 目标 MOVED（击退确实发生；之后敌人回合可能走开）", saw_push and saw_moved)
	await _close(scene)


func _test_maxim_middle_finger() -> void:
	var scene = await _open("res://scenes/tests/battle_maxim_finger_ui.tscn")
	var actor: UnitState = scene.session.current_unit()
	_check("第一回合是马克西姆（u%d）" % (actor.unit_id if actor != null else -1), actor != null and actor.unit_id == 1)
	var ally: UnitState = scene.scenario.unit_by_id(2)
	var button: Button = await _panel_button(scene, actor, &"maxim_middle_finger")
	_check("角色面板有【竖中指】按钮", button != null)
	if button != null:
		button.pressed.emit()
		await _frames(3)
		_check("竖中指进入目标选择（%s）" % scene.selection.mode_name(),
			scene.selection.mode == SelectionState.Mode.SKILL_TARGET)
		var candidates: Array = scene.board_view.skill_candidate_cells()
		_check("高亮副武器射程内的友军帕拉萨提格 (50,45)（候选 %d 格）" % candidates.size(),
			candidates.has(Vector2i(50, 45)))
		scene.intents.on_click(Vector2i(50, 45))
		await _frames(28)
		_check("竖中指冷却 3（%d）" % actor.get_skill_cd(&"maxim_middle_finger"),
			actor.get_skill_cd(&"maxim_middle_finger") == 3)
		_check("对友军帕拉萨提嘲讽成功：其下回合开始强制移动到马克西姆周围 (49,45)（%s）" % str(scene.grid.get_cell_of(2)),
			scene.grid.get_cell_of(2) == Vector2i(49, 45))
		_check("嘲讽标记已消耗；马克西姆获得一次闪避 +60%%（%.2f）" % actor.evasion_next_attack_bonus(),
			not ally.has_taunt() and absf(actor.evasion_next_attack_bonus() - 0.60) < 0.001)
	await _close(scene)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
