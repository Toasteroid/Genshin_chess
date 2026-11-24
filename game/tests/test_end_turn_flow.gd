extends SceneTree
## 「结束回合」的推进纪律回归（用户 2026-11-24 报：Layla 结束回合时有时不结算、卡住，要右键一次）。
##
## 根因（已查明，两条真 bug）：
##   ① `request_end_turn()` 自己会再 `await` 一次推进，而推进循环里也有 await ——
##      两个推进循环可以并行，互相抢 `session.advance()`。症状就是「点一下没反应、再点一次才好」，
##      而且**双击会连下一个队友的回合一起吃掉**。
##   ② `PlayerActionSource.submit_next()` 在「结束回合」分支只清了请求标志，没清掉已排队的行动 ——
##      这一发会躺到下一个单位身上被执行。
##
## 修法（语义写死在这里）：
##   · 推进**单飞**：`advance_busy` 期间再进来的推进请求直接忽略；
##   · 过渡期间的「结束回合」点击也忽略（它属于同一个过渡，不是新回合的请求）；
##   · 结束回合**丢弃**已排队的意图；
##   · 停到「等玩家输入」之前，再复查一次排队意图（动画窗口里点的技能不会丢）。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"
const END_TURN: StringName = &"end_turn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	print("=== 结束回合的推进纪律 ===")
	_run.call_deferred()


func _run() -> void:
	await _test_single_press()
	await _test_press_during_advance()
	await _test_advance_is_single_flight()
	await _test_many_presses()
	_test_pending_action_is_dropped()
	_finish()


func _finish() -> void:
	for scene in _scenes:
		if is_instance_valid(scene):
			scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _spawn():
	var packed: PackedScene = load(SCENE_PATH)
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	await scene._advance_until_player_turn()
	return scene


func _settle() -> void:
	for i: int in 400:
		await process_frame
		var any_busy: bool = false
		for scene in _scenes:
			if is_instance_valid(scene) and scene.advance_busy:
				any_busy = true
		if not any_busy and i > 6:
			return


# ---------------------------------------------------------------- ① 正常单击
func _test_single_press() -> void:
	var scene = await _spawn()
	var before_id: int = scene.session.current_unit().unit_id
	scene.intents.on_skill_pressed(END_TURN)
	await _settle()
	var after_id: int = scene.session.current_unit().unit_id
	_check("单击结束回合：u%d -> u%d（换人了）" % [before_id, after_id], after_id != before_id)
	_check("单击后不残留结束请求", not scene.player_source.is_end_requested())
	_check("单击后停在我方回合",
		scene.session.current_unit().side == UnitState.Side.PLAYER)
	scene.queue_free()


# ---------------------------------------------------------------- ② 过渡中的点击：登记但不越界
func _test_press_during_advance() -> void:
	# 用户 2026-11-24 第二次报「Layla 结束回合后卡住」。上一版修法为了防双击，把过渡期间的点击**直接忽略**，
	# 于是动画没播完时点一下就「没反应」—— 这是更糟的回归。
	# 现在的语义：请求**绑定到点击时的那个单位**，照样生效，但绝不会结束下一个单位的回合。
	var scene = await _spawn()
	var acting: int = scene.session.current_unit().unit_id
	scene.driver.force_busy_for_test(true)   # 模拟「过渡动画还没播完」
	scene.intents.on_skill_pressed(END_TURN)
	_check("过渡中点击仍然登记请求（不再「点了没反应」）", scene.player_source.is_end_requested())
	_check("请求绑定到点击时的那个单位（u%d）" % acting,
		scene.player_source.end_requested_for(acting))
	_check("请求不对别的单位生效", not scene.player_source.end_requested_for(acting + 1))
	scene.driver.force_busy_for_test(false)
	await scene._advance_until_player_turn()
	await _settle()
	_check("过渡中点的结束回合最终生效（u%d -> u%d）" % [acting, scene.session.current_unit().unit_id],
		scene.session.current_unit().unit_id != acting)
	scene.queue_free()

	# 反例：请求绑定的单位已经结束回合（过渡已处理）-> 该请求必须被丢弃，不能吃掉新单位
	var scene2 = await _spawn()
	var old_unit: int = scene2.session.current_unit().unit_id
	scene2.player_source.request_end_turn(old_unit)   # 旧单位的请求还挂着
	scene2.session.end_turn()                          # 过渡已经结束了它的回合
	await scene2._advance_until_player_turn()
	await _settle()
	var now_unit: UnitState = scene2.session.current_unit()
	_check("过期请求不会结束新单位（u%d -> u%s）" % [old_unit, str(now_unit.unit_id)],
		now_unit.unit_id != old_unit)
	_check("过期请求已被丢弃", not scene2.player_source.is_end_requested())
	scene2.queue_free()


# ---------------------------------------------------------------- ③ 推进单飞
func _test_advance_is_single_flight() -> void:
	var scene = await _spawn()
	var before_id: int = scene.session.current_unit().unit_id
	var before_round: int = scene.session.round_number() if scene.session.has_method("round_number") else -1
	# 模拟「推进正在跑」（真实游戏里就是动画/结算还没结束）。
	scene.driver.force_busy_for_test(true)
	# 用 call_deferred 起一个「第二个推进请求」（不能直接调用 async 函数而不 await）
		# 它会**等**这一轮跑完，而不是另起一轮
	scene.call_deferred("_advance_until_player_turn")
	await process_frame
	await process_frame
	_check("推进已在跑时，第二次调用不抢 advance（当前回合没变）",
		scene.session.current_unit().unit_id == before_id)
	_check("第二次调用不会把 advance_busy 提前清掉", scene.advance_busy)
	# 让「正在跑的那一轮」结束：等待者这时才继续，并且必须自己收敛（幂等）
	scene.driver.force_busy_for_test(false)
	for i: int in 30:
		await process_frame
	_check("等完上一轮后，第二次调用收敛并落下 advance_busy", not scene.advance_busy)
	scene.queue_free()


# ---------------------------------------------------------------- ④ 连点多次
func _test_many_presses() -> void:
	var scene = await _spawn()
	for i: int in 5:
		scene.intents.on_skill_pressed(END_TURN)
	await _settle()
	_check("连点 5 次后推进已停下", not scene.advance_busy)
	_check("连点 5 次后不残留结束请求", not scene.player_source.is_end_requested())
	var cur: UnitState = scene.session.current_unit()
	_check("连点 5 次后仍处于可操作状态（战斗结束也算正常收场）",
		scene.session.is_over() or (cur != null and cur.side == UnitState.Side.PLAYER))
	scene.queue_free()


# ---------------------------------------------------------------- ⑤ 结束回合丢弃已排队意图
func _test_pending_action_is_dropped() -> void:
	var source: PlayerActionSource = PlayerActionSource.new()
	var dummy: BattleAction = BattleAction.new()
	source.push_action(dummy)
	source.request_end_turn()
	var submitted: bool = source.submit_next(null, null, null)
	_check("同时有排队行动与结束请求时，不提交行动（返回 false）", not submitted)
	_check("结束请求被消费", not source.is_end_requested())
	_check("已排队的行动被**丢弃**（不留给下一个单位）", not source.has_pending_action())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
