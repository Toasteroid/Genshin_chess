extends SceneTree
## 架构边界：测试场景与生产场景分离；测试配置不得成为生产默认。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 生产场景/测试场景边界 ===")
	var production = load("res://scenes/battle/battle.tscn").instantiate()
	_check("生产场景不默认测试关卡", production.scenario_path.is_empty())
	_check("生产场景不默认 level_id", production.level_id.is_empty())
	_check("生产场景不默认 map_path", production.map_path.is_empty())
	production.free()

	var test_scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	_check("测试场景显式提供 3v3 配置", str(test_scene.scenario_path).ends_with("skirmish_3v3_arena.json"))
	test_scene.free()

	var service = load("res://scripts/core/combat_fire_service.gd")
	_check("共享开火服务存在", service != null)
	var target_action = load("res://scripts/core/target_shot_action.gd")
	_check("靶场动作仍存在（薄适配器）", target_action != null)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
