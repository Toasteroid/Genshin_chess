extends SceneTree
## 监视（唯一的回合外技能）的**端到端**回归 —— 用户 2026-11-24 报「监视莫名其妙自动取消、而且没开火」。
##
## 实测真相：监视确实开了枪，3 发全打空，而且**没有任何「谁在打谁」的表现**，
## 于是玩家看到的就是「圈没了、什么都没发生」。所以这个套件把三件事钉死：
##   ① 按钮开监视真的生效（flag / AP / HUD）
##   ② **别的单位**开始回合不会清掉我的监视（只有我自己的回合开始才会，R-32）
##   ③ 触发时**真的发一枪**：门禁放行 -> 结算 -> OVERWATCH_TRIGGERED 事件 -> 耗弹 -> 清监视
## 并且表现层必须有痕迹（presentation_log 里有 overwatch_triggered）。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"

const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const TurnStartAction = preload("res://scripts/core/turn_start_action.gd")

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	print("=== 监视端到端回归 ===")
	_run.call_deferred()


func _run() -> void:
	var scene = await _spawn()
	if scene != null:
		await _test_activate(scene)
		_test_other_turn_does_not_clear(scene)
		_test_fire_through_registry(scene)
	await _test_presentation_order(scene)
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
	if packed == null:
		_check("场景可加载", false)
		return null
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	await scene._advance_until_player_turn()
	return scene


# ---------------------------------------------------------------- ① 按钮开监视
func _test_activate(scene) -> void:
	var unit: UnitState = scene.session.current_unit()
	_check("停在我方回合（u%d）" % (unit.unit_id if unit != null else -1),
		unit != null and unit.side == UnitState.Side.PLAYER)
	if unit == null:
		return
	var weapon: WeaponState = scene.scenario.main_weapon_of(unit.unit_id)
	var state: Dictionary = SkillCatalog.availability(SkillCatalog.OVERWATCH, unit, weapon, null)
	_check("监视按钮可用（%s）" % state.reason, bool(state.enabled))
	_check("按下前不在监视", not unit.is_on_overwatch())
	
	scene.intents.on_skill_pressed(SkillCatalog.OVERWATCH)
	await process_frame
	await process_frame
	_check("按下后进入监视", unit.is_on_overwatch())
	_check("监视付清全部 AP（剩 %d）" % unit.get_ap(), unit.get_ap() == 0)
	

# ---------------------------------------------------------------- ② 别人的回合不清我的监视
func _test_other_turn_does_not_clear(scene) -> void:
	var watcher: UnitState = scene.scenario.unit_by_id(1)
	var other: UnitState = scene.scenario.unit_by_id(2)
	_check("取到两个我方单位", watcher != null and other != null)
	if watcher == null or other == null:
		return
	watcher.set_on_overwatch(true)
	var balance: CombatBalance = CombatBalance.load_from()
	var other_turn: TurnStartAction = TurnStartAction.new(
		other, balance, Rng.new(1), null, [])
	var guard: int = 0
	while not other_turn.is_finished() and guard < 16:
		other_turn.step()
		guard += 1
	_check("别的单位开始回合**不会**清掉我的监视", watcher.is_on_overwatch())
	var own_turn: TurnStartAction = TurnStartAction.new(
		watcher, balance, Rng.new(1), null, [])
	guard = 0
	while not own_turn.is_finished() and guard < 16:
		own_turn.step()
		guard += 1
	_check("我自己的回合开始才清掉监视（R-32）", not watcher.is_on_overwatch())


# ---------------------------------------------------------------- ③ 真的开火
func _test_fire_through_registry(scene) -> void:
	var shooter: UnitState = scene.scenario.unit_by_id(1)
	var weapon: WeaponState = scene.scenario.main_weapon_of(1)
	var registry: ReactionRegistry = scene.scenario.reaction_registry()
	_check("场景拿到反应注册表", registry != null and weapon != null)
	if registry == null or weapon == null:
		return
	shooter.set_on_overwatch(true)
	shooter.set_ap(0)   # 开启监视时已付清
	var module: ReactionModule = registry.build(&"overwatch", shooter, weapon)
	_check("按配置建出监视模块", module != null)
	if module == null:
		return
	module.events = scene.session.event_sink()
	
	# 找一个「刚好在射程 + LoS 内」的格子当移动终点（用门禁自己判，保证是合法触发点）
	var mover: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != shooter.side and unit.is_active():
			mover = unit
			break
	_check("找到一个敌方移动者", mover != null)
	if mover == null:
		return
	var grid: GridState = scene.grid
	var trigger_cell: Vector2i = Vector2i(-1, -1)
	var size: Vector2i = grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			if trigger_cell.x >= 0:
				break
			var cell: Vector2i = Vector2i(x, y)
			if grid.get_occupant(cell) >= 0:
				continue
			var context: InterruptContext = InterruptContext.make(
				InterruptContext.Point.MOVE_TILE, mover.unit_id, cell, cell, -1)
			if module.can_trigger(context):
				trigger_cell = cell
	_check("存在一个能触发监视的落点（%s）" % str(trigger_cell), trigger_cell.x >= 0)
	if trigger_cell.x < 0:
		return
	
	# 把移动者挪到那个格子，然后触发
	grid.place_unit(mover.unit_id, trigger_cell)
	var context2: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, mover.unit_id, trigger_cell, trigger_cell, -1)
	var ammo_before: int = weapon.ammo
	var actions: Array = module.poll(context2)
	_check("门禁放行后产出 1 个监视射击行动（实际 %d）" % actions.size(), actions.size() == 1)
	if actions.is_empty():
		return
	var action: BattleAction = actions[0] as BattleAction
	var guard: int = 0
	while not action.is_finished() and guard < 8:
		action.step()
		guard += 1
	_check("监视真的结算了一次齐射", module.results.size() == 1)
	if module.results.size() == 1:
		var volley: AttackResolver.VolleyResult = module.results[0]
		_check("结算没有被拒（%s）" % volley.rejected_reason, volley.rejected_reason.is_empty())
		_check("打出去了（耗弹 %d -> %d）" % [ammo_before, weapon.ammo],
			weapon.ammo < ammo_before)
		_check("打出的是齐射（%d 发）" % volley.shots_fired, volley.shots_fired > 0)
	_check("触发后监视清空（R-32）", not shooter.is_on_overwatch())

# 触发必须有可断言的表现痕迹：事件 + 步骤日志
	var has_triggered_event: bool = false
	var has_shot_event: bool = false
	for event: BattleEvent in scene.session.drain_events():
		if event.kind == BattleEvent.Kind.OVERWATCH_TRIGGERED:
			has_triggered_event = true
		if event.kind == BattleEvent.Kind.SHOT_RESOLVED:
			has_shot_event = true
	_check("发出 OVERWATCH_TRIGGERED 事件（表现层据此画准星/虚线）", has_triggered_event)
	_check("发出逐发 SHOT_RESOLVED 事件", has_shot_event)


## ④ 表现序列（用户 2026-11-24 指定 6 步，缺一不可）：
##   ① 移动者停在能打的那格 ② 我方准星套在敌人身上 ③ 我方瞄准线 + 子弹飞出
##   ④ 我方头顶「OVERWATCH」 ⑤ 扣血/MISS（SHOT_RESOLVED）⑥ 敌人继续行动
## 这里只验**表现**这一段（① 停下由 overwatch_hold 记录；⑥ 由移动被中断后续跑保证，
## 已在逻辑套件里验证「触发后行动继续」）。
func _test_presentation_order(scene) -> void:
	var shooter: UnitState = scene.scenario.unit_by_id(1)
	var mover: UnitState = scene.scenario.unit_by_id(12)
	_check("取到我方监视者与敌方移动者", shooter != null and mover != null)
	if shooter == null or mover == null:
		return
	shooter.set_on_overwatch(true)
	scene.presentation_log.clear()
	# 直接把触发事件塞进事件队列，让表现层按真实路径播
	scene.session.event_sink().append(BattleEvent.make(
		BattleEvent.Kind.OVERWATCH_TRIGGERED, shooter.unit_id, mover.unit_id, 0.0, "overwatch"))
	await scene.presenter.play_events()
	var log: Array = scene.presentation_log
	print("  表现步骤：" + str(log))
	var order: Array[String] = [
		"overwatch_hold", "overwatch_callout", "overwatch_aim",
		"overwatch_aim_line", "overwatch_shot", "overwatch_clear"]
	var cursor: int = 0
	for step: String in order:
		var found: int = log.find(step)
		_check("表现步骤 %s 出现且顺序正确" % step, found >= cursor)
		if found >= cursor:
			cursor = found + 1
	_check("我方头顶出现了 OVERWATCH 提示",
		scene.unit_views.view_of(shooter.unit_id) != null \
		and (scene.unit_views.view_of(shooter.unit_id) as UnitView).has_overwatch_callout())
	_check("我方准星用的是 overwatch.png（与我方开火同款）",
		scene.hud.fx.last_aim_path().ends_with("overwatch.png"))
	_check("子弹已经飞出去过（弹道素材非空）",
		not scene.hud.fx.last_projectile_path().is_empty())
	_check("表现收干净：准星已清", not scene.hud.fx.has_enemy_aim())
	_check("表现收干净：瞄准线已清", not scene.board_view.has_aim_line())
	shooter.set_on_overwatch(false)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
