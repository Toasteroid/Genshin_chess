extends SceneTree
## 左下角角色技能面板：3 个阿廖莎技能、描述、点击信号、底部栏移除。
## 2026-12-27：皮肤层解耦——面板/行实际样式必须来自 BattleStyle（改前改后一致由样式金标对拍兜底）。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 左下角色技能面板 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	var actor: UnitState = scene.session.current_unit()
	_check("当前是阿廖莎", actor != null and actor.unit_id == 1)
	if actor != null:
		scene.hud.refresh_skill_bar(actor)
		await _frames(2)
		var panel: CharacterSkillPanel = scene.hud.character_skill_panel
		_check("场景建出角色技能面板", panel != null)
		_check("场景建出左侧技能按钮", scene.hud.character_skill_toggle != null)
		if panel != null:
			var panel_style: StyleBoxTexture = panel.get_theme_stylebox("panel") as StyleBoxTexture
			var want_panel: StyleBoxTexture = BattleStyleClass.character_panel_style()
			_check("面板底样式来自 BattleStyle 皮肤入口（九宫格装饰面板纹理/边距一致）",
				panel_style != null and want_panel != null and panel_style.texture != null
				and panel_style.texture == want_panel.texture
				and panel_style.texture_margin_left == want_panel.texture_margin_left
				and panel_style.texture_margin_top == want_panel.texture_margin_top)
			var row0: PanelContainer = panel.row_of(&"alyosha_aim")
			var row_style: StyleBox = row0.get_theme_stylebox("panel") if row0 != null else null
			var want_row: StyleBox = BattleStyleClass.character_row_style()
			_check("技能行样式来自 BattleStyle 皮肤入口（右上切角底板 bg/切角/内边距一致）",
				row_style != null and want_row != null and row_style.get_script() == want_row.get_script()
				and row_style.get("bg_color") == want_row.get("bg_color")
				and is_equal_approx(float(row_style.get("cut_size")), float(want_row.get("cut_size")))
				and is_equal_approx(row_style.content_margin_left, want_row.content_margin_left)
				and is_equal_approx(row_style.content_margin_top, want_row.content_margin_top))
			var entries: Array[SkillCatalog.Entry] = panel.visible_entries()
			_check("面板有 3 个角色技能（%d）" % entries.size(), entries.size() == 3)
			var ids: Array[StringName] = []
			var all_desc: bool = true
			for entry: SkillCatalog.Entry in entries:
				ids.append(entry.id)
				if entry.character_skill == null or entry.character_skill.description.is_empty():
					all_desc = false
			_check("包含起伏/地形/瞄准", ids.has(&"alyosha_aim")
				and ids.has(&"alyosha_terrain") and ids.has(&"alyosha_high_ground"))
			_check("三个技能都有描述", all_desc)
			_check("底部技能栏不再放角色技能", scene.hud.skill_bar.slot_of(&"alyosha_aim") == null)
			_check("意图层能从面板查到技能", scene.hud.entry_of_skill(&"alyosha_high_ground") != null)
			var seen: Array[StringName] = []
			panel.skill_pressed.connect(func(id: StringName) -> void: seen.append(id))
			var button: Button = panel.button_of(&"alyosha_high_ground")
			_check("有居高临下图标按钮", button != null)
			if button != null:
				button.pressed.emit()
				await _frames(4)
			_check("点图标发出技能信号", seen.has(&"alyosha_high_ground"))
			_check("点击后真正施放：阿廖莎进入飞行", actor.is_flying())
			var hg_entry: SkillCatalog.Entry = panel.entry_of(&"alyosha_high_ground")
			var hg_state: Dictionary = SkillCatalog.availability_of(
				hg_entry, actor, scene.scenario.main_weapon_of(actor.unit_id),
				scene.scenario.side_weapon_of(actor.unit_id), scene.scenario.units)
			_check("施放后立即进入冷却（%s）" % str(hg_state.get("reason", "")),
				not bool(hg_state.get("enabled", true)))
			var hg_button: Button = panel.button_of(&"alyosha_high_ground")
			_check("施放后按钮立即变暗", hg_button != null and hg_button.modulate.a < 0.9)
		# 切换按钮：默认收起，点击后展开到右侧
		var toggle: Button = scene.hud.character_skill_toggle
		var host: Control = scene.hud.character_skill_host
		_check("面板默认收起", host != null and not host.visible)
		if toggle != null:
			toggle.pressed.emit()
		_check("点击后展开", host != null and host.visible)
		if host != null and toggle != null:
			_check("展开方向在按钮右侧", host.get_global_rect().position.x > toggle.get_global_rect().end.x)
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
