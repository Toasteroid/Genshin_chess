extends SceneTree
## 继续游戏页的检索 / 排序 / 行内改名 / 删除（2026-12-25 版式改版后仍守原契约）。
##   ① 按存档名搜索（不区分大小写、包含匹配）；
##   ② 按保存时间搜索（例如 "2026-12-05" 只命中那一天）；
##   ③ 两种排序：按时间（新 -> 旧）/ 按存档名（A -> Z），并走真实鼠标点击；
##   ④ 行内改名：真实点击「改名」出现输入框，确认后只动名字、不动保存时间；
##   ⑤ 删除会真的删掉槽位文件，槽位网格与结果同步刷新；
##   ⑥ 失败路径双通道（返回值 + 状态栏文案 + push_warning）。

const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const SaveSearchClass = preload("res://scripts/systems/save/save_search.gd")
const PageScene = preload("res://scenes/ui/saves.tscn")
const TEST_DIR: String = "user://saves_manage_test"

var _checks: int = 0
var _failures: int = 0
var _store = null
var _page = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 继续游戏页：搜索 / 排序 / 行内改名 / 删除 ===")
	_store = SaveStoreClass.new()
	_store.dir = TEST_DIR
	_store.clear_all_for_tests()
	_write_save(1, "妖精村开局", "2026-12-05T10:00:00", "wave_1")
	_write_save(2, "", "2026-12-05T18:30:00", "wave_2")
	_write_save(5, "BOSS 前", "2026-12-06T09:15:00", "wave_3")

	_page = PageScene.instantiate()
	_page.store = _store
	root.add_child(_page)
	await _frames(3)

	# ---------- 真实点击：排序按钮 ----------
	_check("初始排序口径为按保存时间", _page.sort_mode() == "time")
	await _click_control(_page.sort_name_button())
	_check("真实鼠标点击「按存档名」后排序口径切换（%s）" % _page.sort_mode(), _page.sort_mode() == "name")
	_check("选中排序按钮以几何主按钮高亮（%s）" % _button_texture_path(_page.sort_name_button(), "normal"),
		_button_texture_path(_page.sort_name_button(), "normal").ends_with("button_primary_normal.png")
		and _button_texture_path(_page.sort_time_button(), "normal").ends_with("button_secondary_normal.png"))
	await _click_control(_page.sort_time_button())
	_check("真实鼠标点击「按保存时间」后切换回来（%s）" % _page.sort_mode(), _page.sort_mode() == "time")

	# ---------- ① 按名字搜索 ----------
	var by_name: Array[Dictionary] = _page.search_rows("boss", "time")
	_check("按名字搜索（boss，不区分大小写）命中 1 个（%d）" % by_name.size(), by_name.size() == 1)
	_check("命中的是 5 号槽（%s）" % str(by_name[0].get("slot", -1) if not by_name.is_empty() else ""),
		not by_name.is_empty() and int(by_name[0].get("slot", 0)) == 5)

	# ---------- ② 按时间搜索 ----------
	var by_time: Array[Dictionary] = _page.search_rows("2026-12-05", "time")
	_check("按日期搜索（2026-12-05）命中 2 个（%d）" % by_time.size(), by_time.size() == 2)
	var by_chapter: Array[Dictionary] = _page.search_rows("wave_3", "time")
	_check("也能按章节搜（wave_3，%d）" % by_chapter.size(), by_chapter.size() == 1)

	# ---------- ③ 排序 ----------
	var all_rows: Array[Dictionary] = _page.search_rows("", "time")
	_check("按时间排序：最新在前（%d）" % int(all_rows[0].get("slot", -1)),
		int(all_rows[0].get("slot", 0)) == 5)
	var by_name_sorted: Array[Dictionary] = _page.search_rows("", "name")
	_check("按名字排序：BOSS 前在第一个（%d）" % int(by_name_sorted[0].get("slot", -1)),
		int(by_name_sorted[0].get("slot", 0)) == 5)
	var empty_named: int = 0
	for row: Dictionary in by_name_sorted:
		if str(row.get("name", "")).is_empty():
			empty_named += 1
	_check("空名字的档也在结果里（回落关卡 id 参与排序，%d 个）" % empty_named, empty_named == 1)
	_check("按名字排序的槽序（%s）" % str(by_name_sorted.map(func(r): return int(r.get("slot", 0)))),
		int(by_name_sorted[0].get("slot", 0)) == 5)

	# ---------- ④ 界面：行内改名（真实鼠标点击） ----------
	_page.apply_search()
	_check("搜索结果列表行数 == 搜索命中数（%d）" % _page.result_count(), _page.result_count() == 3)
	await _click_control(_page.result_rename_button(0))
	var name_edit: LineEdit = _page.result_name_edit(0)
	_check("真实点击「改名」后出现行内输入框（%s）" %
		("可见" if name_edit != null and name_edit.visible else "未出现"),
		name_edit != null and name_edit.visible)
	if name_edit != null:
		name_edit.text = "BOSS 前（改）"
	await _click_control(_page.result_confirm_button(0))
	var renamed = _store.load_slot(5)
	_check("改名落盘（%s）" % (renamed.name if renamed != null else "<空>"),
		renamed != null and renamed.name == "BOSS 前（改）")
	_check("改名不动保存时间（%s）" % (renamed.updated_at if renamed != null else ""),
		renamed != null and renamed.updated_at == "2026-12-06T09:15:00")
	_check("状态栏给出改名反馈（%s）" % _page.status_text(), _page.status_text().contains("改名"))
	var slot_button = _page.slot_card(5)
	_check("槽位网格同步显示新名字（%s）" % slot_button.display_text().replace("\n", " / "),
		slot_button.display_text().contains("BOSS 前（改）"))
	_page.apply_search()
	var renamed_rows: Array[Dictionary] = _page.search_rows("改", "time")
	_check("改名后能被新名字搜到（%d）" % renamed_rows.size(), renamed_rows.size() == 1)

	# ---------- ⑤ 删除（真实鼠标点击） ----------
	_page.apply_search()
	var before_count: int = _page.result_count()
	await _click_control(_page.result_delete_button(0))
	_check("删除后槽位文件消失（%s）" % _store.path_of(5), not FileAccess.file_exists(_store.path_of(5)))
	_check("删除后搜索结果少一行（%d -> %d）" % [before_count, _page.result_count()],
		_page.result_count() == before_count - 1)
	var empty_button = _page.slot_card(5)
	_check("删除后网格里 5 号变空（%s）" % empty_button.display_text().replace("\n", " / "),
		empty_button.display_text().contains("空槽"))
	_check("状态栏给出删除反馈（%s）" % _page.status_text(), _page.status_text().contains("删除"))

	# ---------- ⑥ 失败路径（不静默） ----------
	var empty_rename: Dictionary = _page.rename_slot(1, "   ")
	_check("空名字改名被拒（%s）" % str(empty_rename.get("reason", "")),
		not bool(empty_rename.get("ok", true)))
	_check("空名字被拒时状态栏有文案（%s）" % _page.status_text(),
		_page.status_text().contains("不能为空"))
	var missing_delete: Dictionary = _page.delete_slot(9)
	_check("删不存在的槽位失败（%s）" % str(missing_delete.get("reason", "")),
		not bool(missing_delete.get("ok", true)))
	_check("删除失败时状态栏有文案（%s）" % _page.status_text(),
		_page.status_text().contains("删除存档 09 失败"))
	_page.search_edit_node().text = "根本不存在的名字"
	_page.apply_search()
	_check("搜不到时结果为 0 且状态栏说明原因（%s）" % _page.status_text(),
		_page.result_count() == 0 and _page.status_text().contains("没有匹配"))

	# ---------- 版面：1080p 下整张书页放得下（不然玩家看不到右侧检索/删除） ----------
	var sheet: Panel = _page.sheet_node()
	var minimum: Vector2 = sheet.get_combined_minimum_size()
	_check("书页 1728×920 在 1920×1080 内放得下（%s）" % str(minimum),
		minimum.x <= 1920.0 and minimum.y <= 1080.0 and minimum == Vector2(1728.0, 920.0))
	var search_edit: LineEdit = _page.search_edit_node()
	_check("搜索框可见且有高度（%s）" % str(search_edit.size), search_edit.visible and search_edit.size.y >= 30.0)
	_page.search_edit_node().text = ""
	_page.apply_search()
	_check("清空关键词后结果回到全部（%d）" % _page.result_count(), _page.result_count() == 2)
	_check("清空关键词后状态栏回到初始提示（%s）" % _page.status_text(),
		_page.status_text() == "选择已有存档继续游戏")

	# ---------- 排序口径只有一份（SaveSearch） ----------
	var rows: Array = _store.list_slots()
	_check("SaveSearch.apply == 服务/页面同一口径（%d）" % SaveSearchClass.apply(rows, "", "time").size(),
		SaveSearchClass.apply(rows, "", "time").size() == rows.size())

	_page.queue_free()
	_store.clear_all_for_tests()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _write_save(slot: int, save_name: String, stamp: String, chapter: String) -> void:
	var data = SaveDataClass.new()
	data.slot = slot
	data.name = save_name
	data.level_id = "fairy_village_01"
	data.map_path = "res://data/maps/fairy_village_01.json"
	data.battle = {"chapter": chapter, "units": []}
	data.updated_at = stamp
	data.add_party_member("alyosha", "standard_rifle", Vector2i(4, 4), "", "", "")
	var result: Dictionary = _store.save(data, false)
	if not bool(result.get("ok", false)):
		print("  [准备] 写测试档失败：%s" % str(result.get("reason", "")))


func _button_texture_path(button: Button, state: String) -> String:
	if button == null:
		return ""
	var box: StyleBox = button.get_theme_stylebox(state)
	if box is StyleBoxTexture:
		var texture: Texture2D = (box as StyleBoxTexture).texture
		if texture != null:
			return texture.resource_path
	return ""


## 真实视口点击：与真实鼠标相同的 GUI 命中路径。
## 先等两帧让容器的重建布局落定，否则同步 apply_search() 后立即取坐标会测到旧位置。
func _click_control(control: Control) -> void:
	if control == null:
		return
	await _frames(2)
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return
	var pos: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
		await process_frame
	await _frames(4)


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
