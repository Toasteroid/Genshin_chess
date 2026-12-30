extends SceneTree
## 选人页「保存预设」：每单位全局装备预设（主/副/护甲/小道具）落盘 + 再次进入选人页自动套用。
## 口径（用户 2026-12-27 确认）：
##   · 每个单位全局一份，跨关卡/重启/所有存档共用；
##   · 进入选人页自动以预设为初始配装；临时改动本局出战有效，再次保存才覆盖预设；
##   · 预设无效/过期 → 告警并回退默认配装（不静默、不卡死出击）。
const PageScene = preload("res://scenes/ui/party_select.tscn")
const StoreClass = preload("res://scripts/systems/campaign/loadout_preset_store.gd")
const WidgetsClass = preload("res://scripts/ui/party_select_widgets.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")
const LEVEL_PATH: String = "res://data/maps/fairy_village_trainground_2.json"
const CONFIG: String = "jeremia"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 选人页装备预设（落盘 / 覆盖 / 自动套用 / 坏预设回退）===")
	_test_store()
	await _test_party_page()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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


func _test_store() -> void:
	var temp_path: String = "user://loadout_presets_test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	var store = StoreClass.new(temp_path)
	_check("headless/测试进程默认预设文件按 PID 隔离（%s）" % StoreClass.default_path(),
		StoreClass.default_path() != StoreClass.SAVE_PATH and StoreClass.default_path().begins_with("user://loadout_presets_headless_"))
	_check("首次读取无预设文件 → 空字典（不报错）", store.load_all().is_empty() and store.last_error == "")
	var preset_a: Dictionary = {"main": "sniper_01", "side": "burst_rifle", "armor": "armor_light_01", "gear": "bandage"}
	var saved: Dictionary = store.save_preset(CONFIG, preset_a)
	_check("保存 jeremia 预设成功并落盘（%s）" % str(saved.get("path", "")),
		bool(saved.get("ok", false)) and FileAccess.file_exists(temp_path))
	var fresh = StoreClass.new(temp_path)
	var read_back: Dictionary = fresh.preset_of(CONFIG)
	_check("重新 new 一个 store 读取（模拟重启）四件套一致（%s）" % str(read_back),
		read_back.get("main", "") == "sniper_01" and read_back.get("side", "") == "burst_rifle"
		and read_back.get("armor", "") == "armor_light_01" and read_back.get("gear", "") == "bandage")
	# 保存另一个单位不覆盖 jeremia
	var save_b: Dictionary = fresh.save_preset("semion", {"main": "burst_rifle", "side": "", "armor": "", "gear": ""})
	var both: Dictionary = StoreClass.new(temp_path).load_all()
	_check("多单位预设互不覆盖（jeremia + semion）",
		bool(save_b.get("ok", false)) and both.size() == 2
		and str((both.get(CONFIG, {}) as Dictionary).get("main", "")) == "sniper_01"
		and str((both.get("semion", {}) as Dictionary).get("main", "")) == "burst_rifle")
	# 覆盖同一单位预设
	var saved2: Dictionary = StoreClass.new(temp_path).save_preset(CONFIG, {"main": "sword_01", "side": "", "armor": "", "gear": "bandage"})
	var overwritten: Dictionary = StoreClass.new(temp_path).preset_of(CONFIG)
	_check("再次保存覆盖旧预设（main sniper_01 → sword_01，侧/甲清空）",
		bool(saved2.get("ok", false)) and overwritten.get("main", "") == "sword_01"
		and overwritten.get("side", "") == "" and overwritten.get("armor", "") == ""
		and overwritten.get("gear", "") == "bandage")
	# 空主武器拒绝（不静默、不破坏旧文件）
	var bad_save: Dictionary = StoreClass.new(temp_path).save_preset(CONFIG, {"main": "", "side": "", "armor": "", "gear": ""})
	var after_bad: Dictionary = StoreClass.new(temp_path).preset_of(CONFIG)
	_check("空主武器拒绝保存（ok=false + 原因）且旧预设保持不变",
		not bool(bad_save.get("ok", true)) and not str(bad_save.get("reason", "")).is_empty()
		and after_bad.get("main", "") == "sword_01")
	# 坏文件：读取报错返回空，保存拒绝覆盖坏文件
	var bad_path: String = temp_path + ".corrupt.cfg"
	var f: FileAccess = FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string("NOT A VALID CFG [[[")
	f.close()
	var corrupt = StoreClass.new(bad_path)
	var corrupt_all: Dictionary = corrupt.load_all()
	var corrupt_save: Dictionary = corrupt.save_preset(CONFIG, preset_a)
	_check("损坏预设文件：load_all 返回空且 save 拒绝覆盖（保留现场，不静默）",
		corrupt_all.is_empty() and not bool(corrupt_save.get("ok", true))
		and FileAccess.get_file_as_string(bad_path).begins_with("NOT A VALID CFG"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_path))


func _weapon_ids() -> Array[String]:
	return WidgetsClass.weapon_ids()


func _make_page() -> Control:
	var page = PageScene.instantiate()
	page.level_path_override = LEVEL_PATH
	root.add_child(page)
	return page


func _click_control(page: Control, control: Control) -> void:
	if control == null:
		return
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		page.get_viewport().push_input(event, true)
		await process_frame
	await _frames(2)


func _test_party_page() -> void:
	var store_path: String = StoreClass.default_path()
	if FileAccess.file_exists(store_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(store_path))
	var page = _make_page()
	await _frames(4)
	_check("选人页底部有「保存预设」按钮（same secondary geo 样式，排在底栏按钮区）",
		page.preset_button() != null and page.preset_button().text == "保存预设"
		and page.preset_button().visible and page.preset_button().get_parent() == page._footer)
	page._select_unit(CONFIG)
	await _frames(3)
	var weapons: Array[String] = _weapon_ids()
	var default_loadout: Dictionary = page.loadout_of(CONFIG)
	var alt_main: String = ""
	for w: String in weapons:
		if w != str(default_loadout.get("main", "")):
			alt_main = w
			break
	_check("测试数据：存在可替换的合法主武器（默认 %s / 备选 %s）" % [str(default_loadout.get("main", "")), alt_main],
		not alt_main.is_empty())
	# 通过真实配装变更回调设置四件套（与真实 PopupMenu 选择走同一个入口）
	page._on_loadout_changed(CONFIG, "main", alt_main)
	page._on_loadout_changed(CONFIG, "side", "burst_rifle")
	page._on_loadout_changed(CONFIG, "armor", "armor_light_01")
	page._on_loadout_changed(CONFIG, "gear", "bandage")
	await _frames(3)
	var want: Dictionary = page.loadout_of(CONFIG)
	_check("配置完成：jeremia 四件套 = %s" % str(want),
		want.get("main", "") == alt_main and want.get("side", "") == "burst_rifle"
		and want.get("armor", "") == "armor_light_01" and want.get("gear", "") == "bandage")
	# 只通过 preset_button 发出 pressed（Button 真实点击链的同一信号槽）
	await _click_control(page, page.preset_button())
	await _frames(2)
	_check("真实点击「保存预设」：状态栏给出已保存反馈（%s）" % page._status.text,
		page._status.text.contains("已保存") and page._status.text.contains("预设"))
	# 读盘核对
	var disk: Dictionary = StoreClass.new(store_path).preset_of(CONFIG)
	_check("预设已落盘（读回四件套一致，路径 %s）" % store_path,
		FileAccess.file_exists(store_path) and disk.get("main", "") == alt_main
		and disk.get("side", "") == "burst_rifle" and disk.get("armor", "") == "armor_light_01"
		and disk.get("gear", "") == "bandage")
	# 临时改动不保存：本局出战用当前页配装；新进入的选人页必须仍用已保存预设
	var temp_main: String = ""
	for w2: String in weapons:
		if w2 != alt_main:
			temp_main = w2
			break
	page._on_loadout_changed(CONFIG, "main", temp_main)
	await _frames(2)
	var built_now: Dictionary = page._build_party_members()
	var current_member_ok: bool = false
	if bool(built_now.get("ok", false)):
		for m: Dictionary in (built_now.get("party", []) as Array):
			if str(m.get("config", "")) == CONFIG:
				current_member_ok = str(m.get("main_weapon", "")) == temp_main
	_check("临时改动（未保存）本局有效：当前页组队用临时主武器 %s" % temp_main, current_member_ok)
	page.queue_free()
	await _frames(3)
	var page2 = _make_page()
	await _frames(4)
	var reloaded: Dictionary = page2.loadout_of(CONFIG)
	_check("重新进入选人页（模拟再次出战/重启）：自动套用已保存预设（main=%s，不是临时改动 %s）" % [
		str(reloaded.get("main", "")), temp_main],
		reloaded.get("main", "") == alt_main and reloaded.get("side", "") == "burst_rifle"
		and reloaded.get("armor", "") == "armor_light_01" and reloaded.get("gear", "") == "bandage")
	var built2: Dictionary = page2._build_party_members()
	var party_uses_preset: bool = false
	if bool(built2.get("ok", false)):
		for m2: Dictionary in (built2.get("party", []) as Array):
			if str(m2.get("config", "")) == CONFIG:
				party_uses_preset = str(m2.get("main_weapon", "")) == alt_main
	_check("再次出战的组队数据（_build_party_members）用预设主武器", party_uses_preset)
	# 再次保存覆盖：改成 temp_main 再点保存；下一次进入页面用新预设
	page2._select_unit(CONFIG)
	await _frames(2)
	page2._on_loadout_changed(CONFIG, "main", temp_main)
	await _frames(2)
	await _click_control(page2, page2.preset_button())
	await _frames(2)
	var disk2: Dictionary = StoreClass.new(store_path).preset_of(CONFIG)
	_check("再次保存覆盖旧预设（读回 main=%s）" % str(disk2.get("main", "")), disk2.get("main", "") == temp_main)
	page2.queue_free()
	await _frames(3)
	# 坏预设回退默认：写入不存在的主武器 id，再进入选人页
	var bad_store = StoreClass.new(store_path)
	var bad_result: Dictionary = bad_store.save_preset(CONFIG, {"main": "not_a_real_weapon", "side": "", "armor": "", "gear": ""})
	_check("构造坏预设（不存在的武器）成功写盘（测试前置）", bool(bad_result.get("ok", false)))
	var page3 = _make_page()
	await _frames(4)
	var fallback_default: Dictionary = page3._builder.default_loadout_of(CONFIG)
	var fallback_loaded: Dictionary = page3.loadout_of(CONFIG)
	_check("坏预设不卡死：回退单位默认配装（main=%s）并留下 Reject 记录" % str(fallback_loaded.get("main", "")),
		fallback_loaded.get("main", "") == str(fallback_default.get("main", ""))
		and fallback_loaded.get("main", "") != "not_a_real_weapon")
	var rejected_bad: bool = false
	for item: Variant in RejectClass.recent():
		var text: String = str(item)
		if text.contains("预设"):
			rejected_bad = true
			break
	_check("坏预设回退有 Reject 留痕（不静默）", rejected_bad)
	page3.queue_free()
	await _frames(2)
	if FileAccess.file_exists(store_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(store_path))
