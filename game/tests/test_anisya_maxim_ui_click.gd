extends SceneTree
## T7 真实点击：安妮西娅（大风车终点选择 / 翔坠自施）与马克西姆（撬棍打击选敌 / 竖中指选友军→下回合强制移动）。
## 走 battle.tscn 真场景：面板按钮 pressed → 选择模式 → on_click 坐标 → 动作提交 → 冷却/结果。

const SelectionState = preload("res://scripts/ui/battle/selection_state.gd")
const CharacterSkillPanel = preload("res://scripts/ui/battle/character_skill_panel.gd")
const Reject = preload("res://scripts/ui/battle/reject.gd")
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
	var target_cell: Vector2i = Vector2i(50, 45)
	var origin_cell: Vector2i = scene.scenario.grid.get_cell_of(1)
	var button: Button = await _panel_button(scene, actor, &"anisya_slam")
	_check("角色面板有【翔坠】按钮", button != null)
	_check("初始有 1 个靶标（%d）" % target_count.call(), target_count.call() == 1)
	if button == null:
		await _close(scene)
		return
	button.pressed.emit()
	for i: int in 180:
		await _frames(1)
		if scene.selection.mode == SelectionState.Mode.SKILL_LANDING:
			break
	_check("施放后进入下一回合的落点选择（不是立刻播放落击/自动结算；mode=%s）" % scene.selection.mode_name(),
		scene.selection.mode == SelectionState.Mode.SKILL_LANDING and actor.get_skill_cd(&"anisya_slam") == 4)
	_check("落点选择期间：靶标仍在（%d）、安妮西娅仍在原格 %s 且飞行中" % [target_count.call(), str(origin_cell)],
		target_count.call() == 1 and scene.scenario.grid.get_cell_of(1) == origin_cell
		and actor.is_flying() and actor.has_delayed_strike())
	var green_cells: Array = scene.board_view.skill_candidate_cells()
	var land_cell: Vector2i = Vector2i(-1, -1)
	for raw: Variant in green_cells:
		var c: Vector2i = raw as Vector2i
		if c == origin_cell:
			continue
		if maxi(absi(c.x - target_cell.x), absi(c.y - target_cell.y)) <= 1:
			land_cell = c
			break
	_check("半径内绿色虚线候选格存在且不含靶标格（候选 %d 个，选中相邻落点 %s）" % [green_cells.size(), str(land_cell)],
		not green_cells.is_empty() and green_cells.has(land_cell) and not green_cells.has(target_cell)
		and not green_cells.has(origin_cell))
	# 右键/结束回合与技能按钮都不能取消落点选择（必须点绿色虚线格）
	scene.intents.request_end_turn()
	scene.intents.on_skill_pressed(&"anisya_slam")
	await _frames(2)
	_check("落点选择期间不能结束回合/点技能取消（仍 SKILL_LANDING，mode=%s）" % scene.selection.mode_name(),
		scene.selection.mode == SelectionState.Mode.SKILL_LANDING
		and scene.session.current_unit() == actor and scene.input_unit_id == 1)
	# 点非法格（自身格）被拒，保留选择且给出 HUD 文案（不静默）
	scene.intents.on_click(origin_cell)
	await _frames(2)
	var land_hud: String = scene.hud.hud_label.text if scene.hud.hud_label != null else ""
	_check("点击非法落点被拒并保留落点选择（HUD=%s）" % land_hud,
		scene.selection.mode == SelectionState.Mode.SKILL_LANDING and target_count.call() == 1
		and land_hud.contains("落点"))
	# 点击绿色虚线落点：移动过去 + 自动攻击相邻 8 格（打碎靶标）；本回合继续可操作（AP 2）
	scene.intents.on_click(land_cell)
	for i: int in 120:
		await _frames(1)
		if target_count.call() == 0 and not actor.is_flying():
			break
	await _frames(8)
	_check("点击落点后：移动到落点 %s（%s）、不再飞行、待落击清空" % [str(land_cell), str(scene.scenario.grid.get_cell_of(1))],
		scene.scenario.grid.get_cell_of(1) == land_cell and not actor.is_flying() and not actor.has_delayed_strike())
	_check("落点相邻 8 格的靶标被打碎（剩 %d）" % target_count.call(), target_count.call() == 0)
	_check("落地攻击不耗 AP（AP=%d），本回合继续可操作（mode=%s）" % [actor.get_ap(), scene.selection.mode_name()],
		actor.get_ap() == 2 and scene.selection.mode == SelectionState.Mode.UNIT
		and scene.session.current_unit() == actor)
	await _close(scene)

	# 下个自己回合没有任何可攻击敌人/靶标：二段仍可点落点落地（不被吞掉）
	var scene2 = await _open("res://scenes/tests/battle_anisya_slam_ui.tscn")
	var actor2: UnitState = scene2.session.current_unit()
	scene2.scenario.targets.damage(Vector2i(50, 45), 1)
	await _frames(2)
	var button2: Button = await _panel_button(scene2, actor2, &"anisya_slam")
	_check("无目标场景：初始靶标 0，翔坠按钮仍在", scene2.scenario.targets.remaining() == 0 and button2 != null)
	if button2 != null:
		button2.pressed.emit()
		for i: int in 180:
			await _frames(1)
			if scene2.selection.mode == SelectionState.Mode.SKILL_LANDING:
				break
		var green2: Array = scene2.board_view.skill_candidate_cells()
		var origin2: Vector2i = scene2.scenario.grid.get_cell_of(1)
		var dest2: Vector2i = Vector2i(-1, -1)
		for raw2: Variant in green2:
			if (raw2 as Vector2i) != origin2:
				dest2 = raw2 as Vector2i
				break
		_check("无目标时仍进入落点选择（mode=%s，候选 %d）" % [scene2.selection.mode_name(), green2.size()],
			scene2.selection.mode == SelectionState.Mode.SKILL_LANDING and not green2.is_empty()
			and dest2.x >= 0 and actor2.has_delayed_strike())
		if dest2.x >= 0:
			scene2.intents.on_click(dest2)
			for i: int in 120:
				await _frames(1)
				if scene2.scenario.grid.get_cell_of(1) == dest2 and not actor2.is_flying():
					break
			await _frames(8)
			_check("无目标点击落点：仍移动到 %s、落地清状态、AP 2 本回合继续（mode=%s）" % [str(dest2), scene2.selection.mode_name()],
				scene2.scenario.grid.get_cell_of(1) == dest2 and not actor2.is_flying()
				and not actor2.has_delayed_strike() and actor2.get_ap() == 2
				and scene2.session.current_unit() == actor2 and scene2.selection.mode == SelectionState.Mode.UNIT)
	await _close(scene2)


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
		# P2.2：敌方 AI 更积极（技能后接攻击）；攻击演出用真实计时器等待（headless 帧很快），
		# 冷却在整轮推进结束后写入，因此按真实时间等待冷却落盘（上限 2.5s），不改断言语义。
		var waited: float = 0.0
		while waited < 2.5 and actor.get_skill_cd(&"maxim_crowbar") != 2:
			await create_timer(0.05).timeout
			waited += 0.05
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
