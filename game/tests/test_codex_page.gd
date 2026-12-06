extends SceneTree
## 图鉴页：角色/NPC 两页签、卡片、详情、技能；无出击/武器选择。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 图鉴页 ===")
	var page = load("res://scenes/ui/codex.tscn").instantiate()
	get_root().add_child(page)
	await _frames(3)
	var tabs: Dictionary = page._tabs
	var characters: Array = tabs.get("characters", []) as Array
	var npcs: Array = tabs.get("npcs", []) as Array
	var enemies: Array = tabs.get("enemies", []) as Array
	_check("角色条目 2（%d）" % characters.size(), characters.size() == 2)
	_check("NPC 条目 8（%d）" % npcs.size(), npcs.size() == 8)
	_check("敌人条目 4（%d）" % enemies.size(), enemies.size() == 4)
	_check("初始在角色页", page._current_tab == "characters")
	_check("角色卡片已生成（%d）" % page._grid.get_child_count(), page._grid.get_child_count() >= 2)
	_check("详情已显示", page._detail.get_child_count() > 0)

	# 角色详情含技能
	var skill_texts: Array[String] = []
	for child: Node in page._detail.get_children():
		if child is Label:
			skill_texts.append((child as Label).text)
	_check("角色详情含技能条目", skill_texts.has("技能"))

	page._switch_tab("npcs")
	await _frames(3)
	_check("切到 NPC 页", page._current_tab == "npcs")
	_check("NPC 卡片已生成（%d）" % page._grid.get_child_count(), page._grid.get_child_count() >= 8)
	_check("NPC 详情已显示", page._detail.get_child_count() > 0)
	# NPC 技能图标（有素材的文档 NPC）
	var icon_ok: int = 0
	for id: String in ["jeremia", "maxim", "semion", "yevgeniya", "anisya"]:
		var summary: Dictionary = _find_summary(npcs, id)
		for skill: Dictionary in (summary.get("skills", []) as Array):
			if str(skill.get("icon", "")).begins_with("res://") and ResourceLoader.exists(str(skill.get("icon", ""))):
				icon_ok += 1
	_check("文档 NPC 技能图标已接入（%d 个）" % icon_ok, icon_ok >= 15)
	# 选一个文档 NPC（马克西姆）
	page._select_unit("maxim")
	await _frames(2)
	_check("马克西姆有技能", _has_skill_text(page._detail, "撬棍打击"))
	page._switch_tab("enemies")
	await _frames(3)
	_check("切到敌人页", page._current_tab == "enemies")
	_check("敌人卡片已生成（%d）" % page._grid.get_child_count(), page._grid.get_child_count() >= 4)
	_check("敌人页不含 NPC 马克西姆", _find_summary(page._tabs.get("enemies", []) as Array, "maxim").is_empty())
	_check("NPC 页不含敌人", _find_summary(page._tabs.get("npcs", []) as Array, "fatui_guerrilla").is_empty())
	_check("敌人页无出击按钮", not _has_button(page, "出击"))
	_check("角色页无武器选择", not _has_option(page, "主武器"))
	_check("卡片不显示出战出生位置", not _has_label_text(page._grid, "出生"))
	# 角色页小人旋转
	page._switch_tab("characters")
	await _frames(2)
	page._select_unit("vodyanitsa")
	await _frames(2)
	var preview: PawnPreview = _find_preview(page._grid)
	var rotate: Button = _find_rotate(page._grid)
	_check("角色页有小人预览", preview != null)
	_check("角色页有旋转按钮", rotate != null)
	if preview != null and rotate != null:
		var before: String = preview.facing()
		rotate.pressed.emit()
		await _frames(1)
		_check("旋转按钮生效（%s → %s）" % [before, preview.facing()], preview.facing() != before)
	var home: Dictionary = ConfigLoader.read_json("res://data/ui/home.json")
	var codex_button_enabled: bool = false
	for button: Dictionary in (home.get("buttons", []) as Array):
		if str(button.get("id", "")) == "codex":
			codex_button_enabled = bool(button.get("enabled", false))
	_check("主页图鉴按钮已启用", codex_button_enabled)
	_check("主页图鉴入口指向图鉴场景",
		str(home.get("codex_scene", "")) == "res://scenes/ui/codex.tscn")

	# 每条目的技能都必须是字典（单位 JSON 的 skills 是 id 字符串，进图鉴前必须展开）
	var bad_skill_entries: Array = []
	for tab_id: String in ["characters", "npcs", "enemies"]:
		for summary: Dictionary in (page._tabs.get(tab_id, []) as Array):
			for raw_skill: Variant in (summary.get("skills", []) as Array):
				if not (raw_skill is Dictionary):
					bad_skill_entries.append("%s/%s:%s" % [tab_id, str(summary.get("id", "")), str(raw_skill)])
	_check("所有图鉴条目的技能都已展开成字典（异常 %s）" % str(bad_skill_entries),
		bad_skill_entries.is_empty())
	# 每个条目都能填出详情（真机曾在 fill_detail 里崩过）
	var detail_failures: Array = []
	for tab_id2: String in ["characters", "npcs", "enemies"]:
		page._switch_tab(tab_id2)
		await _frames(1)
		for summary2: Dictionary in (page._tabs.get(tab_id2, []) as Array):
			var entry_id: String = str(summary2.get("id", ""))
			page._select_unit(entry_id)
			await _frames(1)
			if page._detail.get_child_count() == 0:
				detail_failures.append("%s/%s" % [tab_id2, entry_id])
	_check("每个图鉴条目都能填出详情（异常 %s）" % str(detail_failures), detail_failures.is_empty())

	# 显示字段必须在数据里（AGENTS §12.1 内容私用；代码里不许有 name_en/avatar 兜底表）
	var missing_name: Array[String] = []
	var missing_avatar: Array[String] = []
	for tab_id3: String in ["characters", "npcs", "enemies"]:
		for summary3: Dictionary in (page._tabs.get(tab_id3, []) as Array):
			var entry_id3: String = str(summary3.get("id", ""))
			var unit_path: String = "res://data/units/" + entry_id3 + ".json"
			if not FileAccess.file_exists(unit_path):
				continue   # 只有文档的 NPC 走 data/codex/npc_docs.json
			var unit: Variant = JSON.parse_string(FileAccess.get_file_as_string(unit_path))
			if not (unit is Dictionary):
				missing_name.append(entry_id3 + "(JSON)")
				continue
			if str((unit as Dictionary).get("name_en", "")).strip_edges().is_empty():
				missing_name.append(entry_id3)
			var avatar_key: String = str((unit as Dictionary).get("avatar", ""))
			if avatar_key.is_empty() or not ResourceLoader.exists(
					"res://assets/ui/avatar/avatar_circle/" + avatar_key + ".png"):
				missing_avatar.append("%s:%s" % [entry_id3, avatar_key])
	_check("单位数据都有 name_en（缺 %s）" % str(missing_name), missing_name.is_empty())
	_check("单位数据都有可用头像（异常 %s）" % str(missing_avatar), missing_avatar.is_empty())
	var catalog_src: String = FileAccess.get_file_as_string("res://scripts/systems/campaign/codex_catalog.gd")
	_check("图鉴装配里没有硬编码兜底表", not catalog_src.contains("FALLBACK"))
	page.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _has_skill_text(node: Node, needle: String) -> bool:
	for child: Node in node.get_children():
		if child is Label and (child as Label).text.contains(needle):
			return true
		if _has_skill_text(child, needle):
			return true
	return false


func _has_button(node: Node, text: String) -> bool:
	for child: Node in node.get_children():
		if child is Button and (child as Button).text == text:
			return true
		if _has_button(child, text):
			return true
	return false


func _find_summary(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if str(entry.get("id", "")) == id:
			return entry
	return {}


func _find_preview(node: Node) -> PawnPreview:
	for child: Node in node.get_children():
		if child is PawnPreview:
			return child as PawnPreview
		var found: PawnPreview = _find_preview(child)
		if found != null:
			return found
	return null


func _find_rotate(node: Node) -> Button:
	for child: Node in node.get_children():
		if child is Button and (child as Button).text == "↻":
			return child as Button
		var found: Button = _find_rotate(child)
		if found != null:
			return found
	return null


func _has_label_text(node: Node, needle: String) -> bool:
	for child: Node in node.get_children():
		if child is Label and (child as Label).text.contains(needle):
			return true
		if _has_label_text(child, needle):
			return true
	return false


func _has_option(node: Node, text: String) -> bool:
	for child: Node in node.get_children():
		if child is OptionButton:
			for i: int in (child as OptionButton).item_count:
				if (child as OptionButton).get_item_text(i).contains(text):
					return true
		if _has_option(child, text):
			return true
	return false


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
