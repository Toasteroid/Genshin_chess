extends SceneTree
## 设置页（2026-12-25 三栏文献风 + 斜向瀑布按钮）守卫：
##   ① 7 个档位按 settings.json 顺序生成，label 原样，不再拼（当前）；
##   ② 8 枚按钮全部使用 geo.route_button 整图，字体统一左侧思源宋体 28px；
##   ③ 4×2 斜向瀑布：按钮 600×150，每行左移 38px；当前档位唯一勾标记 + 左书脊当前值；
##   ④ U05 背景、1728×920 书页、四边结霜贴屏、无「·」「|」分隔符；
##   ⑤ 真实鼠标点击档位：保存偏好、窗口应用、当前标记移动、4:3 小字当前摘要、玩家可见提示；
##   ⑥ 失败反馈双通道（Reject + HUD 文案）；
##   ⑦ 真实鼠标点击返回主页：切到 home.tscn。
## 测试会备份并恢复 user://display.cfg 与窗口尺寸，不污染玩家预置。

const PageScene: PackedScene = preload("res://scenes/ui/settings.tscn")
const CONFIG_PATH: String = "res://data/ui/settings.json"
const DISPLAY_CFG_PATH: String = "user://display.cfg"
const SERIF_FONT_SUFFIX: String = "SourceHanSerifCN-SemiBold.otf"
const EXPECTED_OPTION_FONT_SIZE: int = 28
const ROUTE_NORMAL: String = "route_button_normal.png"
const ROUTE_HOVER: String = "route_button_hover.png"

var _checks: int = 0
var _failures: int = 0

var _config: Dictionary = {}
var _backup_ready: bool = false
var _cfg_existed: bool = false
var _cfg_bytes: PackedByteArray = PackedByteArray()
var _old_window_size: Vector2i = Vector2i.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 设置页（斜向瀑布按钮 / 当前档位 / 真实点击） ===")
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_backup_display()
	DisplaySettings.save_choice("1920x1080")   # 固定初始当前档，测试结束恢复
	Reject.clear()

	var page = await _open_page()
	_check("7 个档位按 settings.json 顺序生成",
		page.option_count() == 7 and page.option_count() == (_config.get("resolutions", []) as Array).size()
		and _option_ids_match(page))
	var labels_ok: bool = true
	var no_current_suffix: bool = true
	for index: int in page.option_count():
		var want_label: String = str(((_config.get("resolutions", []) as Array)[index] as Dictionary).get("label", ""))
		labels_ok = labels_ok and page.option_button(index).text == want_label
		no_current_suffix = no_current_suffix and not page.option_button(index).text.contains("当前")
	_check("档位按钮文字来自配置 label，当前档不再拼「（当前）」后缀", labels_ok and no_current_suffix)

	var all_buttons: Array[Node] = page.find_children("*", "Button", true, false)
	_check("页面只有 7 个档位 + 返回主页共 8 枚按钮",
		all_buttons.size() == 8 and page.back_button() != null and page.back_button().text == "返回主页")

	var fonts_ok: bool = true
	for index: int in page.option_count():
		fonts_ok = fonts_ok and _button_font_ok(page.option_button(index))
	fonts_ok = fonts_ok and _button_font_ok(page.back_button())
	_check("7 个档位与返回按钮统一使用左侧思源宋体 28px（放大并同艺术字）", fonts_ok)

	var route_ok: bool = true
	for index: int in page.option_count():
		var is_current: bool = page.option_id(index) == page.current_id()
		route_ok = route_ok and _route_styles_ok(page.option_button(index), is_current)
	route_ok = route_ok and _route_styles_ok(page.back_button(), false)
	_check("8 枚按钮 normal/hover/pressed/focus 全部走路线整图；当前档 normal 用 hover 整图", route_ok)

	var layout_ok: bool = true
	for index: int in 8:
		var expected_pos: Vector2 = _expected_cell_pos(index)
		var button: Button = page.option_button(index) if index < 7 else page.back_button()
		layout_ok = layout_ok and button.position.is_equal_approx(expected_pos) \
			and button.size.is_equal_approx(Vector2(600.0, 150.0))
	_check("4×2 斜向瀑布：600×150，每行左移 38px，顶部 x=420、y=150",
		layout_ok and page.sheet_size() == Vector2(1728.0, 920.0))
	_check("8 枚按钮全部在 1728×920 书页内",
		_buttons_inside_sheet(page))

	var backdrop: TextureRect = page.background_node()
	_check("U05 设置页背景接入 Backdrop（%s）" % (
		backdrop.texture.resource_path if backdrop != null and backdrop.texture != null else "<空>"),
		backdrop != null and backdrop.texture != null
		and backdrop.texture.resource_path.ends_with("ui_bg_settings.png")
		and backdrop.texture.get_size() == Vector2(2560.0, 1440.0))
	var frost: Control = page.frost_frame_node()
	var frost_rect: Rect2 = frost.get_global_rect() if frost != null else Rect2()
	_check("四边结霜为共享 ScreenFrostFrame，最上层且底边贴屏（%s）" % str(frost_rect),
		frost != null and page.get_child(page.get_child_count() - 1) == frost
		and is_equal_approx(frost_rect.end.y, page.get_global_rect().end.y)
		and is_equal_approx(frost_rect.end.x, page.get_global_rect().end.x))

	var visible_markers: Array[int] = []
	for index: int in page.option_count():
		if page.option_marker(index).visible:
			visible_markers.append(index)
	_check("当前 1920×1080 唯一勾标记在正确按钮上，左书脊显示当前值（%s）" % str(visible_markers),
		visible_markers == [1] and page.current_id() == "1920x1080"
		and page.current_summary_text() == "1920 × 1080"
		and page.hint_text() == "设计分辨率 1920 × 1080，界面按比例缩放")

	var labels: Array[String] = _ui_texts(page)
	var separator_ok: bool = true
	var slash_ok: bool = true
	var fluff_ok: bool = true
	for text: String in labels:
		if text.contains("·") or text.contains("|"):
			separator_ok = false
		if text.contains("/"):
			slash_ok = false
		if text.contains("每行") or text.contains("共") or text.contains("空格"):
			fluff_ok = false
	_check("界面文案无「·」「|」与斜杠分隔（%d 条）" % labels.size(), separator_ok and slash_ok)
	_check("界面文案不含「每行/共/空格」等冗余计数", fluff_ok)

	# 真实鼠标点击档位：保存偏好、应用窗口、标记移动、4:3 小字当前摘要。
	var target_index: int = _option_index(page, "1280x960")
	await _click_control(page.option_button(target_index))
	await _frames(3)
	var after_click_markers: Array[int] = []
	for index: int in page.option_count():
		if page.option_marker(index).visible:
			after_click_markers.append(index)
	_check("真实点击 1280×960 后保存偏好并切换唯一当前档位（%s）" % str(after_click_markers),
		target_index >= 0 and DisplaySettings.get_saved_id() == "1280x960"
		and page.current_id() == "1280x960" and after_click_markers == [target_index]
		and _route_styles_ok(page.option_button(target_index), true))
	_check("真实点击后左书脊当前值与 4:3 小字更新（%s）" % page.current_summary_text(),
		page.current_summary_text() == "1280 × 960（4:3）")
	_check("真实点击后玩家可见提示显示已切换（%s）" % page.hint_text(),
		page.hint_text().begins_with("已切换到 1280x960"))

	# 失败反馈：走页面自身的反馈出口，验证 HUD 文案 + Reject 双通道（不写坏偏好）。
	Reject.clear()
	page._report_display_result("不存在的档位", false, "模拟失败")
	_check("失败时 HUD 写「切换失败：…」且 Reject 留下范围与原因（%s）" % page.hint_text(),
		page.hint_text() == "切换失败：模拟失败"
		and Reject.contains("设置:分辨率") and Reject.contains("模拟失败"))

	if is_instance_valid(page):
		page.queue_free()
	await _frames(1)
	_restore_display()
	await _frames(2)

	# 返回主页真实点击：不使用假回调。
	var back_page = await _open_page()
	var back_button: Button = back_page.back_button()
	_check("返回主页按钮在右下格（%s）" % str(back_button.position),
		back_button.position.is_equal_approx(_expected_cell_pos(7)))
	await _click_control(back_button)
	await _frames(6)
	var switched: Node = current_scene
	var switched_path: String = switched.scene_file_path if switched != null else "<无>"
	_check("真实点击返回主页后进入 home.tscn（%s）" % switched_path,
		switched != null and switched_path.ends_with("home.tscn"))

	if is_instance_valid(back_page):
		back_page.queue_free()
	_restore_display()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _open_page() -> Control:
	var page: Control = PageScene.instantiate() as Control
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frames(3)
	return page


func _option_ids_match(page) -> bool:
	var entries: Array = _config.get("resolutions", []) as Array
	if page.option_count() != entries.size():
		return false
	for index: int in entries.size():
		if page.option_id(index) != str((entries[index] as Dictionary).get("id", "")):
			return false
	return true


func _option_index(page, resolution_id: String) -> int:
	for index: int in page.option_count():
		if page.option_id(index) == resolution_id:
			return index
	return -1


func _button_font_ok(button: Button) -> bool:
	if button == null:
		return false
	var font: Font = button.get_theme_font("font")
	return font != null and font.resource_path.ends_with(SERIF_FONT_SUFFIX) \
		and button.get_theme_font_size("font_size") == EXPECTED_OPTION_FONT_SIZE


func _route_styles_ok(button: Button, is_current: bool) -> bool:
	if button == null:
		return false
	var expected_normal: String = ROUTE_HOVER if is_current else ROUTE_NORMAL
	var focus_style: StyleBox = button.get_theme_stylebox("focus")
	var focus_tex_path: String = ""
	if focus_style is StyleBoxTexture:
		var focus_tex: Texture2D = (focus_style as StyleBoxTexture).texture
		if focus_tex != null:
			focus_tex_path = focus_tex.resource_path
	return _style_texture_path(button, "normal").ends_with(expected_normal) \
		and _style_texture_path(button, "hover").ends_with(ROUTE_HOVER) \
		and _style_texture_path(button, "pressed").ends_with(ROUTE_HOVER) \
		and focus_tex_path.ends_with("focus_ring.png")


func _style_texture_path(node: Control, state: String) -> String:
	var box: StyleBox = node.get_theme_stylebox(state)
	if box is StyleBoxTexture:
		var texture: Texture2D = (box as StyleBoxTexture).texture
		if texture != null:
			return texture.resource_path
	return ""


func _expected_cell_pos(index: int) -> Vector2:
	var col: int = index % 2
	var row: int = index / 2
	return Vector2(420.0 + float(col) * (600.0 + 24.0) - float(row) * 38.0,
		150.0 + float(row) * (150.0 + 18.0))


func _buttons_inside_sheet(page) -> bool:
	var sheet_rect: Rect2 = page.sheet_node().get_global_rect()
	for index: int in 8:
		var button: Button = page.option_button(index) if index < 7 else page.back_button()
		var button_rect: Rect2 = button.get_global_rect()
		if button_rect.position.x < sheet_rect.position.x \
				or button_rect.position.y < sheet_rect.position.y \
				or button_rect.end.x > sheet_rect.end.x \
				or button_rect.end.y > sheet_rect.end.y:
			return false
	return true


func _ui_texts(page: Node) -> Array[String]:
	var out: Array[String] = []
	for node: Node in page.find_children("*", "Control", true, false):
		if node is Label:
			out.append((node as Label).text)
		elif node is Button:
			out.append((node as Button).text)
	return out


## 真实视口点击：与真实鼠标相同的 GUI 命中路径；先等布局落定。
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


func _backup_display() -> void:
	_old_window_size = root.size
	_cfg_existed = FileAccess.file_exists(DISPLAY_CFG_PATH)
	if _cfg_existed:
		var file: FileAccess = FileAccess.open(DISPLAY_CFG_PATH, FileAccess.READ)
		if file != null:
			_cfg_bytes = file.get_buffer(file.get_length())
			file.close()
		else:
			_cfg_existed = false
	_backup_ready = true


func _restore_display() -> void:
	if not _backup_ready:
		return
	if _cfg_existed:
		var file: FileAccess = FileAccess.open(DISPLAY_CFG_PATH, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_cfg_bytes)
			file.close()
	elif FileAccess.file_exists(DISPLAY_CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DISPLAY_CFG_PATH))
	if _old_window_size.x > 0 and _old_window_size.y > 0:
		DisplayServer.window_set_size(_old_window_size)
		root.size = _old_window_size
	_backup_ready = false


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
