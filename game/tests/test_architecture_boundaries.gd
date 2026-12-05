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

	# ---- 技能栏刷新必须走带「门」信息的包装：裸调 hud.refresh_skill_bar(actor) 会把
	# door_adjacent 默认成 false，刷一次就把开门按钮抹掉（真机 2026-12-05 事故）。
	var scene_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_scene.gd")
	# 只允许 _refresh_skill_bar 包装里那一处；**全 ui/battle 目录**出现第二处就是又裸调了。
	# 计数前去掉注释行，否则注释里提到这个调用也会被算进去。
	var raw_calls: int = 0
	var raw_files: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at("res://scripts/ui/battle"):
		if not file_name.ends_with(".gd"):
			continue
		var src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/" + file_name)
		var code_lines: PackedStringArray = []
		for line: String in src.split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			code_lines.append(line)
		var hits: int = "\n".join(code_lines).count("hud.refresh_skill_bar(")
		if hits > 0:
			raw_files.append("%s×%d" % [file_name, hits])
			raw_calls += hits
	_check("hud.refresh_skill_bar 只允许出现在 _refresh_skill_bar 包装里（实测 %d 处：%s）" % [
		raw_calls, ", ".join(raw_files)], raw_calls == 1)
	_check("battle_scene 保留 _refresh_skill_bar 包装", scene_src.contains("func _refresh_skill_bar("))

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
