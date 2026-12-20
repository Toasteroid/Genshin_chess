extends SceneTree
## 存档系统守卫（Save 服务 = 存档状态的唯一持有者）：
##   ① 选人出发写档 -> 战斗自动存档 -> 重新读档，快照还在（可以「继续战斗」）
##   ② 通关记档：cleared / unlocked 落盘，重新读还在
##   ③ 胜利清快照：has_battle() 变 false（再进来不是回到一半）
##   ④ 坏档不崩：写坏 JSON 后 boot，服务仍可用且 push_error
##
## 运行：godot --headless --path game -s res://tests/test_save_service.gd

## 8 路并行跑全量时，固定目录会被别的套件踩到（真机踩过：读到的不是自己写的档）
## 必须 var：GDScript 的 const 只认编译期常量，OS.get_process_id() 是运行期调用 → 整脚本解析失败。
var TEST_DIR: String = "user://saves_test_%d" % OS.get_process_id()
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 存档服务 ===")
	var service = load("res://scripts/systems/save/save_service.gd").new()
	get_root().add_child(service)
	await process_frame
	# 隔离守卫（2026-12-20）：Godot 4.7 的 --headless 不会让 OS.has_feature("headless") 变 true，
	# 所以测试进程必须由 SaveStore.is_headless_process() 判定并自动隔离目录，绝不能写玩家真档。
	var probe_store = SaveStoreClass.new()
	_check("headless 进程判定为真（%s）" % str(SaveStoreClass.is_headless_process()),
		SaveStoreClass.is_headless_process())
	_check("裸 SaveStore 默认目录隔离到 saves_headless_<pid>（%s）" % probe_store.dir,
		probe_store.dir == "user://saves_headless_%d" % OS.get_process_id()
		and probe_store.dir != SaveStoreClass.DIR)
	_check("SaveService 默认目录同样隔离（%s）" % str(service._default_store_dir()),
		service._default_store_dir() == probe_store.dir and service._default_store_dir() != SaveStoreClass.DIR)
	# 用独立槽位，避免踩到玩家真档
	service.boot(90, TEST_DIR)
	await process_frame

	_check("空槽位 = 全新存档（不崩）", service.data != null and service.data.level_id == "")
	_check("空槽位没有可继续的战斗", not service.has_battle())

	# ① 选人出发
	var party: Array[Dictionary] = [{"config": "alyosha", "main_weapon": "standard_rifle",
		"side_weapon": "", "armor": "", "gear": "", "cell": Vector2i(4, 4)}]
	var saved: Dictionary = service.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, party)
	_check("选人出发写档成功（%s）" % str(saved.get("reason", "")), bool(saved.get("ok", false)))
	_check("档里有关卡 id", service.data.level_id == "fairy_village_01")
	_check("档里有队伍（%d）" % (service.data.party as Array).size(), (service.data.party as Array).size() == 1)

	# ② 战斗自动存档
	var snapshot: Dictionary = {"chapter": "wave_1", "units": [{"unit_id": 1, "hp": 3}], "waves": {}}
	service._last_autosave_ms = 0
	var auto1: Dictionary = service.autosave_battle(snapshot)
	_check("战斗自动存档成功（%s）" % str(auto1.get("reason", "")), bool(auto1.get("ok", false)))
	_check("has_battle（可以继续）", service.has_battle())
	_check("快照里的章节对（%s）" % str(service.pending_battle().get("chapter", "")),
		str(service.pending_battle().get("chapter", "")) == "wave_1")

	# 节流：紧接着再存一次不写盘（ok 但 reason=节流）
	var auto2: Dictionary = service.autosave_battle({"chapter": "wave_2"})
	_check("自动存档有节流（%s）" % str(auto2.get("reason", "")),
		bool(auto2.get("ok", false)) and str(auto2.get("reason", "")) == "节流")

	# ③ 重新读档（模拟重开游戏）
	var again = load("res://scripts/systems/save/save_service.gd").new()
	get_root().add_child(again)
	await process_frame
	again.boot(90, TEST_DIR)
	await process_frame
	_check("重开后仍然读到关卡", again.data.level_id == "fairy_village_01")
	_check("重开后仍然有可继续的战斗", again.has_battle())
	_check("重开后快照内容一致（%s）" % str(again.pending_battle().get("chapter", "")),
		str(again.pending_battle().get("chapter", "")) == "wave_1")

	# ④ 通关 + 解锁
	var cleared: Dictionary = again.mark_cleared("fairy_village_01")
	_check("记通关成功（%s）" % str(cleared.get("reason", "")), bool(cleared.get("ok", false)))
	_check("通关后没有待继续的战斗（快照被清）", not again.has_battle())
	_check("进度里记为已通关", again.is_cleared("fairy_village_01"))
	var reloaded = load("res://scripts/systems/save/save_service.gd").new()
	get_root().add_child(reloaded)
	await process_frame
	reloaded.boot(90, TEST_DIR)
	await process_frame
	_check("重开后进度仍在（已通关）", reloaded.is_cleared("fairy_village_01"))
	# 解锁名单由战役图推导：01 的 next = betegale_lake_01
	_check("重开后解锁仍在（%s）" % str(reloaded.progress.unlocked), reloaded.progress.is_unlocked("betegale_lake_01"))

	# ⑤ 坏档：写一段坏 JSON，boot 不崩、能继续用
	var path: String = "%s/slot_91.json" % TEST_DIR
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("{ 这不是 JSON")
		f.close()
	var broken = load("res://scripts/systems/save/save_service.gd").new()
	get_root().add_child(broken)
	await process_frame
	broken.boot(91, TEST_DIR)
	await process_frame
	_check("坏档不崩（服务仍可用）", broken.data != null)
	_check("坏档时没有可继续的战斗", not broken.has_battle())

	# 清理测试槽位
	for slot_id: int in [90, 91]:
		var abs_path: String = ProjectSettings.globalize_path("%s/slot_%d.json" % [TEST_DIR, slot_id])
		DirAccess.remove_absolute(abs_path)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
