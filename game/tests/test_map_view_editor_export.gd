extends SceneTree
## 端到端守卫：编辑器真实导出的地图 JSON（含染色/家具）→ MapData → MapView。
## 这是「染色格子写回 Godot」的整条链路，而不是只测手工拼的 Dictionary。
const FIXTURE: String = "res://tests/fixtures/editor_tinted_map.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 编辑器导出染色地图 → Godot（端到端） ===")
	var data: MapData = MapData.from_json(FIXTURE)
	_check("fixture 解析干净（%s）" % str(data.errors), data.is_clean())
	_check("尺寸 60×40", data.width == 60 and data.height == 40)
	_check("家具 1 件，带 #00cc66（%s）" % str(data.props), data.props.size() == 1
		and str(data.props[0].get("tint", "")) == "#00cc66")
	_check("地面染色格 10,10 = #2277ff", str(data.tints.get("terrain", {}).get("610", "")) == "#2277ff")
	_check("墙染色格 11,11 = #ff3300", str(data.tints.get("walls", {}).get("671", "")) == "#ff3300")

	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView build 成功（%s）" % str(view.errors), view.build(data))
	_check("7 个 TileMapLayer + TerrainTints + WallTints + Props（共 %d）" % view.get_child_count(),
		view.get_child_count() == 10)
	_check("地形染色覆盖真实格（10,10）", view.terrain_layer.get_used_cells().has(Vector2i(10, 10)))
	_check("墙染色格有墙（11,11）", view.walls_layer.get_used_cells().has(Vector2i(11, 11)))

	var terrain_tints: Node = view.get_node_or_null("TerrainTints")
	var wall_tints: Node = view.get_node_or_null("WallTints")
	var props_node: Node = view.get_node_or_null("Props")
	_check("TerrainTints 1 块", terrain_tints != null and terrain_tints.get_child_count() == 1)
	_check("WallTints 1 块", wall_tints != null and wall_tints.get_child_count() == 1)
	_check("Props 原图+覆盖 2 个 Sprite（%d）" % (props_node.get_child_count() if props_node != null else -1),
		props_node != null and props_node.get_child_count() == 2)
	if terrain_tints != null and terrain_tints.get_child_count() == 1:
		var rect: ColorRect = terrain_tints.get_child(0) as ColorRect
		_check("地形染色块半透明（a=%.2f）" % rect.color.a, absf(rect.color.a - 0.45) < 0.01)
	if props_node != null and props_node.get_child_count() == 2:
		var overlay: Sprite2D = props_node.get_child(1) as Sprite2D
		_check("家具染色覆盖半透明（a=%.2f）" % overlay.modulate.a, absf(overlay.modulate.a - 0.45) < 0.01)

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
