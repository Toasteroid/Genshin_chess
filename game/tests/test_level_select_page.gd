extends SceneTree
## 选关界面守卫：卡数量数据驱动、点卡进选人、**两张卡等高**、**已通关徽标**（用户 2026-12-13 报障）。
const Scene = preload("res://scenes/ui/level_select.tscn")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 选关界面 ===")
	await _test_layout_and_click()
	await _test_cleared_badge()
	LevelPickClass.set_pick("", "")
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_layout_and_click() -> void:
	LevelPickClass.set_pick("", "")
	var page = Scene.instantiate()
	root.add_child(page)
	await _frames(4)
	var cards: Array = _cards(page)
	_check("关卡卡数量与关卡目录一致（%d / %d）" % [cards.size(), page._levels.size()],
		cards.size() == page._levels.size() and cards.size() >= 2)
	var ids: Array[String] = []
	for card: Node in cards:
		ids.append(str(card.get_meta("level_id")))
	_check("两张关卡卡都在（%s）" % str(ids),
		ids.has("fairy_village_01") and ids.has("betegale_lake_01"))
	var by_id: Dictionary = {}
	for card: Node in cards:
		by_id[str(card.get_meta("level_id"))] = card
	_check("后续节点数自动读 Graph：vol1=1 / vol2=1 / vol3=1（vol4）/ vol4=1（vol5）/ vol5=1（vol6）/ vol6=0（终点）",
		_has_text(by_id.get("fairy_village_01"), "后续 1 个节点")
		and _has_text(by_id.get("betegale_lake_01"), "后续 1 个节点")
		and _has_text(by_id.get("fairy_village_trainground"), "后续 1 个节点")
		and _has_text(by_id.get("fairy_village_trainground_2"), "后续 1 个节点")
		and _has_text(by_id.get("winter_palace_01"), "后续 1 个节点")
		and _has_text(by_id.get("winter_palace_plaza"), "后续 0 个节点"))

	# 用户 2026-12-31：epic（史诗级）= 金色序号/标题 + 「史诗级」标记（数据源 LevelContract.difficulty）
	var epic_row: Node = by_id.get("winter_palace_01")
	_check("vol5 行 meta：difficulty=epic / epic=true / high_difficulty=true",
		epic_row != null and str(epic_row.get_meta("difficulty", "")) == "epic"
		and bool(epic_row.get_meta("epic", false)) and bool(epic_row.get_meta("high_difficulty", false)))
	_check("vol5 行有「史诗级」标记（不是「高难度」）",
		epic_row != null and _has_text(epic_row, "史诗级") and not _has_text(epic_row, "高难度"))
	var normal_row: Node = by_id.get("fairy_village_01")
	_check("普通关行 meta：difficulty=normal / epic=false",
		normal_row != null and str(normal_row.get_meta("difficulty", "")) == "normal"
		and not bool(normal_row.get_meta("epic", false)))
	var epic_title: Label = epic_row.find_child("LevelTitle", true, false) as Label if epic_row != null else null
	var normal_title: Label = normal_row.find_child("LevelTitle", true, false) as Label if normal_row != null else null
	_check("vol5 标题金色（#8a6210），普通关标题不是金色",
		epic_title != null and epic_title.get_theme_color("font_color") == Color("8a6210")
		and normal_title != null and normal_title.get_theme_color("font_color") != Color("8a6210"))
	var epic_index: Label = epic_row.find_child("IndexLabel", true, false) as Label if epic_row != null else null
	_check("vol5 序号金色（#8a6210）", epic_index != null and epic_index.get_theme_color("font_color") == Color("8a6210"))

	# 高度必须统一（用户 2026-12-13：两张卡高度不一样）
	var heights: Array[float] = []
	for card: Control in cards:
		heights.append(card.size.y)
	var same_height: bool = true
	for height: float in heights:
		if absf(height - heights[0]) > 1.0:
			same_height = false
	_check("两张卡等高（%s）" % str(heights), same_height)

	var entry: Array = []
	for level: Dictionary in page._levels:
		entry.append(level)
	_check("关卡目录有 level_path",
		not entry.is_empty() and str(entry[0].get("level_path", "")).ends_with("fairy_village_01.json"))
	if not entry.is_empty():
		var entered: bool = page.enter_level(entry[0])
		_check("点关卡能进入", entered)
		_check("记住了关卡选择", LevelPickClass.has_pick() and LevelPickClass.id == "fairy_village_01")
	LevelPickClass.set_pick("", "")
	page.queue_free()
	await _frames(2)


## 已通关：进度里有这个关卡时，卡片要显示「已通关」并变成「再次挑战」，
## 而且**高度不能变**（徽标行永远占位）。
func _test_cleared_badge() -> void:
	# 进度只有一份：直接用 /root/Save 的 progress（boot 到 headless 测试目录）
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save != null:
		save.ensure()
		save.progress.load_from_dict({"cleared": ["fairy_village_01"], "unlocked": ["betegale_lake_01"]})
	var page = Scene.instantiate()
	root.add_child(page)
	await _frames(4)
	var cards: Array = _cards(page)
	var cleared_card: Control = null
	var other_card: Control = null
	for card: Control in cards:
		if str(card.get_meta("level_id")) == "fairy_village_01":
			cleared_card = card
		else:
			other_card = card
	_check("找到已通关卡与另一张卡", cleared_card != null and other_card != null)
	if cleared_card == null or other_card == null:
		page.queue_free()
		return
	_check("已通关卡显示「已通关」徽标", _has_text(cleared_card, "已通关"))
	var button: Button = _enter_button(cleared_card)
	_check("已通关卡的按钮变成「再次挑战」（%s）" % (button.text if button != null else "<无按钮>"),
		button != null and button.text == "再次挑战")
	_check("未通关的卡没有「已通关」徽标", not _has_text(other_card, "已通关"))
	# 用户报障的核心：通关后卡片高度不能变
	_check("通关后两张卡仍然等高（%.0f / %.0f）" % [cleared_card.size.y, other_card.size.y],
		absf(cleared_card.size.y - other_card.size.y) <= 1.0)
	page.queue_free()
	await _frames(2)
	if save != null:
		save.progress.load_from_dict({})


func _cards(page) -> Array:
	var out: Array = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			out.append(node)
	return out


## 卡片里某段文字是否存在（Label / Button 都算）。
func _has_text(card: Node, needle: String) -> bool:
	for node: Node in card.find_children("*", "Label", true, false):
		if str((node as Label).text).contains(needle):
			return true
	for node: Node in card.find_children("*", "Button", true, false):
		if str((node as Button).text).contains(needle):
			return true
	return false


func _enter_button(card: Node) -> Button:
	for node: Node in card.find_children("*", "Button", true, false):
		return node as Button
	return null


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
