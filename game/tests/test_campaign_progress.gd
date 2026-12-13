extends SceneTree
## 通关进度守卫：
## ① CampaignProgress 写入/读回（cleared/unlocked）；
## ② 选关页对已通关节点显示「已通关」、未解锁节点按钮禁用；
## ③ 尾声场景播完会记录通关（数据里的 level_id/unlocks）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 通关进度 ===")
	var store: SaveStore = SaveStore.new()
	store.dir = "user://saves_test_campaign_%d" % OS.get_process_id()
	store.clear_all_for_tests()
	# clear_all_for_tests 必须**真的**清空目录（2026-12-07：旧实现把 DirAccess 对象当路径拼接，
	# 删除永远失败且不报错 → PID 复用时残留 slot_1.json 让下面第一条断言随机变红）。
	var seed_data: SaveData = SaveData.new()
	seed_data.slot = 1
	seed_data.level_id = "fairy_village_01"
	var seeded: Dictionary = store.save(seed_data)
	_check("能造一个残留档（%s）" % str(seeded.get("reason", "")), bool(seeded.get("ok", false)))
	store.clear_all_for_tests()
	_check("clear_all_for_tests 真的清空目录（残留 %d 个槽位）" % store.list_slots().size(),
		store.list_slots().is_empty())

	var progress: CampaignProgress = CampaignProgress.new()
	progress.setup(store, 1)
	_check("初始进度可读（空）", progress.load_progress() and progress.cleared.is_empty())

	# 章节归属（DEVELOPMENT.md §7）：进度写入必须知道关卡属于哪一卷
	_check("fairy_village_01 属于 vol1（%s）" % CampaignProgress.volume_of("fairy_village_01"),
		CampaignProgress.volume_of("fairy_village_01") == "vol1")
	_check("未知关卡没有归属（%s）" % CampaignProgress.volume_of("no_such_level"),
		CampaignProgress.volume_of("no_such_level").is_empty())
	var bogus: Dictionary = progress.mark_cleared("no_such_level", [])
	_check("未知关卡拒绝记通关（%s）" % str(bogus.get("reason", "")),
		not bool(bogus.get("ok", true)) and not progress.is_cleared("no_such_level"))
	_check("vol1 没有声明能解锁它的前序卷（%s）" % str(CampaignProgress.declared_unlocks_from("vol1")),
		CampaignProgress.declared_unlocks_from("vol1").is_empty())
	# 改别的卷的数据不影响 vol1 的已通关集合（隔离的最小断言）
	var snapshot: Array = progress.cleared.duplicate()
	progress.load_progress()
	_check("重新读档后已通关集合与内存一致（%s）" % str(progress.cleared),
		progress.cleared == snapshot)

	var result: Dictionary = progress.mark_cleared("fairy_village_01", ["fairy_village_02"])
	_check("记录通关成功（%s）" % str(result.get("reason", "")), bool(result.get("ok", false)))
	_check("内存里已通关", progress.is_cleared("fairy_village_01"))
	_check("内存里解锁了下一关", progress.is_unlocked("fairy_village_02"))

	# 新实例读回（真的落盘）
	var again: CampaignProgress = CampaignProgress.new()
	again.setup(store, 1)
	again.load_progress()
	_check("读回已通关", again.is_cleared("fairy_village_01"))
	_check("读回已解锁", again.is_unlocked("fairy_village_02"))

	# 选关页徽标
	var page = load("res://scenes/ui/level_select.tscn").instantiate()
	# 注入绑到测试目录的进度：并行跑套件时不要去看玩家/其它套件的槽位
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

	# 尾声场景写进度：先清空，再播完
	store.clear_all_for_tests()
	var house = load("res://scenes/battle/house.tscn").instantiate()
	house.return_on_finish = false
	# 注入测试目录：旧代码尾声自己 new 一个裸 SaveStore（写 user://saves），
	# 而断言读的是测试目录 —— 靠着 clear 不生效留下的残留档「假绿」，真实写入从未被验证（2026-12-07 修正）。
	var epilogue_progress: CampaignProgress = CampaignProgress.new()
	epilogue_progress.setup(store, 1)
	epilogue_progress.load_progress()
	house.progress_override = epilogue_progress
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
	# 解锁名单由 Save 按战役图推导（唯一来源）：01 的 next = betegale_lake_01
	_check("尾声播完解锁了第二关（%s）" % str(persisted.unlocked), persisted.is_unlocked("betegale_lake_01"))
	house.queue_free()
	await _frames(1)
	store.clear_all_for_tests()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
