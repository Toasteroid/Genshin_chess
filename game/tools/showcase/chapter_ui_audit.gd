extends SceneTree
## 真实章节战斗 UI 审计（headless）：逐章进入战斗、点开面板、选目标，列出 HUD 里仍是圆角/纯色
## StyleBoxFlat 的次级面板（按 节点名+类+样式+圆角 聚合），以及右侧多面板可见性与样式类别。
## 运行：godot --headless --path game -s res://tools/showcase/chapter_ui_audit.gd

const SCENE = "res://scenes/battle/battle.tscn"
const CHAPTERS: Array = [
	["vol1 妖精村", "fairy_village_01", 3],
	["vol2 贝特佳勒湖", "betegale_lake_01", 9],
	["vol3 军事演习", "fairy_village_trainground", 2],
]
const PANELS: Array = ["TurnOrderBar", "WaveBar", "BossHealthBars", "InfoPanel", "InfoToggle", "CharacterSkillPanelHost", "CharacterSkillToggle", "SkillBar", "CoverToggle", "BattleToast", "RoundLabel"]

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await process_frame

func _run() -> void:
	for row: Array in CHAPTERS:
		var label: String = str(row[0])
		var level: String = str(row[1])
		var skips: int = int(row[2])
		var scene = load(SCENE).instantiate()
		scene.pacing_enabled = false
		scene.enemy_aim_seconds = 0.0
		scene.auto_advance = false
		scene.level_id = level
		root.add_child(scene)
		await _frames(10)
		for i: int in skips:
			if scene.story_runner != null:
				scene.story_runner.skip_chapter()
				await _frames(2)
		if scene.has_method("_story_battle_start"):
			scene._story_battle_start()
			await _frames(8)
		if scene.has_method("_advance_until_player_turn") and scene.session != null and not scene.session.is_over():
			await scene._advance_until_player_turn()
			await _frames(4)
		print("==== ", label, " (", level, ") ====")
		var hud: Node = scene.get_node_or_null("BattleHUD")
		if hud == null:
			print("  [WARN] 无 BattleHUD")
			scene.queue_free()
			await _frames(2)
			continue
		# 点开真实入口：技能面板 + INFO 面板 + 掩体按钮
		if scene.hud != null:
			scene.hud._on_character_skill_toggle_pressed()
			if scene.hud.info_toggle != null:
				scene.hud.info_toggle.pressed.emit()
			if scene.hud.cover_button != null:
				scene.hud.cover_button.pressed.emit()
		await _frames(4)
		# 选一个敌方目标（真实选择态）→ 让 INFO 面板建出选中目标卡 + 开火预判卡
		var actor: UnitState = scene.session.current_unit() if scene.session != null else null
		var foe: UnitState = null
		if scene.scenario != null:
			for u: UnitState in scene.scenario.units:
				if u.side == UnitState.Side.ENEMY and not u.is_gone() and not u.is_scripted_idle():
					foe = u
					break
		if actor != null and foe != null and scene.selection != null:
			scene.selection.selected_unit_id = actor.unit_id
			scene.selection.mode = SelectionState.Mode.ATTACK_TARGET
			scene.selection.target_unit_id = foe.unit_id
			if scene.hud != null:
				scene.hud.refresh_info_panel()
			await _frames(2)
		print("  ACTOR_ID=", actor.unit_id if actor != null else -1, " TARGET_ID=", foe.unit_id if foe != null else -1)
		for pname: String in PANELS:
			var n: Node = _find_named(hud, pname)
			if n == null:
				continue
			var vis: String = str((n as CanvasItem).is_visible_in_tree()) if n is CanvasItem else "?"
			print("  PANEL ", pname, " type=", n.get_class(), " visible=", vis)
		var seen: Dictionary = {}
		_walk(hud, seen)
		var keys: Array = seen.keys()
		keys.sort()
		for k: String in keys:
			print("  FLAT ", k, " x", seen[k])
		scene.queue_free()
		await _frames(3)
	quit(0)

func _find_named(rootn: Node, name: String) -> Node:
	if rootn.name == name:
		return rootn
	for c: Node in rootn.get_children():
		var f: Node = _find_named(c, name)
		if f != null:
			return f
	return null

func _walk(n: Node, seen: Dictionary) -> void:
	if n is Control:
		var ctrl: Control = n as Control
		var types: Array = []
		if n is Panel or n is PanelContainer:
			types.append("panel")
		if n is Button:
			types.append("normal")
			types.append("hover")
			types.append("pressed")
		var nm: String = str(ctrl.name)
		if nm.begins_with("@"):
			nm = str(ctrl.get_parent().name) + "/" + ctrl.get_class()
		for sk: String in types:
			var sb: StyleBox = ctrl.get_theme_stylebox(sk)
			if sb is StyleBoxFlat:
				var f: StyleBoxFlat = sb as StyleBoxFlat
				var r: int = f.corner_radius_top_left
				if f.bg_color.a > 0.01 or f.border_width_left > 0:
					var key: String = "%s [%s.%s] r=%d bg_a=%.2f border=%d" % [nm, ctrl.get_class(), sk, r, f.bg_color.a, f.border_width_left]
					seen[key] = int(seen.get(key, 0)) + 1
	for c: Node in n.get_children():
		_walk(c, seen)
