extends SceneTree
## vol2 通关状态丢失回归（用户 2026-12-20 再次报障：vol2 通关经常掉、vol1 从不掉，怀疑平行系统）。
## 复现的真实路径：
##   A. vol2 战斗中途 ESC 存档到 2 号槽 → 继续打完 → 1 号槽不得被串写、2 号槽记通关、活跃槽=2；
##      重启（boot 0 = 读上次活跃槽）仍回到 2 号槽且 vol2 已通关。
##   B. 存档页选择 2 号槽继续 vol2 → 打完 → 重启默认回到活跃槽 2，vol2 通关仍在；选关卡片显示已通关。
##   C. 删除当前槽位后内存进度必须清空，之后写入不得把已删进度复活。
## 运行：godot --headless --path game -s res://tests/test_vol2_clear_slots.gd
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const LevelSelect = preload("res://scenes/ui/level_select.tscn")
const ACTIVE_FILE: String = "active_slot.txt"
var DIR: String = "user://saves_probe_vol2_slots_%d" % OS.get_process_id()
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _party() -> Array[Dictionary]:
	return [{"config": "alyosha", "main_weapon": "sniper_01", "cell": Vector2i(10, 20)}]


func _clean() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for name: String in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir + "/" + name)
		DirAccess.remove_absolute(abs_dir)


func _slot_cleared(slot: int) -> Array:
	var path: String = "%s/slot_%d.json" % [DIR, slot]
	if not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		return []
	var progress: Dictionary = (data as Dictionary).get("progress", {}) as Dictionary
	return progress.get("cleared", []) as Array


func _active_slot() -> int:
	var path: String = "%s/%s" % [DIR, ACTIVE_FILE]
	if not FileAccess.file_exists(path):
		return -1
	return int(FileAccess.get_file_as_string(path).strip_edges())


func _finish_vol2_battle() -> bool:
	var b = BattleScenePack.instantiate()
	b.level_id = "betegale_lake_01"
	b.pacing_enabled = false
	b.auto_advance = false
	b.enemy_aim_seconds = 0.0
	b.result_navigation_enabled = false
	b.level_exit_enabled = false
	root.add_child(b)
	await _frames(12)
	if b.session == null:
		return false
	var guard: int = 0
	while not b.story_runner.finished_once and guard < 14:
		guard += 1
		b.story_runner.skip_chapter()
		await _frames(3)
	var ok: bool = b.story_runner.finished_once and b.level_cleared_recorded
	b.queue_free()
	await _frames(2)
	return ok


func _run() -> void:
	print("=== vol2 通关状态 / 存档槽位单一真相 ===")
	var save = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save == null:
		_quit()
		return

	# ---------- A. 战斗中存档到 2 号槽，继续打完 ----------
	print("-- A. ESC 存档到 2 号槽后直接打完 vol2 --")
	_clean()
	save.boot(1, DIR)
	_check("A 初始在 1 号槽", save.slot == 1)
	_check("A vol1 记通关", bool(save.mark_cleared("fairy_village_01").get("ok", false)))
	_check("A 选人出发 vol2 写档", bool(save.record_party("betegale_lake_01",
		"res://data/maps/betegale_lake_01.json", 7, _party()).get("ok", false)))
	var snap: Dictionary = {"chapter": "betegale_2_memory", "units": [], "targets": {}, "waves": {}}
	var saved: Dictionary = save.save_to_slot(2, snap, "")
	_check("A 中途保存到 2 号槽成功", bool(saved.get("ok", false)))
	_check("A 槽位三处一致（service.slot=%d / data.slot=%d / progress.slot=%d）" % [
		save.slot, save.data.slot, save.progress.slot],
		save.slot == 2 and save.data.slot == 2 and save.progress.slot == 2)
	_check("A 活跃槽指针=2（%d）" % _active_slot(), _active_slot() == 2)
	_check("A 1 号槽仍是 [vol1]（%s）" % str(_slot_cleared(1)), _slot_cleared(1) == ["fairy_village_01"])
	BattleRequestClass.set_pending("betegale_lake_01", "res://data/maps/betegale_lake_01.json", _party(), {})
	var finished_a: bool = await _finish_vol2_battle()
	_check("A 真实战斗场景走到 level_clear 并落盘", finished_a)
	_check("A 2 号槽记录 vol1+vol2（%s）" % str(_slot_cleared(2)),
		_slot_cleared(2).has("fairy_village_01") and _slot_cleared(2).has("betegale_lake_01"))
	_check("A 1 号槽未被串写（仍 %s）" % str(_slot_cleared(1)), _slot_cleared(1) == ["fairy_village_01"])
	# 模拟重启：boot(0) = 读取上次活跃槽
	save.boot(0, DIR)
	_check("A 重启默认回到活跃的 2 号槽（实际 %d）" % save.slot, save.slot == 2)
	_check("A 重启后 vol2 仍已通关（%s）" % str(save.progress.cleared),
		save.is_cleared("betegale_lake_01") and save.is_cleared("fairy_village_01"))

	# ---------- B. 存档页读 2 号槽后打完，重启 ----------
	print("-- B. 从 2 号槽继续 vol2 打到通关后重启 --")
	_clean()
	save.boot(1, DIR)
	save.mark_cleared("fairy_village_01")
	save.record_party("betegale_lake_01", "res://data/maps/betegale_lake_01.json", 7, _party())
	save.save_to_slot(2, {"chapter": "betegale_2_memory", "units": [], "targets": {}, "waves": {}}, "")
	# 等价于「继续游戏」→存档页选择 2 号槽（SavesPage.resume_slot 内部就是 service.boot(slot)）
	save.boot(2, DIR)
	_check("B 从 2 号槽继续（slot=%d cleared=%s）" % [save.slot, str(save.progress.cleared)],
		save.slot == 2 and save.progress.cleared == ["fairy_village_01"])
	_check("B 2 号槽打完 vol2 落盘", bool(save.mark_cleared("betegale_lake_01").get("ok", false)))
	_check("B 2 号槽有 vol1+vol2（%s）" % str(_slot_cleared(2)), _slot_cleared(2) == ["fairy_village_01", "betegale_lake_01"])
	# 模拟退出重开（游戏默认 ensure() → boot(0) 读活跃槽）
	save.boot(0, DIR)
	_check("B 重启回到活跃的 2 号槽（实际 %d）" % save.slot, save.slot == 2)
	_check("B 重启后 vol2 已通关（%s）" % str(save.progress.cleared), save.is_cleared("betegale_lake_01"))
	var page = LevelSelect.instantiate()
	root.add_child(page)
	await _frames(6)
	var btn: Button = page.card_buttons.get("betegale_lake_01", null) as Button
	_check("B 选关页 vol2 卡片是「再次挑战」（%s）" % (btn.text if btn != null else "null"),
		btn != null and btn.text == "再次挑战" and not btn.disabled)
	page.queue_free()
	await _frames(2)

	# ---------- C. 删除当前槽位后进度清空且不复活 ----------
	print("-- C. 删除当前槽位 --")
	_clean()
	save.boot(1, DIR)
	save.mark_cleared("fairy_village_01")
	save.mark_cleared("betegale_lake_01")
	_check("C 删除前内存有 vol1+vol2", save.is_cleared("fairy_village_01") and save.is_cleared("betegale_lake_01"))
	_check("C 删除当前 1 号槽成功", bool(save.delete_slot(1).get("ok", false)))
	_check("C 删除后内存进度清空（%s）" % str(save.progress.cleared),
		not save.is_cleared("fairy_village_01") and not save.is_cleared("betegale_lake_01"))
	save.record_party("fairy_village_01", "res://data/maps/fairy_village_01.json", 7, _party())
	_check("C 删除后重新写档不复活旧通关（%s）" % str(_slot_cleared(1)), _slot_cleared(1).is_empty())
	_clean()
	_quit()


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
