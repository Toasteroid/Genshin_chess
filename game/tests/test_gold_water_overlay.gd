extends SceneTree
## 湖面金色流动遮罩（vol2「金血」）：
##   ① 纯函数：水体格按行合并成矩形段，覆盖的格数与地图水体格数一致；
##   ② 真实入口：进 vol2 -> 场景上挂着 WaterOverlay，shader 参数来自关卡数据；
##   ③ 开关：没写 water_overlay 的关卡（vol1）不该有这层。

const Pack = preload("res://scenes/battle/battle.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 湖面金色流动遮罩 ===")
	_test_spans()
	await _test_scene()
	_quit()


## ① 纯函数：矩形段 = 水体格（不多不少），且是水平段（高度 1 格）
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
	# 与地图里的水体格数对比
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


## ② 真实入口：场景里真的有遮罩，参数来自数据，流动在 shader 里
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
	_check("浓度来自关卡数据（%.2f）" % float(overlay.shader_param("density")),
		is_equal_approx(float(overlay.shader_param("density")), 0.55))
	_check("流速来自关卡数据（%.2f）" % float(overlay.shader_param("flow_speed")),
		is_equal_approx(float(overlay.shader_param("flow_speed")), 0.08))
	var shader_code: String = overlay.material_of().shader.code
	_check("流动由 TIME 驱动（不每帧重绘）", shader_code.contains("TIME"))
	_check("遮罩压在小人层之下（z=%d）" % overlay.z_index, overlay.z_index > 0 and overlay.z_index < 7)
	battle.queue_free()
	await _frames(1)

	# ③ 开关：vol1 关卡没有 water_overlay 段
	var vol1: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	_check("vol1 没有湖面遮罩开关", not vol1.has("water_overlay"))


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
