extends SceneTree
## 选关界面守卫：读到关卡目录、点卡片记住选择并进入选人（不真的切场景由 enter_level 返回值判定）。
const Scene = preload("res://scenes/ui/level_select.tscn")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 选关界面 ===")
	LevelPickClass.set_pick("", "")
	var page = Scene.instantiate()
	root.add_child(page)
	await process_frame
	await process_frame
	var cards: Array = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			cards.append(node)
	# 卡数量必须与关卡目录**数据驱动**一致（以前硬编码 1 张：加第二关就会红，
	# 那是把测试耦合写进了断言，不是真回归）
	_check("关卡卡数量与关卡目录一致（%d / %d）" % [cards.size(), page._levels.size()],
		cards.size() == page._levels.size() and cards.size() >= 2)
	var ids: Array[String] = []
	for card: Node in cards:
		ids.append(str(card.get_meta("level_id")))
	_check("两张关卡卡都在（%s）" % str(ids),
		ids.has("fairy_village_01") and ids.has("betegale_lake_01"))
	var entry: Array = []
	for level: Dictionary in page._levels:
		entry.append(level)
	_check("关卡目录有 level_path", not entry.is_empty() and str(entry[0].get("level_path", "")).ends_with("fairy_village_01.json"))
	if not entry.is_empty():
		var entered: bool = page.enter_level(entry[0])
		_check("点关卡能进入", entered)
		_check("记住了关卡选择", LevelPickClass.has_pick() and LevelPickClass.id == "fairy_village_01")
	LevelPickClass.set_pick("", "")
	page.queue_free()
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
