extends SceneTree
## P2 选人界面守卫（2026-12-27 重制版）：晨雪玻璃版式 + 右上切角卡片 + 卷宗详情 +
## 自由选人接口（底部「自由选人模式」提示 / 多选对勾 / 上限拒绝不静默 / 未接入出击拒绝）。
## 保留旧语义：两张卡、技能展示、没有禁用字符、出击写存档并设置战斗请求、默认关卡来自数据。
const PageScene = preload("res://scenes/ui/party_select.tscn")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")
var _checks: int = 0
var _failures: int = 0
var _page: Control = null


func _initialize() -> void:
	print("=== 选人界面 ===")
	_page = PageScene.instantiate()
	root.add_child(_page)
	await process_frame
	await process_frame
	await process_frame
	var cards: Array[Control] = _unit_cards()
	_check("两张单位卡", cards.size() == 2)
	_check("卡上有关键角色", cards.any(func(c: Control) -> bool: return str(c.get_meta("unit_config")) == "alyosha")
		and cards.any(func(c: Control) -> bool: return str(c.get_meta("unit_config")) == "vodyanitsa"))
	_check("卡片是真实 Button 且尺寸为 196×236 切角卡",
		cards.all(func(c: Control) -> bool: return c is Button and c.custom_minimum_size == Vector2(196.0, 236.0)))

	var joined: String = _labels_join()
	# 「·」只允许出现在文档原文的人名/技能名里；UI 文案（标题/状态/按钮）不得用它做分隔
	var stripped: String = joined.replace("阿廖莎·林德贝克五世", "").replace("精确瞄准·I", "")
	_check("UI 文案没有「·」分隔符", not stripped.contains("·"))
	_check("界面上没有「|」", not joined.contains("|"))
	_check("默认详情是第一个单位（精确瞄准）", joined.contains("精确瞄准"))
	_check("新标题栏包含「出击准备」与关卡名/地形（不再重复关卡名拼标题）",
		joined.contains("出击准备") and joined.contains("妖精村") and joined.contains("地形 115 × 90"))
	_page._select_unit("vodyanitsa")
	await process_frame
	await process_frame
	var after_join: String = _labels_join()
	_check("切换选中后详情显示沃雅妮莎的技能（伴尔共沦）", after_join.contains("伴尔共沦"))
	_check("展示了角色名与元素", after_join.contains("沃雅妮莎") and after_join.contains("冰"))
	_check("英文名在中文名之前（Alyosha Lindbeck V）", _english_before_chinese("alyosha", "Alyosha Lindbeck V", "阿廖莎·林德贝克五世"))
	_check("图鉴显示名生效（沃雅妮莎，不再把 Vodyanitsa 当中文名）", after_join.contains("沃雅妮莎") and after_join.contains("Vodyanitsa"))
	# 卡片本身是点击层：全尺寸 Button（真实鼠标点击走它）
	var alyosha_card: Button = _card_of("alyosha")
	var vodyanitsa_card: Button = _card_of("vodyanitsa")
	_check("卡片有独立点击层（全尺寸 Button）",
		alyosha_card != null and vodyanitsa_card != null
		and alyosha_card.size.x == 196.0 and alyosha_card.size.y == 236.0)
	if vodyanitsa_card != null:
		vodyanitsa_card.pressed.emit()
		await process_frame
		_check("点击卡片能切换选中（%s）" % _page._selected, _page._selected == "vodyanitsa")
	# 真实像素点击：整卡 Button + 子节点 ignore 鼠标，真实 GUI 命中链也能切人
	_page._select_unit("alyosha")
	await process_frame
	await _click_control(vodyanitsa_card)
	_check("真实像素点击卡片切换选中（%s）" % _page._selected, _page._selected == "vodyanitsa")
	await _click_control(alyosha_card)
	_check("真实像素点击另一张卡片切换选中（%s）" % _page._selected, _page._selected == "alyosha")
	var previews: Array = []
	for node: Node in _page.find_children("*", "Node2D", true, false):
		if node.has_method("rotate_next"):
			previews.append(node)
	_check("左侧小人预览已创建（2 个）", previews.size() == 2)
	var empty_slots: int = 0
	for node: Node in _page.find_children("*", "Control", true, false):
		if node.has_meta("empty_slot"):
			empty_slots += 1
	_check("3 列补空槽：2 人 → 1 个空槽（%d）" % empty_slots, empty_slots == 1)
	_check("空槽有「空位」文案", _labels_join().contains("空位"))
	var first_facing: String = previews[0].facing() if not previews.is_empty() else ""
	var cycle: Array[String] = []
	for step: int in 4:
		cycle.append(previews[0].rotate_next())
	_check("旋转顺序 前 右 后 左 一圈回到起点（%s → %s）" % [first_facing, " ".join(cycle)],
		first_facing == "south" and cycle.size() == 4
		and cycle[0] == "east" and cycle[1] == "north" and cycle[2] == "west" and cycle[3] == "south")
	_check("右侧详情显示技能与武器", after_join.contains("技能") and after_join.contains("主武器"))

	# 快速切换单位：详情面板子节点数必须稳定（只清自己的子节点、不堆积）
	var before_children: int = _page._detail.get_child_count()
	for round_index: int in 6:
		_page._select_unit("vodyanitsa" if round_index % 2 == 0 else "alyosha")
	await process_frame
	await process_frame
	var after_children: int = _page._detail.get_child_count()
	_check("反复切换后详情节点不堆积（%d → %d）" % [before_children, after_children],
		after_children <= before_children + 1)

	# 主武器/副武器/护甲/小道具：切角浅玻璃选择器 + 浅玻璃 PopupMenu（不再是默认 OptionButton/TabContainer）
	var pickers: Array = []
	for node: Node in _page.find_children("*", "Button", true, false):
		if node.has_meta("loadout_slot"):
			pickers.append(node)
	_check("存在四件套选择器（主/副/护甲/小道具）", pickers.size() == 4)
	var popup_ok: bool = true
	for picker: Button in pickers:
		var popup: PopupMenu = picker.get_node_or_null("PickerMenu") as PopupMenu
		if popup == null or popup.theme == null or popup.theme.get_stylebox("panel", "PopupMenu") == null \
				or popup.theme.get_stylebox("hover", "PopupMenu") == null:
			popup_ok = false
		if not picker.has_theme_stylebox_override("normal") or not picker.has_theme_stylebox_override("hover") \
				or not picker.has_theme_stylebox_override("pressed") or not picker.has_theme_stylebox_override("focus"):
			popup_ok = false
	_check("选择器四态样式齐全 + 下拉弹层为浅玻璃切角主题", pickers.size() == 4 and popup_ok)
	_check("旧 OptionButton 已退役", _page.find_children("*", "OptionButton", true, false).is_empty())
	var tabs: Array = []
	for node: Node in _page.find_children("*", "Button", true, false):
		if node.has_meta("loadout_tab"):
			tabs.append(node)
	_check("右侧底部有四页签（主/副/护甲/小道具）",
		tabs.size() == 4 and tabs.map(func(b: Button) -> String: return b.text) == ["主武器", "副武器", "护甲", "小道具"])
	_check("旧默认 TabContainer 已退役", _page.find_children("*", "TabContainer", true, false).is_empty())
	_check("详情页签有信息片（主武器）", _has_node_named("TabInfo")
		and (_page.find_child("TabInfo", true, false) as Label).text.contains("伤害"))
	# 切页签不重建整卷宗（只换信息片文案）
	var gear_tab: Button = _loadout_tab("gear")
	if gear_tab != null:
		gear_tab.pressed.emit()
		await process_frame
		_check("点击「小道具」页签 → 信息片切到小道具（无 → 无）",
			(_page.find_child("TabInfo", true, false) as Label).text == "无")
		var main_tab: Button = _loadout_tab("main")
		if main_tab != null:
			main_tab.pressed.emit()
			await process_frame
	_check("有出击按钮", _find_button("出击") != null)
	# 用户 2026-12-13 报障：出击按钮偏大，底栏溢出到画面外（重制版统一高 40）。
	var launch_button: Button = _find_button("出击")
	var back_button: Button = _find_button("返回主页")
	_check("出击按钮高度与返回主页按钮一致（%0.0f / %0.0f）" % [
		launch_button.custom_minimum_size.y if launch_button != null else -1.0,
		back_button.custom_minimum_size.y if back_button != null else -1.0],
		launch_button != null and back_button != null
			and absf(launch_button.custom_minimum_size.y - back_button.custom_minimum_size.y) <= 0.5)
	_check("出击按钮高度 ≤ 48（%0.0f）" % (launch_button.custom_minimum_size.y if launch_button != null else -1.0),
		launch_button != null and launch_button.custom_minimum_size.y <= 48.0)
	_check("旧的底栏「返回」按钮已退役", _find_button("返回") == null)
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
	_check("立绘覆盖层宽 622（新比例，盖住名单区）", _page._art_overlay.size.x > 600.0 and _page._art_overlay.size.x < 640.0)
	var overlay_rect: Rect2 = _page._art_overlay.get_global_rect()
	var detail_rect: Rect2 = _page._detail_panel.get_global_rect()
	_check("覆盖层右边界贴住卷宗左边界（间隙 %0.0fpx，应为 16）" % (detail_rect.position.x - overlay_rect.end.x),
		absf((detail_rect.position.x - overlay_rect.end.x) - 16.0) < 2.0)
	_check("立绘淡入且加载到图（%s）" % str(_page._art_texture.texture),
		_page.artwork_visible() and _page._art_texture.texture != null)
	_page._art_button.pressed.emit()
	await create_timer(0.5).timeout
	_check("再点一次收起且不留竖线", not _page._art_expanded and not _page._art_overlay.visible
		and _find_button("切换立绘").text == "切换立绘")
	# 展开状态下切到 NPC：必须自动收起，且按钮隐藏
	_page._art_button.pressed.emit()
	await create_timer(0.5).timeout
	_page._select_unit("alyosha")
	await create_timer(0.45).timeout
	_check("切到 NPC 自动收起立绘", not _page._art_expanded and not _page._art_overlay.visible)
	_check("有返回主页按钮（放在左标题栏底部）", _find_button("返回主页") != null)

	# 改一件小道具：下拉回调必须刷新详情页签，并写进请求/存档
	_page._on_loadout_changed("alyosha", "gear", "bandage")
	await process_frame
	await process_frame
	var gear_texts: Array[String] = []
	for node: Node in _page.find_children("*", "Label", true, false):
		gear_texts.append((node as Label).text)
	_check("小道具页签显示绷带属性", "".join(gear_texts).contains("绷带"))
	# 真实像素点击页签：主武器 ↔ 小道具（浅玻璃分段页签走真实点击链）
	var main_tab_btn: Button = _loadout_tab("main")
	var gear_tab_btn: Button = _loadout_tab("gear")
	await _click_control(main_tab_btn)
	_check("真实像素点击主武器页签 → 信息片切回武器属性",
		(_page.find_child("TabInfo", true, false) as Label).text.contains("伤害"))
	await _click_control(gear_tab_btn)
	_check("真实像素点击小道具页签 → 信息片切回绷带属性",
		(_page.find_child("TabInfo", true, false) as Label).text.contains("绷带"))
	_check("小道具选择器显示已选绷带", _selector_of("gear") != null
		and _selector_of("gear").text.contains("绷带") and str(_selector_of("gear").get_meta("selected_id", "")) == "bandage")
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
	_check("默认 null 配装规范为空串（不再把 <null> 写进请求：armor=%s）" % str(first_member.get("armor", "")),
		str(first_member.get("armor", "")) == "" and str(first_member.get("gear", "")) == "bandage")
	_check("请求只能取一次", not BattleRequestClass.has_pending())
	store.clear_all_for_tests()

	await _test_free_selection_interface()
	await _test_default_level_from_data()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 自由选人接口（预留）

func _test_free_selection_interface() -> void:
	print("-- 自由选人接口（默认关闭；开启后底部提示/多选对勾/上限拒绝/出击守卫） --")
	RejectClass.clear()
	_page._select_unit("alyosha")
	await process_frame
	_check("旧行为：默认不是自由选人模式", not _page.is_free_selection_available()
		and not _page.is_free_selection_mode() and not _page._free_hint.visible)
	_check("接口方法齐全（设置/查询候选/上限/已选/提示文案）",
		_page.has_method("set_free_selection_available")
		and _page.has_method("is_free_selection_available") and _page.has_method("is_free_selection_mode")
		and _page.has_method("free_selection_candidates") and _page.has_method("free_selection_max")
		and _page.has_method("free_selection_selected") and _page.has_method("free_selection_hint_text")
		and _page.free_selection_hint_text() == "自由选人模式")
	_check("自由选人提示文案固定在底部节点（FreeModeHintLabel）",
		_page._free_hint_label.text == "自由选人模式"
		and _page._free_hint.get_global_rect().position.y > _page.get_global_rect().position.y + 700.0)

	# 开启：候选人 2 人、上限 2、默认全选；底部出现提示；卡片右上角对勾
	_page.set_free_selection_available(true, ["alyosha", "vodyanitsa"], 2)
	await process_frame
	_check("开启自由选人模式：可用/候选 2/上限 2/已选 2",
		_page.is_free_selection_available() and _page.free_selection_candidates() == ["alyosha", "vodyanitsa"]
		and _page.free_selection_max() == 2 and _page.free_selection_selected() == ["alyosha", "vodyanitsa"])
	_check("底部显示「自由选人模式」提示", _page._free_hint.visible and _page._free_hint_label.text == "自由选人模式")
	_check("多选对勾可见（两张卡右上角 kit.icon.check）",
		_check_node("alyosha") != null and _check_node("alyosha").visible
		and _check_node("vodyanitsa") != null and _check_node("vodyanitsa").visible
		and bool(_card_of("alyosha").get_meta("free_selected", false))
		and bool(_card_of("vodyanitsa").get_meta("free_selected", false)))
	var hint_rect: Rect2 = _page._free_hint.get_global_rect()
	_check("自由选人提示在底栏内且不与出击按钮重叠",
		hint_rect.end.y <= _page.get_global_rect().end.y
		and hint_rect.end.x <= _find_button("出击").get_global_rect().position.x)

	# 多选切换：点掉沃雅妮莎 → 只剩阿廖莎，对勾隐藏；再点 → 又勾上
	var vodyanitsa_card: Button = _card_of("vodyanitsa")
	if vodyanitsa_card != null:
		await _click_control(vodyanitsa_card)
		_check("真实像素点击候选人可取消多选（对勾隐藏，视图切到该角色）",
			_page.free_selection_selected() == ["alyosha"]
			and not _check_node("vodyanitsa").visible and _check_node("alyosha").visible
			and _page._selected == "vodyanitsa")
		vodyanitsa_card.pressed.emit()
		await process_frame
		_check("再点候选人可重新勾选（多选恢复 2 人）",
			_page.free_selection_selected() == ["alyosha", "vodyanitsa"]
			and _check_node("vodyanitsa").visible and _check_node("alyosha").visible)

	# 上限拒绝：最多 1 人，初始只勾阿廖莎；点沃雅妮莎必须拒绝且控制台/界面双留痕
	_page.set_free_selection_available(true, ["alyosha", "vodyanitsa"], 1, ["alyosha"])
	await process_frame
	RejectClass.clear()
	if vodyanitsa_card != null:
		vodyanitsa_card.pressed.emit()
		await process_frame
		_check("超出上限时拒绝勾选（仍只有阿廖莎）",
			_page.free_selection_selected() == ["alyosha"]
			and not _check_node("vodyanitsa").visible and _check_node("alyosha").visible)
		_check("上限拒绝不静默：Reject 记录 + 底栏可见文案",
			RejectClass.contains("自由选人已满")
			and _page._status.text.contains("自由选人已满") and _page._status.visible)
	# 自由选人结果与固定名单不一致时：出击组队必须明确拒绝（真正的自由选人队伍构建尚未接入）
	RejectClass.clear()
	var blocked: Dictionary = _page._build_party_members()
	_check("自由选人未接出击逻辑：组队明确拒绝且留痕",
		not bool(blocked.get("ok", true)) and str(blocked.get("reason", "")).contains("自由选人")
		and RejectClass.contains("自由选人逻辑尚未接入"))
	_page._on_launch_pressed()
	_check("拒绝出击同步写底栏文案", _page._status.text.contains("自由选人") and _page._status.visible)

	# 关闭：提示隐藏、对勾隐藏、恢复单选查看
	_page.set_free_selection_available(false)
	await process_frame
	_check("关闭自由选人模式：提示隐藏/对勾全隐藏/状态清空",
		not _page.is_free_selection_available() and _page.free_selection_selected().is_empty()
		and not _page._free_hint.visible
		and not _check_node("alyosha").visible and not _check_node("vodyanitsa").visible
		and not bool(_card_of("alyosha").get_meta("free_selected", false)))
	_page._select_unit("alyosha")
	if vodyanitsa_card != null:
		vodyanitsa_card.pressed.emit()
		await process_frame
		vodyanitsa_card.pressed.emit()
		await process_frame
		_check("关闭后仍可单选查看（再点不取消选中）", _page._selected == "vodyanitsa"
			and _page.free_selection_selected().is_empty())

	# 默认候选来自 PartyBuilder.selectable（本关 = 沃雅妮莎）；非法候选必须拒绝且不静默
	_page.set_free_selection_available(true)
	await process_frame
	_check("候选为空时回退 PartyBuilder.selectable（%s）" % str(_page.free_selection_candidates()),
		_page.free_selection_candidates() == ["vodyanitsa"] and _page.free_selection_selected() == ["vodyanitsa"]
		and _page._free_hint.visible)
	_page.set_free_selection_available(false)
	RejectClass.clear()
	_page.set_free_selection_available(true, ["nobody"])
	await process_frame
	_check("非法候选拒绝开启且不静默",
		not _page.is_free_selection_available() and not _page._free_hint.visible
		and RejectClass.contains("自由选人候选不在本关名单")
		and _page._status.text.contains("自由选人没有可选角色"))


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


# ---------------------------------------------------------------- 读回助手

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
		_page.get_viewport().push_input(event, true)
		await process_frame
	await process_frame
	await process_frame


func _unit_cards() -> Array[Control]:
	var out: Array[Control] = []
	for node: Node in _page.find_children("*", "Button", true, false):
		if node.has_meta("unit_config"):
			out.append(node as Control)
	return out


func _card_of(config: String) -> Button:
	for node: Node in _page.find_children("*", "Button", true, false):
		if node.has_meta("unit_config") and str(node.get_meta("unit_config")) == config:
			return node as Button
	return null


func _check_node(config: String) -> Control:
	var card: Button = _card_of(config)
	if card == null:
		return null
	return card.find_child("FreeSelectCheck", true, false) as Control


func _selector_of(slot: String) -> Button:
	for node: Node in _page.find_children("*", "Button", true, false):
		if str(node.get_meta("loadout_slot", "")) == slot:
			return node as Button
	return null


func _loadout_tab(slot: String) -> Button:
	for node: Node in _page.find_children("*", "Button", true, false):
		if str(node.get_meta("loadout_tab", "")) == slot:
			return node as Button
	return null


func _has_node_named(node_name: String) -> bool:
	return _page.find_child(node_name, true, false) != null


func _labels_join() -> String:
	var labels: Array[String] = []
	for node: Node in _page.find_children("*", "Label", true, false):
		labels.append((node as Label).text)
	return "".join(labels)


func _english_before_chinese(config: String, english: String, chinese: String) -> bool:
	var card: Button = _card_of(config)
	if card == null:
		return false
	var ordered: Array[String] = []
	for node: Node in card.find_children("*", "Label", true, false):
		ordered.append((node as Label).text)
	var en_index: int = ordered.find(english)
	var cn_index: int = ordered.find(chinese)
	return en_index >= 0 and cn_index > en_index


func _find_button(text: String) -> Button:
	for node: Node in _page.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			return node
	return null


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
