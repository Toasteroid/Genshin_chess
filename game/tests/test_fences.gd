extends SceneTree
## 栅栏：4×4拆切后的半身掩体、可通行、Godot 墙层可渲染。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 栅栏 ===")
	var path: String = "res://assets/ui/fence/Barfence/r3c0.png"
	var table: Dictionary = AssetDeclarations.load_table()
	var entry: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(32, 32))
	_check("栅栏声明为半身掩体/可通行", str(entry.get("kind", "")) == "PASSABLE_COVER" and not str(entry.get("error", "")).length() > 0)
	var rows: Array = []
	for y: int in 20:
		var row: Array = []
		for x: int in 20:
			row.append([1, 0 if Vector2i(x, y) == Vector2i(5, 5) else -1])
		rows.append(row)
	var data: MapData = MapData.from_dict({
		"id": "fence", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"], "walls": [path]},
		"layers": {"terrain": [[[400, 0]]], "walls": rows},
	})
	_check("栅栏地图干净（%s）" % str(data.errors), data.is_clean())
	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 出 GridState", grid != null)
	if grid != null:
		_check("栅栏格半身掩体", grid.get_cell_kind(Vector2i(5, 5)) == CellKind.Type.PASSABLE_COVER)
		_check("栅栏格可通行", grid.is_terrain_walkable(Vector2i(5, 5)))
	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView 渲染栅栏", view.build(data) and view.walls_layer.get_used_cells().has(Vector2i(5, 5)))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
