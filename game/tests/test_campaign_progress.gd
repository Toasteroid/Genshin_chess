extends SceneTree
## 通关进度守卫：
## ① CampaignProgress 是纯内存数据对象（无 store/slot/读写盘）；唯一落盘入口是 Save.mark_cleared；
## ② 选关页对已通关节点显示「已通关」、未解锁节点按钮禁用；
## ③ 尾声场景播完会经 /root/Save 记录通关（数据里的 level_id；解锁由战役图推导）。

var DIR: String = "user://saves_test_campaign_%d" % OS.get_process_id()
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 通关进度 ===")
	var store: SaveStore = SaveStore.new()
	store.dir = DIR
	store.clear_all_for_tests()
	var seed_data: SaveData = SaveData.new()
	seed_data.slot = 1
	seed_data.level_id = "fairy_village_01"
	var seeded: Dictionary = store.save(seed_data)
	_check("能造一个残留档（%s）" % str(seeded.get("reason", "")), bool(seeded.get("ok", false)))
	store.clear_all_for_tests()
	_check("clear_all_for_tests 真的清空目录（残留 %d 个槽位）" % store.list_slots().size(),
		store.list_slots().is_empty())

	var save: Node = get_root().get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save == null:
		_quit()
		return
	save.boot(1, DIR)
	save.store.clear_all_for_tests()
	save.boot(1, DIR)
	var progress: CampaignProgress = save.progress
	_check("初始进度可读（空）", progress.cleared.is_empty())

	_check("fairy_village_01 属于 vol1（%s）" % CampaignProgress.volume_of("fairy_village_01"),
		CampaignProgress.volume_of("fairy_village_01") == "vol1")
	_check("未知关卡没有归属（%s）" % CampaignProgress.volume_of("no_such_level"),
		CampaignProgress.volume_of("no_such_level").is_empty())
	var bogus: Dictionary = progress.apply_cleared("no_such_level", [])
	_check("未知关卡拒绝记通关（%s）" % str(bogus.get("reason", "")),
		not bool(bogus.get("ok", true)) and not progress.is_cleared("no_such_level"))
	_check("vol1 没有声明能解锁它的前序卷（%s）" % str(CampaignProgress.declared_unlocks_from("vol1")),
		CampaignProgress.declared_unlocks_from("vol1").is_empty())

	# 纯内存序列化往返（不离盘）
	progress.load_from_dict({"cleared": ["fairy_village_01"], "unlocked": ["betegale_lake_01"]})
	var roundtrip: Dictionary = progress.to_progress_dict()
	_check("内存序列化往返保留 cleared/unlocked",
		(roundtrip.get("cleared", []) as Array).has("fairy_village_01")
		and (roundtrip.get("unlocked", []) as Array).has("betegale_lake_01"))
	save.boot(1, DIR)

	# ① 唯一落盘入口 Save.mark_cleared
	var result: Dictionary = save.mark_cleared("fairy_village_01")
	_check("记录通关成功（%s）" % str(result.get("reason", "")), bool(result.get("ok", false)))
	_check("内存里已通关", save.is_cleared("fairy_village_01"))
	_check("内存里解锁了下一关（%s）" % str(progress.unlocked), progress.is_unlocked("betegale_lake_01"))
	var disk: SaveData = store.load_slot(1)
	var disk_progress: Dictionary = disk.progress if disk != null else {}
	_check("盘上 cleared 含 fairy_village_01", (disk_progress.get("cleared", []) as Array).has("fairy_village_01"))
	_check("盘上 unlocked 含 betegale_lake_01", (disk_progress.get("unlocked", []) as Array).has("betegale_lake_01"))
	save.boot(1, DIR)
	_check("重新读档后仍已通关", save.is_cleared("fairy_village_01"))
	_check("重新读档后仍已解锁", save.progress.is_unlocked("betegale_lake_01"))

	# 守卫：CampaignProgress 是纯内存对象（没有 setup/load_progress/mark_cleared/store）
	var cp_script: GDScript = load("res://scripts/systems/save/campaign_progress.gd") as GDScript
	var names: Array = cp_script.get_script_method_list().map(func(m: Dictionary) -> String: return str(m.get("name", "")))
	_check("CampaignProgress 只有 apply_cleared/load_from_dict/to_progress_dict（无 mark_cleared/load_progress/setup）",
		names.has("apply_cleared") and names.has("load_from_dict") and names.has("to_progress_dict")
		and not names.has("mark_cleared") and not names.has("load_progress") and not names.has("setup"))
	var cp_source: String = FileAccess.get_file_as_string("res://scripts/systems/save/campaign_progress.gd")
	_check("CampaignProgress 源码不引用 save_store/持有 store/load_slot",
		not cp_source.contains("save_store.gd") and not cp_source.contains("_store")
		and not cp_source.contains("load_slot(") and not cp_source.contains("SaveStoreClass"))

	# 选关页徽标（直接读 /root/Save 的进度；无测试注入钩子）
	var page = load("res://scenes/ui/level_select.tscn").instantiate()
	get_root().add_child(page)
	await _frames(3)
	var card: Control = _find_card(page, "fairy_village_01")
	_check("选关页找到妖精村节点", card != null)
	if card != null:
		_check("已通关节点显示徽标", _has_text(card, "已通关"))
		var button: Button = _find_button(card)
		_check("已通关按钮变成「再次挑战」（%s）" % (button.text if button != null else "-"),
			button != null and button.text == "再次挑战")
	page.queue_free()
	await _frames(1)

	# ③ 尾声场景写进度：走 /root/Save（测试把 Save 指向测试目录），先清空再播完
	save.store.clear_all_for_tests()
	save.boot(1, DIR)
	var house = load("res://scenes/battle/house.tscn").instantiate()
	house.return_on_finish = false
	get_root().add_child(house)
	await _frames(4)
	var guard: int = 0
	while guard < 40 and house.view != null and house.view.is_busy():
		house.view.advance()
		await _frames(2)
		guard += 1
	await _frames(4)
	_check("尾声播完（finished）", house.finished)
	var persisted: SaveData = store.load_slot(1)
	var p_progress: Dictionary = persisted.progress if persisted != null else {}
	_check("尾声播完写入了通关（%s）" % str(p_progress.get("cleared", [])),
		(p_progress.get("cleared", []) as Array).has("fairy_village_01"))
	_check("尾声播完解锁了第二关（%s）" % str(p_progress.get("unlocked", [])),
		(p_progress.get("unlocked", []) as Array).has("betegale_lake_01"))
	house.queue_free()
	await _frames(1)
	save.store.clear_all_for_tests()
	_quit()


func _find_card(root: Node, level_id: String) -> Control:
	for child: Node in root.find_children("*", "PanelContainer", true, false):
		if child.has_meta("level_id") and str(child.get_meta("level_id")) == level_id:
			return child as Control
	return null


func _has_text(root: Node, needle: String) -> bool:
	for label: Node in root.find_children("*", "Label", true, false):
		if (label as Label).text.contains(needle):
			return true
	return false


func _find_button(root: Node) -> Button:
	for child: Node in root.find_children("*", "Button", true, false):
		return child as Button
	return null


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
