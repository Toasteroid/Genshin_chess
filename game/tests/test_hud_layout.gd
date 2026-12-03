extends SceneTree
## 大地图正式副本 UI 要求守卫：上方栏与行动轴透明、信息栏默认隐藏且能开关、技能条黑底。
const Scene = preload("res://scenes/tests/battle_3v3.tscn")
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
	_check("长条技能区有黑底", strip != null)
	if strip != null:
		var style = (strip as Panel).get_theme_stylebox("panel")
		_check("黑底是半透明 StyleBoxFlat", style is StyleBoxFlat and (style as StyleBoxFlat).bg_color.a > 0.3 and (style as StyleBoxFlat).bg_color.a < 0.9)
	scene.queue_free()
	_finish()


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
