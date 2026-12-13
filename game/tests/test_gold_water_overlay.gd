extends SceneTree
## 湖面金色流动遮罩（vol2「金血」）：
##   ① 纯函数：水体格按行合并成矩形段，覆盖的格数与地图水体格数一致；
##   ② 向心渐变（2026-12-13 用户口径）：湖边几格 alpha=0，越往湖心越浓，且整体半透明；
##   ③ 真实入口：进 vol2 -> 场景上挂着 WaterOverlay，shader 参数来自关卡数据；
##   ④ 开关：没写 water_overlay 的关卡（vol1）不该有这层。

const Pack = preload("res://scenes/battle/battle.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 湖面金色流动遮罩（半透明 + 向心渐变）===")
	_test_spans()
	await _test_scene()
	_quit()


func _test_spans() -> void:
	var map_data: MapData = MapData.from_json("res://data/maps/betegale_lake_01.json")
	_check("地图读进来了（%s）" % str(map_data != null and map_data.is_clean()),
		map_data != null and map_data.is_clean())
	if map_data == null:
		return
	var spans: Array[Rect2] = WaterOverlay.collect_water_spans(map_data)
	_check("合并出矩形段（%d 段）" % spans.size(), spans.size() > 40)
	var covered: int = 0
	var row_only: bool = true
	for span: Rect2 in spans:
		covered += int(span.size.x) / BoardInteraction.CELL_SIZE
		if not is_equal_approx(span.size.y, float(BoardInteraction.CELL_SIZE)):
			row_only = false
	_check("每段都是单行水平段", row_only)
	var water_cells: int = 0
	var cells: PackedInt32Array = map_data.decode_layer("terrain")
	var palette: Array = map_data.palette_of("terrain")
	for index: int in cells.size():
		if cells[index] < 0:
			continue
		var tile_name: String = str(palette[cells[index]])
		if tile_name == "ocean" or tile_name.begins_with("water"):
			water_cells += 1
	_check("段覆盖的格数 == 水体格数（%d / %d）" % [covered, water_cells], covered == water_cells)
	_check("水体格数量级正确（%d 格）" % water_cells, water_cells > 2000)


func _test_scene() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	root.add_child(battle)
	await _frames(10)
	var overlay = battle.water_overlay
	_check("场景上挂了遮罩（%s）" % str(overlay != null), overlay != null)
	if overlay == null:
		battle.queue_free()
		return
	_check("遮罩启用了", overlay.is_enabled())
	_check("遮罩有 shader", overlay.has_shader())
	_check("矩形段数量（%d）" % overlay.span_count(), overlay.span_count() > 40)
	var density: float = float(overlay.shader_param("density"))
	_check("浓度来自关卡数据且半透明（%.2f）" % density, density > 0.0 and density <= 0.85)
	_check("流速来自关卡数据（%.2f）" % float(overlay.shader_param("flow_speed")),
		is_equal_approx(float(overlay.shader_param("flow_speed")), 0.08))
	_check("把离岸深度贴图交给了 shader", overlay.depth_texture() != null
		and overlay.shader_param("depth_tex") != null)
	var shader_code: String = overlay.material_of().shader.code
	_check("流动由 TIME 驱动", shader_code.contains("TIME"))
	_check("shader 按离岸深度算 alpha", shader_code.contains("depth_tex") and shader_code.contains("col.a"))
	_check("遮罩压在小人层之下（z=%d）" % overlay.z_index, overlay.z_index > 0 and overlay.z_index < 7)

	# 向心渐变：找湖心格（深度最大）与它那一行靠岸的格
	var map_data: MapData = MapData.from_json("res://data/maps/betegale_lake_01.json")
	var cells: PackedInt32Array = map_data.decode_layer("terrain")
	var palette: Array = map_data.palette_of("terrain")
	var is_water := func(cell: Vector2i) -> bool:
		var index: int = cell.y * map_data.width + cell.x
		var tile: String = str(palette[cells[index]]) if cells[index] >= 0 else ""
		return tile == "ocean" or tile.begins_with("water")
	var center := Vector2i(45, 30)
	_check("湖心是水（%s，深度 %d）" % [str(center), overlay.depth_of(center)],
		bool(is_water.call(center)) and overlay.depth_of(center) > 0)
	var center_alpha: float = overlay.alpha_of(center)
	_check("湖心是半透明而不是全不透明（alpha=%.2f）" % center_alpha,
		center_alpha > 0.2 and center_alpha < 1.0)
	# 沿同一行往岸边走：alpha 必须单调不增，最靠岸的水格 alpha == 0（湖边保持原样）
	var shore_x: int = center.x
	for x: int in range(center.x, -1, -1):
		var cell: Vector2i = Vector2i(x, center.y)
		if not bool(is_water.call(cell)):
			break
		shore_x = x
	var shore_alpha: float = overlay.alpha_of(Vector2i(shore_x, center.y))
	_check("最靠岸的水格保持原样（x=%d, alpha=%.3f）" % [shore_x, shore_alpha],
		is_zero_approx(shore_alpha))
	var monotone: bool = true
	var previous: float = 0.0
	var samples: Array[String] = []
	for x: int in range(shore_x, center.x + 1):
		var cell: Vector2i = Vector2i(x, center.y)
		if not bool(is_water.call(cell)):
			continue
		var value: float = overlay.alpha_of(cell)
		samples.append("%.2f" % value)
		if value > previous + 0.0001:
			previous = value
		elif value < previous - 0.0001:
			monotone = false
	_check("向心单调变化（前 6 个：%s）" % str(samples.slice(0, 6)), monotone)
	_check("x=center.x 处是这一行最浓（%.2f）" % overlay.alpha_of(center),
		overlay.alpha_of(center) >= previous - 0.0001)

	# 关卡数据里没有 water_overlay 的关卡不该有这层
	var vol1: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	_check("vol1 没有湖面遮罩开关", not vol1.has("water_overlay"))
	battle.queue_free()
	await _frames(1)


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


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
