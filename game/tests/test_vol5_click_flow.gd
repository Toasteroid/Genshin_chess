extends SceneTree
## vol5 真实入口点击流程（第一章：选关页真实点击 → 选人页真实点击出击 → 战斗场景真实装配 → 真实点击推进对白到开战）。
## 覆盖：章节解锁（campaign 图）→ LevelPick → BattleRequest → 150×50 三合一地图装配 → 剧本章节推进。
## 运行：godot --headless --path game -s res://tests/test_vol5_click_flow.gd

const LevelSelectScene = preload("res://scenes/ui/level_select.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const LEVEL_ID: String = "winter_palace_01"
const VOL4_CLEARED: Array = [
	"fairy_village_01", "betegale_lake_01",
	"fairy_village_trainground", "fairy_village_trainground_2",
]
## 8 人名单（用户 2026-12-31：A2 四人 + A5 四人；薇斯纳是敌方 BOSS 不在我方）
const REQUIRED: Array = ["vodyanitsa", "yevgeniya", "anisya", "maxim", "prasatige", "jeremia", "semion", "visage"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol5 真实入口点击流程（选关 → 选人 → 战斗 → 开战） ===")
	await _test_full_click_flow()
	LevelPickClass.set_pick("", "")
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


func _click_control(control: Control) -> void:
	var pos: Vector2 = control.get_global_rect().get_center()
	var viewport: Viewport = control.get_viewport()
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		viewport.push_input(ev, true)
		await process_frame
	await _frames(2)


func _wheel(position: Vector2, button_index: int) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.position = position
	ev.global_position = position
	ev.button_index = button_index
	ev.pressed = true
	ev.factor = 1.0
	root.push_input(ev, true)
	await _frames(2)


func _in_view(scroller: Control, target: Control) -> bool:
	return scroller.get_global_rect().has_point(target.get_global_rect().get_center())


func _test_full_click_flow() -> void:
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save != null:
		save.ensure()
		save.progress.load_from_dict({"cleared": VOL4_CLEARED.duplicate(), "unlocked": [LEVEL_ID]})

	# ① 选关页：真实点击第五章关卡卡
	var page = LevelSelectScene.instantiate()
	root.add_child(page)
	await _frames(4)
	var card: Control = null
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id") and str(node.get_meta("level_id")) == LEVEL_ID:
			card = node as Control
	_check("选关页出现第五章关卡卡（winter_palace_01）", card != null)
	if card == null:
		page.queue_free()
		return
	var button: Button = null
	for node: Node in card.find_children("*", "Button", true, false):
		button = node as Button
		break
	_check("vol4 通关后第五章卡解锁（按钮可用：%s）" % (button.text if button != null else "<无>"),
		button != null and not button.disabled)
	if button == null:
		page.queue_free()
		return
	# 第五章卡在斜向滚动区下方：真实滚轮把它滚进可视区（玩家动作），再真实点击
	var scroller: Control = page.scroll_area
	var wheel_pos: Vector2 = scroller.get_global_rect().get_center()
	var steps: int = 0
	while steps < 60 and not _in_view(scroller, button):
		await _wheel(wheel_pos, MOUSE_BUTTON_WHEEL_DOWN)
		steps += 1
	_check("真实滚轮把第五章卡滚进可视区（%d 步，offset=%.0f）" % [steps, scroller.scroll_offset],
		steps < 60 and _in_view(scroller, button))
	await _click_control(button)
	await _frames(10)
	var scene_after_pick: Node = current_scene
	_check("真实点击关卡卡 → 切到选人页（%s）" % (scene_after_pick.scene_file_path if scene_after_pick != null else "null"),
		scene_after_pick != null and scene_after_pick.scene_file_path.ends_with("party_select.tscn"))
	_check("LevelPick 记住第五章（%s）" % str(LevelPickClass.id), LevelPickClass.id == LEVEL_ID)
	page.queue_free()
	await _frames(2)
	if scene_after_pick == null or not scene_after_pick.scene_file_path.ends_with("party_select.tscn"):
		return

	# ② 选人页：八名必需角色就位 → 真实点击出击
	var party_page: Node = scene_after_pick
	var level_id: String = str(party_page._builder.level.id) if party_page._builder != null else ""
	_check("选人页加载的关卡 = winter_palace_01（%s）" % level_id, level_id == LEVEL_ID)
	var selected: Array = party_page._builder.selected if party_page._builder != null else []
	var missing: Array = []
	for config: String in REQUIRED:
		if not selected.has(config):
			missing.append(config)
	_check("八名必需角色都在默认队伍里（缺 %s）" % str(missing), missing.is_empty())
	_check("选人页有出击按钮", party_page._launch_button != null)
	if party_page._launch_button == null:
		return
	await _click_control(party_page._launch_button)
	await _frames(16)
	var battle: Node = current_scene
	_check("真实点击出击 → 切到战斗场景（%s）" % (battle.scene_file_path if battle != null else "null"),
		battle != null and battle.scene_file_path.ends_with("battle.tscn"))
	if battle == null or not battle.scene_file_path.ends_with("battle.tscn"):
		return
	# 战斗场景已按真实流程装配：关掉 pacing / 自动推进，后续断言才可复现
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	battle.enemy_aim_seconds = 0.0
	await _frames(10)

	# ③ 战斗场景：装配 + 三合一地图 + 剧本开场
	_check("战斗场景装配无错（%s）" % str(battle.scenario.errors if battle.scenario != null else "null"),
		battle.session != null and battle.scenario != null and not battle.scenario.has_errors())
	if battle.session == null or battle.story_runner == null:
		return
	var size: Vector2i = battle.grid.get_grid_size() if battle.grid != null else Vector2i.ZERO
	_check("三合一地图尺寸 150×50（%s）" % str(size), size == Vector2i(150, 50))
	var party_configs: Array = []
	for unit: UnitState in battle.session.units:
		if unit.side == UnitState.Side.PLAYER:
			party_configs.append(str(unit.config_id) if "config_id" in unit else "")
	_check("我方 8 人全部上场（%d 人）" % party_configs.size(), party_configs.size() == 8)
	_check("开场章节 = vol5_1_prelude（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol5_1_prelude")

	# ④ 真实点击推进对白 → 开战章 → 波次开打 → 玩家可操作
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	var advanced: bool = await driver._advance_dialogue(200)
	await _frames(10)
	_check("真实点击推进序章对白 → 进入 A2 章（%s）" % battle.story_runner.current_chapter(),
		advanced and battle.story_runner.current_chapter() == "vol5_2_a2")
	# A2 章前还有一段剧情（安妮西娅 / 沃雅妮莎），继续真实点击到 battle_start
	var advanced_a2: bool = await driver._advance_dialogue(200)
	await _frames(10)
	_check("真实点击推进 A2 剧情 → 开战（chapter=%s）" % battle.story_runner.current_chapter(), advanced_a2)
	var player_ready: bool = false
	for _i: int in 600:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			player_ready = true
			break
	_check("开战后轮到玩家操作（current=u%d input=u%d）" % [
		battle.session.current_unit().unit_id if battle.session.current_unit() != null else -1,
		int(battle.input_unit_id)], player_ready)
	# 用户 2026-12-31：第 1..5 波改成 region_entered（走进刷怪区才刷）——开战后敌人还没入场，
	# 必须「有 A2 我方单位踏进 x 8..10 的触发带」才刷第 1 波（4 个敌人）。
	_check("开战后第一波（region_entered）尚未入场（在场敌人 %d 个）" % _alive_enemies(battle),
		_alive_enemies(battle) == 0)
	var walker: UnitState = battle.scenario.unit_by_id(1)
	if walker != null and battle.grid != null:
		battle.grid.remove_unit(1)
		battle.grid.place_unit(1, Vector2i(8, 30))
		battle.wave_spawner.tick(battle.session.round_number())
		await _frames(6)
	_check("A2 单位踏进触发带 x8..10 → 第 1 波入场（在场敌人 %d 个）" % _alive_enemies(battle),
		_alive_enemies(battle) == 4)
	driver.running = false
	driver.queue_free()
	await _frames(2)
	if save != null:
		save.progress.load_from_dict({})


func _alive_enemies(battle: Node) -> int:
	var count: int = 0
	for unit: UnitState in battle.session.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_active():
			count += 1
	return count
