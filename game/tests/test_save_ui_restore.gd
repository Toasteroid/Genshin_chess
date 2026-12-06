extends SceneTree
## 读档后的界面完整性（用户 2026-12-06 报障）：
## 「从存档读取后发现头像没了，行动轴没了，大量内容全部缺失。」
## 读档是**直接回填状态**的，没有任何 TURN_START/ROUND_START 事件会去刷 HUD —— 这里守住这件事。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const SnapshotClass = preload("res://scripts/core/battle_snapshot.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")

var _checks: int = 0
var _failures: int = 0
var _test_dir: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_dir = "user://saves_uirestore_%d" % OS.get_process_id()
	print("=== 读档后的界面完整性（头像/行动轴/技能栏/信息栏）===")
	var first = await _start_battle({})
	await _frames(8)
	for i: int in 3:
		first.story_runner.skip_chapter()
		await _frames(2)
	first._story_battle_start()
	await _pump(first, 90)
	_check("第一回合已开始（ROUND %d / 行动者 u%d）" % [
		first.session.round_number(), first.session.turn_manager.current_id()],
		first.session.round_number() >= 1 and first.session.turn_manager.current_id() >= 0)
	# 把本回合走到只剩 1 个行动者（存档时行动轴很短，读档后必须补全）
	var axis_before: int = first.session.turn_manager.action_axis().size()
	for shrink: int in 8:
		if first.session.turn_manager.action_axis().size() <= 1:
			break
		first.session.end_turn()
		for push2: int in 6:
			first.session.advance()
		await _frames(2)
	await _frames(4)
	# 3v3 测试场景只有 1 个单位占槽位：手动注入一条「本回合完整顺序」，
	# 验证它会被存进快照并在读档后完整显示（真机上这条列表是 5~9 个人）
	var full_axis: Array[int] = []
	for unit2: UnitState in first.scenario.units:
		if not unit2.is_dead() and not unit2.is_gone():
			full_axis.append(unit2.unit_id)
	first.session.turn_manager._round_axis = full_axis.duplicate()
	_check("存档时行动轴只剩 %d 个（完整 %d 个）" % [
		first.session.turn_manager.action_axis().size(), full_axis.size()], full_axis.size() > 1)
	var fresh: Dictionary = _hud_of(first)
	_check("存档前：头像存在", bool(fresh.get("portrait", false)))
	_check("存档前：行动轴有条目（%d）" % int(fresh["turn_entries"]), int(fresh["turn_entries"]) > 0)
	_check("存档前：技能栏有按钮（%d）" % int(fresh["skill_buttons"]), int(fresh["skill_buttons"]) > 0)

	var snapshot: Dictionary = SnapshotClass.capture(
		first.scenario, first.grid, first.wave_director, first.wave_spawner, "wave_1", first.session)
	first.queue_free()
	await _frames(3)

	var saver = SaveServiceClass.new()
	root.add_child(saver)
	await process_frame
	saver.boot(1, _test_dir)
	saver.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, [] as Array[Dictionary])
	var saved: Dictionary = saver.autosave_battle(snapshot)
	_check("存档成功（%s）" % str(saved.get("reason", "")), bool(saved.get("ok", false)))
	var reloaded = SaveServiceClass.new()
	root.add_child(reloaded)
	await process_frame
	reloaded.boot(1, _test_dir)
	_check("存档里有战斗", reloaded.has_battle())

	var second = await _start_battle(reloaded.pending_battle())
	# 关键：**不等回合推进**，场景刚就绪就要有完整界面
	# （用户 2026-12-06：读档后头像/行动轴/大量内容缺失 —— 读档没人刷 HUD）
	await _frames(4)
	var early: Dictionary = _hud_of(second)
	_check("读档刚就绪：头像已在（%s）" % str(early.get("portrait_path", "")), bool(early.get("portrait", false)))
	_check("读档刚就绪：行动轴已有条目（%d）" % int(early.get("turn_entries", -1)),
		int(early.get("turn_entries", -1)) > 0)
	_check("读档刚就绪：技能栏已有按钮（%d）" % int(early.get("skill_buttons", -1)),
		int(early.get("skill_buttons", -1)) > 0)
	await _pump(second, 90)
	var after: Dictionary = _hud_of(second)
	_check("读档后：头像存在（读档前 %s）" % str(fresh["portrait"]), bool(after["portrait"]))
	_check("读档后：行动轴有条目（%d，读档前 %d）" % [int(after["turn_entries"]), int(fresh["turn_entries"])],
		int(after["turn_entries"]) >= int(fresh["turn_entries"]))
	_check("读档后：技能栏有按钮（%d，读档前 %d）" % [int(after["skill_buttons"]), int(fresh["skill_buttons"])],
		int(after["skill_buttons"]) >= int(fresh["skill_buttons"]))
	_check("读档后：信息栏有内容（%d）" % int(after["info_children"]), int(after["info_children"]) > 0)
	_check("读档后：行动轴显示回合号（%s）" % str(after["round_label"]), not str(after["round_label"]).is_empty())
	# 行动轴要显示**本回合完整顺序**（用户 2026-12-06：读档后行动轴不全）
	var tm = second.session.turn_manager
	_check("读档后：行动轴 = 本回合完整顺序（显示 %d / 剩余 %d）" % [
		tm.action_axis_display().size(), tm.action_axis().size()],
		tm.action_axis_display().size() == full_axis.size())
	_check("读档后：单位视图齐全（%d 个活人 / %d 个视图）" % [int(after["alive_units"]), int(after["views"])],
		int(after["views"]) >= int(after["alive_units"]))

	second.queue_free()
	await _frames(3)

	# ---------- 场景 C：从 ESC 菜单跳到存档页时树还停着暂停 ----------
	# 用户 2026-12-06：读档后头像/行动轴/大量内容全没了 —— 冻结的推进链刷不出界面
	paused = true
	var third = await _start_battle(reloaded.pending_battle())
	# 关掉自动推进：界面不能靠「回合开始事件」来补（读档后可能根本没这个事件）
	third.auto_advance = false
	await _frames(6)
	_check("读档时树被解除暂停", not paused)
	var third_hud: Dictionary = _hud_of(third)
	_check("暂停状态读档：头像已在（%s）" % str(third_hud.get("portrait_path", "")),
		bool(third_hud.get("portrait", false)))
	_check("暂停状态读档：行动轴已有条目（%d）" % int(third_hud.get("turn_entries", -1)),
		int(third_hud.get("turn_entries", -1)) > 0)
	_check("暂停状态读档：技能栏已有按钮（%d）" % int(third_hud.get("skill_buttons", -1)),
		int(third_hud.get("skill_buttons", -1)) > 0)
	# 直接守「读档补刷」这个函数：把界面清空，再补一次必须回来
	third.hud.hero_portrait.configure("", "")
	third.hud.turn_order_bar.configure(null, null)
	_check("清空后行动轴为 0（%d）" % third.hud.turn_order_bar.entry_count(),
		third.hud.turn_order_bar.entry_count() == 0)
	third._refresh_hud_for_restored_state()
	await _frames(2)
	_check("补刷后行动轴恢复（%d）" % third.hud.turn_order_bar.entry_count(),
		third.hud.turn_order_bar.entry_count() > 0)
	_check("补刷后头像恢复（%s）" % str(third.hud.hero_portrait.portrait_path),
		third.hud.hero_portrait.has_portrait())
	third.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/slot_1.json" % _test_dir))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_test_dir))
	saver.queue_free()
	reloaded.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _hud_of(scene) -> Dictionary:
	var alive: int = 0
	if scene.scenario != null:
		for unit: UnitState in scene.scenario.units:
			if not unit.is_dead() and not unit.is_gone():
				alive += 1
	var portrait: bool = false
	var portrait_path: String = ""
	if scene.hud.hero_portrait != null:
		portrait = scene.hud.hero_portrait.has_portrait()
		portrait_path = str(scene.hud.hero_portrait.get("portrait_path"))
	var entries: int = -1
	if scene.hud.turn_order_bar != null:
		entries = scene.hud.turn_order_bar.entry_count()
	var skill_buttons: int = -1
	if scene.hud.skill_bar != null:
		skill_buttons = scene.hud.skill_bar.get_child_count()
	var info_children: int = -1
	if scene.hud.info_panel != null:
		info_children = scene.hud.info_panel.get_child_count()
	var round_label: String = ""
	if scene.hud.round_label != null:
		round_label = scene.hud.round_label.text
	var views: int = 0
	if scene.scenario != null:
		for unit: UnitState in scene.scenario.units:
			if scene.unit_views.view_of(unit.unit_id) != null:
				views += 1
	return {
		"portrait": portrait,
		"portrait_path": portrait_path,
		"turn_entries": entries,
		"skill_buttons": skill_buttons,
		"info_children": info_children,
		"round_label": round_label,
		"alive_units": alive,
		"views": views,
	}


## 一直泵帧直到当前行动者确定（auto_advance 的推进是异步的）
func _pump(scene, frames: int) -> void:
	for i: int in frames:
		if scene.session != null and scene.session.turn_manager.current_id() >= 0 \
				and scene.session.round_number() >= 1:
			await _frames(6)
			return
		await process_frame


func _start_battle(snapshot: Dictionary):
	BattleRequestClass.set_pending("fairy_village_01",
		"res://data/maps/fairy_village_01.json", [], snapshot)
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = true
	root.add_child(scene)
	return scene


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
