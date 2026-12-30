extends SceneTree
## 选关页「斜向几何 + 斜轨滚动」守卫（2026-12-25）：
##   三个独立平行四边形面板沿斜轨错位；初始三关都在视口里但内容略高于视口；
##   滚轮沿斜轨移动内容（dx/dy = slope）；滚到底允许继续超滚，停止后回弹到内容底部；
##   侧面滚动条的轨道与 handle 也沿同一斜向移动。
const Scene = preload("res://scenes/ui/level_select.tscn")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 选关页：斜向平行四边形 / 斜轨滚动 / 超滚回弹 ===")
	await _test_diagonal_scroll()
	await _test_route_tabs_and_divider()
	LevelPickClass.set_pick("", "")
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_diagonal_scroll() -> void:
	LevelPickClass.set_pick("", "")
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在（选关斜向滚动）", save != null)
	if save != null:
		save.ensure()
		save.progress.load_from_dict({})
		save.data.battle = {}
		save.data.level_id = ""
	var page: Node = Scene.instantiate()
	root.add_child(page)
	await _frames(8)

	var scroller: Control = page.scroll_area
	var bar: Control = page.scrollbar
	_check("斜向滚动视口 / 滚动条 / 内容层都在",
		scroller != null and bar != null and page.scroll_content != null)
	if scroller == null or bar == null or page.scroll_content == null:
		page.queue_free()
		await _frames(2)
		return

	var cards: Array[Control] = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			cards.append(node as Control)
	# 面板数量完全数据驱动：campaign.json 沃雅妮莎线有几个节点就有几块（2026-12-29 加入 vol5 后为 5）。
	var expected: int = page._levels.size()
	_check("关卡面板数 = 本线关卡数（%d；数据驱动）" % expected, expected >= 4 and cards.size() == expected)
	var panels_have_style: bool = cards.size() == expected
	var panels_same_size: bool = cards.size() == expected
	for card: Control in cards:
		var style: StyleBoxTexture = card.get_theme_stylebox("panel") as StyleBoxTexture
		if style == null or style.texture == null \
				or not style.texture.resource_path.ends_with("/slant_panel_normal.png"):
			panels_have_style = false
		if absf(card.size.x - 900.0) > 1.0 or absf(card.size.y - 268.0) > 1.0:
			panels_same_size = false
	_check("面板均使用斜向面板皮", panels_have_style)
	_check("四块面板等大且为 900×268（%s）" % (str(cards[0].size) if cards.size() > 0 else "<无>"),
		panels_same_size)
	var stagger_dy: float = cards[1].position.y - cards[0].position.y if cards.size() == expected else 0.0
	var stagger_dx: float = cards[1].position.x - cards[0].position.x if cards.size() == expected else 0.0
	var rail_slope: float = scroller.slope
	_check("面板沿斜轨错位（dx=%.1f dy=%.1f slope=%.3f）" % [stagger_dx, stagger_dy, rail_slope],
		cards.size() == expected and stagger_dy > 200.0 and stagger_dx < -20.0
		and absf(-stagger_dx / stagger_dy - rail_slope) < 0.01)

	# 四关：前三块面板初始在视口内；第 4 块（vol4）通过斜向滚动到达，内容总高大于视口。
	var normal_max: float = scroller.normal_max()
	var first_three_visible: bool = cards.size() == expected
	for i: int in mini(3, cards.size()):
		if cards[i].position.y >= scroller.size.y:
			first_three_visible = false
	# 第 4 关起（vol4 / vol5）都在内容内、靠斜向滚动到达。
	var rest_in_content: bool = cards.size() == expected and cards.size() > 3
	for i: int in range(3, cards.size()):
		if cards[i].position.y >= page.scroll_content.size.y:
			rest_in_content = false
	_check("前三关初始可见；其余关卡在内容内、可滚动到达（normal_max=%.1f）" % normal_max,
		first_three_visible and rest_in_content
		and normal_max > 200.0 and normal_max <= 260.0 * float(expected - 1))

	# 斜向滚动条的轨道和 handle 都是斜的。
	var track: PackedVector2Array = bar.track_points()
	_check("侧面滚动条轨道是斜的（%s → %s）" % [str(track[0]), str(track[1])],
		absf(track[1].x - track[0].x) > 40.0 and track[1].y > track[0].y)
	var handle_zero: PackedVector2Array = bar.handle_points()
	_check("滚动条 handle 初始在轨道起点附近", handle_zero.size() == 4 and handle_zero[0].y < track[1].y)

	# 真实滚轮输入：经 root.push_input(local coords) 走 scroller._input。
	var wheel_center: Vector2 = scroller.get_global_rect().get_center()
	await _wheel(wheel_center, MOUSE_BUTTON_WHEEL_DOWN)
	var offset_after_wheel: float = scroller.scroll_offset
	_check("滚轮让内容斜向滚动（offset=%.1f pos=%s）" % [offset_after_wheel, str(page.scroll_content.position)],
		offset_after_wheel > 0.0
		and absf(page.scroll_content.position.x - rail_slope * offset_after_wheel) < 0.05
		and absf(page.scroll_content.position.y + offset_after_wheel) < 0.05
		and offset_after_wheel <= normal_max)
	var handle_after_wheel: PackedVector2Array = bar.handle_points()
	_check("滚动后滚动条 handle 沿斜轨移动",
		handle_after_wheel[0].y > handle_zero[0].y + 1.0 or handle_after_wheel[0].x < handle_zero[0].x - 1.0)

	# 行 hover 切换斜向面板的 hover 皮（已解锁行才连 hover）。
	var first_row: Control = cards[0]
	first_row.mouse_entered.emit()
	var hovered_style: StyleBoxTexture = first_row.get_theme_stylebox("panel") as StyleBoxTexture
	_check("已解锁行 hover 切换为 slant_panel_hover.png",
		hovered_style != null and hovered_style.texture != null
		and hovered_style.texture.resource_path.ends_with("/slant_panel_hover.png"))
	first_row.mouse_exited.emit()

	# 正常到底 → handle 到轨道末端；继续滚 → 超滚且 handle 越出轨道。
	scroller.set_progress(1.0)
	await _frames(2)
	var handle_at_bottom: PackedVector2Array = bar.handle_points()
	_check("正常滚到底（offset=normal_max=%.1f）" % normal_max,
		absf(scroller.scroll_offset - normal_max) <= 1.0)
	scroller.scroll_by(1000.0)
	await _frames(2)
	var oversized: bool = scroller.scroll_offset > normal_max + 100.0
	var handle_overscroll: PackedVector2Array = bar.handle_points()
	_check("到底后还能继续超滚（offset=%.1f，超出 %.1f）" % [
		scroller.scroll_offset, scroller.scroll_offset - normal_max],
		oversized and absf(scroller.scroll_offset - normal_max) <= scroller.overscroll_limit + 0.5)
	_check("超滚时内容继续沿斜轨移动且滚动条 handle 越过轨道末端",
		absf(page.scroll_content.position.x - rail_slope * scroller.scroll_offset) < 0.05
		and absf(page.scroll_content.position.y + scroller.scroll_offset) < 0.05
		and handle_overscroll[0].y > handle_at_bottom[0].y + 5.0)

	# 停止输入后回弹到正常底部（delay 0.32 + duration 0.38，留 0.3s 余量）。
	await create_timer(1.0).timeout
	await _frames(2)
	_check("停止滚动后自动回弹到正常底部（offset=%.1f normal_max=%.1f）" % [
		scroller.scroll_offset, normal_max],
		absf(scroller.scroll_offset - normal_max) <= 1.0
		and absf(page.scroll_content.position.x - rail_slope * normal_max) < 0.1
		and absf(page.scroll_content.position.y + normal_max) < 0.1)

	# 点击斜向滚动条靠近底端：直接把进度映射到正常范围底部（不出现超滚）。
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = track[1]
	bar._gui_input(click)
	await _frames(2)
	_check("点击斜向滚动条底端能跳到正常底部",
		absf(scroller.scroll_offset - normal_max) <= 1.0
		and page.scroll_content.position.x >= rail_slope * normal_max - 0.1)

	_check("选关页复用了共享的贴边结霜画框",
		page.find_child("FrostFrame", true, false) != null)
	page.queue_free()
	await _frames(3)
	if save != null:
		save.progress.load_from_dict({})


func _test_route_tabs_and_divider() -> void:
	LevelPickClass.set_pick("", "")
	var save: Node = root.get_node_or_null("Save")
	if save != null:
		save.ensure()
		save.progress.load_from_dict({})
		save.data.battle = {}
		save.data.level_id = ""
	var page: Node = Scene.instantiate()
	root.add_child(page)
	await _frames(8)

	var tabs: Dictionary = page._route_tabs
	_check("左侧路线是 3 个可切换的 AI 整图按钮", tabs.size() == 3
		and tabs.has("vodyanitsa") and tabs.has("vesna") and tabs.has("odette"))

	var rail_slope: float = page.scroll_area.slope if page.scroll_area != null else 0.0
	var tabs_use_ai_skin: bool = tabs.size() == 3
	var tabs_same_size: bool = tabs.size() == 3
	var tabs_images_ok: bool = tabs.size() == 3
	var tabs_no_manual_decor: bool = tabs.size() == 3
	for line_id: String in ["vodyanitsa", "vesna", "odette"]:
		var tab: Control = tabs.get(line_id) as Control
		if tab == null:
			tabs_use_ai_skin = false
			tabs_same_size = false
			tabs_images_ok = false
			tabs_no_manual_decor = false
			continue
		var style: StyleBoxTexture = tab.get_theme_stylebox("normal") as StyleBoxTexture
		var expected_skin: String = "/route_button_hover.png" if line_id == "vodyanitsa" else "/route_button_normal.png"
		if style == null or style.texture == null or not style.texture.resource_path.ends_with(expected_skin):
			tabs_use_ai_skin = false
		if style == null or style.texture == null or style.texture.get_size() != Vector2(2048, 512):
			tabs_images_ok = false
		if absf(tab.size.x - 304.0) > 1.0 or absf(tab.size.y - 76.0) > 1.0:
			tabs_same_size = false
		for child: Node in tab.get_children():
			if child.name == "Snowflake" or child.name == "Vines":
				tabs_no_manual_decor = false
	_check("路线按钮整图：默认沃雅妮莎选中态暂用已通过 hover、另两条 normal", tabs_use_ai_skin)
	_check("整张 AI 按钮图按 304×76 固定显示（2048×512、4:1）", tabs_same_size and tabs_images_ok)
	_check("按钮不再拆装独立雪花/曲线子节点（雪花与曲线烘在同一张 AI 整图）", tabs_no_manual_decor)

	var vody_tab: Control = tabs.get("vodyanitsa") as Control
	var vesna_tab_gap: Control = tabs.get("vesna") as Control
	var tab_gap: float = vesna_tab_gap.position.y - (vody_tab.position.y + vody_tab.size.y) if vody_tab != null and vesna_tab_gap != null else -1.0
	_check("路线按钮间距（%.1fpx ≥ 15）" % tab_gap, tab_gap >= 15.0)

	var font_colors: Array[Color] = []
	var neutral_glass_ok: bool = tabs.size() == 3
	for line_id: String in ["vodyanitsa", "vesna", "odette"]:
		var route_tab: Control = tabs.get(line_id) as Control
		if route_tab == null:
			neutral_glass_ok = false
			continue
		font_colors.append(route_tab.get_theme_color("font_color"))
		var route_style: StyleBoxTexture = route_tab.get_theme_stylebox("normal") as StyleBoxTexture
		if route_style == null or route_style.modulate_color != Color.WHITE:
			neutral_glass_ok = false
	_check("三条路线用不同的深色字体区分（%s）" % str(font_colors),
		font_colors.size() == 3 and font_colors[0] != font_colors[1]
		and font_colors[0] != font_colors[2] and font_colors[1] != font_colors[2])
	_check("按钮玻璃底不再按路线 tint（三条按钮 modulate 均为白色）", neutral_glass_ok)

	_check("旧栏间竖线已移除（没有 RailDivider 节点）",
		page.find_child("RailDivider", true, false) == null)
	var divider: Variant = page.find_child("SlantDivider", true, false)
	var divider_points: PackedVector2Array = divider.divider_points() if divider != null else PackedVector2Array()
	var divider_span_ok: bool = divider_points.size() == 2 \
		and divider_points[1].y > divider_points[0].y \
		and divider_points[1].y - divider_points[0].y > 700.0
	_check("栏间改为贯穿章节区的斜分隔线（dy=%.1f）" % (
		divider_points[1].y - divider_points[0].y if divider_points.size() == 2 else 0.0),
		divider_span_ok)
	var divider_slope_ok: bool = divider_span_ok \
		and absf((divider_points[0].x - divider_points[1].x) / (divider_points[1].y - divider_points[0].y) - rail_slope) < 0.002
	_check("斜分隔线与平行四边形边缘平行（同斜率）", divider_slope_ok)

	# 真实视口点击：走 GUI 命中（整张 AI 按钮矩形可点击），不是直接调选择函数。
	var vesna_tab: Control = tabs["vesna"] as Control
	await _click_control(vesna_tab)
	var cards_vesna: Array[Control] = _level_cards(page)
	var progress_value: Label = page.find_child("ProgressValue", true, false) as Label
	_check("点薇斯纳线：正文清空、滚动条隐藏、页眉保留、进度 00 / 00",
		cards_vesna.is_empty() and page.scroll_area == null and page.scrollbar == null
		and page.find_child("IndexHeader", true, false) != null
		and page.find_child("ChapterIndex", true, false) != null
		and progress_value != null and progress_value.text == "00 / 00")
	var vesna_style: StyleBoxTexture = vesna_tab.get_theme_stylebox("normal") as StyleBoxTexture
	var vody_style: StyleBoxTexture = (tabs["vodyanitsa"] as Control).get_theme_stylebox("normal") as StyleBoxTexture
	_check("点薇斯纳线后按钮选中态切换（hover 整图 ↔ normal 整图）",
		vesna_style != null and vesna_style.texture != null
		and vesna_style.texture.resource_path.ends_with("/route_button_hover.png")
		and vody_style != null and vody_style.texture != null
		and vody_style.texture.resource_path.ends_with("/route_button_normal.png"))

	await _click_control(tabs["odette"] as Control)
	var cards_odette: Array[Control] = _level_cards(page)
	progress_value = page.find_child("ProgressValue", true, false) as Label
	_check("点奥黛塔线：同样空白，进度 00 / 00",
		cards_odette.is_empty() and page.scroll_area == null and page.scrollbar == null
		and progress_value != null and progress_value.text == "00 / 00")

	await _click_control(tabs["vodyanitsa"] as Control)
	var cards_back: Array[Control] = _level_cards(page)
	progress_value = page.find_child("ProgressValue", true, false) as Label
	# 切回时重建 PanelContainer；带自动换行的描述若在 0 宽时入树会把行高撑成数千像素
	# （用户 2026-12-25 报障），所以必须同时断言切回后三张卡仍是 900×268。
	var expected: int = page._levels.size()
	var cards_back_size_ok: bool = cards_back.size() == expected
	for card: Control in cards_back:
		if absf(card.size.x - 900.0) > 1.0 or absf(card.size.y - 268.0) > 1.0:
			cards_back_size_ok = false
	var progress_expected: String = "00 / %02d" % expected
	_check("切回沃雅妮莎线：%d 关恢复、卡高仍 900×268、滚动条恢复、进度 %s" % [expected, progress_expected],
		cards_back.size() == expected and cards_back_size_ok
		and page.scroll_area != null and page.scrollbar != null
		and progress_value != null and progress_value.text == progress_expected)

	page.queue_free()
	await _frames(3)
	if save != null:
		save.progress.load_from_dict({})


func _level_cards(page: Node) -> Array[Control]:
	var cards: Array[Control] = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			cards.append(node as Control)
	return cards


func _click_control(control: Control) -> void:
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


func _wheel(position: Vector2, button_index: int) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button_index
	event.pressed = true
	event.factor = 1.0
	root.push_input(event, true)
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
