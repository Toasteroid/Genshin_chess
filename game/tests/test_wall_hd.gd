extends SceneTree
## 墙/门/栅栏 HD 256 接入守卫（2027-01-01 高精度重画轮）。
## 口径：A/B/C 墙 8 型 + 门 door_doorsimple + 3 型已上场栅栏换 256（32 视觉×8），
##   旧 32 备份在 assets_map_rollback/wall|fence；声明表仍 1×1；MapView 墙层自动 MapHdLod；
##   门开合 / 纵向门用 Sprite 时必须按 32/256 缩回一格（否则 256 贴图糊满 8×8 格）。
## 旧代码（无 HD 墙/门缩放）上会红：墙层 tile_size=32；开门 Sprite scale=1 且 256×256。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const MAP_VIEW = preload("res://scripts/ui/battle/map_view.gd")
const MapHdLodClass = preload("res://scripts/ui/battle/map_hd_lod.gd")

const WALL_TYPES: Array[String] = ["wall_atlas_bricks", "wall_atlas_planks", "wall_atlas_smooth",
	"compactedmachinery_atlas", "rock_atlas", "rockflecked_atlas", "rockflecked_atlas_m", "sandbags_atlas"]
const FENCE_TYPES: Array[String] = ["Solidfence", "Picket_Planks", "Brickfence_short"]
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 墙/门/栅栏 HD 256 接入守卫 ===")
	_test_assets()
	_test_declarations()
	_test_map_view()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_assets() -> void:
	var bad: Array[String] = []
	for at: String in WALL_TYPES:
		for t: String in _tiles():
			var path: String = "res://assets/ui/wall/%s/%s.png" % [at, t]
			var im: Image = _load_image(path)
			if im == null or im.get_width() != 256 or im.get_height() != 256:
				bad.append(path.get_file())
	_check("8 型墙 ×16 = 128 张全为 256×256（异常 %d）" % bad.size(), bad.is_empty())
	var door: Image = _load_image("res://assets/ui/wall/door_doorsimple.png")
	_check("门 door_doorsimple 为 256×256（实际 %s）" % (str([door.get_width(), door.get_height()]) if door != null else "nil"),
		door != null and door.get_width() == 256 and door.get_height() == 256)
	var fbad: Array[String] = []
	for at: String in FENCE_TYPES:
		for t: String in _tiles():
			var path2: String = "res://assets/ui/fence/%s/%s.png" % [at, t]
			var im2: Image = _load_image(path2)
			if im2 == null or im2.get_width() != 256 or im2.get_height() != 256:
				fbad.append(path2.get_file())
	_check("3 型已上场栅栏 ×16 = 48 张全为 256×256（异常 %d）" % fbad.size(), fbad.is_empty())
	var old_wall: Image = _load_image("res://assets_map_rollback/wall/rock_atlas/r0c0.png")
	var old_door: Image = _load_image("res://assets_map_rollback/wall/door/door_doorsimple.png")
	var old_fence: Image = _load_image("res://assets_map_rollback/fence/Picket_Planks/r0c0.png")
	_check("旧 32 墙/门/栅栏备份存在且 32×32",
		old_wall != null and old_wall.get_width() == 32 and old_door != null and old_door.get_width() == 32
		and old_fence != null and old_fence.get_width() == 32)
	# 未上场类型 / 其他门不误改
	var keep: Image = _load_image("res://assets/ui/fence/Barfence/r0c0.png")
	var keep_door: Image = _load_image("res://assets/ui/wall/door_autodoor.png")
	_check("未上场栅栏仍 32", keep != null and keep.get_width() == 32)
	_check("未使用门仍 32", keep_door != null and keep_door.get_width() == 32)
	# 门严格左右镜像（重画 v2 口径）
	var dim: Image = _load_image("res://assets/ui/wall/door_doorsimple.png")
	var mirror_bad: int = 0
	if dim != null:
		for y: int in range(0, 256, 4):
			for x: int in range(0, 128, 4):
				var a: Color = dim.get_pixel(x, y)
				var b: Color = dim.get_pixel(255 - x, y)
				if a.a > 0.5 or b.a > 0.5:
					mirror_bad += 1 if not a.is_equal_approx(b) else 0
	_check("门严格左右镜像（差异采样 %d）" % mirror_bad, dim != null and mirror_bad == 0)


func _test_declarations() -> void:
	var table: Dictionary = AssetDeclarations.load_table()
	for pair: Array in [["res://assets/ui/wall/rock_atlas/r0c3.png", "full_cover", "IMPASSABLE_COVER"],
			["res://assets/ui/wall/wall_atlas_bricks/r0c3.png", "full_cover", "IMPASSABLE_COVER"],
			["res://assets/ui/wall/sandbags_atlas/r0c3.png", "half_cover", "PASSABLE_COVER"],
			["res://assets/ui/wall/rockflecked_atlas_m/r0c3.png", "lava_wall", "BLOCKER"]]:
		var d: Dictionary = AssetDeclarations.resolve(table, str(pair[0]), Vector2i(256, 256))
		_check("%s 256 仍 %s/%s/1×1" % [str(pair[0]).get_file(), str(pair[1]), str(pair[2])],
			str(d.get("category", "")) == str(pair[1]) and str(d.get("kind", "")) == str(pair[2])
			and int(d.get("cells_w", 0)) == 1 and int(d.get("cells_h", 0)) == 1 and str(d.get("error", "")) == "")
	var dd: Dictionary = AssetDeclarations.resolve(table, "res://assets/ui/wall/door_doorsimple.png", Vector2i(256, 256))
	_check("门 256 仍 door=true/1×1/IMPASSABLE_COVER", bool(dd.get("door", false)) and str(dd.get("kind", "")) == "IMPASSABLE_COVER"
		and int(dd.get("cells_w", 0)) == 1 and int(dd.get("cells_h", 0)) == 1)
	var fd: Dictionary = AssetDeclarations.resolve(table, "res://assets/ui/fence/Picket_Planks/r0c0.png", Vector2i(256, 256))
	_check("栅栏 256 仍 half_cover/1×1", str(fd.get("category", "")) == "half_cover" and str(fd.get("kind", "")) == "PASSABLE_COVER"
		and int(fd.get("cells_w", 0)) == 1 and int(fd.get("cells_h", 0)) == 1)


func _test_map_view() -> void:
	var cells: Dictionary = {Vector2i(5, 5): 0, Vector2i(6, 5): 1, Vector2i(7, 5): 2, Vector2i(8, 5): 3, Vector2i(9, 5): 3}
	var map: Dictionary = {
		"id": "wall_hd", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"], "walls": [
			"res://assets/ui/wall/rock_atlas/r0c3.png",
			"res://assets/ui/wall/sandbags_atlas/r0c3.png",
			"res://assets/ui/fence/Picket_Planks/r0c3.png",
			"res://assets/ui/wall/door_doorsimple.png"]},
		"layers": {"terrain": [[[400, 0]]], "walls": _rle_rows(20, 20, cells)},
		"door_rotations": {"109": 1}, "props": [],
	}
	var md: MapData = MapData.from_dict(map)
	_check("测试地图解析干净（%s）" % str(md.errors), md.is_clean())
	var grid: GridState = MapLoader.load_grid(md)
	_check("MapLoader 出 GridState", grid != null)
	var view: MapView = MAP_VIEW.new()
	get_root().add_child(view)
	_check("MapView.build 成功（%s）" % str(view.errors), view.build(md) and view.errors.is_empty())
	var wl: TileMapLayer = view.walls_layer
	_check("墙层 tile_size=256（实际 %s）" % str(wl.tile_set.tile_size if wl != null else "?"), wl != null and wl.tile_set.tile_size == Vector2i(256, 256))
	_check("墙层 scale=0.125（实际 %s）" % str(wl.scale if wl != null else "?"), wl != null and is_equal_approx(wl.scale.x, 0.125) and is_equal_approx(wl.scale.y, 0.125))
	_check("墙层铺出 5 格（实际 %d）" % (wl.get_used_cells().size() if wl != null else -1), wl != null and wl.get_used_cells().size() == 5)
	if grid == null or view.errors.size() > 0:
		return
	view.bind_door_grid(grid)
	# 水平门 (8,5) 打开 + 纵向门 (9,5) 打开：Sprite 必须缩回 0.125，贴图 256
	grid.set_door_open(Vector2i(8, 5), true)
	grid.set_door_open(Vector2i(9, 5), true)
	var overlay: Node = view.get_node_or_null("DoorOverlay")
	_check("开门后 DoorOverlay 有 2 个门 sprite（%d）" % (overlay.get_child_count() if overlay != null else -1),
		overlay != null and overlay.get_child_count() == 2)
	var scaled: int = 0
	var big: int = 0
	if overlay != null:
		for child: Node in overlay.get_children():
			var sp: Sprite2D = child as Sprite2D
			if sp == null or sp.texture == null:
				continue
			if sp.texture.get_width() == 256:
				if is_equal_approx(sp.scale.x, 0.125) and is_equal_approx(sp.scale.y, 0.125):
					scaled += 1
				else:
					big += 1
	_check("门 Sprite 按 32/256 缩到 0.125（正确 %d / 未缩 %d）" % [scaled, big], scaled == 2 and big == 0)
	_check("开门后门格已从 TileMap 隐藏", not wl.get_used_cells().has(Vector2i(8, 5)) and not wl.get_used_cells().has(Vector2i(9, 5)))
	grid.set_door_open(Vector2i(8, 5), false)
	grid.set_door_open(Vector2i(9, 5), false)
	# 水平门关门：TileMap 恢复；纵向门（rotation=1）始终走 Sprite（TileMap 保持隐藏），关门 modulate 恢复 1
	_check("水平门关门后 TileMap 恢复", wl.get_used_cells().has(Vector2i(8, 5)))
	_check("纵向门始终由 Sprite 表现（TileMap 保持隐藏）", not wl.get_used_cells().has(Vector2i(9, 5)))
	var rot_sprite: Sprite2D = null
	if overlay != null:
		for child: Node in overlay.get_children():
			var sp: Sprite2D = child as Sprite2D
			if sp != null and sp.name.begins_with("Door_"):
				rot_sprite = sp
	_check("纵向门关门后 sprite 可见（modulate.a=1）", rot_sprite != null and absf(rot_sprite.modulate.a - 1.0) < 0.01)


func _rle_rows(w: int, h: int, cells: Dictionary) -> Array:
	var rows: Array = []
	for y: int in h:
		var runs: Array = []
		for x: int in w:
			var v: int = int(cells.get(Vector2i(x, y), -1))
			if not runs.is_empty() and int(runs[runs.size() - 1][1]) == v:
				runs[runs.size() - 1][0] = int(runs[runs.size() - 1][0]) + 1
			else:
				runs.append([1, v])
		rows.append(runs)
	return rows


func _tiles() -> Array[String]:
	var out: Array[String] = []
	for r: int in 4:
		for c: int in 4:
			out.append("r%dc%d" % [r, c])
	return out


func _load_image(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	return Image.load_from_file(ProjectSettings.globalize_path(path))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
