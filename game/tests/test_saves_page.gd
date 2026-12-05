extends SceneTree
## 存档页 = 主页「继续游戏」：列出真实槽位，点了就继续那一局。
##   ① 有存档的槽位可点、空槽位禁用；
##   ② 有战斗快照 -> 目标是战场；只有关卡存档 -> 目标是选关页；
##   ③ 点下去 BattleRequest 拿到的快照和存档一致。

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
	print("=== 存档页（继续游戏） ===")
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
	var first: Button = page.get_node("%SlotGrid").get_child(0) as Button
	_check("槽位 1 显示关卡中文名（%s）" % first.text.replace("\n", " / "),
		first.text.contains("妖精村"))
	_check("槽位 1 显示战斗章节（%s）" % first.text.replace("\n", " / "),
		first.text.contains("wave_1"))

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

	# 没快照 -> 选关
	var r3: Dictionary = page.resume_slot(3)
	_check("没有快照的存档去选关页（%s）" % str(r3.get("scene", "")),
		bool(r3.get("ok", false)) and str(r3.get("scene", "")).ends_with("level_select.tscn"))

	page.queue_free()
	store.clear_all_for_tests()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
