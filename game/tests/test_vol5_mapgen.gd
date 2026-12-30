extends SceneTree
## 第五章 winter_palace_01「单关卡契约」（用户 2026-12-31 对齐后）：
##   · 删三关只留 winter_palace_01（vol5_open/rooms/plaza 已退役）；
##   · 地图几何是手工设计（编辑器导出，tools/mapgen/maps/winter_palace_01.map.json 合并进来）；
##   · 8 人名单（A2 4 + A5 4）、epic 难度、region_entered 波次、分章 control_units、说话人全称都有头像、void 镂空地形格。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const LEVEL_PATH: String = "res://data/maps/winter_palace_01.json"
const GEOM_PATH: String = "res://tools/mapgen/maps/winter_palace_01.map.json"
const RETIRED: Array[String] = ["vol5_open", "vol5_rooms", "vol5_plaza"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 第五章单关卡契约（winter_palace_01）===")
	for old_id: String in RETIRED:
		_check("三张占位图已退役：%s.json 不存在" % old_id, not FileAccess.file_exists("res://data/maps/%s.json" % old_id))
	_check("编辑器导出的手绘几何文件存在", FileAccess.file_exists(GEOM_PATH))
	var level: Dictionary = _load_json(LEVEL_PATH)
	_check("关卡 JSON 可解析", not level.is_empty())
	if level.is_empty():
		_finish()
		return
	_check("schema：volume=vol5 / id=winter_palace_01 / version=1 / schema_version=2",
		str(level.get("volume", "")) == "vol5" and str(level.get("id", "")) == "winter_palace_01"
		and int(level.get("version", 0)) == 1 and int(level.get("schema_version", 0)) == 2)
	_check("难度 = epic（用户 2026-12-31：金色史诗级）", str(level.get("difficulty", "")) == "epic")
	_check("clear = annihilation + gate story_end",
		str((level.get("clear", {}) as Dictionary).get("type", "")) == "annihilation"
		and str((level.get("clear", {}) as Dictionary).get("gate", "")) == "story_end")
	_test_roster(level)
	_test_waves(level)
	_test_script(level)
	_test_geometry(level)
	_test_doors(level)
	_finish()


func _test_roster(level: Dictionary) -> void:
	var units: Array = level.get("units", [])
	_check("我方 8 人（实际 %d）" % units.size(), units.size() == 8)
	var configs: Array[String] = []
	var west: int = 0
	var east: int = 0
	for entry: Variant in units:
		var unit: Dictionary = entry as Dictionary
		var config: String = str(unit.get("config", ""))
		configs.append(config)
		var cell: Array = unit.get("cell", [])
		if cell.size() == 2:
			var x: int = int(cell[0])
			if x < 50:
				west += 1
			elif x >= 75:
				east += 1
	_check("A2 四人（沃雅妮莎/萨拉/安妮西娅/马克西姆）在西区", configs.has("vodyanitsa") and configs.has("yevgeniya")
		and configs.has("anisya") and configs.has("maxim") and west == 4)
	_check("A5 四人（帕拉萨提/车尔尼/西蒙/维萨戈）在东区", configs.has("prasatige") and configs.has("jeremia")
		and configs.has("semion") and configs.has("visage") and east == 4)
	_check("薇斯纳不在我方名单（她是敌方 BOSS Vesna_alter）", not configs.has("vesna") and not configs.has("Vesna_alter"))
	var required: Array = level.get("required_units", [])
	_check("required_units = 8 人（实际 %d）" % required.size(), required.size() == 8)
	var ids: Array[int] = []
	for entry2: Variant in units:
		ids.append(int((entry2 as Dictionary).get("unit_id", 0)))
	ids.sort()
	_check("unit_id 连续 1..8", str(ids) == str([1, 2, 3, 4, 5, 6, 7, 8]))


func _test_waves(level: Dictionary) -> void:
	var waves: Array = level.get("waves", [])
	_check("波次 6 波（实际 %d）" % waves.size(), waves.size() == 6)
	var region_waves: Array[int] = []
	for entry: Variant in waves:
		var wave: Dictionary = entry as Dictionary
		var trigger: Dictionary = wave.get("trigger", {})
		if str(trigger.get("type", "")) == "region_entered":
			var id: int = int(wave.get("id", 0))
			region_waves.append(id)
			var cells: Array = trigger.get("cells", [])
			var trigger_units: Array[int] = _int_list(trigger.get("units", []))
			# 用户 2026-12-30 口径（bug 6）：刷怪区 = 各自战区内等宽竖带；敌人刷在该带内空格
			var band: Rect2i = _cells_rect(cells)
			var expected_band: Rect2i = _expected_band(id)
			_check("波次 %d：触发带 = 等宽竖带 x%d..%d × y%d..%d（实际 x%d..%d × y%d..%d，%d 格）" % [id,
				expected_band.position.x, expected_band.end.x - 1, expected_band.position.y, expected_band.end.y - 1,
				band.position.x, band.end.x - 1, band.position.y, band.end.y - 1, cells.size()],
				band == expected_band and cells.size() == expected_band.size.x * expected_band.size.y
				and not trigger_units.is_empty())
			var spawn_outside: Array[String] = []
			for unit_raw: Variant in (wave.get("units", []) as Array):
				var unit_row: Dictionary = unit_raw as Dictionary
				var raw_cell: Variant = unit_row.get("cell", null)
				if not (raw_cell is Array) or (raw_cell as Array).size() != 2:
					spawn_outside.append("非法格")
					continue
				var spawn_cell: Vector2i = Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1]))
				if not band.has_point(spawn_cell):
					spawn_outside.append("%s@%s" % [str(unit_row.get("config", "")), str(spawn_cell)])
			_check("波次 %d 的敌人都刷在触发带内（带外：%s）" % [id, str(spawn_outside)], spawn_outside.is_empty())
			# 纵向刷出（用户 2026-12-30 优化）：敌人排布垂直于我方推进方向 —— 落在带中线附近的一列上，
			# 优先每人独占一行 y；A5 带内可达区只有走廊 7 行，第 3 波 9 人时同一行再就近并排（每行 ≤2 人）
			var rows_count: Dictionary = {}
			var min_x: int = 999
			var max_x: int = -1
			var min_y: int = 999
			var max_y: int = -1
			for unit_raw2: Variant in (wave.get("units", []) as Array):
				var u2: Dictionary = unit_raw2 as Dictionary
				var c2: Array = u2.get("cell", [])
				var cy: int = int(c2[1])
				var cx2: int = int(c2[0])
				rows_count[cy] = int(rows_count.get(cy, 0)) + 1
				min_x = mini(min_x, cx2)
				max_x = maxi(max_x, cx2)
				min_y = mini(min_y, cy)
				max_y = maxi(max_y, cy)
			var max_per_row: int = 0
			for rc: Variant in rows_count.values():
				max_per_row = maxi(max_per_row, int(rc))
			var unit_total: int = (wave.get("units", []) as Array).size()
			var distinct_rows: int = rows_count.size()
			_check("波次 %d 纵向排布：x 跨度 ≤2（实际 %d..%d）、每行 ≤2 人（实际 %d）、%d 人占 %d 行（y %d..%d）" % [
				id, min_x, max_x, max_per_row, unit_total, distinct_rows, min_y, max_y],
				max_x - min_x <= 2 and max_per_row <= 2 and (distinct_rows >= mini(unit_total, 6) or id <= 2))
			if id <= 2:
				_check("波次 %d 的触发单位 = A2 四人 [1,2,3,4]（实际 %s）" % [id, str(trigger_units)], str(trigger_units) == str([1, 2, 3, 4]))
			else:
				_check("波次 %d 的触发单位 = A5 四人 [5,6,7,8]（实际 %s）" % [id, str(trigger_units)], str(trigger_units) == str([5, 6, 7, 8]))
			var after_wave: int = int(trigger.get("after_wave", 0))
			_check("波次 %d：after_wave = %d（顺序闯关：提前进下一带不刷；上一波清空后已站在带里立刻连刷）" % [id, maxi(0, id - 1)],
				after_wave == (id - 1 if id > 1 else 0))
	_check("第 1..5 波都是 region_entered（按刷怪区触发，不是 turn）", str(region_waves) == str([1, 2, 3, 4, 5]))
	# 等宽切分：A2 战区 x6..48 → 两带 22 / 21 列首尾相接；A5 战区 x75..143 → 三带各 23 列（自东向西：121..143、98..120、75..97）
	var widths: Dictionary = {}
	for wid: int in [1, 2, 3, 4, 5]:
		widths[wid] = _expected_band(wid).size.x
	_check("刷怪区等宽：A2 两带 22/21 列（差 ≤1，x6..48 首尾相接）；A5 三带各 23 列（x75..143 首尾相接）",
		absi(int(widths[1]) - int(widths[2])) <= 1 and int(widths[1]) + int(widths[2]) == 43
		and int(widths[3]) == 23 and int(widths[4]) == 23 and int(widths[5]) == 23
		and int(widths[3]) + int(widths[4]) + int(widths[5]) == 69)
	var last: Dictionary = waves[5] as Dictionary
	_check("第 6 波 = wave_cleared 5（前 5 波清空后决战）",
		str((last.get("trigger", {}) as Dictionary).get("type", "")) == "wave_cleared"
		and int((last.get("trigger", {}) as Dictionary).get("wave", 0)) == 5)


func _test_script(level: Dictionary) -> void:
	var script: Dictionary = level.get("script", {})
	var chapters: Array = script.get("chapters", [])
	_check("剧本 7 章（实际 %d）" % chapters.size(), chapters.size() == 7)
	var control_by_chapter: Dictionary = {}
	var speakers: Dictionary = {}
	for entry: Variant in chapters:
		var chapter: Dictionary = entry as Dictionary
		for step_raw: Variant in chapter.get("steps", []):
			var step: Dictionary = step_raw as Dictionary
			if str(step.get("op", "")) == "control_units":
				control_by_chapter[str(chapter.get("id", ""))] = _int_list(step.get("units", []))
			elif str(step.get("op", "")) == "say":
				speakers[str(step.get("speaker", ""))] = true
	_check("vol5_1_prelude：control_units = A2 四人（实际 %s）" % str(control_by_chapter.get("vol5_1_prelude", [])),
		str(control_by_chapter.get("vol5_1_prelude", [])) == str([1, 2, 3, 4]))
	_check("vol5_2_a2：control_units = A2 四人（实际 %s）" % str(control_by_chapter.get("vol5_2_a2", [])),
		str(control_by_chapter.get("vol5_2_a2", [])) == str([1, 2, 3, 4]))
	_check("vol5_3_a5：control_units = A5 四人（A2 被屏蔽；实际 %s）" % str(control_by_chapter.get("vol5_3_a5", [])),
		str(control_by_chapter.get("vol5_3_a5", [])) == str([5, 6, 7, 8]))
	_check("vol5_4_merge：control_units = 8 人（汇合后全员可行动；实际 %s）" % str(control_by_chapter.get("vol5_4_merge", [])),
		str(control_by_chapter.get("vol5_4_merge", [])) == str([1, 2, 3, 4, 5, 6, 7, 8]))
	var short_names: Array[String] = ["萨拉", "车尔尼", "安妮西娅", "帕拉萨提", "维萨戈", "西蒙", "马克西姆", "巴格拉米扬", "阿廖莎", "薇斯纳"]
	var leftover: Array[String] = []
	for name: String in short_names:
		if speakers.has(name):
			leftover.append(name)
	_check("说话人不再有简称（残留：%s）" % str(leftover), leftover.is_empty())
	var no_art: Array[String] = []
	for speaker: String in speakers.keys():
		if speaker == "众人":
			continue
		var key: String = str(StoryView.SPEAKER_ART.get(speaker, ""))
		if key.is_empty() or not ResourceLoader.exists(BattleStyleClass.circle_avatar_path(key)):
			no_art.append(speaker)
	_check("全部说话人都有圆形头像（缺：%s）" % str(no_art), no_art.is_empty())


func _test_geometry(level: Dictionary) -> void:
	var size_raw: Array = level.get("size", [])
	_check("150×50（%s）" % str(size_raw), size_raw.size() == 2 and int(size_raw[0]) == 150 and int(size_raw[1]) == 50)
	var palette: Dictionary = level.get("palette", {})
	for key: String in ["terrain", "grass", "trees", "debris", "walls", "filth"]:
		_check("palette 有 %s 层" % key, palette.has(key) and not (palette[key] as Array).is_empty())
	var layers: Dictionary = level.get("layers", {})
	var terrain_palette: Array = palette.get("terrain", [])
	_check("地形调色板含 void（镂空地形格）", terrain_palette.has("void"))
	var terrain: PackedInt32Array = _decode(layers.get("terrain", []), 150, 50)
	var void_count: int = 0
	var negative: int = 0
	for value: int in terrain:
		if value < 0:
			negative += 1
		elif str(terrain_palette[value]) == "void":
			void_count += 1
	_check("无 terrain=-1 的空格（镂空必须是 void 地形格；-1=%d）" % negative, negative == 0)
	_check("void 镂空格 = 3125（上方两块非战场区；实际 %d）" % void_count, void_count == 3125)
	_check("props 218 件（实际 %d）" % (level.get("props", []) as Array).size(), (level.get("props", []) as Array).size() == 218)
	# 中央广场对称（用户 2026-12-30 优化）：左上/左下两个浅色方块左移 1 格（x54..59 → x53..58，灯台 56..57 → 55..56），
	# 把空出的 x=59 还原为通道深色地砖 —— 中央通道 x59..65、方块 53..58 ↔ 66..71 全部关于 x=62 对称。
	var idx_flag: int = terrain_palette.find("flagstone")
	var idx_tile: int = terrain_palette.find("tilestone")
	var idx_pave: int = terrain_palette.find("pavedtile")
	var idx_carpet: int = terrain_palette.find("carpet")
	var expected_row: Dictionary = {}
	for x: int in range(51, 74):
		if x == 51 or x == 73:
			expected_row[x] = idx_flag
		elif x == 52 or x == 72:
			expected_row[x] = idx_tile
		elif x >= 53 and x <= 58:
			expected_row[x] = idx_flag
		elif x == 59 or x == 60 or x == 64 or x == 65:
			expected_row[x] = idx_pave
		elif x >= 61 and x <= 63:
			expected_row[x] = idx_carpet
		elif x >= 66 and x <= 71:
			expected_row[x] = idx_flag
	var block_bad: Array[String] = []
	for y: int in [10, 11, 12, 13, 14, 15, 22, 23, 24, 25, 26, 27]:
		for x: int in range(51, 74):
			var want: int = int(expected_row[x])
			if terrain[y * 150 + x] != want:
				block_bad.append("(%d,%d)=%d≠%d" % [x, y, terrain[y * 150 + x], want])
	_check("广场方块左移后左右对称：方块 53..58 ↔ 66..71、通道 59..65 完整（异常 %s）" % str(block_bad.slice(0, 6)),
		block_bad.is_empty())
	var walls: PackedInt32Array = _decode(layers.get("walls", []), 150, 50)
	var wall_missing: Array[String] = []
	var wall_extra: Array[String] = []
	for pair: Array in [
		[[55, 12], [56, 12], [55, 13], [56, 13]], [[68, 12], [69, 12], [68, 13], [69, 13]],
		[[55, 24], [56, 24], [55, 25], [56, 25]], [[68, 24], [69, 24], [68, 25], [69, 25]],
	]:
		for c: Array in pair:
			if walls[int(c[1]) * 150 + int(c[0])] < 0:
				wall_missing.append("(%d,%d)" % [int(c[0]), int(c[1])])
	for c2: Array in [[57, 12], [57, 13], [57, 24], [57, 25]]:
		if walls[int(c2[1]) * 150 + int(c2[0])] >= 0:
			wall_extra.append("(%d,%d)" % [int(c2[0]), int(c2[1])])
	_check("四块 2×2 石灯台都在（左 55..56 / 右 68..69；缺 %s，旧位残留 %s）" % [str(wall_missing), str(wall_extra)],
		wall_missing.is_empty() and wall_extra.is_empty())
	var armchairs: Array[String] = []
	for prop_raw: Variant in (level.get("props", []) as Array):
		var prop: Dictionary = prop_raw as Dictionary
		if str(prop.get("item", "")).contains("armchair"):
			armchairs.append("%d,%d" % [int(prop.get("x", -1)), int(prop.get("y", -1))])
	armchairs.sort()
	var plaza_chairs_want: Array[String] = ["53,14", "53,22", "53,32", "71,14", "71,22", "71,32"]
	var plaza_chairs_got: Array[String] = []
	for chair: String in plaza_chairs_want:
		if armchairs.has(chair):
			plaza_chairs_got.append(chair)
	_check("广场 6 张扶手椅位置不变（53/71 × 14/22/32；广场实际 %s）" % str(plaza_chairs_got),
		plaza_chairs_got == plaza_chairs_want)
	_check("有竖门（door_rotations 非空）", not (level.get("door_rotations", {}) as Dictionary).is_empty())
	# 真实管线：MapData → MapLoader → GridState；void 必须是 BLOCKER，且所有出生点/波次落点都可走
	var data: MapData = MapData.from_json(LEVEL_PATH)
	_check("MapData 解析干净（%s）" % str(data.errors), data.is_clean())
	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 载入成功", grid != null)
	if grid == null:
		return
	_check("void 格 (10,10) = BLOCKER", grid.get_cell_kind(Vector2i(10, 10)) == CellKind.Type.BLOCKER)
	var blocked_starts: Array[String] = []
	for entry: Variant in level.get("units", []):
		var cell: Array = (entry as Dictionary).get("cell", [])
		var at: Vector2i = Vector2i(int(cell[0]), int(cell[1]))
		if not grid.is_terrain_walkable(at):
			blocked_starts.append("u%d@%s" % [int((entry as Dictionary).get("unit_id", 0)), str(at)])
	_check("8 个我方出生点都可站（%s）" % str(blocked_starts), blocked_starts.is_empty())
	var seen: Dictionary = _flood(grid, Vector2i(2, 36))
	var lost: Array[String] = []
	for entry2: Variant in level.get("units", []):
		var cell2: Array = (entry2 as Dictionary).get("cell", [])
		if not seen.has(Vector2i(int(cell2[0]), int(cell2[1]))):
			lost.append(str(cell2))
	for entry3: Variant in level.get("waves", []):
		for u: Variant in (entry3 as Dictionary).get("units", []):
			var cell3: Array = (u as Dictionary).get("cell", [])
			if not seen.has(Vector2i(int(cell3[0]), int(cell3[1]))):
				lost.append("w%d:%s" % [int((entry3 as Dictionary).get("id", 0)), str(cell3)])
	_check("全部出生点 + 全部波次落点从 A2 出生点可达（不可达：%s）" % str(lost), lost.is_empty())


func _flood(grid: GridState, start: Vector2i) -> Dictionary:
	var seen: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for delta: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = cell + delta
			if not grid.is_inside(next) or seen.has(next):
				continue
			if not grid.is_terrain_walkable(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## 期望的刷怪带（与 tools/mapgen/winter_palace.mjs 的 REGION_BANDS 同口径，测试独立写死以便红）
func _expected_band(id: int) -> Rect2i:
	match id:
		1: return Rect2i(6, 26, 22, 23)
		2: return Rect2i(28, 26, 21, 23)
		3: return Rect2i(121, 26, 23, 23)
		4: return Rect2i(98, 26, 23, 23)
		5: return Rect2i(75, 26, 23, 23)
	return Rect2i(-1, -1, 0, 0)


## 触发带格子的外接矩形（应恰为一整块矩形：等宽竖带）
func _cells_rect(cells: Array) -> Rect2i:
	if cells.is_empty():
		return Rect2i(-1, -1, 0, 0)
	var min_x: int = 1 << 30
	var min_y: int = 1 << 30
	var max_x: int = -1
	var max_y: int = -1
	for raw: Variant in cells:
		var pair: Array = raw as Array
		var x: int = int(pair[0])
		var y: int = int(pair[1])
		min_x = mini(min_x, x)
		min_y = mini(min_y, y)
		max_x = maxi(max_x, x)
		max_y = maxi(max_y, y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _int_list(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			out.append(int(item))
	return out


## 用户 2026-12-30 bug 3：门贴图错误（右半区 A5 的 12 扇门显示成墙，实际应为 door_doorsimple.png）——
## 根因：地图调色板让所有门单元格指向 door_wallplanks.png。现口径（用户确认）：全部门（含西区 A2 竖门）
## 统一 door_doorsimple.png；门格在 asset_declarations 的 door_* 规则里 = 不可通行全身掩体 + door 标记（MapView 画门）。
func _test_doors(level: Dictionary) -> void:
	var palette: Dictionary = level.get("palette", {})
	var walls_palette: Array = palette.get("walls", []) as Array
	var doorsimple_path: String = "res://assets/ui/wall/door_doorsimple.png"
	var doorsimple_idx: int = walls_palette.find(doorsimple_path)
	_check("墙调色板含 door_doorsimple.png（idx=%d）" % doorsimple_idx, doorsimple_idx >= 0)
	_check("墙调色板不再引用 door_wallplanks.png",
		not walls_palette.has("res://assets/ui/wall/door_wallplanks.png"))
	var walls: PackedInt32Array = _decode((level.get("layers", {}) as Dictionary).get("walls", []), 150, 50)
	# 全部门格：A5 走廊上下两排 x=80/93/107/121/135/146 × y=34/42（12 扇）+ 西区竖门 (7,28)
	var expected_doors: Array = [[7, 28]]
	for dx: int in [80, 93, 107, 121, 135, 146]:
		expected_doors.append([dx, 34])
		expected_doors.append([dx, 42])
	var wrong_door: Array[String] = []
	for raw_cell: Variant in expected_doors:
		var c: Array = raw_cell as Array
		var value: int = walls[int(c[1]) * 150 + int(c[0])]
		if value != doorsimple_idx:
			wrong_door.append("(%d,%d)=%d" % [int(c[0]), int(c[1]), value])
	_check("13 扇门（A5 12 扇 + 西区 (7,28)）全部指向 door_doorsimple.png（异常 %s）" % str(wrong_door),
		wrong_door.is_empty())
	# 全图所有 door_* 贴图格也必须是 doorsimple（不留混贴）
	var other_door_cells: Array[String] = []
	for y: int in 50:
		for x: int in 150:
			var v: int = walls[y * 150 + x]
			if v >= 0 and v < walls_palette.size():
				var path: String = str(walls_palette[v])
				if path.contains("/wall/door_") and path != doorsimple_path:
					other_door_cells.append("(%d,%d)=%s" % [x, y, path.get_file()])
	_check("全图没有其它门贴图残留（%s）" % str(other_door_cells.slice(0, 6)), other_door_cells.is_empty())
	var rotations: Dictionary = level.get("door_rotations", {}) as Dictionary
	_check("旋转门表仍只有西区竖门 (7,28)：%s" % str(rotations),
		rotations.size() == 1 and int(rotations.get("4207", -1)) == 1)
	# 声明表：door_*.png 规则 = 不可通行 + door=true（MapView 据此走门精灵叠层）
	var table: Dictionary = AssetDeclarations.load_table()
	var entry: Dictionary = AssetDeclarations.resolve(table, doorsimple_path, Vector2i(32, 32))
	_check("door_doorsimple 声明：kind=%s / door=%s（MapView 门叠层依赖）" % [
		str(entry.get("kind", "")), str(entry.get("door", false))],
		str(entry.get("kind", "")) == "IMPASSABLE_COVER" and bool(entry.get("door", false)))


func _decode(rows: Array, w: int, h: int) -> PackedInt32Array:
	var cells: PackedInt32Array = PackedInt32Array()
	cells.resize(w * h)
	cells.fill(-1)
	for y: int in range(0, mini(h, rows.size())):
		var x: int = 0
		for pair: Variant in rows[y]:
			var count: int = int((pair as Array)[0])
			var value: int = int((pair as Array)[1])
			for _i: int in count:
				if x < w:
					cells[y * w + x] = value
				x += 1
	return cells


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
