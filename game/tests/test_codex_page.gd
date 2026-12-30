extends SceneTree
## 图鉴页：动态数据、左侧书脊、固定立绘区、右侧正面矩形卷宗、技能展开、敌人血霜、真实点击。

const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 图鉴页 ===")
	var page = load("res://scenes/ui/codex.tscn").instantiate()
	get_root().add_child(page)
	await _frames(3)
	var tabs: Dictionary = page.tabs()
	var characters: Array = tabs.get("characters", []) as Array
	var npcs: Array = tabs.get("npcs", []) as Array
	var enemies: Array = tabs.get("enemies", []) as Array
	_check("角色条目 2（%d）" % characters.size(), characters.size() == 2)
	_check("NPC 条目 8（%d）" % npcs.size(), npcs.size() == 8)
	_check("敌人条目 17（%d）" % enemies.size(), enemies.size() == 17)
	var vol5_enemies: Array[String] = ["fatui_psychics", "fatui_psychics_marshal", "fatui_commander", "fatui_commissar",
		"fatui_meteorology", "fatui_houndtrainer", "fatui_husky", "fatui_biochemicals", "Vesna_alter"]
	var vol5_missing: Array[String] = []
	for eid: String in vol5_enemies:
		if _find_summary(enemies, eid).is_empty():
			vol5_missing.append(eid)
	_check("第五章 9 个敌人全部进入图鉴（缺 %s）" % str(vol5_missing), vol5_missing.is_empty())
	_check("旧 data/codex 清单与文档 NPC 清单已退役",
		not FileAccess.file_exists("res://data/codex/codex.json")
		and not FileAccess.file_exists("res://data/codex/npc_docs.json")
		and DirAccess.open("res://data/codex") == null)
	_check("旧文档 NPC 已进入正式 NPC 页", _find_summary(npcs, "yevgeniya").size() > 0
		and _find_summary(npcs, "jeremia").size() > 0
		and _find_summary(npcs, "semion").size() > 0)
	_check("敌人页补入四个第三卷敌人", _find_summary(enemies, "fatui_ghost").size() > 0
		and _find_summary(enemies, "fatui_mutant").size() > 0
		and _find_summary(enemies, "fatui_blizzard_artillery").size() > 0
		and _find_summary(enemies, "fatui_towerguard").size() > 0)
	var placeholder_hits: Array[String] = []
	for id: String in ["fae_survivor", "training_dummy", "layla", "linnea", "nicole", "sandrone"]:
		for entries: Array in [characters, npcs, enemies]:
			if not _find_summary(entries, id).is_empty():
				placeholder_hits.append(id)
	_check("占位/技术单位不进图鉴（异常 %s）" % str(placeholder_hits), placeholder_hits.is_empty())
	# 2026-12-27：头像存在性校验从逻辑层 CodexCatalog 迁到表现层（CodexRoster.missing_avatar_entries）
	var real_missing: Array[String] = CodexRoster.missing_avatar_entries(tabs)
	_check("图鉴全部单位头像存在（缺失 %s）" % str(real_missing), real_missing.is_empty())
	var broken_tabs: Dictionary = {
		"characters": [{"id": "fake_missing", "avatar": "没有这张图_xyz"}, {"id": "fake_empty", "avatar": ""}],
		"npcs": [],
		"enemies": [],
	}
	var missing: Array[String] = CodexRoster.missing_avatar_entries(broken_tabs)
	_check("头像缺失/空 avatar 会被 CodexRoster 报出（%s）" % str(missing),
		missing.size() == 2 and missing[0].contains("fake_missing") and missing[1].contains("fake_empty"))

	# 数据面来源：每个条目都能回到单位 JSON，且技能已展开为字典，长字段原样带入。
	var data_ok: bool = true
	for tab_id: String in ["characters", "npcs", "enemies"]:
		for summary: Dictionary in (tabs.get(tab_id, []) as Array):
			var id: String = str(summary.get("id", ""))
			var path: String = "res://data/units/" + id + ".json"
			if not FileAccess.file_exists(path):
				data_ok = false
				continue
			var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not (raw is Dictionary) or not ((raw as Dictionary).get("codex", null) is Dictionary):
				data_ok = false
				continue
			if str(summary.get("display_name", "")).is_empty():
				data_ok = false
			for raw_skill: Variant in (summary.get("skills", []) as Array):
				if not (raw_skill is Dictionary) or str((raw_skill as Dictionary).get("id", "")).is_empty() \
						or str((raw_skill as Dictionary).get("name", "")).is_empty():
					data_ok = false
	_check("图鉴全部来自带 codex 块的单位 JSON，技能展开为完整字典", data_ok)
	var charm: Dictionary = _skill_in(characters, "vodyanitsa", "vodyanitsa_charm")
	_check("技能长字段随数据带入图鉴（long_description + lines）",
		not str(charm.get("long_description", "")).is_empty()
		and (charm.get("lines", []) as Array).size() >= 1)
	var catalog_src: String = FileAccess.get_file_as_string("res://scripts/systems/campaign/codex_catalog.gd")
	_check("图鉴装配只扫描 data/units，不读旧清单", catalog_src.contains("res://data/units/")
		and not catalog_src.contains("FileAccess.get_file_as_string(\"res://data/codex")
		and not catalog_src.contains("preload(\"res://data/codex"))

	# 初始画面与几何：正面矩形右侧框、固定立绘区、720/750 等设计尺寸。
	_check("初始在角色页并选中首位角色", page.current_tab() == "characters"
		and page.selected_unit_id() == "vodyanitsa")
	_check("初始中文名来自 codex.display_name（%s）" % _dossier_name(page), _dossier_name(page) == "沃雅妮莎")
	_check("画布页签为 1728×920", page.sheet_node().size == Vector2(1728.0, 920.0))
	_check("舞台使用 U61b 正面框，固定立绘区 560×480 位于本地 (95,135)",
		_tex_path(page.stage_node().stage_frame().texture).ends_with("ui_codex_stage.png")
		and page.stage_node().fixed_art_region().position == Vector2(95.0, 135.0)
		and page.stage_node().fixed_art_region().size == Vector2(560.0, 480.0))
	_check("右侧卷宗使用 U62 正面矩形框，内容区 560×620",
		_tex_path(page.dossier_node().frame_node().texture).ends_with("ui_codex_dossier.png")
		and page.dossier_node().scroll_node().size == Vector2(560.0, 620.0))
	_check("卷宗滚动条在框内、与右框平行",
		page.dossier_node().scroll_bar_node().position.x > page.dossier_node().scroll_node().position.x
		and page.dossier_node().scroll_bar_node().position.x + page.dossier_node().scroll_bar_node().size.x \
			<= page.dossier_node().FRAME_SIZE.x
		and page.dossier_node().scroll_bar_node().size.y > 500.0)
	_check("技能条使用 U63 正面矩形条框，共 3 条", page.dossier_node().skill_rows().size() == 3
		and _row_bg_path(page, "vodyanitsa_charm").ends_with("ui_codex_skill_row.png"))
	_check("技能条描述完整落在 140 高条框内",
		_rows_content_inside(page.dossier_node().skill_rows()))
	var arrow_center_ok: bool = true
	for row: Control in page.dossier_node().skill_rows():
		var arrow: Button = (row as CodexSkillRow).arrow_button()
		var background: TextureRect = (row as CodexSkillRow).row_background()
		if absf(arrow.get_global_rect().get_center().y - background.get_global_rect().get_center().y) > 1.0:
			arrow_center_ok = false
	_check("每个技能条的展开箭头位于条框垂直中心", arrow_center_ok)
	_check("底部头像索引为 2 个圆形 token，选中态使用 U58",
		page.roster_node().token_buttons().size() == 2
		and _ring_path(page, "vodyanitsa").ends_with("ui_codex_token_selected.png")
		and _ring_path(page, "vesna").ends_with("ui_codex_token_normal.png"))
	_check("角色页初始没有敌人血霜", page.blood_frost_strength() < 0.05)

	# 真实点击头像：选中态、中文名、卷宗全部替换。
	await _click_control(page.roster_node().token_button("vesna"))
	_check("点击薇斯纳头像后选中并替换卷宗", page.selected_unit_id() == "vesna"
		and _dossier_name(page) == "薇斯纳"
		and _ring_path(page, "vesna").ends_with("ui_codex_token_selected.png")
		and _ring_path(page, "vodyanitsa").ends_with("ui_codex_token_normal.png"))
	_check("薇斯纳立绘从角色立绘目录读取", page.stage_node().has_art()
		and _art_path(page.stage_node().art_texture_node().texture).ends_with("Vesna-strike.png"))

	# 真实点击 NPC 页签：旧文档 NPC 拥有正式数据、立绘与大招图标。
	await _click_control(page.tab_button("npcs"))
	await _wait(0.4)
	_check("点击 NPC 页签切页、标题与页签色同步", page.current_tab() == "npcs"
		and page.tab_label("npcs").text == "NPC"
		and page.tab_label("npcs").get_theme_font_size("font_size") == 38
		and page.tab_label("characters").get_theme_font_size("font_size") == 28)
	_check("NPC 页没有角色页的血霜", page.blood_frost_strength() < 0.05)
	await _click_control(page.roster_node().token_button("yevgeniya"))
	_check("叶甫格尼雅来自正式单位数据，中文名与立绘正确", page.selected_unit_id() == "yevgeniya"
		and _dossier_name(page) == "叶甫格尼雅·萨拉耶夫九世"
		and _art_path(page.stage_node().art_texture_node().texture).ends_with("npc_Yevgeniya_Shalaev_IX.png"))
	_check("叶甫格尼雅三个技能行与图标已显示", page.dossier_node().skill_rows().size() == 3
		and _row_has_icon(page, "yevgeniya_rob")
		and not page.dossier_node().skill_row("yevgeniya_rob").is_queued_for_deletion())
	_check("叶甫格尼雅已补齐武器与小人，可切换模型", page.stage_node().has_pawn()
		and not page.mode_button("model").disabled)

	# 真实点击敌人页签：血霜蔓延、敌人框与立绘、NO SKILL。
	await _click_control(page.tab_button("enemies"))
	await _wait(0.45)
	_check("点击敌人页签后血霜强度到位", page.current_tab() == "enemies"
		and page.blood_frost_strength() > 0.9)
	var blood: Control = page.blood_frost_overlay()
	_check("血霜只叠在霜层：draw_trim=false / draw_frost=true / 用 shader",
		not bool(blood.get("draw_trim")) and bool(blood.get("draw_frost"))
		and blood.material is ShaderMaterial
		and (blood.material as ShaderMaterial).get_shader_parameter("strength") != null)
	_check("血霜 overlay 是页面最上层装饰", page.blood_frost_overlay().get_index() == page.get_child_count() - 1)
	await _click_control(page.roster_node().token_button("fatui_line_infantry"))
	_check("愚人众线列军显示 NO SKILL 而不是伪造技能条", page.selected_unit_id() == "fatui_line_infantry"
		and page.dossier_node().skill_rows().is_empty()
		and page.dossier_node().no_skill_label() != null
		and page.dossier_node().no_skill_label().text == "NO SKILL")
	_check("敌人框使用敌人页立绘目录", page.stage_node().has_art()
		and _art_path(page.stage_node().art_texture_node().texture).ends_with("enemy/fatui_line_infantry.png"))

	# 回到角色页：血霜退去；技能展开抽屉和收起；一枚箭头只控制自己。
	await _click_control(page.tab_button("characters"))
	await _wait(0.45)
	_check("切回角色页后血霜退去", page.blood_frost_strength() < 0.05)
	await _click_control(page.roster_node().token_button("vodyanitsa"))
	var first_row: CodexSkillRow = page.dossier_node().skill_row("vodyanitsa_charm") as CodexSkillRow
	_check("技能详情默认收起", first_row != null and first_row.drawer_node() == null)
	await _click_control(first_row.arrow_button())
	await _frames(2)
	var expanded: CodexSkillRow = page.dossier_node().skill_row("vodyanitsa_charm") as CodexSkillRow
	var drawer: PanelContainer = expanded.drawer_node()
	_check("点击箭头后在该条下方展开同宽详情抽屉", drawer != null
		and expanded.arrow_label().text == "▲"
		and is_equal_approx(drawer.custom_minimum_size.x, 560.0)
		and page.dossier_node().expanded_skill_id() == "vodyanitsa_charm")
	_check("抽屉包含完整描述、长简介与台词",
		drawer != null and _has_label_containing(drawer, "潮声在夜色中漫过甲板")
		and _has_label_containing(drawer, "她唱歌。她的歌是海妖冲锋的号角")
		and _has_label_containing(drawer, "控制全场 1~3 名敌人"))
	await _click_control(page.dossier_node().skill_row("vodyanitsa_charm").arrow_button())
	_check("再次点击同一箭头收起详情", page.dossier_node().expanded_skill_id().is_empty()
		and page.dossier_node().skill_row("vodyanitsa_charm").drawer_node() == null)
	await _click_control(page.dossier_node().skill_row("vodyanitsa_coronation").arrow_button())
	await _frames(2)
	_check("展开另一条时只保留这一条的抽屉",
		page.dossier_node().expanded_skill_id() == "vodyanitsa_coronation"
		and page.dossier_node().skill_row("vodyanitsa_coronation").drawer_node() != null
		and page.dossier_node().skill_row("vodyanitsa_charm").drawer_node() == null)
	await _click_control(page.dossier_node().skill_row("vodyanitsa_coronation").arrow_button())

	# 真实点击视图切换：霜融过渡后模型层出现，旋转按钮真实点击生效。
	await _click_control(page.mode_button("model"))
	await _wait(0.42)
	var preview: PawnPreview = page.stage_node().pawn_preview()
	_check("点击模型后模型层可见、模型旋转按钮出现", page.view_mode() == "model"
		and preview != null and page.stage_node().model_holder().visible
		and not page.stage_node().fixed_art_region().visible
		and page.stage_node().rotate_button().visible)
	if preview != null:
		var before: String = preview.facing()
		await _click_control(page.stage_node().rotate_button())
		_check("真实点击旋转按钮改变小人朝向（%s → %s）" % [before, preview.facing()],
			preview.facing() != before)
	await _click_control(page.mode_button("art"))
	await _wait(0.42)
	_check("点击立绘后回到立绘层", page.view_mode() == "art"
		and page.stage_node().fixed_art_region().visible
		and not page.stage_node().model_holder().visible)

	# 每条数据真实点击可达：页签 + 头像索引；同时核对立绘、技能行与描述不越框。
	var click_failures: Array[String] = []
	for tab_click: String in ["characters", "npcs", "enemies"]:
		await _click_control(page.tab_button(tab_click))
		await _frames(1)
		for summary: Dictionary in (page.tabs().get(tab_click, []) as Array):
			var unit_id: String = str(summary.get("id", ""))
			var token: Button = page.roster_node().token_button(unit_id)
			if token == null:
				click_failures.append(unit_id + ":no-token")
				continue
			await _click_control(token)
			if page.selected_unit_id() != unit_id \
					or _dossier_name(page) != str(summary.get("display_name", "")):
				click_failures.append(unit_id + ":select")
			if not page.stage_node().has_art():
				click_failures.append(unit_id + ":art")
			if not _rows_content_inside(page.dossier_node().skill_rows()):
				click_failures.append(unit_id + ":overflow")
			var skill_count: int = (summary.get("skills", []) as Array).size()
			if skill_count > 0 and page.dossier_node().skill_rows().size() != skill_count:
				click_failures.append(unit_id + ":rows")
			if skill_count == 0 and (page.dossier_node().no_skill_label() == null
					or page.dossier_node().no_skill_label().text != "NO SKILL"):
				click_failures.append(unit_id + ":no-skill")
	_check("所有 18 个条目都能真实点击进入且内容完整（异常 %s）" % str(click_failures),
		click_failures.is_empty())

	var home: Dictionary = ConfigLoader.read_json("res://data/ui/home.json")
	var codex_button_enabled: bool = false
	for button: Dictionary in (home.get("buttons", []) as Array):
		if str(button.get("id", "")) == "codex":
			codex_button_enabled = bool(button.get("enabled", false))
	_check("主页图鉴按钮已启用且指向图鉴场景", codex_button_enabled
		and str(home.get("codex_scene", "")) == "res://scenes/ui/codex.tscn")
	var stage_src: String = FileAccess.get_file_as_string("res://scripts/ui/codex_stage.gd")
	var dossier_src: String = FileAccess.get_file_as_string("res://scripts/ui/codex_dossier.gd")
	var row_src: String = FileAccess.get_file_as_string("res://scripts/ui/codex_skill_row.gd")
	_check("右侧不再引用旧 select_pawns_frame / 斜切 route_button",
		not dossier_src.contains("select_pawns_frame") and not dossier_src.contains("route_button")
		and not row_src.contains("select_pawns_frame") and not row_src.contains("route_button")
		and not stage_src.contains("select_pawns_frame"))

	# 最后走真实返回按钮。
	await _click_control(page.back_button())
	await _frames(3)
	_check("点击返回主页切到主页场景",
		current_scene != null and current_scene.scene_file_path == "res://scenes/ui/home.tscn")
	if page != null and is_instance_valid(page):
		page.queue_free()
	await _frames(1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _skill_in(entries: Array, unit_id: String, skill_id: String) -> Dictionary:
	var summary: Dictionary = _find_summary(entries, unit_id)
	for raw_skill: Variant in (summary.get("skills", []) as Array):
		if raw_skill is Dictionary and str((raw_skill as Dictionary).get("id", "")) == skill_id:
			return raw_skill as Dictionary
	return {}


func _find_summary(entries: Array, unit_id: String) -> Dictionary:
	for entry: Variant in entries:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == unit_id:
			return entry as Dictionary
	return {}


func _dossier_name(page) -> String:
	var label: Label = page.dossier_node().header_name_label()
	return label.text if label != null else ""


func _row_bg_path(page, skill_id: String) -> String:
	var row: CodexSkillRow = page.dossier_node().skill_row(skill_id) as CodexSkillRow
	return _tex_path(row.row_background().texture) if row != null else ""


func _row_has_icon(page, skill_id: String) -> bool:
	var row: CodexSkillRow = page.dossier_node().skill_row(skill_id) as CodexSkillRow
	if row == null:
		return false
	var icon_source: Node = row.icon_frame()
	for child: Node in icon_source.get_children():
		if child is TextureRect and (child as TextureRect).texture != null:
			return true
	return false


func _rows_content_inside(rows: Array[Control]) -> bool:
	for raw_row: Control in rows:
		var row: CodexSkillRow = raw_row as CodexSkillRow
		if row == null:
			continue
		var background: TextureRect = row.row_background()
		var description: Label = row.description_label()
		if background == null or description == null:
			return false
		if description.get_global_rect().end.y > background.get_global_rect().end.y + 0.5:
			return false
		if description.get_global_rect().end.x > background.get_global_rect().end.x + 0.5:
			return false
	return true


func _ring_path(page, unit_id: String) -> String:
	var button: Button = page.roster_node().token_button(unit_id)
	if button == null:
		return ""
	var ring: TextureRect = button.get_node("TokenRing") as TextureRect
	return _tex_path(ring.texture) if ring != null else ""


func _art_path(texture: Texture2D) -> String:
	return _tex_path(texture)


func _tex_path(texture: Texture2D) -> String:
	if texture == null:
		return ""
	if texture is AtlasTexture:
		return (texture as AtlasTexture).atlas.resource_path if (texture as AtlasTexture).atlas != null else ""
	return texture.resource_path


func _has_label_containing(node: Node, needle: String) -> bool:
	for child: Node in node.get_children():
		if child is Label and (child as Label).text.contains(needle):
			return true
		if _has_label_containing(child, needle):
			return true
	return false


func _click_control(control: Control) -> void:
	if control == null:
		return
	await _frames(2)
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
		await process_frame
	await _frames(4)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
