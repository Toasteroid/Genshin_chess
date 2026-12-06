extends SceneTree
## 靶场点按语义（用户 2026-12-06 报「一打就发现还是和原来一模一样」）：
##   开火按钮按下去之后，**第一次点靶子只锁定**（准星/瞄准线 + 按钮显示 [LOCK ON]），
##   再点同一个靶子才真正开火；「先瞄准靶子、后按开火按钮」也不能一点就走火。
## 运行：godot --headless --path game -s res://tests/test_skill_aim_target.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	print("=== 靶场两段式：锁定 → 再点开火 ===")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.auto_advance = false
	_scene.enemy_aim_seconds = 0.0
	_scene.level_id = LEVEL
	_scene.story_scene_change_enabled = false
	get_root().add_child(_scene)
	await _frames(6)
	_scene.session.set_victory_enabled(false)
	if not _scene.session.is_over():
		await _scene._advance_until_player_turn()
	await _frames(4)
	var targets: Array[Vector2i] = _nearest_targets(2)
	_check("靶场里有靶子（%d 个候选）" % targets.size(), targets.size() >= 1)
	if targets.size() < 1:
		_finish()
		return
	var cell: Vector2i = targets[0]
	var before: int = _scene.scenario.targets.remaining()

	# ---- ① 按开火 → 第一次点靶子：只锁定，不销毁
	_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(3)
	_check("按开火后进入瞄准（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "main")
	_scene.intents.on_click(cell)
	await _frames(6)
	_check("第一次点靶子不销毁（%d→%d）" % [before, _scene.scenario.targets.remaining()],
		_scene.scenario.targets.remaining() == before)
	_check("第一次点靶子 = 瞄准（aimed=%s）" % str(_scene.intents.target_intents.aimed_target_cell),
		_scene.intents.target_intents.aimed_target_cell == cell)
	_check("锁定靶心后按钮显示 [LOCK ON]（%s）" % _slot_label(SkillCatalog.MAIN_FIRE),
		_slot_label(SkillCatalog.MAIN_FIRE) == "[LOCK ON]")
	_check("锁定后瞄准态仍在（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "main")

	# ---- ② 再点同一个靶子：开火 + 销毁 + 标记清空
	_scene.intents.on_click(cell)
	await _frames(12)
	_check("第二次点同一个靶子真的开火（%d→%d）" % [before, _scene.scenario.targets.remaining()],
		_scene.scenario.targets.remaining() == before - 1)
	_check("开火后瞄准态被清空（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "")
	_check("开火后标记清空", _slot_label(SkillCatalog.MAIN_FIRE) == "")

	# ---- ③ 「先瞄准靶子、后按开火」也不能一点就走火
	if targets.size() >= 2:
		var cell2: Vector2i = targets[1]
		var before2: int = _scene.scenario.targets.remaining()
		_scene.intents.on_click(cell2)   # 未按开火：先瞄准
		await _frames(4)
		_check("先点靶子（未按开火）只瞄准（aimed=%s）" % str(_scene.intents.target_intents.aimed_target_cell),
			_scene.intents.target_intents.aimed_target_cell == cell2)
		_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)   # 再按开火：必须重置瞄准
		await _frames(3)
		_check("按开火后靶子瞄准被重置（aimed=%s）" % str(_scene.intents.target_intents.aimed_target_cell),
			_scene.intents.target_intents.aimed_target_cell == Vector2i(-1, -1))
		_scene.intents.on_click(cell2)
		await _frames(6)
		_check("按开火后第一次点同一个靶子仍不开火（%d→%d）" % [before2, _scene.scenario.targets.remaining()],
			_scene.scenario.targets.remaining() == before2)
		_check("此时按钮显示 [LOCK ON]（%s）" % _slot_label(SkillCatalog.MAIN_FIRE),
			_slot_label(SkillCatalog.MAIN_FIRE) == "[LOCK ON]")
	_scene.queue_free()
	_finish()


## 最近的若干个靶子格（按与当前单位的距离排序）
func _nearest_targets(count: int) -> Array[Vector2i]:
	var actor: UnitState = _scene.session.current_unit()
	var from_cell: Vector2i = _scene.grid.get_cell_of(actor.unit_id) if actor != null else Vector2i.ZERO
	var all: Array[Vector2i] = []
	for cell: Vector2i in _scene.scenario.targets.cells():
		all.append(cell)
	all.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = maxi(absi(a.x - from_cell.x), absi(a.y - from_cell.y))
		var db: int = maxi(absi(b.x - from_cell.x), absi(b.y - from_cell.y))
		return da < db)
	var out: Array[Vector2i] = []
	for i: int in mini(count, all.size()):
		out.append(all[i])
	return out


func _slot_label(id: StringName) -> String:
	var bar = _scene.hud.skill_bar
	if bar == null:
		return ""
	var slot = bar.slot_of(id)
	if slot == null or not slot.has_method("armed_label_text"):
		return ""
	return str(slot.call("armed_label_text"))


func _finish() -> void:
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
