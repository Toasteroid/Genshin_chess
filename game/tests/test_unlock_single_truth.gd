extends SceneTree
## 解锁判据唯一性（AGENTS §15.5 判例表「解锁关系」）。
## 用户口径（2026-12-13）：找到最上位的一份判据 —— 就是 campaign.json 的图（requires + 已通关集合）。
##   ① 选关页只认战役图，不再把存档 unlocked 数组 OR 进来；
##   ② 尾声剧本不再自带 unlocks（mark_cleared 内部按图推导）；
##   ③ 数据面只有一份：campaign.json；存档里的 unlocked 是缓存。
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
## 每个进程独立目录（8 路并行会互相踩）；用 var 因为 get_process_id() 不是常量表达式
var DIR: String = "user://saves_probe_unlock_%d" % OS.get_process_id()
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 解锁判据唯一（战役图）===")
	_clean_dir()
	# ① 尾声数据里不许再有 unlocks
	var epilogue: Dictionary = ConfigLoader.read_json("res://data/story/fairy_village_epilogue.json")
	_check("尾声剧本没有 unlocks 字段（%s）" % str(epilogue.keys()),
		not epilogue.has("unlocks"))
	_check("尾声仍声明自己属于哪个关卡", str(epilogue.get("level_id", "")) == "fairy_village_01")

	# ② mark_cleared 自己按图推导解锁
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save != null:
		save.boot(1, DIR)
		var result: Dictionary = save.mark_cleared("fairy_village_01")
		_check("记通关成功（%s）" % str(result.get("reason", "")), bool(result.get("ok", false)))
		# 战役图里 01 的 next 就是 02（betegale_lake_01）——以图为准
		_check("解锁名单来自战役图（%s）" % str(save.progress.unlocked),
			save.progress.is_unlocked("betegale_lake_01"))

	# ③ 存档里有 unlocked、但战役图不满足 → 关卡仍然锁着（判据唯一）
	var graph = CampaignGraphClass.new()
	_check("战役图可加载", graph.load_from_file("res://data/campaign/campaign.json"))
	var gated: Dictionary = graph.node_of("betegale_lake_01")
	_check("战役图里第二关需要第一关通关（%s）" % str(gated.get("requires", [])),
		(gated.get("requires", []) as Array).has("fairy_village_01"))
	_check("图：没有通关记录时仍然锁定", not graph.is_unlocked(gated, []))

	# ④ 真实入口：选关页的按钮状态（玩家看到的东西）
	#    存档 unlocked 里有 02、但一关都没通过 → 按钮必须还是「未解锁」
	var page = (load(LEVEL_SELECT) as PackedScene).instantiate()
	var fake: CampaignProgressClass = CampaignProgressClass.new()
	# 选关页只需要「读」进度；仍给一个真 store，避免 setup() 的「没有 store」报错噪音
	var fake_store = SaveStoreClass.new()
	fake_store.dir = DIR
	fake.setup(fake_store, 1)
	fake.unlocked = ["betegale_lake_01"]
	fake.cleared = []
	page.progress_override = fake
	root.add_child(page)
	await _frames(6)
	var locked_button: Button = page.card_buttons.get("betegale_lake_01", null) as Button
	_check("选关页画出了第二关的按钮", locked_button != null)
	if locked_button != null:
		_check("存档 unlocked 不足以解锁（按钮仍锁着：%s）" % locked_button.text, locked_button.disabled)
	page.queue_free()
	await _frames(2)

	#    图满足（01 通关）→ 按钮可点
	var page2 = (load(LEVEL_SELECT) as PackedScene).instantiate()
	var fake2: CampaignProgressClass = CampaignProgressClass.new()
	var fake_store2 = SaveStoreClass.new()
	fake_store2.dir = DIR
	fake2.setup(fake_store2, 1)
	fake2.cleared = ["fairy_village_01"]
	page2.progress_override = fake2
	root.add_child(page2)
	await _frames(6)
	var open_button: Button = page2.card_buttons.get("betegale_lake_01", null) as Button
	_check("01 通关后第二关可进入", open_button != null and not open_button.disabled)
	page2.queue_free()
	_clean_dir()
	_quit()


func _clean_dir() -> void:
	var absolute: String = ProjectSettings.globalize_path(DIR)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name: String in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute + "/" + name)
	DirAccess.remove_absolute(absolute)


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


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
