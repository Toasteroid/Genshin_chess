extends SceneTree
## 飞行特效必须持续循环；落地后清掉。同时也检查 Vesna 的起飞循环。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 飞行持续特效 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(3)
	var actor: UnitState = scene.session.current_unit()
	_check("当前是阿廖莎", actor != null and actor.unit_id == 1)
	if actor != null:
		scene.hud.refresh_skill_bar(actor)
		scene._on_skill_pressed(&"alyosha_high_ground")
		await _frames(8)
		_check("居高临下进入飞行", actor.is_flying())
		_check("施加「起飞」Hediff", actor.has_hediff("alyosha_takeoff"))
		var takeoff: HediffInstance = actor.get_hediff("alyosha_takeoff")
		_check("起飞 Hediff 有描述/3 次开火",
			takeoff != null and not takeoff.definition.description.is_empty()
			and takeoff.remaining_turns == 3)
		_check("飞行持续特效已创建（%d）" % scene.effect_layer.loop_count(),
			scene.effect_layer.loop_count() >= 1)
		# 特效必须跟“视图动画位置”，不能在逻辑格先跳。
		var view: UnitView = scene.unit_views.view_of(actor.unit_id)
		var effect: Node = scene.effect_layer.get_child(0) if scene.effect_layer.get_child_count() > 0 else null
		if view != null and effect != null:
			view.move_to(view.position + Vector2(96, 0), 0.4)
			await _frames(3)
			_check("特效跟随视图而非逻辑格（%.1f）" % effect.global_position.distance_to(view.global_position),
				effect.global_position.distance_to(view.global_position) < 6.0)
			view.snap_to(BoardInteraction.cell_center(scene.grid.get_cell_of(actor.unit_id)))
		actor.consume_flying_shot()
		actor.consume_flying_shot()
		_check("两次开火后起飞 Hediff 剩余 1 次",
			actor.get_hediff("alyosha_takeoff") != null
			and actor.get_hediff("alyosha_takeoff").remaining_turns == 1)
		actor.consume_flying_shot()
		await _frames(4)
		_check("落地后移除起飞 Hediff", not actor.has_hediff("alyosha_takeoff"))
		_check("落地后持续特效已清理（%d）" % scene.effect_layer.loop_count(),
			scene.effect_layer.loop_count() == 0)
	# 薇斯纳起飞也是持续型
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	get_root().add_child(layer)
	await _frames(1)
	var node: Node = layer.play_loop("vesna_takeoff", Vector2i(2, 2))
	_check("Vesna 起飞循环节点创建", node != null)
	await _wait(1.0)
	_check("超过一轮 0.75s 后仍在", node != null and is_instance_valid(node) and layer.loop_count() == 1)
	layer.stop_loop(node)
	await _frames(2)
	_check("停止后清理", layer.loop_count() == 0)
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
