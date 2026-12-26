extends SceneTree
## 大地图正式副本 UI 要求守卫：上方栏与行动轴透明、信息栏默认隐藏且能开关、技能条黑底。
const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const SKIN_GOLDEN_PATH: String = "res://tests/fixtures/battle_ui_skin_golden.json"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 战斗 HUD 排布 ===")
	var scene = Scene.instantiate()
	root.add_child(scene)
	for frame: int in 4:
		await process_frame
	var hud = scene.hud
	_check("HUD 已建立", hud != null)
	if hud == null:
		_finish()
		return
	_check("上方栏透明（StyleBoxEmpty）", hud.top_bar != null and hud.top_bar.get_theme_stylebox("panel") is StyleBoxEmpty)
	var axis_panel: Control = hud.turn_order_bar.get_parent() if hud.turn_order_bar != null else null
	_check("行动轴透明（StyleBoxEmpty）", axis_panel != null and axis_panel.get_theme_stylebox("panel") is StyleBoxEmpty)
	_check("信息栏默认隐藏", hud.info_panel_host != null and not hud.info_panel_host.visible)
	_check("有 INFO 三角按钮", hud.info_toggle != null and hud.info_toggle.text.begins_with("INFO"))
	if hud.info_toggle != null:
		hud.info_toggle.pressed.emit()
		await process_frame
		_check("点 INFO 后信息栏出现", hud.info_panel_host.visible)
		_check("按钮变成 INFO ▶", hud.info_toggle.text.contains("▶"))
		hud.info_toggle.pressed.emit()
		await process_frame
		_check("再点一次隐藏", not hud.info_panel_host.visible)
	var skill_panel: Control = hud.skill_bar.get_parent() if hud.skill_bar != null else null
	_check("行动轴上方有 ROUND X", hud.round_label != null and hud.round_label.text.begins_with("ROUND "))
	_check("顶部提示不再带「第 N 大回合」", hud.hud_label != null and not hud.hud_label.text.contains("大回合"))
	_check("信息栏含战斗信息段", hud.info_panel.lines().has("战斗信息"))
	_check("数值来源段改名为「每一项怎么算」", str(hud.info_panel.SECTION_LABELS[hud.info_panel.SECTION_SOURCES]) == "每一项怎么算")
	_check("技能栏面板透明", skill_panel != null and skill_panel.get_theme_stylebox("panel") is StyleBoxEmpty)
	var strip: Node = skill_panel.get_node_or_null("SkillStripBackground") if skill_panel != null else null
	_check("长条技能区有装饰底板", strip != null)
	if strip != null:
		var style = (strip as Panel).get_theme_stylebox("panel")
		_check("底板是带纹理的装饰 StyleBoxTexture（深色固定整图 1024×160，无九宫格边距）",
			style is StyleBoxTexture and (style as StyleBoxTexture).texture != null
			and (style as StyleBoxTexture).texture.get_size() == Vector2(1024, 160)
			and (style as StyleBoxTexture).texture_margin_left == 0.0
			and (style as StyleBoxTexture).texture_margin_top == 0.0)
	_test_skin_matches_golden(hud)
	scene.queue_free()
	_finish()


## 2026-12-27 皮肤层解耦对拍：真实场景里的 HUD 节点样式必须与解耦前金标一致。
func _test_skin_matches_golden(hud) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("HUD 样式金标可读（%s）" % SKIN_GOLDEN_PATH, raw is Dictionary)
	if not (raw is Dictionary):
		return
	var golden: Dictionary = raw as Dictionary
	var toast_spec: Dictionary = golden.get("toast", {}) as Dictionary
	hud.show_toast("皮肤金标对拍")
	var toast_style: StyleBox = hud.toast_panel.get_theme_stylebox("panel") if hud.toast_panel != null else null
	_check("运行时 Toast 右上切角底板 = 金标（bg/边/切角/内边距/字号/字色）",
		_chamfer_matches(toast_style, toast_spec)
		and is_equal_approx(toast_style.content_margin_left, float(toast_spec.get("pad_x", -1.0)))
		and is_equal_approx(toast_style.content_margin_top, float(toast_spec.get("pad_y", -1.0)))
		and hud.toast_label.get_theme_font_size("font_size") == int(toast_spec.get("font_size", -1))
		and _color_close(hud.toast_label.get_theme_color("font_color"), toast_spec.get("font_color", [])))
	var strip_spec: Dictionary = golden.get("skill_strip", {}) as Dictionary
	var skill_panel: Control = hud.skill_bar.get_parent() if hud.skill_bar != null else null
	var strip_node: Panel = skill_panel.get_node_or_null("SkillStripBackground") as Panel \
		if skill_panel != null else null
	var strip_style: StyleBoxTexture = strip_node.get_theme_stylebox("panel") as StyleBoxTexture \
		if strip_node != null else null
	_check("运行时技能条装饰底板 = 金标（纹理/四边边距）",
		strip_style != null and strip_style.texture != null
		and strip_style.texture.resource_path == str(strip_spec.get("texture", ""))
		and strip_style.texture_margin_left == int(strip_spec.get("left", -1))
		and strip_style.texture_margin_top == int(strip_spec.get("top", -1)))
	var toggles: Dictionary = golden.get("toggle", {}) as Dictionary
	_check("运行时角色技能开关 = 金标",
		_toggle_matches(hud.character_skill_toggle, toggles.get("character", {}) as Dictionary))
	_check("运行时 INFO 开关 = 金标",
		_toggle_matches(hud.info_toggle, toggles.get("info", {}) as Dictionary))
	var round_spec: Dictionary = golden.get("round_label", {}) as Dictionary
	_check("运行时 ROUND 标签字号/字色 = 金标",
		hud.round_label != null
		and hud.round_label.get_theme_font_size("font_size") == int(round_spec.get("font_size", -1))
		and _color_close(hud.round_label.get_theme_color("font_color"), round_spec.get("font_color", [])))
	var cover_spec: Dictionary = golden.get("cover_button", {}) as Dictionary
	_check("运行时掩体边界按钮字号 = 金标",
		hud.cover_button != null
		and hud.cover_button.get_theme_font_size("font_size") == int(cover_spec.get("font_size", -1)))


func _toggle_matches(button: Button, spec: Dictionary) -> bool:
	if button == null or spec.is_empty():
		return false
	var normal: StyleBoxTexture = button.get_theme_stylebox("normal") as StyleBoxTexture
	var hover: StyleBoxTexture = button.get_theme_stylebox("hover") as StyleBoxTexture
	if normal == null or hover == null or normal.texture == null or hover.texture != normal.texture:
		return false
	return normal.texture.resource_path == str(spec.get("texture", "")) \
		and _color_close(hover.modulate_color, spec.get("hover_modulate", [])) \
		and button.get_theme_font_size("font_size") == int(spec.get("font_size", -1)) \
		and _color_close(button.get_theme_color("font_color"), spec.get("font_color", []))


func _chamfer_matches(style: StyleBox, spec: Dictionary) -> bool:
	if style == null or style.get_script() == null:
		return false
	if str(style.get_script().resource_path) != "res://scripts/ui/chamfer_style_box.gd":
		return false
	return _color_close(style.get("bg_color"), spec.get("bg", [])) \
		and _color_close(style.get("border_color"), spec.get("border", [])) \
		and is_equal_approx(float(style.get("cut_size")), float(spec.get("cut", -1.0)))


func _style_matches(style: StyleBoxFlat, spec: Dictionary) -> bool:
	if style == null or not _color_close(style.bg_color, spec.get("bg", [])):
		return false
	if spec.has("border") and not _color_close(style.border_color, spec.get("border", [])):
		return false
	return int(style.border_width_left) == int(spec.get("border_width", -1)) \
		and int(style.border_width_top) == int(spec.get("border_width", -1)) \
		and int(style.corner_radius_top_left) == int(spec.get("radius", -1)) \
		and int(style.corner_radius_bottom_right) == int(spec.get("radius", -1))


func _color_close(color: Color, raw: Variant) -> bool:
	if not (raw is Array):
		return false
	var arr: Array = raw as Array
	if arr.size() != 3 and arr.size() != 4:
		return false
	var alpha: float = float(arr[3]) if arr.size() == 4 else 1.0
	return absf(color.r - float(arr[0])) < 0.0005 and absf(color.g - float(arr[1])) < 0.0005 \
		and absf(color.b - float(arr[2])) < 0.0005 and absf(color.a - alpha) < 0.0005


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
