extends SceneTree
## 妖精村地图守卫（生成产物 → Godot 唯一真相）。
## 守住四件事：① 地图数据干净、能被 MapLoader 接受；② 左 1/3 进攻区不放任何结构；
## ③ 村庄有实质内容（房间/门/家具/围栏）；④ 关卡的出生点全部可站人。
## 任何一条红了，说明生成器或关卡数据把地图搞坏了。

const MAP: String = "res://data/maps/fairy_village_01.json"
const BATTLE: String = "res://data/maps/fairy_village_01.json"
const ATTACK_ZONE_X: int = 38

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 妖精村地图守卫 ===")
	var data: MapData = MapData.from_json(MAP)
	_check("MapData 解析干净（%s）" % str(data.errors), data.is_clean())
	_check("尺寸 115×90", data.width == 115 and data.height == 90)
	_check("单文件 schema_version=2", data.schema_version == 2)
	_check("有 walls 层", data.has_layer("walls"))

	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 出 GridState", grid != null)
	if grid == null:
		_finish()
		return
	_check("GridState 尺寸一致", grid.get_grid_size() == Vector2i(115, 90))

	# ---- ① 左 1/3 进攻区：不放任何东西 ----
	var walls_layer: PackedInt32Array = data.decode_layer("walls")
	var walls_palette: Array = data.palette_of("walls")
	var attack_structures: int = 0
	for index: int in walls_layer.size():
		if walls_layer[index] < 0:
			continue
		if (index % data.width) < ATTACK_ZONE_X:
			attack_structures += 1
	_check("进攻区（x<%d）没有墙/门/栅栏（实际 %d）" % [ATTACK_ZONE_X, attack_structures], attack_structures == 0)

	var attack_props: int = 0
	for entry: Dictionary in data.props:
		# 靶子是战斗道具，不是房间家具；教学靶允许放在进攻区
		if str(entry.get("item", "")).contains("target"):
			continue
		if int(entry.get("x", 0)) < ATTACK_ZONE_X:
			attack_props += 1
	_check("进攻区没有家具（实际 %d）" % attack_props, attack_props == 0)

	# ---- ② 村庄有实质内容 ----
	var door_cells: int = 0
	var fence_cells: int = 0
	for index: int in walls_layer.size():
		if walls_layer[index] < 0:
			continue
		var file: String = str(walls_palette[walls_layer[index]])
		if file.contains("/door_"):
			door_cells += 1
		elif file.contains("/fence/"):
			fence_cells += 1
	_check("房间门 ≥ 20（实际 %d）" % door_cells, door_cells >= 20)
	# 门朝向自检（用户 2026-11-28 报「竖墙上有横门」）：门必须顺着它所在的那段墙。
	# 规则与 tools/mapgen/door_orient.mjs 一致：沿墙段更长的那条轴决定横/竖（墙角附近也稳）。
	var wall_like := func(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= data.width or y >= data.height:
			return false
		return walls_layer[y * data.width + x] >= 0
	var door_run := func(x: int, y: int, dx: int, dy: int) -> int:
		var length: int = 0
		var cx: int = x + dx
		var cy: int = y + dy
		while length < 64 and wall_like.call(cx, cy):
			length += 1
			cx += dx
			cy += dy
		return length
	var wrong_doors: int = 0
	var wrong_examples: Array[String] = []
	for index: int in walls_layer.size():
		if walls_layer[index] < 0:
			continue
		if not str(walls_palette[walls_layer[index]]).contains("/door_"):
			continue
		var dx: int = index % data.width
		var dy: int = int(index / data.width)
		var vertical_run: int = int(door_run.call(dx, dy, 0, -1)) + int(door_run.call(dx, dy, 0, 1))
		var horizontal_run: int = int(door_run.call(dx, dy, -1, 0)) + int(door_run.call(dx, dy, 1, 0))
		var want_vertical: bool = vertical_run > horizontal_run
		var have_vertical: bool = int(data.door_rotations.get(str(index), 0)) % 2 == 1
		if want_vertical != have_vertical:
			wrong_doors += 1
			if wrong_examples.size() < 5:
				wrong_examples.append("(%d,%d) 墙段 竖%d/横%d 旋%d" % [dx, dy, vertical_run, horizontal_run, int(data.door_rotations.get(str(index), 0))])
	_check("门朝向全部顺着墙（错 %d 扇：%s）" % [wrong_doors, str(wrong_examples)], wrong_doors == 0)
	_check("栅栏 ≥ 150 格（实际 %d）" % fence_cells, fence_cells >= 150)
	_check("家具 ≥ 120 件（实际 %d）" % data.props.size(), data.props.size() >= 120)

	# 房间用途必须落到家具上（不是只改个名字）：仓库有货、宿舍有床、娱乐厅有电视和台球桌、厨房有炉灶
	var storage_goods: int = 0
	var beds: int = 0
	var recreation: int = 0
	var stoves: int = 0
	var candles: int = 0
	for entry: Dictionary in data.props:
		var item_id: String = str(entry.get("item", ""))
		if item_id.contains("crate") or item_id.contains("barrel") or item_id.contains("canister") 				or item_id.contains("bundle") or item_id.contains("shelf"):
			storage_goods += 1
		elif item_id.contains("bed"):
			beds += 1
		elif item_id.contains("television") or item_id.contains("billiard"):
			recreation += 1
		elif item_id.contains("stove"):
			stoves += 1
		elif item_id.contains("candles"):
			candles += 1
	_check("仓库货物（箱/桶/罐/捆/货架）≥ 30（实际 %d）" % storage_goods, storage_goods >= 30)
	_check("床位 ≥ 12（实际 %d）" % beds, beds >= 12)
	_check("娱乐家具（电视/台球桌）≥ 2（实际 %d）" % recreation, recreation >= 2)
	_check("厨房炉灶 ≥ 2（实际 %d）" % stoves, stoves >= 2)
	_check("神殿蜡烛 ≥ 5（实际 %d）" % candles, candles >= 5)
	_check("GridState 门登记数 == 贴图门格数（%d/%d）" % [grid.door_cells().size(), door_cells],
		grid.door_cells().size() == door_cells)

	# ---- ③ 家具数据完整 ----
	var bad_kind: int = 0
	var out_of_bounds: int = 0
	var multi_cell_prop: Dictionary = {}
	for entry: Dictionary in data.props:
		if CellKind.from_name(str(entry.get("kind", ""))) < 0:
			bad_kind += 1
		var w: int = int(entry.get("w", 1))
		var h: int = int(entry.get("h", 1))
		var ox: int = int(entry.get("x", 0))
		var oy: int = int(entry.get("y", 0))
		if ox < 0 or oy < 0 or ox + w > data.width or oy + h > data.height:
			out_of_bounds += 1
		if multi_cell_prop.is_empty() and (w > 1 or h > 1):
			multi_cell_prop = entry
	_check("家具 kind 全部合法（非法 %d）" % bad_kind, bad_kind == 0)
	_check("家具全部在界内（越界 %d）" % out_of_bounds, out_of_bounds == 0)
	if not multi_cell_prop.is_empty():
		var ox: int = int(multi_cell_prop.get("x", 0))
		var oy: int = int(multi_cell_prop.get("y", 0))
		var ok: bool = true
		for dy: int in int(multi_cell_prop.get("h", 1)):
			for dx: int in int(multi_cell_prop.get("w", 1)):
				if not grid.is_prop(Vector2i(ox + dx, oy + dy)):
					ok = false
		_check("多格家具 %s 的 footprint 每格都登记为道具" % str(multi_cell_prop.get("item", "")), ok)

	# ---- ③.5 家具朝向：椅子必须紧挨桌子且坐人方向对桌；电视屏幕不能对着墙 ----
	var table_cells: Dictionary = {}
	for entry: Dictionary in data.props:
		if str(entry.get("item", "")).contains("table"):
			for dy: int in int(entry.get("h", 1)):
				for dx: int in int(entry.get("w", 1)):
					table_cells[Vector2i(int(entry.get("x", 0)) + dx, int(entry.get("y", 0)) + dy)] = true
	var chairs_total: int = 0
	var chairs_isolated: int = 0
	var chairs_bad: int = 0
	for entry: Dictionary in data.props:
		var item: String = str(entry.get("item", ""))
		if not item.contains("diningchair"):
			continue
		chairs_total += 1
		var cell: Vector2i = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		var parts: PackedStringArray = item.split("_")
		var variant: String = parts[parts.size() - 1]
		var expected: Array[String] = []
		if table_cells.has(cell + Vector2i(0, -1)):
			expected.append("back")      # 桌子在北 → 椅子朝北
		if table_cells.has(cell + Vector2i(0, 1)):
			expected.append("front")     # 桌子在南 → 椅子朝南
		if table_cells.has(cell + Vector2i(1, 0)):
			expected.append("side")      # 桌子在东 → 椅子朝东
		if table_cells.has(cell + Vector2i(-1, 0)):
			expected.append("none")      # 桌子在西 → 素材没有朝西贴图，不该出现
		if expected.is_empty():
			chairs_isolated += 1
		elif not expected.has(variant):
			chairs_bad += 1
	# 椅子不能落在墙格上（2026-11-29 自动挪椅子时踩过：把椅子挪进了墙里）
	var chairs_in_wall: int = 0
	for entry: Dictionary in data.props:
		if not str(entry.get("item", "")).contains("chair"):
			continue
		var cx: int = int(entry.get("x", 0))
		var cy: int = int(entry.get("y", 0))
		if cx < 0 or cy < 0 or cx >= data.width or cy >= data.height:
			continue
		if walls_layer[cy * data.width + cx] >= 0:
			chairs_in_wall += 1
	_check("椅子都不在墙格上（在墙里 %d 把）" % chairs_in_wall, chairs_in_wall == 0)
	_check("餐椅 ≥ 12 把（实际 %d）" % chairs_total, chairs_total >= 12)
	_check("每把餐椅都紧挨桌子（孤立 %d）" % chairs_isolated, chairs_isolated == 0)
	_check("椅子坐人的方向都对着桌子（不对 %d）" % chairs_bad, chairs_bad == 0)

	var tv_back: int = 0
	for entry: Dictionary in data.props:
		if str(entry.get("item", "")).contains("television_back"):
			tv_back += 1
	_check("没有屏幕朝墙的电视（实际 %d）" % tv_back, tv_back == 0)

	# ---- ③.6 地面贴图必须成块（不能是 45° 斜条纹） ----
	# 背景：曾经用「线性下标 % 4」判贴图，展开是 (x+3y)%4==0 的斜线；这里用「4 邻孤立率 + 最大连通块」把它钉死。
	var terrain_layer: PackedInt32Array = data.decode_layer("terrain")
	var terrain_palette: Array = data.palette_of("terrain")
	var tile_counts: Dictionary = {}
	var tile_isolated: Dictionary = {}
	for index: int in terrain_layer.size():
		var value: int = terrain_layer[index]
		if value < 0:
			continue
		var tile_name: String = str(terrain_palette[value])
		tile_counts[tile_name] = int(tile_counts.get(tile_name, 0)) + 1
		var x: int = index % data.width
		var y: int = index / data.width
		var neighbors: int = 0
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + offset.x
			var ny: int = y + offset.y
			if nx < 0 or ny < 0 or nx >= data.width or ny >= data.height:
				continue
			if terrain_layer[ny * data.width + nx] == value:
				neighbors += 1
		if neighbors == 0:
			tile_isolated[tile_name] = int(tile_isolated.get(tile_name, 0)) + 1
	for key: String in ["marsh", "mud", "mossy", "soil"]:
		var total: int = int(tile_counts.get(key, 0))
		if total < 50:
			continue
		var isolated_count: int = int(tile_isolated.get(key, 0))
		var ratio: float = 100.0 * float(isolated_count) / float(total)
		_check("%s 成块分布（孤立格 %d/%d = %.1f%%）" % [key, isolated_count, total, ratio], ratio <= 25.0)

	# 最大连通块：斜条纹会让最大块只有 1 格
	for key: String in ["marsh", "mossy"]:
		var target: int = -1
		for i: int in terrain_palette.size():
			if str(terrain_palette[i]) == key:
				target = i
		if target < 0:
			continue
		var seen: Dictionary = {}
		var largest: int = 0
		for index: int in terrain_layer.size():
			if terrain_layer[index] != target or seen.has(index):
				continue
			var stack: Array[int] = [index]
			var size: int = 0
			seen[index] = true
			while not stack.is_empty():
				var current: int = stack.pop_back()
				size += 1
				var cx: int = current % data.width
				var cy: int = current / data.width
				for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx2: int = cx + offset.x
					var ny2: int = cy + offset.y
					if nx2 < 0 or ny2 < 0 or nx2 >= data.width or ny2 >= data.height:
						continue
					var next_index: int = ny2 * data.width + nx2
					if terrain_layer[next_index] == target and not seen.has(next_index):
						seen[next_index] = true
						stack.append(next_index)
			largest = maxi(largest, size)
		_check("%s 最大连通块 ≥ 20 格（实际 %d）" % [key, largest], largest >= 20)

	# ---- ③.7 敌人集结地 → 玩家出生点必须走得通（敌人搬到左上角后最容易踩的坑） ----
	var level: Dictionary = ConfigLoader.read_json(BATTLE)
	var pathfinder: BattlePathfinder = BattlePathfinder.new()
	pathfinder.setup(grid)
	var player_cells: Array[Vector2i] = []
	var enemy_cells: Array[Vector2i] = []
	for unit: Dictionary in level.get("units", []):
		if str(unit.get("side", "PLAYER")) == "PLAYER":
			player_cells.append(_cell_of(unit))
	for wave: Dictionary in level.get("waves", []):
		for unit: Dictionary in wave.get("units", []):
			enemy_cells.append(_cell_of(unit))
	var unreachable: int = 0
	if not player_cells.is_empty():
		var anchor: Vector2i = player_cells[0]
		for enemy_cell: Vector2i in enemy_cells:
			if enemy_cell.x < 0 or anchor.x < 0:
				continue
			if not pathfinder.is_reachable(enemy_cell, anchor):
				unreachable += 1
	_check("敌人锚点都能走到玩家出生点（不可达 %d / %d）" % [unreachable, enemy_cells.size()], unreachable == 0)
	var corner_enemies: int = 0
	for enemy_cell: Vector2i in enemy_cells:
		if enemy_cell.x <= 20 and enemy_cell.y <= 14:
			corner_enemies += 1
	_check("敌人锚点都在左上角集结地（x≤20 且 y≤14，实际 %d / %d）" % [corner_enemies, enemy_cells.size()],
		corner_enemies == enemy_cells.size())

	# ---- ④ 关卡出生点全部可站人 ----
	var spawn_cells: Array[Vector2i] = []
	for unit: Dictionary in level.get("units", []):
		spawn_cells.append(_cell_of(unit))
	for wave: Dictionary in level.get("waves", []):
		for unit: Dictionary in wave.get("units", []):
			spawn_cells.append(_cell_of(unit))
	var blocked: int = 0
	var outside: int = 0
	for cell: Vector2i in spawn_cells:
		if not grid.is_inside(cell):
			outside += 1
		elif not grid.is_terrain_walkable(cell) or grid.is_door(cell):
			blocked += 1
	_check("出生点格数 %d（玩家 2 + 三波 16）" % spawn_cells.size(), spawn_cells.size() == 18)
	_check("出生点都在界内（越界 %d）" % outside, outside == 0)
	_check("出生点都可站人（不可站 %d）" % blocked, blocked == 0)

	# ---- ⑤ 真渲染器（MapView）能吃下这张图 ----
	var view: MapView = MapView.new()
	get_root().add_child(view)
	var built: bool = view.build(data)
	_check("MapView.build 成功", built)
	_check("MapView 无错误（%s）" % str(view.errors), view.errors.is_empty())
	var structure_cells: int = 0
	for index: int in walls_layer.size():
		if walls_layer[index] >= 0:
			structure_cells += 1
	_check("墙层格数 = 墙+门+栅栏（%d / %d）" % [view.walls_layer.get_used_cells().size(), structure_cells],
		view.walls_layer.get_used_cells().size() == structure_cells)
	_check("地表层铺满 115×90（实际 %d）" % view.terrain_layer.get_used_cells().size(),
		view.terrain_layer.get_used_cells().size() == 115 * 90)

	_finish()


func _cell_of(unit: Dictionary) -> Vector2i:
	var cell: Array = unit.get("cell", [])
	if cell.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(cell[0]), int(cell[1]))


func _check(name: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  [OK] " + name)
	else:
		_failures += 1
		print("  [FAIL] " + name)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
