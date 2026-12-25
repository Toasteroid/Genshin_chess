extends SceneTree
## 继续游戏页（存档页）：真实槽位列表 + 已审核版面的结构/文案守卫 + 材质接入。
##   ① 有存档的槽位可点、空槽位禁用；
##   ② 有战斗快照 -> 目标是战场；只有关卡存档 -> 目标是选关页；
##   ③ 点下去 BattleRequest 拿到的快照和存档一致；
##   ④ 50 个槽位 5×10 全量铺在书页内、四边结霜为最上层、左侧保留 03 / 50 口径；
##   ⑤ 真实鼠标点击无快照槽位后必须真的切到 level_select.tscn。

const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const PageScene = preload("res://scenes/ui/saves.tscn")
const TEST_DIR: String = "user://saves_page_test"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 继续游戏页（存档页） ===")
	var store = SaveStoreClass.new()
	store.dir = TEST_DIR
	store.clear_all_for_tests()

	# 槽位 1：带战斗快照（继续战斗）
	var with_battle = SaveDataClass.new()
	with_battle.slot = 1
	with_battle.level_id = "fairy_village_01"
	with_battle.map_path = "res://data/maps/fairy_village_01.json"
	with_battle.battle = {"chapter": "wave_1", "units": []}
	with_battle.add_party_member("alyosha", "standard_rifle", Vector2i(4, 4), "", "", "")
	_check("测试档写入", bool(store.save(with_battle).get("ok", false)))

	# 槽位 3：只有关卡存档（没有快照）
	var no_battle = SaveDataClass.new()
	no_battle.slot = 3
	no_battle.level_id = "fairy_village_01"
	no_battle.map_path = "res://data/maps/fairy_village_01.json"
	_check("第二份测试档写入", bool(store.save(no_battle).get("ok", false)))

	var page = PageScene.instantiate()
	page.store = store
	root.add_child(page)
	await _frames(3)
	_check("槽位数按配置生成（%d）" % page.slot_button_count(), page.slot_button_count() == 50)
	var enabled: Array[int] = page.enabled_slots()
	_check("只有两个槽位可点（%s）" % str(enabled), enabled == [1, 3])
	var first = page.slot_card(1)
	_check("槽位 1 显示关卡中文名（%s）" % first.display_text().replace("\n", " / "),
		first.display_text().contains("妖精村"))
	_check("槽位 1 显示战斗章节（%s）" % first.display_text().replace("\n", " / "),
		first.display_text().contains("wave_1"))
	var empty_card = page.slot_card(2)
	_check("空槽是空槽禁用态（%s）" % empty_card.display_text().replace("\n", " / "),
		empty_card.disabled and empty_card.display_text().contains("空槽"))

	# 版面：50 槽全量 5×10、书页尺寸、底部结霜贴屏、左侧 03 / 50 口径。
	var grid: GridContainer = page.slot_grid_node()
	var grid_in_scroll: bool = false
	var ancestor: Node = grid.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			grid_in_scroll = true
		ancestor = ancestor.get_parent()
	_check("50 个槽位直接铺在书页内，5 列 × 10 行全部可见，不套滚动容器",
		page.slot_button_count() == 50 and grid.columns == 5 and not grid_in_scroll
		and grid.get_child_count() == 50)
	_check("书页 1728×920 且槽位区在书页内（左上 %s，右下 %s）" %
		[str(grid.position), str(grid.position + grid.size)],
		page.sheet_size() == Vector2(1728, 920)
		and grid.position.x >= 0.0 and grid.position.y >= 0.0
		and grid.position.x + grid.size.x <= 1728.0 and grid.position.y + grid.size.y <= 920.0)
	var frost: Control = page.frost_frame_node()
	var frost_rect: Rect2 = frost.get_global_rect() if frost != null else Rect2()
	_check("四边结霜是共享 ScreenFrostFrame、全屏最上层且底边贴屏（%s）" % str(frost_rect),
		frost != null and page.get_child(page.get_child_count() - 1) == frost
		and frost.get_parent() == page
		and frost_rect.position == page.get_global_rect().position
		and is_equal_approx(frost_rect.end.y, page.get_global_rect().end.y)
		and is_equal_approx(frost_rect.end.x, page.get_global_rect().end.x))
	_check("左侧保留页题与 已使用存档 02 / 50（%s，%s）" % [page.page_title_text(), page.count_text()],
		page.page_title_text() == "继续游戏" and page.count_text() == "02 / 50")

	# 静态文案守卫：无「·」「|」分隔符、除 03 / 50 外不拿斜杠拼标题、不写废话计数。
	var static_texts: Array[String] = _static_ui_texts(page)
	var separator_ok: bool = true
	var slash_ok: bool = true
	var fluff_ok: bool = true
	for text: String in static_texts:
		if text.contains("·") or text.contains("|"):
			separator_ok = false
		if text.contains("/") and text != "/ 50":
			slash_ok = false
		if text.contains("每行") or text.contains("共") or text.contains("空格") or text.contains("（关键词"):
			fluff_ok = false
	_check("界面静态文案无「·」「|」分隔符（%d 条）" % static_texts.size(), separator_ok)
	_check("界面静态文案除 03 / 50 外不含斜杠拼标题与废话计数", slash_ok and fluff_ok)
	_check("结果标题只报数量，不拼关键词（%s）" % page.result_title_text(),
		page.result_title_text() == "搜索结果：2 个")

	# 新素材接线守卫：背景 / 槽位四态 / 输入框两态 / 滚动条四态，全部真的用在页面上。
	var background: TextureRect = page.get_node("Backdrop") as TextureRect
	var bar: VScrollBar = page.result_scroll_bar()
	var check_slot_assets: bool = \
		_style_texture_path(first, "normal").ends_with("ui_save_slot_normal.png") \
		and _style_texture_path(first, "hover").ends_with("ui_save_slot_hover.png") \
		and _style_texture_path(first, "pressed").ends_with("ui_save_slot_pressed.png") \
		and _style_texture_path(empty_card, "normal").ends_with("ui_save_slot_empty_disabled.png") \
		and _style_texture_path(empty_card, "disabled").ends_with("ui_save_slot_empty_disabled.png")
	var check_input_assets: bool = \
		_style_texture_path(page.search_edit_node(), "normal").ends_with("ui_input_normal.png") \
		and _style_texture_path(page.search_edit_node(), "focus").ends_with("ui_input_focus.png")
	var check_scroll_assets: bool = bar != null \
		and _style_texture_path(bar, "scroll").ends_with("ui_scroll_track.png") \
		and _style_texture_path(bar, "grabber").ends_with("ui_scroll_grabber_normal.png") \
		and _style_texture_path(bar, "grabber_highlight").ends_with("ui_scroll_grabber_hover.png") \
		and _style_texture_path(bar, "grabber_pressed").ends_with("ui_scroll_grabber_pressed.png")
	_check("U04 背景已实际接入 Backdrop（%s）" % (background.texture.resource_path if background != null and background.texture != null else "<空>"),
		background != null and background.texture != null
		and background.texture.resource_path.ends_with("ui_bg_saves.png"))
	_check("U51-U54 槽位四态与 U30/U31 输入框两态已实际接线", check_slot_assets and check_input_assets)
	_check("U38-U41 细滚动条轨道与三态滑块已实际接线（bar=%s）" % str(bar != null),
		check_scroll_assets)

	# 有快照 -> 战场
	var r1: Dictionary = page.resume_slot(1)
	_check("有快照的存档继续到战场（%s）" % str(r1.get("scene", "")),
		bool(r1.get("ok", false)) and str(r1.get("scene", "")).ends_with("battle.tscn"))
	_check("BattleRequest 带上了快照", BattleRequestClass.has_pending())
	var req: Dictionary = BattleRequestClass.take()
	_check("请求里的关卡/地图/快照一致（%s）" % str(req.get("level_id", "")),
		str(req.get("level_id", "")) == "fairy_village_01"
		and str((req.get("snapshot", {}) as Dictionary).get("chapter", "")) == "wave_1")
	_check("请求里带队伍（%d）" % (req.get("party", []) as Array).size(),
		(req.get("party", []) as Array).size() == 1)

	# 没快照 -> 真实鼠标点击槽位，必须真的切到选关页（不是只断言返回值）。
	await _click_control(page.slot_card(3))
	await _frames(6)
	var switched: Node = current_scene
	var switched_path: String = switched.scene_file_path if switched != null else "<无>"
	_check("真实鼠标点击没有快照的槽位 3 后进入选关页（%s）" % switched_path,
		switched != null and switched_path.ends_with("level_select.tscn"))

	if is_instance_valid(page):
		page.queue_free()
	store.clear_all_for_tests()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _static_ui_texts(page: Node) -> Array[String]:
	var out: Array[String] = []
	# 存档名、章节、时间是玩家/数据驱动的动态文本，不套用「界面文案」禁令。
	var dynamic_labels: Array[String] = ["Name", "Chapter", "Time", "NameLabel", "MetaLabel"]
	for node: Node in page.find_children("*", "Control", true, false):
		if node is Label:
			if dynamic_labels.has(String(node.name)):
				continue
			out.append((node as Label).text)
		elif node is Button:
			out.append((node as Button).text)
		elif node is LineEdit:
			out.append((node as LineEdit).placeholder_text)
	return out


func _style_texture_path(node: Control, state: String) -> String:
	if node == null:
		return ""
	var box: StyleBox = node.get_theme_stylebox(state)
	if box is StyleBoxTexture:
		var texture: Texture2D = (box as StyleBoxTexture).texture
		if texture != null:
			return texture.resource_path
	return ""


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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
