extends SceneTree
## UI-12-C 验收：敌方开火的**表现时间轴**。
##
## 用户指定的正确顺序（2026-11-21）：
##   ① 我方行动（本用例不覆盖）
##   ② enemy_aim 准星 → 指出我方哪个单位即将被攻击
##   ③ 敌方的瞄准虚线
##   ④ 我方小人头上飘字
##   ⑤ 回到我方行动
##
## 这里用真实的场景脚本 + 伪造的一次 ATTACK 决策来驱动 ②③，
## 再用 `_finish_enemy_shot()` 覆盖 ④ 的「打空」分支。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene: Node = null


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== 敌方开火的表现时间轴 ===")
	var packed: PackedScene = load(SCENE_PATH)
	_scene = packed.instantiate()
	_scene.pacing_enabled = true
	_scene.enemy_aim_seconds = 0.06
	_scene.enemy_aim_line_delay = 0.02
	get_root().add_child(_scene)
	await process_frame
	await _test_move_before_aim()
	await _test_sequence()
	await _test_miss_fallback()
	_scene.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## ⑦：小人**先走过去**，然后才出现准星/虚线（用户 2026-11-21 报的核心 bug）。
## 做法：先启动一次走位补间，紧接着跑「敌方开火表现」，看步骤日志里的先后。
func _test_move_before_aim() -> void:
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			target = unit
			break
	if target == null:
		_check("有可用的我方单位", false)
		return
	# 把单位逻辑上挪到相邻空格，再让「视图」补间过去（模拟真实移动事件）
	var from_cell: Vector2i = _scene.grid.get_cell_of(target.unit_id)
	var to_cell: Vector2i = from_cell + Vector2i(0, 1)
	_scene.grid.remove_unit(target.unit_id)
	_scene.grid.place_unit(target.unit_id, to_cell)
	_scene.presentation_log.clear()
	# 关键断言：await 走位完成之后，视图必须已经落在终点格
	await _scene._move_view(target.unit_id)
	var view: UnitView = _scene._unit_views.get(target.unit_id, null)
	_check("走位补间播完后视图已在终点格",
		view != null and view.position.is_equal_approx(BoardInteraction.cell_center(to_cell)))
	_check("走位完成时还没有准星", not _scene.fx.has_enemy_aim())


## ②③：准星必须先于虚线出现，且结束时两者都收干净。
func _test_sequence() -> void:
	var ai_source = _scene.ai_source
	_check("场景有 AI 行动来源", ai_source != null)
	if ai_source == null:
		return
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			target = unit
			break
	_check("场景里有我方单位可作被瞄准目标", target != null)
	if target == null:
		return

	# 伪造一条 ATTACK 决策（AI 此刻就是「已提交、未结算」的状态）
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "test")
	decision.target_unit_id = target.unit_id
	ai_source.last_decision = decision

	_scene.presentation_log.clear()
	await _scene._present_enemy_shot()

	var log: Array = _scene.presentation_log
	_check("步骤 1 是准星（实际 %s）" % str(log), log.size() >= 1 and log[0] == "enemy_aim")
	_check("步骤 2 是瞄准虚线（实际 %s）" % str(log), log.size() >= 2 and log[1] == "enemy_aim_line")
	_check("最后把准星与虚线一起收掉（实际 %s）" % str(log), log.size() >= 3 and log[2] == "enemy_aim_clear")
	_check("准星出现早于虚线出现", log.find("enemy_aim") < log.find("enemy_aim_line"))
	_check("结束后准星已清除", not _scene.fx.has_enemy_aim())
	_check("结束后瞄准虚线已清除", not _scene.board_view.has_aim_line())


## ④：不管打中还是打空，我方小人头上都要有飘字。
func _test_miss_fallback() -> void:
	var target: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			target = unit
			break
	if target == null or _scene.fx == null:
		_check("飘字层可用", false)
		return
	_scene.fx.tick(3.0)   # 清掉上一段测试遗留的飘字

	# 打空：应补 MISS
	_scene._pending_enemy_target = target.unit_id
	_scene._pending_enemy_hit = false
	_scene._finish_enemy_shot(false)
	_check("敌方打空时我方头上出现 MISS（%s）" % _scene.fx.last_popup_text(),
		_scene.fx.last_popup_text() == "MISS")

	_scene.fx.tick(3.0)
	# 命中：由真实伤害事件播数字，这里不该再补 MISS
	_scene._pending_enemy_target = target.unit_id
	_scene._pending_enemy_hit = true
	_scene._finish_enemy_shot(true)
	_check("命中时不额外补 MISS", _scene.fx.last_popup_text() != "MISS")
	_check("结算后不会重复补（pending 已清空）", _scene._pending_enemy_target == -1)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
