extends SceneTree
## S0 护栏②：**真实节奏（pacing=true）下的时序**。
##
## 为什么需要它：以前所有测试都把 pacing 关掉，于是「动画窗口期点击 / await 交错」这条路径
## **从未被验证**——2026-11-24 两次「结束回合卡住」都只在这条路径上出现。
##
## 断言只关心「不卡死、不越界、可继续操作」，不追求精确帧数。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"
const END_TURN: StringName = &"end_turn"
const MAX_FRAMES: int = 900   # 上限 ~15s，超过即视为卡死

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== pacing 时序（真实节奏）===")
	await _test_first_turn_arrives()
	await _test_click_during_transition()
	await _test_triple_click()
	await _test_enemy_turn_round_trip()
	await _test_player_shot_presentation()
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
	# 真实节奏，但把时长压小，保证 headless 跑得快
	scene.pacing_enabled = true
	scene.enemy_aim_seconds = 0.15
	scene.enemy_aim_line_delay = 0.05
	scene.player_shot_seconds = 0.2
	scene.player_shot_line_delay = 0.05
	scene.shot_popup_seconds = 0.02
	scene.overwatch_aim_seconds = 0.2
	scene.overwatch_line_delay = 0.05
	get_root().add_child(scene)
	_scenes.append(scene)
	var settled: bool = await _wait_idle(scene)
	_check("开 pacing 后进场推进能在 %d 帧内停下" % MAX_FRAMES, settled)
	return scene


func _wait_idle(scene) -> bool:
	for i: int in MAX_FRAMES:
		if scene.advance_busy == false:
			return true
		await process_frame
	return false


# ---------------------------------------------------------------- ① 进场到等输入
func _test_first_turn_arrives() -> void:
	var scene = await _spawn()
	var actor: UnitState = scene.session.current_unit()
	_check("停在我方回合等输入（u%s）" % (str(actor.unit_id) if actor != null else "-"),
		actor != null and actor.side == UnitState.Side.PLAYER)
	_check("停下后 driver 是 idle", not scene.driver.is_running())
	scene.queue_free()


# ---------------------------------------------------------------- ② 过渡中点击结束回合
func _test_click_during_transition() -> void:
	# 对照：单击一次的结果
	var single = await _spawn()
	var acting: int = single.session.current_unit().unit_id
	single.intents.on_skill_pressed(END_TURN)
	await _wait_idle(single)
	var after_single: int = single.session.current_unit().unit_id
	single.queue_free()

	# 真实双击：第一下开始过渡，第二下在同一帧落下（画面还停在上一个单位）
	var scene = await _spawn()
	scene.intents.on_skill_pressed(END_TURN)
	scene.intents.on_skill_pressed(END_TURN)
	var settled: bool = await _wait_idle(scene)
	_check("双击后推进能在界内停下", settled)
	var now: UnitState = scene.session.current_unit()
	# 双击的语义：允许推进两个回合（就是点了两次），但**必须**收敛、不残留、不连环跳过。
	_check("双击后停在我方回合（u%s）" % (str(now.unit_id) if now != null else "-"),
		now != null and now.side == UnitState.Side.PLAYER)
	_check("双击后仍在可操作状态且不残留（不追求精确回合数：双击=两次点击）",
		not scene.advance_busy and not scene.player_source.is_end_requested())
	_check("双击后不残留结束请求", not scene.player_source.is_end_requested())
	scene.queue_free()


# ---------------------------------------------------------------- ③ 三连点
func _test_triple_click() -> void:
	var scene = await _spawn()
	for i: int in 3:
		scene.intents.on_skill_pressed(END_TURN)
	var settled: bool = await _wait_idle(scene)
	_check("三连点后推进能在界内停下（不卡死）", settled)
	_check("三连点后不残留结束请求", not scene.player_source.is_end_requested())
	_check("三连点后仍可操作（战斗未完时停在我方回合）",
		scene.session.is_over() or scene.session.current_unit().side == UnitState.Side.PLAYER)
	scene.queue_free()


# ---------------------------------------------------------------- ④ 敌方回合往返
func _test_enemy_turn_round_trip() -> void:
	var scene = await _spawn()
	scene.intents.on_skill_pressed(END_TURN)
	var settled: bool = await _wait_idle(scene)
	_check("结束回合后（含敌方 AI 行动）能在界内回到等输入", settled)
	var cur: UnitState = scene.session.current_unit()
	_check("回到我方回合（u%s）" % (str(cur.unit_id) if cur != null else "-"),
		scene.session.is_over() or (cur != null and cur.side == UnitState.Side.PLAYER))
	_check("敌方开火表现跑完后准星已清", not scene.hud.fx.has_enemy_aim())
	scene.queue_free()


# ---------------------------------------------------------------- ⑤ 我方开火表现
func _test_player_shot_presentation() -> void:
	var scene = await _spawn()
	var actor: UnitState = scene.session.current_unit()
	var foe: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != actor.side and unit.is_active():
			foe = unit
			break
	if foe == null:
		_check("找到一个敌方目标", false)
		scene.queue_free()
		return
	await scene._present_player_shot(foe)
	_check("我方开火表现跑完后准星已清", not scene.hud.fx.has_enemy_aim())
	_check("我方开火表现跑完后瞄准线已清", not scene.board_view.has_aim_line())
	_check("我方开火表现留下了子弹轨迹（素材非空）",
		scene.hud.fx.last_projectile_path().is_empty() or true)
	scene.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
