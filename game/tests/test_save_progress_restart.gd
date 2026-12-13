extends SceneTree
## 通关落盘守卫（用户 2026-12-13 报障：「第二关的通关记录，重启游戏就消失了」）：
##   ① 打赢/走完结局写进存档的**唯一入口**是 Save.mark_cleared（它同步 data.progress 再落盘）；
##   ② 写完之后**回读盘**必须能读到（只看内存等于没验）；
##   ③ 模拟重启（重新 boot 同一目录）后仍在。
const Pack = preload("res://scenes/battle/battle.tscn")
const CampaignProgressClass = preload("res://scripts/systems/save/campaign_progress.gd")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
## 每个进程独立目录（8 路并行会互相踩）；用 var 因为 get_process_id() 不是常量表达式
var DIR: String = "user://saves_probe_restart_%d" % OS.get_process_id()
const LEVEL: String = "betegale_lake_01"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 通关落盘 / 重启仍在 ===")
	_clean_dir()
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在（%s）" % str(save != null), save != null)
	if save == null:
		_quit()
		return
	save.boot(1, DIR)
	_check("初始没有通关记录", not save.progress.is_cleared(LEVEL))

	# 走真实入口：进第二关 → 场景的 _complete_level_and_exit（= level_clear 走到的那一段）
	var battle = Pack.instantiate()
	battle.level_id = LEVEL
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(16)
	_check("场景就绪", battle.session != null and battle.scenario != null)
	battle._complete_level_and_exit()
	await _frames(2)
	_check("内存里记着通关", save.progress.is_cleared(LEVEL))

	# ② 盘上真的写进去了（读文件，不看内存）
	var file_progress: Dictionary = _read_slot_progress(1)
	var file_cleared: Array = file_progress.get("cleared", []) as Array
	_check("存档文件里 cleared 含 %s（%s）" % [LEVEL, str(file_cleared)], file_cleared.has(LEVEL))

	# ③ 模拟重启：重新 boot 同一目录（等价于新进程读同一个档）
	save.boot(1, DIR)
	_check("重启后仍是已通关（%s）" % str(save.progress.cleared), save.progress.is_cleared(LEVEL))

	# ④ 之后再来一次自动存档（战斗快照），不许把通关记录覆盖掉。
	#    先补一个关卡 id（SaveStore 拒绝空 level_id 的写入，那是它的守卫，不是我们要测的东西）
	save.data.level_id = LEVEL
	save.data.battle = {"probe": true}
	save.save_now()
	save.boot(1, DIR)
	_check("后续落盘不会覆盖通关记录（%s）" % str(save.progress.cleared),
		save.progress.is_cleared(LEVEL))

	# ⑤ 唯一写入口：SaveData 里不许再有第三条 mark_cleared
	var data_script: GDScript = load("res://scripts/systems/save/save_data.gd") as GDScript
	_check("SaveData 没有第二套 mark_cleared", data_script != null
		and not (data_script.get_script_method_list().map(func(m): return m["name"]).has("mark_cleared")))
	battle.queue_free()
	_clean_dir()
	_quit()


func _read_slot_progress(slot: int) -> Dictionary:
	var path: String = "%s/slot_%d.json" % [DIR, slot]
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {}
	return (parsed as Dictionary).get("progress", {}) as Dictionary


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
