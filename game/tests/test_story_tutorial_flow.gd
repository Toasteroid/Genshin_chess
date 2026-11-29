extends SceneTree
## 教学一（靶场基础）真实流程：主武器打靶 → 副武器打靶 → 1AP 移动 → 进入教学二。
## 走真实场景 + 真实意图入口（不是直接改状态），验证剧本触发的移动/开火上报。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 教学一（靶场基础）流程 ===")
	var scene = load("res://scenes/battle/battle.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(4)
	_check("进入我方回合", scene.session.current_unit() != null and scene.session.current_unit().unit_id == 1)

	# 跳过出村章节，直接开始教学一
	scene.story_runner.skip_chapter()
	await _frames(3)
	_check("进入靶场章节（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "tutorial_2")
	await _drain_dialogue(scene, 20)
	_check("教学一给出第一个目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.has_objective() and scene.story_view.objective_text().contains("靶子"))

	# ① 主武器打靶（点自己 → 点靶子）
	await _select_alyosha(scene)
	scene.intents.try_target_shot(Vector2i(42, 80))
	await _frames(8)
	_check("主武器开火被剧本记录", scene.story_adapter.weapon_fired(1, "main"))
	_check("靶子少了一个（剩 %d）" % scene.scenario.targets.remaining(), scene.scenario.targets.remaining() == 5)
	await _drain_dialogue(scene, 20)

	# ② 副武器打练习靶（Shift+点击）
	await _ensure_alyosha_turn(scene)
	await _select_alyosha(scene)
	var ap_before: int = scene.session.current_unit().get_ap()
	scene.intents.try_target_shot(Vector2i(46, 48), true)
	await _frames(8)
	_check("副武器开火被剧本记录", scene.story_adapter.weapon_fired(1, "secondary"))
	_check("副武器只花 1 AP（%d → %d）" % [ap_before, scene.session.current_unit().get_ap()],
		scene.session.current_unit() != null and scene.session.current_unit().get_ap() == ap_before - 1)
	await _drain_dialogue(scene, 20)

	# ③ 1AP 移动
	await _ensure_alyosha_turn(scene)
	await _select_alyosha(scene)
	var from_cell: Vector2i = scene.grid.get_cell_of(1)
	# 找一个可走的相邻格（不硬编码，避免地图微调把测试弄红）
	var step: Vector2i = Vector2i.ZERO
	for offset: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var candidate: Vector2i = from_cell + offset
		if scene.grid.is_walkable_for(candidate, 1, Callable(scene.grid, "get_occupant")):
			step = candidate
			break
	_check("找到可走相邻格（%s）" % str(step), step != Vector2i.ZERO)
	scene.intents.on_click(step)
	await _frames(8)
	_check("移动被剧本记录（%d AP）" % scene.story_adapter.moved_ap(1), scene.story_adapter.moved_ap(1) == 1)
	_check("位置真的变了（%s → %s）" % [str(from_cell), str(scene.grid.get_cell_of(1))],
		scene.grid.get_cell_of(1) != from_cell)
	await _drain_dialogue(scene, 24)
	_check("教学一跑完进入教学二（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "tutorial_3")

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _select_alyosha(scene) -> void:
	var cell: Vector2i = scene.grid.get_cell_of(1)
	scene.intents.on_click(cell)
	await _frames(2)


## 确保现在轮到阿廖莎（她是 u1；若有别的我方单位在等，右键结束）
func _ensure_alyosha_turn(scene) -> void:
	var guard: int = 0
	while guard < 4 and (scene.session.current_unit() == null or scene.session.current_unit().unit_id != 1):
		scene.intents.request_end_turn()
		await _frames(6)
		guard += 1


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
