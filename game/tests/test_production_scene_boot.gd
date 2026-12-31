extends SceneTree
## 生产 BattleScene 必须靠显式 level_id 启动，不能回退测试场景。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 生产场景显式关卡启动 ===")
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.level_id = "fairy_village_01"
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(8)
	_check("生产场景装配出 scenario", scene.scenario != null)
	_check("生产场景装配出 grid", scene.grid != null)
	_check("生产关卡是 fairy_village_01", scene.level_id == "fairy_village_01"
		and scene.scenario_path.ends_with("fairy_village_01.json"))
	# 2026-12-31 第一批 P0 回填：内置 Terrain 也必须切到 HD LOD（tile_size=256、图层 scale=0.125）。
	var boot_terrain: TileMapLayer = scene.terrain as TileMapLayer
	var boot_src: TileSetAtlasSource = null
	if boot_terrain != null and boot_terrain.tile_set != null and boot_terrain.tile_set.get_source_count() > 0:
		boot_src = boot_terrain.tile_set.get_source(boot_terrain.tile_set.get_source_id(0)) as TileSetAtlasSource
	_check("内置 Terrain 已切 HD LOD：tile_size=256 / scale=0.125 / region=256 / 贴图 256",
		boot_terrain != null and boot_terrain.tile_set.tile_size == Vector2i(256, 256)
		and is_equal_approx(boot_terrain.scale.x, 0.125)
		and boot_src != null and boot_src.texture_region_size == Vector2i(256, 256)
		and boot_src.texture != null and boot_src.texture.get_width() == 256)
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
