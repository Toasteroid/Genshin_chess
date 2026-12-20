extends SceneTree
## 通关进度守卫：
## ① CampaignProgress 是纯内存进度（只读槽位）；**唯一落盘入口是 Save.mark_cleared**；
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
	# clear_all_for_tests 必须**真的**清空目录（2026-12-07 旧实现把 DirAccess 对象当路径拼接）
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

	# 章节归属（DEVELOPMENT.md §7）：进度写入必须知道关卡属于哪一卷
	_check("fairy_village_01 属于 vol1（%s）" % CampaignProgress.volume_of("fairy_village_01"),
		CampaignProgress.volume_of("fairy_village_01") == "vol1")
	_check("未知关卡没有归属（%s）" % CampaignProgress.volume_of("no_such_level"),
		CampaignProgress.volume_of("no_such_level").is_empty())
	var bogus: Dictionary = progress.apply_cleared("no_such_level", [])
	_check("未知关卡拒绝记通关（%s）" % str(bogus.get("reason", "")),
		not bool(bogus.get("ok", true)) and not progress.is_cleared("no_such_level"))
	_check("vol1 没有声明能解锁它的前序卷（%s）" % str(CampaignProgress.declared_unlocks_from("vol1")),
		CampaignProgress.declared_unlocks_from("vol1").is_empty())
	var snapshot: Array = progress.cleared.duplicate()
	progress.load_progress()
	_check("重新读档后已通关集合与内存一致（%s）" % str(progress.cleared),
		progress.cleared == snapshot)

	# ① 唯一落盘入口 Save.mark_cleared：内存 + 盘上都记通关，解锁由战役图推导
	var result: Dictionary = save.mark_cleared("fairy_village_01")
	_check("记录通关成功（%s）" % str(result.get("reason", "")), bool(result.get("ok", false)))
	_check("内存里已通关", save.is_cleared("fairy_village_01"))
	# 战役图里 01 的 next = betegale_lake_01
	_check("内存里解锁了下一关（%s）" % str(progress.unlocked), progress.is_unlocked("betegale_lake_01"))

	# 新实例读回（真的落盘）
	var again: CampaignProgress = CampaignProgress.new()
	again.setup(store, 1)
	again.load_progress()
	_check("读回已通关", again.is_cleared("fairy_village_01"))
	_check("读回已解锁", again.is_unlocked("betegale_lake_01"))

	# 守卫：CampaignProgress 不得再有第二套写入口（mark_cleared 已退役为纯内存 apply_cleared）
	var cp_script: GDScript = load("res://scripts/systems/save/campaign_progress.gd") as GDScript
	var names: Array = cp_script.get_script_method_list().map(func(m: Dictionary) -> String: return str(m.get("name", "")))
	_check("CampaignProgress 没有 mark_cleared 写盘点（只有 apply_cleared）",
		not names.has("mark_cleared") and names.has("apply_cleared"))

	# 选关页徽标
	var page = load("res://scenes/ui/level_select.tscn").instantiate()
	page.progress_override = again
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
	var persisted: CampaignProgress = CampaignProgress.new()
	persisted.setup(store, 1)
	persisted.load_progress()
	_check("尾声播完写入了通关（%s）" % str(persisted.cleared), persisted.is_cleared("fairy_village_01"))
	_check("尾声播完解锁了第二关（%s）" % str(persisted.unlocked), persisted.is_unlocked("betegale_lake_01"))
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
