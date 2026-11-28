extends SceneTree
## P0-2 守卫：家具 footprint 进 GridState、门状态由 GridState 唯一持有、MapView 跟随开合。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 家具占格 / 门状态 ===")
	var wall_rows: Array = _rle_rows(20, 20, {Vector2i(5, 5): 0})
	var data: MapData = MapData.from_dict({
		"id": "doors", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"], "walls": ["res://assets/ui/wall/door_autodoor.png"]},
		"layers": {"terrain": [[[400, 0]]], "walls": wall_rows},
		"props": [{"item": "furniture:test", "x": 2, "y": 2, "w": 2, "h": 1,
			"kind": "PASSABLE_COVER", "pieces": []}],
	})
	_check("MapData 干净（%s）" % str(data.errors), data.is_clean())
	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 出 GridState", grid != null)
	if grid != null:
		_check("家具 footprint 被登记为占用", grid.is_prop(Vector2i(2, 2)) and grid.is_prop(Vector2i(3, 2)))
		_check("家具 2×1 两格都是半掩体",
			grid.get_cell_kind(Vector2i(2, 2)) == CellKind.Type.PASSABLE_COVER
			and grid.get_cell_kind(Vector2i(3, 2)) == CellKind.Type.PASSABLE_COVER)
		_check("门已登记", grid.is_door(Vector2i(5, 5)))
		_check("关门=全身掩体且不可走",
			grid.get_cell_kind(Vector2i(5, 5)) == CellKind.Type.IMPASSABLE_COVER
			and not grid.is_terrain_walkable(Vector2i(5, 5)))

	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView build（%s）" % str(view.errors), view.build(data))
	if grid != null:
		view.bind_door_grid(grid)
		_check("开门后门格可通行", grid.set_door_open(Vector2i(5, 5), true)
			and grid.get_cell_kind(Vector2i(5, 5)) == CellKind.Type.OPEN)
		var overlay: Node = view.get_node_or_null("DoorOverlay")
		_check("开门后出现半透明门覆盖（%d）" % (overlay.get_child_count() if overlay != null else -1),
			overlay != null and overlay.get_child_count() == 1)
		if overlay != null and overlay.get_child_count() == 1:
			var door_sprite: Sprite2D = overlay.get_child(0) as Sprite2D
			_check("开门覆盖半透明（a=%.2f）" % door_sprite.modulate.a, absf(door_sprite.modulate.a - 0.45) < 0.01)
		_check("开门后 TileMap 门格已隐藏", not view.walls_layer.get_used_cells().has(Vector2i(5, 5)))
		_check("关门恢复不可通行", grid.set_door_open(Vector2i(5, 5), false)
			and grid.get_cell_kind(Vector2i(5, 5)) == CellKind.Type.IMPASSABLE_COVER)
		_check("关门后 TileMap 门格恢复", view.walls_layer.get_used_cells().has(Vector2i(5, 5)))
		_check("关门后覆盖层清空", overlay == null or overlay.get_child_count() == 0)

		# 开门技能：8 邻域找门；0 AP、不结束回合；切换门状态
		grid.place_unit(1, Vector2i(5, 6))
		var door_cell: Vector2i = DoorAction.adjacent_door(grid, 1)
		_check("8 邻域找到门", door_cell == Vector2i(5, 5))
		var pathfinder: BattlePathfinder = BattlePathfinder.new()
		pathfinder.setup(grid)
		_check("关门时寻路认为门格不可走", pathfinder.is_cell_solid(Vector2i(5, 5)))
		var action: DoorAction = DoorAction.new(grid, 1, door_cell, Callable(pathfinder, "sync_cell"))
		_check("开门技能无拒绝原因", action.reject_reason() == "")
		action.step()
		_check("DoorAction 打开门", grid.is_door_open(Vector2i(5, 5)))
		_check("开门后寻路认为门格可走", not pathfinder.is_cell_solid(Vector2i(5, 5)))
		var close_action: DoorAction = DoorAction.new(grid, 1, door_cell, Callable(pathfinder, "sync_cell"))
		close_action.step()
		_check("DoorAction 再按关门", not grid.is_door_open(Vector2i(5, 5)))
		_check("关门后寻路恢复不可走", pathfinder.is_cell_solid(Vector2i(5, 5)))

	# 纵向门：旋转 1，关门不透明 Sprite、开门半透明，TileMap 不参与
	var vertical_rows: Array = _rle_rows(20, 20, {Vector2i(6, 6): 0})
	var vertical_data: MapData = MapData.from_dict({
		"id": "vertical_door", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"], "walls": ["res://assets/ui/wall/door_autodoor.png"]},
		"layers": {"terrain": [[[400, 0]]], "walls": vertical_rows},
		"door_rotations": {"126": 1},
	})
	_check("纵向门地图数据干净（%s）" % str(vertical_data.errors), vertical_data.is_clean())
	var vertical_grid: GridState = MapLoader.load_grid(vertical_data)
	var vertical_view: MapView = MapView.new()
	get_root().add_child(vertical_view)
	_check("纵向门 MapView build", vertical_view.build(vertical_data))
	vertical_view.bind_door_grid(vertical_grid)
	var v_overlay: Node = vertical_view.get_node_or_null("DoorOverlay")
	var v_sprite: Sprite2D = v_overlay.get_child(0) as Sprite2D if v_overlay != null and v_overlay.get_child_count() > 0 else null
	_check("纵向门关门也有 Sprite", v_sprite != null)
	if v_sprite != null:
		_check("纵向门旋转 90°", absf(v_sprite.rotation - PI / 2.0) < 0.01)
		_check("纵向门关门不透明", absf(v_sprite.modulate.a - 1.0) < 0.01)
	_check("纵向门 TileMap 门格隐藏", not vertical_view.walls_layer.get_used_cells().has(Vector2i(6, 6)))
	vertical_grid.set_door_open(Vector2i(6, 6), true)
	_check("纵向门开门半透明", v_sprite != null and absf(v_sprite.modulate.a - 0.45) < 0.01)
	vertical_grid.set_door_open(Vector2i(6, 6), false)
	_check("纵向门关门恢复不透明", v_sprite != null and absf(v_sprite.modulate.a - 1.0) < 0.01)

	# 非法门旋转必须被 MapData 拒绝
	var bad_rotation: MapData = MapData.from_dict({
		"id": "bad_door_rotation", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"], "walls": ["res://assets/ui/wall/door_autodoor.png"]},
		"layers": {"terrain": [[[400, 0]]], "walls": vertical_rows},
		"door_rotations": {"126": 2},
	})
	_check("非法门旋转被拒绝", not bad_rotation.is_clean())

	# 未声明素材必须拒绝加载，不能静默 OPEN
	var bad_data: MapData = MapData.from_dict({
		"id": "bad_asset", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["no_such_tile"]},
		"layers": {"terrain": [[[400, 0]]]},
	})
	_check("未声明地形让 MapLoader 失败", MapLoader.load_grid(bad_data) == null)

	# 出生点被家具占用时必须报错（adopt_grid）
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "spawn_blocked", "grid_size": [20, 20], "seed": 1,
		"units": [{"unit_id": 1, "config": "alyosha", "side": "PLAYER",
			"cell": [2, 2], "main_weapon": "sniper_01"}],
	}, balance, registry)
	var adopted: bool = scenario.adopt_grid(grid)
	_check("出生点在家具上被拒绝", not adopted and str(scenario.errors).contains("被家具占用"))

	# 半掩体只认 4 邻；对角贴不算
	var cover_grid: GridState = GridState.new()
	cover_grid.set_grid_size(Vector2i(10, 10))
	cover_grid.set_cell_kind(Vector2i(4, 5), CellKind.Type.PASSABLE_COVER)
	var orthogonal: int = CombatTargeting.best_cover_kind(Vector2i(1, 5), Vector2i(5, 5), Callable(cover_grid, "cell_kind_at"))
	cover_grid.set_cell_kind(Vector2i(4, 5), CellKind.Type.OPEN)
	cover_grid.set_cell_kind(Vector2i(4, 4), CellKind.Type.PASSABLE_COVER)
	var diagonal: int = CombatTargeting.best_cover_kind(Vector2i(1, 1), Vector2i(5, 5), Callable(cover_grid, "cell_kind_at"))
	_check("半掩体：正侧相邻给掩体", orthogonal == CellKind.Type.PASSABLE_COVER)
	_check("半掩体：对角贴不给掩体", diagonal != CellKind.Type.PASSABLE_COVER)

	var door_entry: SkillCatalog.Entry = SkillCatalog.entry_of(SkillCatalog.DOOR)
	_check("开门技能 0 AP 不结束回合", door_entry != null and door_entry.ap_cost == 0 and not door_entry.ends_turn)
	var icon: Texture2D = load("res://assets/ui/button/open_door.png") as Texture2D
	_check("开门图标 36×36", icon != null and icon.get_width() == 36 and icon.get_height() == 36)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _rle_rows(w: int, h: int, values: Dictionary) -> Array:
	var rows: Array = []
	for y: int in h:
		var row: Array = []
		for x: int in w:
			row.append([1, int(values.get(Vector2i(x, y), -1))])
		rows.append(row)
	return rows


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
