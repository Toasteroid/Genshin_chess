extends SceneTree
## 敌人意图的**表现层**契约（Into the Breach 式公示）。
## 运行：godot --headless --path game -s res://tests/test_ui_intent_overlay.gd
##
## 覆盖：
##   1. 按单位增删：清掉 A 不能顺手把 B 也清了（AGENTS §9.3 容器归属）
##   2. 两步计划各自可读回（ap_index / path / fire）
##   3. 颜色口径：第一 AP 蓝、第二 AP 黄，颜色必须不同
##   4. 绘制口径（源码级守卫）：开火用平行双虚线（FIRE_GAP），移动沿路径逐段虚线
##   5. 空 steps = 清掉该单位（不会留下幽灵意图）


func _initialize() -> void:
	print("=== 敌人意图表现层契约 ===")
	var failures: int = 0

	var board_view_script: GDScript = load("res://scripts/ui/battle/board_view.gd")
	# 注意：BattleBoardView extends Node2D（不是 Control）。as Control 会得到 null，
	# 随后调方法就抛错、_initialize 半途终止、SceneTree 永不 quit —— 看起来像"卡死"。
	var view: Node2D = board_view_script.new() as Node2D
	var step_a: Dictionary = _step(11, 1, false, [Vector2i(5, 5), Vector2i(6, 5)], Vector2i(6, 5))
	var step_b: Dictionary = _step(11, 2, false, [Vector2i(6, 5), Vector2i(7, 5)], Vector2i(7, 5))
	var step_c: Dictionary = _step(12, 1, true, [Vector2i(9, 5)], Vector2i(12, 5))
	view.intents().set_intent(11, [step_a, step_b])
	view.intents().set_intent(12, [step_c])
	failures += _check("两个单位各带意图（%d）" % view.intents().count(), view.intents().count() == 2)
	failures += _check("u11 是两步、u12 是一步（%d/%d）" % [
		view.intents().steps_of(11), view.intents().steps_of(12)],
		view.intents().steps_of(11) == 2 and view.intents().steps_of(12) == 1)
	var read_back: Array = view.intents().intent_of(11)
	failures += _check("读回的第二步 ap_index=2", int((read_back[1] as Dictionary).get("ap_index", 0)) == 2)
	failures += _check("读回的移动 path 有 2 格",
		((read_back[0] as Dictionary).get("path", []) as Array).size() == 2)
	failures += _check("开火步标记 fire=true",
		bool((view.intents().intent_of(12)[0] as Dictionary).get("fire", false)))

	# 容器归属：只清 u11，u12 必须还在
	view.intents().clear_intent(11)
	failures += _check("清掉 u11 后 u12 还在（count=%d）" % view.intents().count(), view.intents().count() == 1)
	failures += _check("u11 已被清（%d 步）" % view.intents().steps_of(11), view.intents().steps_of(11) == 0)

	# 空 steps = 清掉
	view.intents().set_intent(12, [])
	failures += _check("传空 steps 等于清掉该单位", view.intents().count() == 0)

	# 颜色口径
	failures += _check("第一 AP 与第二 AP 颜色不同",
		IntentStyle.color_of(1) != IntentStyle.color_of(2))
	failures += _check("第一 AP 偏蓝（b > r）",
		IntentStyle.color_of(1).b > IntentStyle.color_of(1).r)
	failures += _check("第二 AP 偏黄（r > b）",
		IntentStyle.color_of(2).r > IntentStyle.color_of(2).b)

	# 源码级守卫：开火的平行双虚线 + 路径逐段虚线（视觉无法在 headless 断言）。
	# 绘制已从 BoardView 抽到独立的 IntentOverlay（BoardView 只保留 intents() 入口）。
	var source: String = FileAccess.get_file_as_string(
		"res://scripts/ui/battle/intent_overlay.gd")
	var board_source: String = FileAccess.get_file_as_string(
		"res://scripts/ui/battle/board_view.gd")
	failures += _check("开火走平行双虚线（用 FIRE_GAP）", source.contains("IntentStyle.FIRE_GAP"))
	failures += _check("移动沿路径逐段画（range(path.size() - 1)）",
		source.contains("range(path.size() - 1)"))
	failures += _check("BoardView 只保留 intents() 入口（不再自己存意图）",
		board_source.contains("func intents() -> IntentOverlay")
		and not board_source.contains("func set_intents(")
		and not board_source.contains("_draw_intents"))

	view.free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, failures])
	quit(1 if failures > 0 else 0)


var _checks: int = 0


func _step(unit_id: int, ap_index: int, fire: bool, path: Array, target: Vector2i) -> Dictionary:
	return {
		"unit_id": unit_id,
		"ap_index": ap_index,
		"kind": AiDecision.Kind.MOVE if not fire else AiDecision.Kind.ATTACK,
		"label": "移动" if not fire else "攻击",
		"from_cell": path[0],
		"path": path,
		"target_cell": target,
		"target_unit_id": -1,
		"fire": fire,
	}


func _check(label: String, condition: bool) -> int:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
		return 0
	print("  FAIL %s" % label)
	return 1
