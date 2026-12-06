extends SceneTree
## 教学一（靶场基础）真实流程（用户 2026-12-01 修订版）：
## 点阿廖莎 → 主武器开火按钮进入目标选择 → 第一枪；
## 点阿廖莎 → 副武器开火按钮进入目标选择 → 第二枪。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 教学一（靶场基础）流程 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(4)
	_check("进入我方回合", scene.session.current_unit() != null and scene.session.current_unit().unit_id == 1)
	_check("沃雅妮莎是剧本待机（在场但不占回合）",
		scene.scenario.unit_by_id(2) != null and scene.scenario.unit_by_id(2).is_scripted_idle())

	scene.story_runner.skip_chapter()
	await _frames(3)
	_check("进入靶场章节（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "tutorial_2")
	await _drain_dialogue(scene, 60)
	_check("先要求点阿廖莎并按主武器开火（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("主武器开火"))

	# ① 用户 2026-12-06 新口径：操控当前单位时**无需先点选**，按主武器即进入瞄准；
	#    再按一次取消，第三次按重新进入（后续剧情步骤仍需要绿色射程与开火）。
	scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(4)
	_check("未点选单位也能进入主武器瞄准", scene.story_adapter.aim_armed(1, "main"))
	_check("瞄准态 = main（%s）" % str(scene.intents.target_intents.armed_slot),
		scene.intents.target_intents.armed_slot == "main")
	_check("主武器按钮带已瞄准标记",
		scene.hud.skill_bar.slot_of(SkillCatalog.MAIN_FIRE) != null \
			and scene.hud.skill_bar.slot_of(SkillCatalog.MAIN_FIRE).armed)
	scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(3)
	_check("再按一次取消瞄准（%s）" % str(scene.intents.target_intents.armed_slot),
		scene.intents.target_intents.armed_slot == "")
	_check("取消后绿三角消失",
		not scene.hud.skill_bar.slot_of(SkillCatalog.MAIN_FIRE).armed)
	scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(4)
	_check("第三次按重新进入瞄准（%s）" % str(scene.intents.target_intents.armed_slot),
		scene.intents.target_intents.armed_slot == "main")
	_check("主武器目标选择时显示绿色射程虚线", scene.board_view.has_weapon_range())
	_check("主武器立绘切到狙击枪", str(scene.scenario.unit_by_id(1).pawn_layers().get("weapon", "")).contains("sniper"))
	await _drain_dialogue(scene, 60)
	_check("进入第一枪目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("射击靶心"))
	# 两段式：第一次点靶子只锁定（[LOCK ON]），第二次才开火（用户 2026-12-06 口径）
	scene.intents.on_click(Vector2i(53, 47))
	await _frames(6)
	_check("第一枪第一次点靶子只锁定（靶子 %d 个）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 8)
	scene.intents.on_click(Vector2i(53, 47))
	await _frames(10)
	_check("第一枪被剧本记录", scene.story_adapter.weapon_fired(1, "main"))
	_check("开火后绿色射程线收起", not scene.board_view.has_weapon_range())
	var actor_cell: Vector2i = scene.grid.get_cell_of(1)
	var expected_face: String = "west" if 53 < actor_cell.x else ("east" if 53 > actor_cell.x else "south")
	_check("开火时小人朝向目标（%s）" % scene.unit_views.view_of(1).facing(),
		scene.unit_views.view_of(1).facing() == expected_face or
		(abs(53 - actor_cell.x) == abs(47 - actor_cell.y) and scene.unit_views.view_of(1).facing() in ["north", "south"]))
	_check("第一枪靶子少了一个（%d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 7)
	_check("主武器弹药条少一格（%d/%d）" % [scene.hud.vitals_bars.ammo(), scene.hud.vitals_bars.ammo_cap()],
		scene.hud.vitals_bars.ammo() == 2 and scene.hud.vitals_bars.ammo_cap() == 3)
	await _drain_dialogue(scene, 60)

	# ② 点阿廖莎 → 副武器开火按钮 → 进入目标选择
	await _ensure_alyosha_turn(scene)
	await _select_alyosha(scene)
	scene.intents.on_skill_pressed(SkillCatalog.SUB_FIRE)
	await _frames(4)
	_check("检测到副武器目标选择", scene.story_adapter.aim_armed(1, "secondary"))
	_check("副武器立绘切到手枪", str(scene.scenario.unit_by_id(1).pawn_layers().get("weapon", "")).contains("pistol"))
	await _drain_dialogue(scene, 60)
	_check("进入第二枪目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("单击靶子"))
	scene.intents.on_click(Vector2i(50, 47))
	await _frames(6)
	_check("第二枪第一次点靶子只锁定（靶子 %d 个）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 7)
	scene.intents.on_click(Vector2i(50, 47))
	await _frames(10)
	_check("第二枪被剧本记录", scene.story_adapter.weapon_fired(1, "secondary"))
	_check("第二枪靶子少了一个（%d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 6)
	_check("副武器弹药条少一格（%d/%d）" % [scene.hud.vitals_bars.ammo(), scene.hud.vitals_bars.ammo_cap()],
		scene.hud.vitals_bars.ammo() == 1 and scene.hud.vitals_bars.ammo_cap() == 2)
	await _drain_dialogue(scene, 60)
	_check("教学一清理剩余教学靶（剩 %d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 4)
	_check("教学一跑完进入教学二（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "tutorial_3")
	await _frames(4)
	_check("教学二开场沃雅妮莎开始带队而不是瞬移（%s）" % str(scene.grid.get_cell_of(2)),
		scene.grid.get_cell_of(2) != Vector2i(31, 78) and scene.grid.get_cell_of(2) != Vector2i(51, 45))
	_check("沃雅妮莎在画面外时有绿色导航箭头", scene.story_beacon != null and scene.story_beacon.active)
	# 用户 2026-12-06：教学一 -> 教学二之间**不再**补满弹药，弹夹保持教学一打完的状态
	_check("教学二开场不再补满主武器弹药（保持 %d/%d）" % [scene.scenario.main_weapon_of(1).ammo,
		scene.scenario.main_weapon_of(1).definition.ammo_cap],
		scene.scenario.main_weapon_of(1).ammo == 2)
	_check("教学二开场不再补满副武器弹药（保持 %d/%d）" % [scene.scenario.side_weapon_of(1).ammo,
		scene.scenario.side_weapon_of(1).definition.ammo_cap],
		scene.scenario.side_weapon_of(1).ammo == 1)

	# 教学二收尾：把当前 AP 压到 1，真实点击靶子开主武器。
	# 任务条件是「开火前 AP=1 + 主武器 + 靶子少一个」，不是必须先发生一次移动。
	await _drain_dialogue(scene, 80)
	_check("教学二出现移动/射击目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("移动不超过 1 AP"))
	await _ensure_alyosha_turn(scene)
	await _select_alyosha(scene)
	var actor3: UnitState = scene.session.current_unit()
	var target_cell3: Vector2i = scene.scenario.targets.cells()[0]
	# 测试把角色放到靶子侧后方，避免依赖教学领队走了多远；点击仍走真实入口。
	var near3: Vector2i = target_cell3 + Vector2i(-3, 0)
	for y: int in range(target_cell3.y - 1, target_cell3.y + 2):
		for x: int in range(near3.x - 1, target_cell3.x + 1):
			var c3: Vector2i = Vector2i(x, y)
			if scene.grid.is_inside(c3):
				scene.grid.set_cell_kind(c3, CellKind.Type.OPEN)
				scene.grid.clear_prop(c3)
	scene.grid.place_unit(actor3.unit_id, near3)
	scene.selection.pick_unit(actor3)
	actor3.set_ap(1)
	scene.intents.on_click(target_cell3)
	await _frames(2)
	scene.intents.on_click(target_cell3)
	await _frames(10)
	_check("AP=1 主武器开火被剧本记录（ap=%d）" % scene.story_adapter.weapon_fired_ap(1, "main"),
		scene.story_adapter.weapon_fired_ap(1, "main") == 1)
	_check("教学二靶子少一个（剩 %d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 3)
	await _drain_dialogue(scene, 80)
	_check("教学二射击条件已推进，不再卡在目标文本（%s）" % scene.story_view.objective_text(),
		not scene.story_view.objective_text().contains("移动不超过 1 AP"))
	_check("教学二进入第二靶目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("再打掉一个"))

	# 第二个靶：同样真实点击一次，目标计数应是 4 -> 3 -> 2。
	await _ensure_alyosha_turn(scene)
	await _select_alyosha(scene)
	var target_cell4: Vector2i = scene.scenario.targets.cells()[0]
	var actor4: UnitState = scene.session.current_unit()
	var near4: Vector2i = target_cell4 + Vector2i(-3, 0)
	for y: int in range(target_cell4.y - 1, target_cell4.y + 2):
		for x: int in range(near4.x - 1, target_cell4.x + 1):
			var c4: Vector2i = Vector2i(x, y)
			if scene.grid.is_inside(c4):
				scene.grid.set_cell_kind(c4, CellKind.Type.OPEN)
				scene.grid.clear_prop(c4)
	scene.grid.place_unit(actor4.unit_id, near4)
	scene.selection.pick_unit(actor4)
	actor4.set_ap(1)
	scene.intents.on_click(target_cell4)
	await _frames(2)
	scene.intents.on_click(target_cell4)
	await _frames(10)
	_check("教学二第二发后靶子剩 2（剩 %d）" % scene.scenario.targets.remaining(),
		scene.scenario.targets.remaining() == 2)

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _select_alyosha(scene) -> void:
	var cell: Vector2i = scene.grid.get_cell_of(1)
	scene.intents.on_click(cell)
	await _frames(2)


func _ensure_alyosha_turn(scene) -> void:
	var guard: int = 0
	while guard < 4 and (scene.session.current_unit() == null or scene.session.current_unit().unit_id != 1):
		scene.intents.request_end_turn()
		await _frames(6)
		guard += 1


func _drain_dialogue(scene, limit: int) -> void:
	var guard: int = 0
	while guard < limit and scene.story_view.is_busy():
		scene.story_view.advance()
		await _frames(2)
		guard += 1


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
