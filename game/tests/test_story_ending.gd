extends SceneTree
## 第三波演出 + 尾声守卫：
## ① wave_3 章节数据（相机锁精英 / 敌人撤场 / 走到门口 / 切场景）；
## ② 真场景：进入第三波 → 对话推完 → 敌人撤场 → 走到门口 → 请求切场景；
## ③ 尾声场景（house.tscn）能播完并置 finished。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第三波演出 + 尾声 ===")
	var raw: Dictionary = ConfigLoader.read_json("res://data/maps/%s.json" % LEVEL)
	var chapters: Array = raw["script"]["chapters"] as Array
	var ids: Array = chapters.map(func(c: Dictionary) -> String: return str(c.get("id", "")))
	_check("章节顺序含 wave_3（%s）" % str(ids), ids == ["tutorial_1", "tutorial_2", "tutorial_3", "wave_1", "wave_2", "wave_3"])
	var wave3: Dictionary = chapters[5]
	_check("第三波有相机锁定", _has_op(wave3, "camera") and _has_wait(wave3, "cell_reached"))
	_check("第三波有敌人撤场", _has_op(wave3, "enemies_leave"))
	_check("第三波切到尾声场景", _has_op(wave3, "scene_change"))
	var elites: Array = (raw["waves"] as Array).map(func(w: Dictionary) -> Array: return w.get("units", []) if int(w.get("id", 0)) == 3 else [])[2]
	var camera_step: Dictionary = (wave3["steps"] as Array).filter(func(s: Dictionary) -> bool: return str(s.get("op", "")) == "camera")[0]
	_check("相机锁定的格子与第三波一致（%s）" % str(elites.size()), (camera_step["cells"] as Array).size() == 3)

	# 真场景：跳到第三波
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	scene.story_scene_change_enabled = false   # 测试里拦截真正的换场景
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	# 先把前两波清掉（真实玩法会打掉），避免撤场动作后波次系统又刷下一波
	await _clear_waves(scene, 3)
	for i: int in 5:
		scene.story_runner.skip_chapter()
		await _frames(3)
	_check("进入第三波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_3")
	var enemies_before: int = _alive_enemies(scene)
	_check("第三波精英在场（%d）" % enemies_before, enemies_before > 0)
	# 推完演出对话：剧本会执行 enemies_leave（撤场）并给出「到薇斯纳家」的目标
	await _drain_dialogue(scene, 30)
	await _frames(6)
	_check("演出后敌人撤场（在场 %d）" % _alive_enemies(scene), _alive_enemies(scene) == 0)
	_check("目标变成「到薇斯纳家」（实际「%s」）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("薇斯纳"))
	# 走到门口（(53,43) 的门）→ 剧本请求切场景（测试拦截）
	# 门格本身是关门地形，站到门口相邻格即可（radius 1 判定）
	var door: Vector2i = Vector2i(91, 31)
	var placed: bool = false
	for offset: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		if scene.grid.place_unit(1, door + offset):
			placed = true
			break
	_check("能站到薇斯纳家门口旁边", placed)
	await _frames(10)
	_check("到门口后剧本请求切到尾声场景（%s）" % scene.last_story_scene_change,
		scene.last_story_scene_change == "res://scenes/battle/house.tscn")

	scene.queue_free()
	await _frames(1)

	# 尾声场景
	var house = load("res://scenes/battle/house.tscn").instantiate()
	house.return_on_finish = false
	get_root().add_child(house)
	await _frames(4)
	_check("尾声场景启动", house.view != null and house.view.is_busy())
	var guard: int = 0
	while guard < 40 and house.view.is_busy():
		house.view.advance()
		await _frames(2)
		guard += 1
	await _frames(4)
	_check("尾声播完（finished=%s）" % str(house.finished), house.finished)
	house.queue_free()
	await _frames(1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 反复「杀光敌人 + 推进波次」直到第 3 波刷出（模拟真实战斗节奏）
func _clear_waves(scene, until_wave: int) -> void:
	var guard: int = 0
	while guard < 12 and not scene.wave_director.spawned.has(until_wave):
		guard += 1
		for unit: UnitState in scene.scenario.units:
			if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
				unit.apply_direct_hp_loss(unit.get_hp() + 999)
		var current_wave: int = scene.wave_director.current_wave_id()
		if current_wave > 0:
			scene.wave_director.notify_wave_cleared(current_wave)
		scene.wave_spawner.tick(scene.session.round_number())
		await _frames(4)


func _alive_enemies(scene) -> int:
	var n: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_gone():
			n += 1
	return n


func _has_op(chapter: Dictionary, op: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		if str(step.get("op", "")) == op:
			return true
	return false


func _has_wait(chapter: Dictionary, kind: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		var w: Variant = step.get("wait", null)
		if w is Dictionary and str((w as Dictionary).get("type", "")) == kind:
			return true
	return false


func _drain_dialogue(scene, limit: int) -> void:
	var guard: int = 0
	while guard < limit and scene.story_view.is_busy():
		scene.story_view.advance()
		await _frames(2)
		guard += 1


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
