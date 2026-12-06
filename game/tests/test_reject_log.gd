extends SceneTree
## AGENTS §11 护栏：**严禁静默失败** —— 每次拒绝都必须进控制台 + 可被测试断言。
##
## 钉四类真实路径（2026-11-24 出过事的那几类）：
##   ① 不是你的回合点「结束回合」   ② 技能不可用时点技能
##   ③ 治疗被拒（满血/用完）        ④ 攻击/移动的发起条件不满足
## 断言方式：Reject.recent() 里必须出现对应 scope；玩家可见的还要有 HUD 文案。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 严禁静默失败 ===")
	await _test_end_turn_out_of_turn()
	await _test_skill_unavailable()
	await _test_heal_rejected()
	_test_attack_without_selection()
	await _test_click_after_battle_over()
	_finish()


func _finish() -> void:
	for scene in _scenes:
		if is_instance_valid(scene):
			scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _spawn():
	var scene = (load(SCENE_PATH) as PackedScene).instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	await scene._advance_until_player_turn()
	return scene


# ---------------------------------------------------------------- ① 没有可操作单位时点结束回合
func _test_end_turn_out_of_turn() -> void:
	# 用「没有推进过」的场景：此时没有在等输入的单位，request_end_turn 必须记录并给 HUD
	var scene = (load(SCENE_PATH) as PackedScene).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false      # 不自动推进 -> 没有可操作单位
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	Reject.clear()
	scene.hud.set_hud("（清空）")
	scene.intents.request_end_turn()
	_check("① 结束回合被拒：控制台有记录（%s）" % str(Reject.recent()),
		Reject.contains("结束回合"))
	_check("① 结束回合被拒：HUD 也写了原因（%s）" % scene.hud_label.text.substr(0, 34),
		scene.hud_label.text.contains("不能结束回合"))
	scene.queue_free()


# ---------------------------------------------------------------- ② 技能不可用
func _test_skill_unavailable() -> void:
	var scene = await _spawn()
	var healer: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.skill_grants().has(&"bandage_aid"):
			healer = unit
			break
	_check("找到带绷带的我方单位", healer != null)
	if healer == null:
		scene.queue_free()
		return
	# 把它推到行动位置
	for i: int in 12:
		var cur: UnitState = scene.session.current_unit()
		if cur != null and cur.unit_id == healer.unit_id:
			break
		scene.intents.on_skill_pressed(&"end_turn")
		for j: int in 200:
			await process_frame
			if not scene.advance_busy:
				break
	# 全员满血 -> 绷带不可用
	for unit: UnitState in scene.scenario.units:
		unit.heal(999)
	scene.hud.refresh_skill_bar(healer)
	Reject.clear()
	scene.hud.set_hud("（清空）")
	scene.intents.on_skill_pressed(&"bandage_aid")
	_check("② 技能不可用：控制台有拒绝记录（%s）" % str(Reject.recent()),
		Reject.count() > 0 and Reject.contains("技能:"))
	_check("② 技能不可用：HUD 也写了原因（%s）" % scene.hud_label.text.substr(0, 30),
		scene.hud_label.text != "（清空）" and not scene.hud_label.text.is_empty())
	scene.queue_free()


# ---------------------------------------------------------------- ③ 治疗被拒
func _test_heal_rejected() -> void:
	var scene = await _spawn()
	var healer: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.skill_grants().has(&"bandage_aid"):
			healer = unit
			break
	if healer == null:
		_check("找到带绷带的我方单位", false)
		scene.queue_free()
		return
	# 满血时直接请求治疗 -> HealAction 拒绝，必须进账
	for unit: UnitState in scene.scenario.units:
		unit.heal(999)
	Reject.clear()
	scene.hud.set_hud("（清空）")
	scene.intents.cast_heal(healer, &"bandage_aid", healer)
	_check("③ 治疗被拒：控制台有记录（%s）" % str(Reject.recent()),
		Reject.contains("治疗:"))
	_check("③ 治疗被拒：HUD 写了原因（%s）" % scene.hud_label.text.substr(0, 30),
		scene.hud_label.text.contains("血量已满"))
	scene.queue_free()


# ---------------------------------------------------------------- ④ 没选单位就攻击
# ---------------------------------------------------------------- ④ 选中过期时攻击
## 用户 2026-12-06 口径：操控当前单位时**无需单独点选**。
## 所以「没选中就攻击」不再是「拒绝」，而是自动补选当前单位并照常处理；
## 唯一不可丢弃的是「不是你的回合」——那种情况仍必须 Reject 留痕（见 ⑤ 与 ①）。
func _test_attack_without_selection() -> void:
	var scene = await _spawn()
	var actor: UnitState = scene.session.current_unit()
	var enemy: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER and unit.is_active():
			enemy = unit
			break
	_check("④ 有当前单位与敌人（前置）", actor != null and enemy != null)
	if actor == null or enemy == null:
		scene.queue_free()
		return
	# 把敌人放到射程内，保证这一枪是**合法**的（这样能验证意图真的被执行而不是被拒）
	var foe_home: Vector2i = scene.grid.get_cell_of(enemy.unit_id)
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var spot: Vector2i = Vector2i(-1, -1)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(0, 2)]:
		var c: Vector2i = actor_cell + d
		if scene.grid.is_inside(c) and scene.grid.is_terrain_walkable(c) and scene.grid.get_occupant(c) < 0:
			spot = c
			break
	_check("④ 找到可落敌格（%s）" % str(spot), spot.x >= 0)
	if spot.x < 0:
		scene.queue_free()
		return
	scene.grid.place_unit(enemy.unit_id, spot)
	scene.pathfinder.sync_cells([foe_home, spot])
	scene.selection.clear()   # 模拟「选中过期」（换人瞬间的旧选中）
	scene.intents._ensure_actor_selected()
	_check("④ 选中过期时自动补选当前单位（selected=%d actor=%d）" % [scene.selection.selected_unit_id, actor.unit_id],
		scene.selection.selected_unit_id == actor.unit_id)
	# 再清一次：这次让 try_attack 自己自愈（走真实攻击入口）
	scene.selection.clear()
	Reject.clear()
	var ap_before: int = actor.get_ap()
	await scene.intents.try_attack(enemy, scene.scenario.main_weapon_of(actor.unit_id))
	_check("④ 不再以「发起条件不满足」拒绝（%s）" % str(Reject.recent()),
		not Reject.contains("发起条件不满足"))
	_check("④ 这一枪真的进入结算（AP %d→%d / HUD=%s）" % [ap_before, actor.get_ap(), str(scene.hud_label.text)],
		actor.get_ap() < ap_before or str(scene.hud_label.text).contains("打空") \
			or str(scene.hud_label.text).contains("造成") or str(scene.hud_label.text).contains("未造成"))
	scene.queue_free()


func _test_click_after_battle_over() -> void:
	var scene = await _spawn()
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_active():
			unit.apply_direct_hp_loss(999)
	scene.session.advance()
	var over: bool = scene.session.is_over()
	_check("⑤ 战斗已结束（%s）" % scene.session.over_text(), over)
	if not over:
		scene.queue_free()
		return
	# 直接调用入口
	Reject.clear()
	scene.hud.set_hud("（清空）")
	scene.intents.on_click(Vector2i(2, 2))
	_check("⑤ 结束后 on_click：控制台有记录（%s）" % str(Reject.recent()), Reject.contains("战斗已结束"))
	_check("⑤ 结束后 on_click：HUD 也写原因（%s）" % scene.hud_label.text.substr(0, 30),
		scene.hud_label.text.contains("战斗已结束"))
	# 真实输入入口（on_input 的早退同样不能静默）
	Reject.clear()
	scene.hud.set_hud("（清空）")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(400.0, 300.0)
	scene.intents.on_input(click, scene.camera)
	_check("⑤ 结束后 on_input：控制台有记录（%s）" % str(Reject.recent()), Reject.contains("战斗已结束"))
	_check("⑤ 结束后 on_input：HUD 也写原因（%s）" % scene.hud_label.text.substr(0, 30),
		scene.hud_label.text.contains("战斗已结束"))
	scene.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
