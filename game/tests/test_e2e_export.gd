extends SceneTree
## 端到端：编辑器真实导出的单文件 JSON → Godot MapData / MapLoader / MapView / BattleScenario / LevelContract。
## fixture 由 game/tools/tests/test_editor_godot_e2e.mjs 在每次运行时重新生成，不是手写/陈旧快照。
const FIXTURE: String = "res://tests/fixtures/e2e_export.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 编辑器导出 → Godot 全链路 ===")
	var data: MapData = MapData.from_json(FIXTURE)
	_check("MapData 干净（%s）" % str(data.errors), data.is_clean())
	_check("尺寸 60×40", data.width == 60 and data.height == 40)
	_check("有地形/墙层", data.has_layer("terrain") and data.has_layer("walls"))

	var grid: GridState = MapLoader.load_grid(data)
	_check("MapLoader 出 GridState", grid != null)
	if grid != null:
		_check("GridState 尺寸 60×40", grid.get_grid_size() == Vector2i(60, 40))
		_check("编辑器导出的家具进入 GridState（30,30 半掩体）",
			grid.get_cell_kind(Vector2i(30, 30)) == CellKind.Type.PASSABLE_COVER)

	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView build 成功（%s）" % str(view.errors), view.build(data))
	_check("MapView 画出墙格（20,20）", view.walls_layer.get_used_cells().has(Vector2i(20, 20)))
	var tints: Node = view.get_node_or_null("WallTints")
	var props: Node = view.get_node_or_null("Props")
	_check("墙染色层 1 块", tints != null and tints.get_child_count() == 1)
	# B7 HD 后：armchair_back 整件原图 + 染色覆盖 = 2 片；tablelong_side 整件（3×1 一张 768×256）镜像 = 1 片 → 共 3 片。
	# 旧 32 切片时是 1+1+3=5 片；数量随素材变，只保证「都画出来了」且 HD 整件不再按格拆片。
	_check("家具层有原图+染色覆盖+镜像整件（%d 片；HD 整件应为 3）" % (props.get_child_count() if props != null else -1),
		props != null and props.get_child_count() == 3)

	# 编辑器 T 键镜像必须一路带到 Godot（数据 + 渲染都要对）
	var flipped: Array = []
	for entry: Variant in data.props:
		if entry is Dictionary and bool((entry as Dictionary).get("flip_x", false)):
			flipped.append(entry)
	_check("导出里 1 件镜像家具（实际 %d）" % flipped.size(), flipped.size() == 1)
	var flipped_sprites: int = 0
	if props != null and not flipped.is_empty():
		var target: Dictionary = flipped[0]
		for child: Node in props.get_children():
			var sprite: Sprite2D = child as Sprite2D
			if sprite != null and sprite.flip_h:
				flipped_sprites += 1
		_check("镜像家具在 MapView 里 flip_h（%s 处，%d 片）" % [
			str(target.get("x", -1)) + "," + str(target.get("y", -1)), flipped_sprites], flipped_sprites >= 1)

	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	var scenario: BattleScenario = BattleScenario.from_json(FIXTURE, balance, registry)
	_check("BattleScenario 无装配错误（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("BattleScenario 尺寸 60×40", scenario.grid.get_grid_size() == Vector2i(60, 40))
	_check("BattleScenario 1 个单位", scenario.units.size() == 1)
	if not scenario.has_errors():
		var session: BattleSession = scenario.make_session()
		_check("BattleScenario 能开打（未结束）", session != null and not session.is_over())

	var contract: LevelContract = LevelContract.new()
	_check("LevelContract 读同一文件", contract.load_from_file(FIXTURE))
	_check("LevelContract 自身当地图", contract.map_res == FIXTURE)
	_check("LevelContract 尺寸/单位", contract.grid_size == Vector2i(60, 40) and contract.units.size() == 1)
	# 编辑器导出的敌人波次必须被契约层读到（出生点/波次面板 → 导出 → Godot 的闭环）
	_check("LevelContract 读到 1 波（实际 %d）" % contract.waves.size(), contract.waves.size() == 1)
	_check("第 1 波是 flow_start 触发（%s）" % str(contract.waves[0].get("trigger", {})),
		contract.waves.size() == 1 and str((contract.waves[0].get("trigger", {}) as Dictionary).get("type", "")) == "flow_start")
	_check("敌人总数 3（实际 %d）" % contract.enemy_count(), contract.enemy_count() == 3)
	_check("第 1 波 3 个单位", contract.waves.size() == 1 and (contract.waves[0].get("units", []) as Array).size() == 3)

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
