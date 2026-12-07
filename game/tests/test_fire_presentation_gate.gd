extends SceneTree
## 开火演出窗口的门禁（用户 2026-12-07 报障的真实入口守卫）。
##
## 现象（用户原话）：「我方单位开火的时候，有的时候会先后发射两枚子弹（只是特效），
## 伤害结算完全不变。」
##
## 真因：我方开火表现有 1.6s 的演出窗口（准星 → 瞄准线 → 停留 → 子弹）。
## 这 1.6s 里再点一次同一个敌人，`on_click` 会**再走一遍 try_attack**：
##   ① 第二条弹道飞出去（玩家看到的就是「先后两枚子弹」）；
##   ② 但此时第一枪已经结算、回合已经推进，第二次行动变成**过期意图**，
##      扣血/AP 都不再按它算 —— 所以「伤害结算完全不变」。
##
## 本套件断言的是「玩家看到什么」：一次我方开火只允许**一条**弹道，
## 且演出期间的重复点击必须被明确拒绝（控制台 + HUD 双通道，AGENTS §11）。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
## 本局发射过多少枚子弹（含已经飞完的；`projectile_count()` 只数还在飞的）
var _spawned: int = 0


func _initialize() -> void:
	print("=== 开火演出门禁：一次开火只有一枚子弹 ===")
	_run.call_deferred()


func _run() -> void:
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = true
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.player_shot_seconds = 0.5
	scene.player_shot_line_delay = 0.05
	scene.move_seconds = 0.05
	get_root().add_child(scene)
	await _wait(0.3)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _wait(0.2)

	var actor: UnitState = scene.session.current_unit()
	# 必须轮到**远程**我方单位：近战没有弹道，测不到「两枚子弹」（与 scene_flow 同口径）。
	for _attempt: int in 8:
		if actor == null or scene.session.is_over():
			break
		if actor.side == UnitState.Side.PLAYER:
			var w: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
			if w != null and w.definition != null and w.definition.kind == WeaponDefinition.Kind.RANGED:
				break
		scene._request_end_turn()
		await scene._advance_until_player_turn()
		actor = scene.session.current_unit()
	_check("推进到我方（远程）回合", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null or actor.side != UnitState.Side.PLAYER:
		await _finish(scene)
		return
	# 把一名敌人搬进射程（GridState 公共入口）：只为了让**真实点击**有合法目标；
	# 点击 / 开火 / 弹道 / 回合推进全部走玩家真会走的那条链。
	var target: UnitState = await _bring_enemy_in_range(scene, actor)
	_check("射程内有合法开火目标", target != null)
	if target == null:
		await _finish(scene)
		return
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	var preview: AttackPreview = AttackPreview.compute(
		actor, target, weapon, scene.grid, scene.balance)
	_check("预判合法（含弹道素材 %s）" % preview.projectile_path, preview.legal)

	scene.fx.child_entered_tree.connect(_on_fx_child)
	var cell: Vector2i = scene.grid.get_cell_of(target.unit_id)

	# ① 第一次真实点击：锁定（两段式开火的第一步，不该有子弹）
	_click_at(scene, cell)
	await _frames(3)
	_check("第一次点击只锁定（子弹 0 枚）", _spawned == 0)

	# ② 第二次点击：真正开火，进入演出窗口
	# 让提交后的敌方回合足够长，才能验证「门禁在提交时就释放、不是等整个敌方回合」。
	scene.enemy_aim_seconds = 0.4
	_click_at(scene, cell)
	await _wait(0.1)
	_check("开火演出窗口已打开", scene.is_fire_in_flight())
	_check("窗口内还没有子弹（停留结束后才飞，实际 %d 枚）" % _spawned, _spawned == 0)

	# ③ 演出窗口内再点一次同一个敌人 = 用户报障的动作
	Reject.clear()
	_click_at(scene, cell)
	# 拒绝必须**当场**可见；结算完成后 HUD 会被命中/打空文案覆盖，所以在这里取样。
	var hud_after_click: String = scene.hud_label.text
	await _frames(1)
	_check("重复点击被明确拒绝（控制台留痕）", Reject.contains("开火演出"))
	_check("重复点击有玩家可见文案（HUD：%s）" % hud_after_click.split("\n")[0],
		hud_after_click.contains("演出"))

	# ④ 门禁必须在**行动提交**时释放，而不是等整个敌方回合结束：
	#    否则敌方回合里玩家连点单位查看都会被当成「上一枪还在演出中」。
	var friendly: UnitState = _other_player_unit(scene, actor.unit_id)
	var observed_enemy_phase: bool = false
	var blocked_by_gate: bool = true
	for _i: int in 240:
		await process_frame
		if scene.driver.is_running() and not scene.is_fire_in_flight() and friendly != null:
			observed_enemy_phase = true
			Reject.clear()
			_click_at(scene, scene.grid.get_cell_of(friendly.unit_id))
			blocked_by_gate = Reject.contains("开火演出")
			break
		if not scene.driver.is_running() and not scene.is_fire_in_flight():
			break
	_check("敌方回合推进中点击不再被开火门禁拦住（观察到敌方回合=%s）" % str(observed_enemy_phase),
		observed_enemy_phase and not blocked_by_gate)

	await _wait(0.6)
	_check("一次开火只发射一枚子弹（实际 %d 枚）" % _spawned, _spawned == 1)
	_check("演出结束（门禁已配对释放）", not scene.is_fire_in_flight())
	_check("没有留下过期的待提交行动", not scene.player_source.has_pending_action())

	await _finish(scene)


## 把最近的一名敌人搬到当前单位旁边（2 格内），并同步视图。
func _bring_enemy_in_range(scene, actor: UnitState) -> UnitState:
	var origin: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var best: UnitState = null
	var best_d: int = 1 << 30
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		var d: int = maxi(absi(scene.grid.get_cell_of(unit.unit_id).x - origin.x),
			absi(scene.grid.get_cell_of(unit.unit_id).y - origin.y))
		if d < best_d:
			best_d = d
			best = unit
	if best == null:
		return null
	var dest: Vector2i = Vector2i(-1, -1)
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = origin + Vector2i(dx, dy)
				if not scene.grid.is_inside(cell) or not scene.grid.is_terrain_walkable(cell):
					continue
				if scene.grid.get_occupant(cell) >= 0:
					continue
				dest = cell
				break
			if dest.x >= 0:
				break
		if dest.x >= 0:
			break
	if dest.x < 0:
		return null
	scene.grid.remove_unit(best.unit_id)
	scene.grid.place_unit(best.unit_id, dest)
	scene._sync_view()
	await scene._sync_unit_positions()
	return best


## 另一个在棋盘上的我方单位（用来验证「敌方回合里点单位查看」不被门禁拦）。
func _other_player_unit(scene, exclude_id: int) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER or not unit.is_active():
			continue
		if unit.unit_id == exclude_id:
			continue
		if not scene.grid.has_unit(unit.unit_id):
			continue
		return unit
	return null


## 真实鼠标点击：屏幕坐标必须由事件携带（AGENTS §5.1），并走 _unhandled_input 同一条链。
func _click_at(scene, cell: Vector2i) -> void:
	var screen: Vector2 = BoardInteraction.world_to_screen(
		BoardInteraction.cell_center(cell), scene.camera.get_canvas_transform())
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = screen
	scene._unhandled_input(event)


func _on_fx_child(node: Node) -> void:
	# Projectile 是 BattleFx 的内部类：按方法名识别，不引用内部类型名
	if node.has_method("heading_degrees") and node.has_method("tick"):
		_spawned += 1


func _finish(scene) -> void:
	if scene != null:
		scene.queue_free()
		await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
