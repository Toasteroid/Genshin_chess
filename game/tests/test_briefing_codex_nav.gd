extends SceneTree
## 敌情简报敌人名字超链接 → 图鉴；图鉴「返回敌情简报」按钮与选人页状态还原。
## 口径（用户 2026-12-27 确认）：
##   · 有图鉴条目的敌人名字显示为可点击超链接；无图鉴条目的单位仍是普通文字不可点；
##   · 从敌情简报跳图鉴：图鉴定位到对应条目所在页签并选中；「返回敌情简报」按钮显示在「返回主页」正上方、同款样式；
##   · 点「返回敌情简报」回到原选人页并自动重新打开敌情简报，保留队伍/配装/详情选中单位与页签；
##   · 直接从主页进入图鉴没有该按钮；走「返回主页」会清除交接上下文。
const MAP_VOL3: String = "res://data/maps/fairy_village_trainground.json"
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const CodexNavClass = preload("res://scripts/ui/codex_nav.gd")
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")
const EnemyBriefingClass = preload("res://scripts/systems/campaign/enemy_briefing.gd")
const BriefingOverlayClass = preload("res://scripts/ui/party_select_briefing_overlay.gd")
const PARTY_SCENE: String = "res://scenes/ui/party_select.tscn"
const CODEX_SCENE: String = "res://scenes/ui/codex.tscn"
const HOME_SCENE: String = "res://scenes/ui/home.tscn"
const TARGET_CONFIG: String = "fatui_line_infantry"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌情简报超链接 → 图鉴 → 返回敌情简报 ===")
	CodexNavClass.clear()
	_test_catalog_and_overlay()
	await _test_real_flow()
	LevelPickClass.level_path = ""
	LevelPickClass.id = ""
	CodexNavClass.clear()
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


func _wait_scene(path: String, max_frames: int = 40) -> bool:
	for _i: int in max_frames:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return current_scene != null and current_scene.scene_file_path == path


func _click_control(control: Control) -> void:
	if control == null:
		return
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
		await process_frame
	await _frames(2)


func _test_catalog_and_overlay() -> void:
	_check("图鉴条目判定：fatui_line_infantry 有图鉴条目", CodexCatalogClass.has_entry("fatui_line_infantry"))
	_check("图鉴条目判定：无 codex 块的 vol4_training_dummy 不进入图鉴（false）",
		not CodexCatalogClass.has_entry("vol4_training_dummy") and not CodexCatalogClass.has_entry("vol4_training_dummy_attack")
		and not CodexCatalogClass.has_entry("vol4_training_dummy_visage") and not CodexCatalogClass.has_entry("vol4_training_dummy_sara"))
	# 纯 UI 层：无图鉴条目的单位不是链接；有图鉴条目的才是 LinkButton
	var overlay = BriefingOverlayClass.new()
	root.add_child(overlay)
	var entries: Array = [
		{"config": "fatui_line_infantry", "name": "愚人众线列军", "count": 2, "quantifier": "一些"},
		{"config": "vol4_training_dummy", "name": "训练假人", "count": 1, "quantifier": "极少"},
	]
	var text: String = "你的侦察兵报告如是说：目标地址出现以下敌人。\n一些的愚人众线列军；\n极少的训练假人。\n无令人难以忽视的威胁，无巨大的威胁。"
	overlay.open_with(text, entries, {"fatui_line_infantry": true})
	await _frames(2)
	var link: LinkButton = overlay.link_button("fatui_line_infantry")
	_check("有图鉴条目的敌人名字渲染为超链接 LinkButton（%s）" % (link.text if link != null else "null"),
		link != null and link.text == "愚人众线列军")
	_check("无图鉴条目的单位（训练假人）保持普通文字，不生成超链接按钮",
		overlay.link_button("vol4_training_dummy") == null and overlay.link_buttons().size() == 1)
	var row_has_plain_name: bool = false
	for node: Node in overlay.rows_node().get_children():
		if node.name == "EnemyRow_vol4_training_dummy":
			for child: Node in node.get_children():
				if child is Label and (child as Label).text == "训练假人":
					row_has_plain_name = true
	_check("训练假人那一行仍显示敌人名字（不是缺行）", row_has_plain_name)
	_check("简报完整文本契约不受影响（label_node 仍是全文）", overlay.label_node().text == text)
	# 点击链接发信号（单元层）
	var emitted: Array = []
	overlay.enemy_link_pressed.connect(func(cfg: String) -> void: emitted.append(cfg))
	link.pressed.emit()
	await _frames(1)
	_check("超链接点击发出 enemy_link_pressed(config=fatui_line_infantry)", emitted == ["fatui_line_infantry"])
	overlay.queue_free()
	await _frames(2)


func _test_real_flow() -> void:
	LevelPickClass.set_pick("vol3", MAP_VOL3)
	change_scene_to_file(PARTY_SCENE)
	_check("真实场景切换进入选人页（vol3）", await _wait_scene(PARTY_SCENE))
	await _frames(6)
	var page = current_scene
	# 真实点击敌情简报按钮：先改选人页状态（选中单位/配装/详情页签）以验证返回还原
	page._select_unit("vesna")
	await _frames(3)
	page._on_loadout_changed("vesna", "side", "burst_rifle")
	page._on_loadout_changed("vesna", "armor", "armor_light_01")
	page._detail.set_active_tab("armor")
	page._fill_detail(true)
	await _frames(3)
	var saved_loadout: Dictionary = page.loadout_of("vesna")
	var saved_tab: String = page._detail.active_tab()
	_check("跳转前选人页状态：选中 vesna / 详情页签 armor / 配装 %s" % str(saved_loadout),
		page._selected == "vesna" and saved_tab == "armor"
		and saved_loadout.get("side", "") == "burst_rifle" and saved_loadout.get("armor", "") == "armor_light_01")
	await _click_control(page._briefing_button)
	await _frames(3)
	_check("真实点击「敌情简报」→ 弹层打开", page.is_briefing_open())
	var overlay = page.briefing_overlay()
	var briefing_data: Dictionary = page.briefing_data()
	var link_ok: bool = true
	for raw_entry: Variant in (briefing_data.get("entries", []) as Array):
		var cfg: String = str((raw_entry as Dictionary).get("config", ""))
		var has_codex: bool = CodexCatalogClass.has_entry(cfg)
		if has_codex != (overlay.link_button(cfg) != null):
			link_ok = false
	_check("简报里每一行敌人名字按图鉴条目存在与否决定是否超链接（%d 行）" % (briefing_data.get("entries", []) as Array).size(), link_ok)
	var target_link: LinkButton = overlay.link_button(TARGET_CONFIG)
	_check("vol3 简报含愚人众线列军超链接（%s）" % TARGET_CONFIG, target_link != null)
	if target_link == null:
		return
	# 真实鼠标点击敌情简报里的敌人超链接 → 切到图鉴对应条目
	await _click_control(target_link)
	_check("真实点击简报敌人超链接 → 切到图鉴场景", await _wait_scene(CODEX_SCENE))
	await _frames(5)
	var codex = current_scene
	_check("图鉴定位到该敌人条目（页签=%s / 选中=%s）" % [codex.current_tab(), codex.selected_unit_id()],
		codex.current_tab() == "enemies" and codex.selected_unit_id() == TARGET_CONFIG)
	var back_btn: Button = codex.back_button()
	var brief_btn: Button = codex.briefing_back_button()
	_check("从敌情简报进入：出现「返回敌情简报」按钮（%s）" % (brief_btn.text if brief_btn != null else "null"),
		brief_btn != null and brief_btn.visible and brief_btn.text == "返回敌情简报")
	var style_same: bool = false
	if brief_btn != null and back_btn != null:
		var bs: StyleBox = back_btn.get_theme_stylebox("normal")
		var bb: StyleBox = brief_btn.get_theme_stylebox("normal")
		var same_texture: bool = bs is StyleBoxTexture and bb is StyleBoxTexture \
			and (bs as StyleBoxTexture).texture == (bb as StyleBoxTexture).texture
		var same_icon: bool = (brief_btn.icon == null and back_btn.icon == null) \
			or (brief_btn.icon != null and back_btn.icon != null and brief_btn.icon.resource_path == back_btn.icon.resource_path)
		style_same = same_texture and brief_btn.get_theme_font_size("font_size") == back_btn.get_theme_font_size("font_size") \
			and brief_btn.size == back_btn.size and is_equal_approx(brief_btn.position.x, back_btn.position.x) \
			and brief_btn.position.y < back_btn.position.y and same_icon
	_check("「返回敌情简报」与「返回主页」同款样式且位于其正上方（y %.0f < %.0f，同尺寸 %s）" % [
		brief_btn.position.y if brief_btn != null else -1.0, back_btn.position.y if back_btn != null else -1.0,
		str(brief_btn.size) if brief_btn != null else "-"], style_same)
	# 真实点击「返回敌情简报」→ 回到选人页并还原状态/自动重开简报
	await _click_control(brief_btn)
	_check("真实点击「返回敌情简报」→ 切回选人页场景", await _wait_scene(PARTY_SCENE))
	await _frames(6)
	var page2 = current_scene
	_check("返回后自动重新打开敌情简报", page2 != null and page2.is_briefing_open())
	_check("返回后保留选中单位（%s）与详情页签（%s）" % [page2._selected if page2 != null else "?", page2._detail.active_tab() if page2 != null else "?"],
		page2 != null and page2._selected == "vesna" and page2._detail.active_tab() == saved_tab)
	_check("返回后保留跳转前的配装（%s）" % str(page2.loadout_of("vesna") if page2 != null else {}),
		page2 != null and page2.loadout_of("vesna") == saved_loadout)
	_check("返回后的简报仍可点击敌人超链接（同一套链接逻辑）",
		page2 != null and page2.briefing_overlay() != null and page2.briefing_overlay().link_button(TARGET_CONFIG) != null)
	# 再次从简报进图鉴，然后走「返回主页」：交接上下文必须清空；之后主页直进图鉴没有「返回敌情简报」
	var link_again: LinkButton = page2.briefing_overlay().link_button(TARGET_CONFIG)
	await _click_control(link_again)
	_check("再次点击超链接进入图鉴", await _wait_scene(CODEX_SCENE))
	await _frames(4)
	var codex2 = current_scene
	_check("第二次进入图鉴仍显示「返回敌情简报」", codex2.briefing_back_button() != null)
	await _click_control(codex2.back_button())
	_check("点击「返回主页」回到主页场景", await _wait_scene(HOME_SCENE))
	await _frames(3)
	_check("走「返回主页」后交接上下文已清空（不会残留返回按钮）", not CodexNavClass.has_briefing_return())
	# 主页直进图鉴（CodexNav 已清空 = home_page 的 codex 分支状态）
	change_scene_to_file(CODEX_SCENE)
	_check("直接打开图鉴场景", await _wait_scene(CODEX_SCENE))
	await _frames(4)
	var codex3 = current_scene
	_check("从主页直接进入图鉴：没有「返回敌情简报」按钮（briefing_back_button=%s），仍有「返回主页」" % str(codex3.briefing_back_button()),
		codex3.briefing_back_button() == null and codex3.back_button() != null and codex3.back_button().text == "返回主页")
	# 源码守卫：home_page 的 codex 分支确实调用 CodexNav.clear()
	var home_src: String = FileAccess.get_file_as_string("res://scripts/ui/home_page.gd")
	_check("主页 codex 入口显式清空 CodexNav（直接进入图鉴不出现返回按钮）",
		home_src.contains("CodexNavClass.clear()") and home_src.contains("\"codex\":"))
