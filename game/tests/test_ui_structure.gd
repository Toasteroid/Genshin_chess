extends SceneTree
## S0 护栏①：**UI 结构不变量**（用户 2026-11-24 报「悔棋按钮没了」那类问题的护栏）。
##
## 守的是「结构契约」，不是某个现象：
##   · HUD 部件齐全且在树里；
##   · 技能栏只由 SkillSlot 组成，id 唯一、都有条目；
##   · 外部挂件（悔棋按钮）在技能栏里、在末尾、重建后仍在；
##   · 重建不留下「待删除」残留；
##   · 回合开始时 HUD 文本/面板有内容。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== UI 结构不变量 ===")
	var scene = await _spawn()
	_test_hud_parts(scene)
	_test_skill_slots(scene)
	_test_undo_widget(scene)
	await _test_rebuild(scene)
	_test_hud_content(scene)
	_test_combo_hold_is_announced(scene)
	_finish()


func _finish() -> void:
	for scene in _scenes:
		if is_instance_valid(scene):
			scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _spawn():
	var packed: PackedScene = load(SCENE_PATH)
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	await scene._advance_until_player_turn()
	return scene


func _test_hud_parts(scene) -> void:
	var hud: BattleHud = scene.hud
	_check("HUD 对象存在", hud != null)
	if hud == null:
		return
	_check("头像框存在", hud.hero_portrait != null and hud.hero_portrait.is_inside_tree())
	_check("血量/意志条存在", hud.vitals_bars != null and hud.vitals_bars.is_inside_tree())
	_check("顶部信息栏存在", hud.top_bar != null and hud.top_bar.is_inside_tree())
	_check("角色信息面板存在", hud.info_panel != null and hud.info_panel.is_inside_tree())
	_check("行动轴存在", hud.turn_order_bar != null and hud.turn_order_bar.is_inside_tree())
	_check("回合横幅存在", hud.turn_banner != null and hud.turn_banner.is_inside_tree())
	_check("技能栏存在", hud.skill_bar != null and hud.skill_bar.is_inside_tree())
	_check("特效层存在且是 Node2D", hud.fx is Node2D and hud.fx.is_inside_tree())
	_check("HUD 文本节点存在", scene.hud_label != null and scene.hud_label.is_inside_tree())


func _test_skill_slots(scene) -> void:
	var bar: SkillBar = scene.skill_bar
	# 现在所有角色都装备绷带（用户 2026-11-24 要求），所以槽位 = 通用 11 + 该单位被授予的技能数
	var registry: EquipmentRegistry = scene.scenario.equipment_registry()
	var actor: UnitState = scene.session.current_unit()
	var expected: int = 11
	if registry != null and actor != null:
		expected += SkillCatalog.granted_entries(actor, registry).size()
	_check("技能栏槽位 = 通用 11 + 授予 %d（实际 %d）" % [expected - 11, _slot_count(bar)],
		_slot_count(bar) == expected)
	var ids: Dictionary = {}
	var all_have_entry: bool = true
	var all_have_tooltip: bool = true
	for child: Node in bar.get_children():
		if not (child is SkillSlot):
			continue
		var slot: SkillSlot = child as SkillSlot
		if slot.entry == null:
			all_have_entry = false
		if slot.tooltip_text.is_empty():
			all_have_tooltip = false
		ids[slot.entry_id] = true
	_check("每个技能槽都有条目对象", all_have_entry)
	_check("每个技能槽都有提示文字", all_have_tooltip)
	_check("技能槽 id 唯一（实际 %d 个）" % ids.size(), ids.size() == _slot_count(bar))
	_check("技能栏里没有「待删除」残留", _queued_count(bar) == 0)


func _test_undo_widget(scene) -> void:
	var bar: SkillBar = scene.skill_bar
	var undo = scene.undo_button
	_check("悔棋按钮存在于场景", undo != null)
	if undo == null:
		return
	_check("悔棋按钮挂在技能栏里", undo.get_parent() == bar)
	_check("悔棋按钮在技能栏末尾", bar.get_children().back() == undo)
	_check("悔棋按钮可见", undo.visible)
	_check("悔棋按钮名字稳定（测试与文档都靠它）", undo.name == "UndoButton")


func _test_rebuild(scene) -> void:
	# 切角色时授予技能集合会变 -> 技能栏重建（真实路径）
	var fake: SkillCatalog.Entry = SkillCatalog.Entry.new()
	fake.id = &"__structure_probe__"
	fake.label = "结构探针"
	fake.implemented = true
	fake.granted = true
	fake.kind = &"heal"
	var granted: Array[SkillCatalog.Entry] = [fake]
	scene.skill_bar.build(granted)
	await process_frame
	await process_frame
	_check("重建后槽位 = 11 + 探针 1（实际 %d）" % _slot_count(scene.skill_bar),
		_slot_count(scene.skill_bar) == 12)
	_check("重建后无待删除残留", _queued_count(scene.skill_bar) == 0)
	_check("重建后悔棋按钮仍在树里",
		is_instance_valid(scene.undo_button) and scene.undo_button.is_inside_tree())
	_check("重建后悔棋按钮仍在末尾",
		scene.skill_bar.get_children().back() == scene.undo_button)
	# 复原成通用技能栏（避免影响后续断言/其它用例）
	scene.skill_bar.build()
	await process_frame
	await process_frame
	_check("再重建回通用 11 个（实际 %d）" % _slot_count(scene.skill_bar),
		_slot_count(scene.skill_bar) == 11)


func _test_hud_content(scene) -> void:
	_check("HUD 文本非空（%s）" % scene.hud_label.text.substr(0, 24),
		not scene.hud_label.text.is_empty())
	_check("HUD 文本说明了当前是谁的回合", scene.hud_label.text.contains("回合"))
	# 这两个面板都是 `_draw` 自绘 + 查询 API（不靠子节点），所以断言查询结果
	_check("行动轴有内容（%d 个条目）" % scene.turn_order_bar.entry_count(),
		scene.turn_order_bar.entry_count() > 0)
	_check("信息面板有内容（%d 行）" % scene.info_panel.lines().size(),
		scene.info_panel.lines().size() > 0)
	_check("信息面板有标题（%s）" % scene.info_panel.title_text(),
		not scene.info_panel.title_text().is_empty())
	_check("飘字数量不超过上限（%d/24）" % scene.hud.float_text.text_count(),
		scene.hud.float_text.text_count() <= FloatTextLayer.MAX_TEXTS)


# ---------------------------------------------------------------- AP 耗尽但欠连击：必须说清（用户第三次报）
## 这是「AP 耗尽后不结束回合」的唯一正解：R-10 连击欠账会让回合保持开启，
## 但玩家必须能看到「为什么还没结束 / 我还能做什么」。
func _test_combo_hold_is_announced(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	_check("有当前行动者", actor != null)
	if actor == null:
		return
	actor.set_ap(0)
	actor.grant_combo_shot()
	scene.presenter.begin_player_turn(actor)
	var text: String = scene.hud_label.text
	_check("AP 耗尽 + 欠连击时，HUD 说明「AP 已耗尽」（实际：%s）" % text.substr(0, 46),
		text.contains("AP 已耗尽"))
	_check("AP 耗尽 + 欠连击时，HUD 说明「还有一次连击机会」",
		text.contains("连击"))
	_check("AP 耗尽 + 欠连击时，HUD 说明可以点「结束回合」放弃",
		text.contains("结束回合"))
	actor.clear_combo_shots()


func _slot_count(bar: Node) -> int:
	var n: int = 0
	for child: Node in bar.get_children():
		if child is SkillSlot and not child.is_queued_for_deletion():
			n += 1
	return n


func _queued_count(bar: Node) -> int:
	var n: int = 0
	for child: Node in bar.get_children():
		if child.is_queued_for_deletion():
			n += 1
	return n


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
