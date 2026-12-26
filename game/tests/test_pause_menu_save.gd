extends SceneTree
## 关卡内 ESC 菜单（等同主页菜单 + 保存）：
##   ① ESC 开关菜单，打开时整棵树暂停、战斗不吃输入；
##   ② 菜单项 = 返回游戏 / 保存 + 主页菜单项（除了「继续游戏」）；
##   ③ 点「保存」出槽位选择，选槽位后真的写档（关卡 + 战斗快照）。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const SaveServiceClass = preload("res://scripts/systems/save/save_service.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0
var _dir: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_dir = "user://saves_esc_%d" % OS.get_process_id()
	print("=== 关卡内 ESC 菜单 / 保存 ===")
	# headless 跑 -s 时 autoload 依然存在（只是编译期解析不到标识符），
	# 所以这里直接用现成的 /root/Save，把它的目录指到测试目录即可。
	var service = root.get_node_or_null("Save")
	if service == null:
		service = SaveServiceClass.new()
		service.name = "Save"
		root.add_child(service)
		await process_frame
	service.boot(1, _dir)

	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)

	var menu = scene.get_node_or_null("PauseLayer/PauseMenu")
	_check("场景里有 ESC 菜单", menu != null and scene.is_paused_menu_open() == false)

	# ① ESC 打开
	scene.open_pause_menu()
	await _frames(1)
	_check("ESC 打开菜单并暂停整棵树", menu.visible and paused)
	# 2026-12-27 皮肤层接入：暂停菜单遮罩/标题/提示透明度来自 BattleStyle
	var pause_dim: Color = Color.WHITE
	for node: Node in menu.find_children("*", "ColorRect", true, false):
		pause_dim = (node as ColorRect).color
		break
	_check("暂停菜单遮罩样式来自 BattleStyle 皮肤入口", pause_dim.is_equal_approx(BattleStyleClass.PAUSE_DIM_COLOR))
	var pause_title_size: int = -1
	for node: Node in menu.find_children("*", "Label", true, false):
		var pause_lbl: Label = node as Label
		if pause_lbl != null and pause_lbl.text == "暂停":
			pause_title_size = pause_lbl.get_theme_font_size("font_size")
	_check("暂停菜单标题字号来自 BattleStyle 皮肤入口", pause_title_size == BattleStyleClass.PAUSE_TITLE_FONT_SIZE)
	menu.show_toast("验收提示")
	var pause_toast: Label = menu.get_node_or_null("Toast") as Label
	_check("暂停菜单提示透明度来自 BattleStyle 皮肤入口",
		pause_toast != null and pause_toast.modulate.is_equal_approx(BattleStyleClass.PAUSE_TOAST_MODULATE_VISIBLE))
	# ② 菜单项
	var ids: Array = menu.item_ids()
	_check("菜单项含「返回游戏 / 保存」（%s）" % str(ids),
		ids.has("resume") and ids.has("save"))
	_check("菜单项把主页的「继续游戏」换成了「返回游戏」（不含 continue）", not ids.has("continue"))
	for home_id: String in ["new_game", "settings", "codex", "quit"]:
		if not ids.has(home_id):
			_check("菜单项缺主页项 %s" % home_id, false)

	# ESC 关闭
	scene.resume_from_pause()
	await _frames(1)
	_check("再按 ESC 关闭并恢复", not menu.visible and not paused)

	# ④ 对话中按 ESC（真实按键）：必须开菜单，且**不许**把台词跳掉
	await _test_esc_during_dialogue()

	# ③ 保存：打开槽位选择 -> 选 2 号槽
	scene.open_pause_menu()
	scene.open_save_picker()
	await _frames(1)
	var picker = scene.get_node_or_null("PauseLayer/SaveSlotPicker")
	_check("保存后有槽位选择（%d 个槽）" % picker.slot_count(), picker != null and picker.slot_count() == 10)
	# 2026-12-27 皮肤层接入：槽位选择遮罩与标题样式来自 BattleStyle（值由样式金标兜底）
	var picker_dim: Color = Color.WHITE
	for node: Node in picker.find_children("*", "ColorRect", true, false):
		picker_dim = (node as ColorRect).color
		break
	_check("槽位选择遮罩样式来自 BattleStyle 皮肤入口", picker_dim.is_equal_approx(BattleStyleClass.SAVE_PICKER_DIM))
	var picker_title_size: int = -1
	for node: Node in picker.find_children("*", "Label", true, false):
		var lbl: Label = node as Label
		if lbl != null and lbl.text == "保存到哪个存档？":
			picker_title_size = lbl.get_theme_font_size("font_size")
	_check("槽位选择标题字号来自 BattleStyle 皮肤入口", picker_title_size == BattleStyleClass.SAVE_PICKER_TITLE_FONT_SIZE)
	# 2026-12-27 第 19 批：标题 / 存档名行 / 槽位网格 / 信息行互不重叠（旧版标题压住存档名输入框）
	var p_title: Label = null
	for node: Node in picker.find_children("*", "Label", true, false):
		var lbl: Label = node as Label
		if lbl != null and lbl.text == "保存到哪个存档？":
			p_title = lbl
			break
	var p_row: Control = picker.get_node_or_null("NameRow") as Control
	var p_grid: Control = picker.get_node_or_null("Slots") as Control
	var p_info: Control = picker.get_node_or_null("Info") as Control
	var p_ok: bool = p_title != null and p_row != null and p_grid != null and p_info != null
	var p_msg: String = ""
	if p_ok:
		var tr: Rect2 = p_title.get_global_rect()
		var rr: Rect2 = p_row.get_global_rect()
		var gr: Rect2 = p_grid.get_global_rect()
		var ir: Rect2 = p_info.get_global_rect()
		p_msg = "title[%.0f..%.0f] row[%.0f..%.0f] grid[%.0f..%.0f] info[%.0f..%.0f]" % [tr.position.y, tr.end.y, rr.position.y, rr.end.y, gr.position.y, gr.end.y, ir.position.y, ir.end.y]
		p_ok = tr.end.y <= rr.position.y and rr.end.y <= gr.position.y and gr.end.y <= ir.position.y and tr.position.y >= 0.0 and ir.end.y <= picker.size.y
	_check("槽位选择标题/存档名/槽位网格/信息行互不重叠（%s）" % p_msg, p_ok)
	var slot2: Button = picker.slot_button(2)
	var slots_ctrl: Control = picker.get_node_or_null("Slots") as Control
	_check("槽位按钮裁切省略长存档名（clip_text/ellipsis，不撑宽网格列）",
		slot2 != null and slot2.clip_text
		and slot2.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and slots_ctrl != null and slots_ctrl.size.x <= 660.0)
	_check("2 号槽按钮存在且可点（%s）" % (slot2.text if slot2 != null else "null"),
		slot2 != null and not slot2.disabled and slot2.text.contains("存档 02"))
	picker.name_edit().text = "决战前夜"
	slot2.pressed.emit()
	await _frames(2)
	var store = SaveStoreClass.new()
	store.dir = _dir
	_check("槽位文件真的写出来了（%s）" % store.path_of(2),
		FileAccess.file_exists(store.path_of(2)))
	_check("服务当前槽位 = 2（%d）" % int(service.slot), int(service.slot) == 2)
	var rows: Array[Dictionary] = store.list_slots()
	var slots: Array = []
	for row: Dictionary in rows:
		slots.append(int(row.get("slot", 0)))
	_check("写进了 2 号槽（现有 %s）" % str(slots), slots.has(2))
	var saved_chapter: String = ""
	for row2: Dictionary in rows:
		if int(row2.get("slot", 0)) == 2:
			saved_chapter = str(row2.get("chapter", ""))
	_check("槽位里带战斗章节（%s）" % saved_chapter, not saved_chapter.is_empty())
	var saved_name: String = ""
	for row4: Dictionary in rows:
		if int(row4.get("slot", 0)) == 2:
			saved_name = str(row4.get("name", ""))
	_check("存档自定义名落盘（%s）" % saved_name, saved_name == "决战前夜")
	_check("保存后回到菜单并给出提示（%s）" % menu.toast_text(),
		menu.visible and menu.toast_text().contains("存档"))
	# 保存之后继续打，自动存档必须写回同一个槽位（别偷偷覆盖别的档）
	service.autosave_battle({"chapter": "wave_2", "units": [], "waves": {}}, true)
	var rows_after: Array[Dictionary] = store.list_slots()
	var slot2_chapter: String = ""
	for row3: Dictionary in rows_after:
		if int(row3.get("slot", 0)) == 2:
			slot2_chapter = str(row3.get("chapter", ""))
	_check("后续自动存档写回 2 号槽（章节 %s）" % slot2_chapter, slot2_chapter == "wave_2")

	scene.resume_from_pause()
	scene.queue_free()
	await _frames(1)
	# 清测试存档目录
	var folder: DirAccess = DirAccess.open(_dir)
	if folder != null:
		folder.list_dir_begin()
		var n: String = folder.get_next()
		while n != "":
			if not folder.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [_dir, n]))
			n = folder.get_next()
		folder.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 开场对话进行中，按真实 ESC：菜单开、台词不变（用户 2026-12-06 报障：ESC 被剧本吃掉变成跳过）
func _test_esc_during_dialogue() -> void:
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(8)
	var view = scene.story_view
	_check("开场对话在进行（text 非空）", view != null and not str(view.current_text()).is_empty())
	var text_before: String = str(view.current_text()) if view != null else ""
	_press_escape()
	await _frames(3)
	_check("对话中按 ESC 打开了菜单（%s）" % str(scene.is_paused_menu_open()), scene.is_paused_menu_open())
	var text_after: String = str(view.current_text()) if view != null else ""
	_check("对话中按 ESC 没有跳台词（前=%s / 后=%s）" % [text_before.substr(0, 8), text_after.substr(0, 8)],
		text_before == text_after)
	scene.resume_from_pause()
	await _frames(2)
	scene.queue_free()
	await _frames(2)


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventKey.new()
	release.keycode = KEY_ESCAPE
	release.physical_keycode = KEY_ESCAPE
	release.pressed = false
	Input.parse_input_event(release)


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
