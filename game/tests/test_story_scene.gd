extends SceneTree
## 剧本在真实战斗场景里的垂直切片：开场 → 切回地图 → 走到沃雅妮莎 → 按 F 接糖果。

const LEVEL: String = "fairy_village_01"
const ALYOSHA: int = 1
const VODYANITSA: int = 2

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 剧本 · 真实场景切片（教学一）===")
	var packed: PackedScene = load("res://scenes/tests/battle_3v3.tscn")
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false   # 手动推进，先看清开场
	get_root().add_child(scene)
	await _frames(3)

	_check("剧本宿主已装配（场景只持引用）", scene.story_host != null and scene.story_host.active)
	_check("剧本运行时已创建", scene.story_runner != null)
	# 守卫：适配器的 AP 查询不能是空实现（这里曾经用了不存在的 UnitState.max_ap）
	_check("适配器 ap_spent 可调用（%d）" % scene.story_adapter.ap_spent(1), scene.story_adapter.ap_spent(1) >= 0)
	_check("剧本表现层已创建", scene.story_view != null)
	# 进入地图先同时框住阿廖莎和沃雅妮莎
	var a_cell: Vector2i = scene.grid.get_cell_of(1)
	var v_cell: Vector2i = scene.grid.get_cell_of(2)
	var expect_x: float = ((mini(a_cell.x, v_cell.x) + maxi(a_cell.x, v_cell.x)) * 0.5 + 0.5) * 32.0
	var expect_y: float = ((mini(a_cell.y, v_cell.y) + maxi(a_cell.y, v_cell.y)) * 0.5 + 0.5) * 32.0
	_check("开场镜头同时框住阿廖莎和沃雅妮莎（%.0f,%.0f）" % [scene.camera.global_position.x, scene.camera.global_position.y],
		is_equal_approx(scene.camera.global_position.x, expect_x) and is_equal_approx(scene.camera.global_position.y, expect_y))
	_check("开场第一句在播（说话人 %s）" % scene.story_view.current_speaker(),
		scene.story_view.is_busy() and scene.story_view.current_speaker() == "沃雅妮莎")
	_check("开场有剧情背景", scene.story_view.has_background())

	# 逐句推进，直到出现「走到沃雅妮莎身边」这个要求
	var guard: int = 0
	while guard < 24 and not scene.story_view.has_objective():
		scene.story_view.advance()
		await _frames(2)
		guard += 1
	_check("开场台词推完后给出目标（%s）" % scene.story_view.objective_text(),
		scene.story_view.has_objective() and scene.story_view.objective_text() == "走到沃雅妮莎身边")
	_check("切回地图后剧情背景已收起", not scene.story_view.has_background())

	# 走到沃雅妮莎旁边（她的出生格是 51,45，半径 1 → 50,45 也算）
	_check("阿廖莎能站到沃雅妮莎旁边", scene.grid.place_unit(ALYOSHA, Vector2i(50, 45)))
	await _frames(3)
	_check("到达后目标变成按 F（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text() == "按 F：接过糖果")

	# 真按 F：走场景的输入入口（不是直接调适配器）
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	scene._unhandled_input(key)
	await _frames(3)
	_check("按 F 后给出下一句（%s）" % scene.story_view.current_text(),
		scene.story_view.is_busy() and scene.story_view.current_text().begins_with("沃雅妮莎姐姐最好了"))
	_check("交互完成后目标已清空", not scene.story_view.has_objective())

	# 收尾：推完拜师对白，出现「去训练场」目标
	guard = 0
	while guard < 60 and scene.story_view.is_busy():
		scene.story_view.advance()
		await _frames(2)
		guard += 1
	_check("拜师对白后要求去训练场（%s）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("训练场地"))
	await _frames(2)
	_check("训练场目的地框线出现（%s）" % str(scene.board_view.destination_cell()),
		scene.board_view.has_destination() and scene.board_view.destination_cell() == Vector2i(54, 47))
	# 站到四个靶子最右侧靶子右边一格（54,47）
	_check("阿廖莎能站到训练场目的地", scene.grid.place_unit(ALYOSHA, Vector2i(54, 47)))
	await _frames(4)
	guard = 0
	while guard < 30 and scene.story_runner.current_chapter() == "tutorial_1":
		scene.story_view.advance()
		await _frames(2)
		guard += 1
	# 出村章节跑完后自动进入「教学一：靶场基础」，剧本继续跑（不是结束）
	_check("出村章节完成 → 进入靶场章节（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.is_running() and scene.story_runner.current_chapter() == "tutorial_2")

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
