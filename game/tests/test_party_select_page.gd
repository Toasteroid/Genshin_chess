extends SceneTree
## P2 选人界面守卫：两张卡、技能展示、没有禁用字符、出击写入存档并设置战斗请求。
const PageScene = preload("res://scenes/ui/party_select.tscn")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
var _checks: int = 0
var _failures: int = 0
var _page: Control = null


func _initialize() -> void:
	print("=== 选人界面 ===")
	_page = PageScene.instantiate()
	root.add_child(_page)
	await process_frame
	await process_frame
	var cards: Array[Control] = []
	for node: Node in _page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("unit_config"):
			cards.append(node)
	_check("两张单位卡", cards.size() == 2)
	_check("卡上有关键角色", cards.any(func(c: Control) -> bool: return str(c.get_meta("unit_config")) == "alyosha")
		and cards.any(func(c: Control) -> bool: return str(c.get_meta("unit_config")) == "vodyanitsa"))

	var labels: Array[String] = []
	for node: Node in _page.find_children("*", "Label", true, false):
		labels.append((node as Label).text)
	var joined: String = "".join(labels)
	# 「·」只允许出现在文档原文的人名/技能名里；UI 文案（标题/状态/按钮）不得用它做分隔
	var stripped: String = joined.replace("阿廖莎·林德贝克五世", "").replace("精确瞄准·I", "")
	_check("UI 文案没有「·」分隔符", not stripped.contains("·"))
	_check("界面上没有「|」", not joined.contains("|"))
	_check("默认详情是第一个单位（精确瞄准）", joined.contains("精确瞄准"))
	_page._select_unit("vodyanitsa")
	await process_frame
	await process_frame
	var after_texts: Array[String] = []
	for node: Node in _page.find_children("*", "Label", true, false):
		after_texts.append((node as Label).text)
	var after_join: String = "".join(after_texts)
	_check("切换选中后详情显示沃雅妮莎的技能（伴尔共沦）", after_join.contains("伴尔共沦"))
	_check("展示了角色名与元素", joined.contains("阿廖莎") and joined.contains("冰"))
	_check("英文名在中文名之前（Alyosha Lindbeck V）", joined.contains("Alyosha Lindbeck V"))
	# 卡片点击层：每张卡必须有一个全尺寸的透明 Button（真实鼠标点击走它）
	if cards.size() == 2:
		var tile: Control = cards[1]
		var hit: Button = null
		for child: Node in tile.get_children():
			if child is Button:
				hit = child
		_check("卡片有独立点击层（全尺寸）", hit != null and hit.size.x > 0 and hit.size.y > 0)
		if hit != null:
			hit.pressed.emit()
			_check("点击层能切换选中（%s）" % _page._selected, _page._selected == "vodyanitsa")
	var previews: Array = []
	for node: Node in _page.find_children("*", "Node2D", true, false):
		if node.has_method("rotate_next"):
			previews.append(node)
	_check("左侧小人预览已创建（2 个）", previews.size() == 2)
	var empty_slots: int = 0
	for node: Node in _page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("empty_slot"):
			empty_slots += 1
	_check("本行补满 4 格：2 人 → 2 个空槽（%d）" % empty_slots, empty_slots == 2)
	var first_facing: String = previews[0].facing() if not previews.is_empty() else ""
	var cycle: Array[String] = []
	for step: int in 4:
		cycle.append(previews[0].rotate_next())
	_check("旋转顺序 前 右 后 左 一圈回到起点（%s → %s）" % [first_facing, " ".join(cycle)],
		first_facing == "south" and cycle.size() == 4
		and cycle[0] == "east" and cycle[1] == "north" and cycle[2] == "west" and cycle[3] == "south")
	_check("右侧详情显示技能与武器", joined.contains("技能") and joined.contains("主武器"))

	# 快速切换页签：详情面板子节点数必须稳定（旧实现 queue_free 延迟会堆积）
	var before_children: int = _page._detail.get_child_count()
	for round_index: int in 6:
		_page._select_unit("vodyanitsa" if round_index % 2 == 0 else "alyosha")
	await process_frame
	await process_frame
	var after_children: int = _page._detail.get_child_count()
	_check("反复切换页签后详情节点不堆积（%d → %d）" % [before_children, after_children],
		after_children <= before_children + 1)

	# 主武器下拉：弹层必须是深蓝圆角主题，而不是默认灰黑
	var pickers: Array = []
	for node: Node in _page.find_children("*", "OptionButton", true, false):
		pickers.append(node)
	_check("存在四件套下拉（主/副/护甲/小道具）", pickers.size() >= 4)
	var tabs: Array = []
	for node: Node in _page.find_children("*", "TabContainer", true, false):
		tabs.append(node)
	_check("右侧底部有四页签属性面板", tabs.size() >= 1 and (tabs[0] as TabContainer).get_tab_count() == 4)
	if not pickers.is_empty():
		var picker: OptionButton = pickers[0]
		var popup: PopupMenu = picker.get_popup()
		_check("下拉弹层挂了主题", popup.theme != null)
		_check("下拉弹层有圆角面板样式", popup.theme != null and popup.theme.get_stylebox("panel", "PopupMenu") != null)
		_check("下拉框有 pressed/focus 样式", picker.has_theme_stylebox_override("pressed") and picker.has_theme_stylebox_override("focus"))
	_check("有出击按钮", _find_button("出击") != null)
	# 用户 2026-12-13 报障：出击按钮偏大，底栏溢出到画面外。
	var launch_button: Button = _find_button("出击")
	var back_button: Button = _find_button("返回")
	_check("出击按钮高度与其它底栏按钮一致（%0.0f / %0.0f）" % [
		launch_button.custom_minimum_size.y if launch_button != null else -1.0,
		back_button.custom_minimum_size.y if back_button != null else -1.0],
		launch_button != null and back_button != null
			and absf(launch_button.custom_minimum_size.y - back_button.custom_minimum_size.y) <= 0.5)
	_check("出击按钮高度 ≤ 48（%0.0f）" % (launch_button.custom_minimum_size.y if launch_button != null else -1.0),
		launch_button != null and launch_button.custom_minimum_size.y <= 48.0)
	await process_frame
	await process_frame
	if launch_button != null:
		var page_rect: Rect2 = _page.get_global_rect()
		var button_rect: Rect2 = launch_button.get_global_rect()
		_check("底栏完整落在画面内（按钮底 %.0f / 页底 %.0f）" % [button_rect.end.y, page_rect.end.y],
			button_rect.end.y <= page_rect.end.y + 1.0 and button_rect.position.y >= page_rect.position.y)
	# 阿廖莎是 NPC 且没有立绘 → 按钮必须隐藏（用户 2026-11-25 要求）
	_check("NPC 选中时隐藏切换立绘按钮", _find_button("切换立绘") != null and not _find_button("切换立绘").visible)
	_check("立绘初始收起", not _page._art_expanded and not _page._art_overlay.visible)
	_page._select_unit("vodyanitsa")
	await process_frame
	_check("可操作角色显示切换立绘按钮", _find_button("切换立绘").visible)
	var detail_width_before: float = _page._detail_panel.custom_minimum_size.x
	_page._art_button.pressed.emit()
	await create_timer(0.55).timeout
	_check("展开时侧栏宽度不变（右侧不动，%.0f）" % detail_width_before,
		_page._art_expanded and is_equal_approx(_page._detail_panel.custom_minimum_size.x, detail_width_before))
	_check("立绘覆盖层向左展开（宽 %.0f，应为 960）" % _page._art_overlay.size.x, _page._art_overlay.size.x > 900.0)
	var overlay_right: float = _page._art_overlay.position.x + _page._art_overlay.size.x
	var detail_left: float = _page._detail_panel.get_global_rect().position.x - _page.get_global_rect().position.x
	_check("覆盖层右边界贴住侧栏左边界（间隙 %0.0fpx）" % (detail_left - overlay_right), absf(detail_left - overlay_right - 8.0) < 2.0)
	_check("立绘淡入且加载到图（%s）" % str(_page._art_texture.texture), _page.artwork_visible() and _page._art_texture.texture != null)
	_page._art_button.pressed.emit()
	await create_timer(0.5).timeout
	_check("再点一次收起且不留竖线", not _page._art_expanded and _page._art_overlay.size.x < 4.0 and not _page._art_overlay.visible)
	# 展开状态下切到 NPC：必须自动收起，且按钮隐藏
	_page._art_button.pressed.emit()
	await create_timer(0.5).timeout
	_page._select_unit("alyosha")
	await create_timer(0.45).timeout
	_check("切到 NPC 自动收起立绘", not _page._art_expanded and _page._art_overlay.size.x < 4.0)
	_check("有返回按钮", _find_button("返回") != null)

	# 改一件小道具：下拉回调必须刷新详情页签，并写进请求/存档
	_page._on_loadout_changed("alyosha", "gear", "bandage")
	await process_frame
	await process_frame
	var gear_texts: Array[String] = []
	for node: Node in _page.find_children("*", "Label", true, false):
		gear_texts.append((node as Label).text)
	_check("小道具页签显示绷带属性", "".join(gear_texts).contains("绷带"))
	var store = SaveStoreClass.new()
	store.clear_all_for_tests()
	# 出击必须拆成三步：组队 → 写档 → 发战斗请求（AGENTS §8.6：一个函数不做两件事）
	_check("出击拆成三步（组队/写档/发请求）",
		_page.has_method("_build_party_members") and _page.has_method("_write_party_slot")
		and _page.has_method("_set_battle_request"))
	_check("旧的 _write_save_and_request 已删除", not _page.has_method("_write_save_and_request"))
	var built: Dictionary = _page._build_party_members()
	_check("组队成功（%s）" % str(built.get("reason", "")), bool(built.get("ok", false)))
	var saved: Dictionary = _page._write_party_slot(built.get("members", []))
	_check("出击写入成功（%s）" % str(saved.get("reason", "")), bool(saved.get("ok", false)))
	_page._set_battle_request(built.get("party", []))
	var slot_data = store.load_slot(1)
	_check("存档里有 2 人", slot_data != null and slot_data.party.size() == 2)
	_check("存档写入副武器/护甲/小道具槽位", slot_data != null and slot_data.party.size() > 0
		and slot_data.party[0].has("side_weapon") and slot_data.party[0].has("armor") and slot_data.party[0].has("gear"))
	_check("存档关卡是妖精村", slot_data != null and slot_data.level_id == "fairy_village_01")
	_check("战斗请求已设置", BattleRequestClass.has_pending())
	var request: Dictionary = BattleRequestClass.take()
	_check("请求里带队伍与地图", (request.get("party", []) as Array).size() == 2 and str(request.get("map_path", "")).ends_with("fairy_village_01.json"))
	var first_member: Dictionary = (request.get("party", []) as Array)[0] as Dictionary
	_check("请求携带小道具绷带", str(first_member.get("gear", "")) == "bandage")
	_check("请求只能取一次", not BattleRequestClass.has_pending())
	store.clear_all_for_tests()

	await _test_default_level_from_data()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _find_button(text: String) -> Button:
	for node: Node in _page.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			return node
	return null


# ---------------------------------------------------------------- 默认关卡必须来自数据
## AGENTS §12.2：生产代码不许写死具体地图；兜底关卡必须跟着 campaign.json 走。
func _test_default_level_from_data() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/party_select_page.gd")
	_check("选人页代码里没有写死地图路径", not src.contains("res://data/maps/"))
	var graph: CampaignGraph = CampaignGraph.new()
	_check("campaign.json 能读", graph.load_from_file("res://data/campaign/campaign.json"))
	var expected: String = ""
	if not graph.nodes.is_empty():
		expected = str((graph.nodes[0] as Dictionary).get("level_path", ""))
	_check("默认关卡 = campaign 第一个节点（%s）" % expected,
		not expected.is_empty() and graph.default_level_path() == expected)
	_check("页面兜底用的是数据（%s）" % _page.resolved_level_path, _page.resolved_level_path == expected)
	# 显式 override 优先级最高（编辑器/调试用）
	var page2: Control = PageScene.instantiate()
	page2.level_path_override = "res://data/maps/fairy_village_01.json"
	root.add_child(page2)
	await process_frame
	await process_frame
	_check("level_path_override 优先级最高（%s）" % page2.resolved_level_path,
		page2.resolved_level_path == "res://data/maps/fairy_village_01.json")
	page2.queue_free()
	await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
