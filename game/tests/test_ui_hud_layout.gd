extends SceneTree
## 波次指示器与剧情目标指示器：右边缘对齐、上下分开、不重叠。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 波次/目标指示器布局 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(5)
	scene.story_view.show_objective("跟随沃雅妮莎，来到训练场地")
	scene.hud.set_wave_info(1, 3, 6, 8)
	await _frames(3)
	var wave: Rect2 = scene.hud.wave_bar.get_global_rect()
	var objective: Rect2 = scene.story_view._objective_panel.get_global_rect()
	print("WAVE=", wave, " OBJECTIVE=", objective)
	_check("两个指示器不重叠", not wave.intersects(objective))
	_check("上下分开（wave.bottom %.1f <= objective.top %.1f）" % [wave.end.y, objective.position.y],
		wave.end.y <= objective.position.y)
	_check("右边缘对齐（%.1f vs %.1f）" % [wave.end.x, objective.end.x],
		is_equal_approx(wave.end.x, objective.end.x))
	_check("都在右上角", wave.position.x > 900.0 and objective.position.x > 900.0)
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
