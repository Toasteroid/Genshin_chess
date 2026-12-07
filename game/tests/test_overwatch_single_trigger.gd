extends SceneTree
## 监视（OVERWATCH）的**唯一触发**契约（用户 2026-12-07 报障的真实入口守卫）。
##
## 现象（用户原话）：「OVERWATCH（监视）仍然会出现两颗子弹隔着一段时间先后飞出去」。
##
## 探针实测到两个各自独立的根因（都在公用的反应模块管线里，不是表现层特效问题）：
##   R1 注册不唯一：每次按监视都 append 一个新模块、从不注销。两轮之后同一个单位有两个
##      overwatch 模块；一个 MOVE_TILE 插入点会 poll **所有**来源，于是两个模块各产出一个
##      行动 → 导演 trace 里 `INSERT overwatch(u2->u11) @ MOVE_TILE` 出现两次 →
##      两条弹道 + **双倍伤害**（实测 hp 15→7）。
##   R2 事件早于提交：OVERWATCH_TRIGGERED 在 resolve 之前就广播，结算被拒（例如目标在插入点
##      之后被另一个监视者打倒 = target_invalid）时仍然播完整「准星→瞄准线→子弹」——
##      玩家看到一枚**没有伤害**的子弹（「不确定是不是 MISS」就是这么来的）。
##
## 本套件钉死三条不变量：
##   ① 同一单位同一种反应只允许登记一个模块（再次开启 = 替换）；
##   ② 一次监视触发 = 一条弹道 + 一次齐射；
##   ③ 结算被拒 = 什么都没发生：不广播 OVERWATCH_TRIGGERED、不飞子弹、监视保留。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []
var _bullets: int = 0


func _initialize() -> void:
	print("=== 监视唯一触发：一个模块 / 一条弹道 / 一次齐射 ===")
	_run.call_deferred()


func _run() -> void:
	var a = await _spawn()
	if a != null:
		_test_module_identity(a)
		await _test_rejected_trigger_is_not_presented(a)
	var b = await _spawn()
	if b != null:
		await _test_one_press_one_volley(b)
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
	scene.pacing_enabled = true
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.overwatch_aim_seconds = 0.2
	scene.overwatch_line_delay = 0.05
	scene.move_seconds = 0.05
	scene.player_shot_seconds = 0.2
	get_root().add_child(scene)
	_scenes.append(scene)
	await _wait(0.4)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _wait(0.2)
	return scene


# ---------------------------------------------------------------- ① 模块身份
## 同一 (单位, 反应) 只能有一个登记项：再次开启 = 替换（换武器/重新开启都走这里），
## 绝不叠加。旧实现每按一次就 append 一次，于是两个模块在同一个插入点各开一枪。
func _test_module_identity(scene) -> void:
	var registry: ReactionRegistry = scene.scenario.reaction_registry()
	_check("场景有反应注册表", registry != null)
	if registry == null:
		return
	var units: Array[UnitState] = []
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			units.append(unit)
	_check("有至少两个我方单位用于身份测试", units.size() >= 2)
	if units.size() < 2:
		return
	var u1: UnitState = units[0]
	var u2: UnitState = units[1]
	var w1: WeaponState = scene.scenario.main_weapon_of(u1.unit_id)
	var w2: WeaponState = scene.scenario.main_weapon_of(u2.unit_id)
	var first: ReactionModule = registry.build(&"overwatch", u1, w1)
	var second: ReactionModule = registry.build(&"overwatch", u1, w1)
	var other: ReactionModule = registry.build(&"overwatch", u2, w2)
	_check("两次构建出的模块是不同实例", first != null and second != null and first != second)
	scene.session.register_reaction(first)
	_check("登记第一个模块后：该单位 1 个", _overwatch_count(scene, u1.unit_id) == 1)
	scene.session.register_reaction(second)
	_check("同单位再登记一次 → **替换**而不是叠加（实际 %d 个）" % _overwatch_count(scene, u1.unit_id),
		_overwatch_count(scene, u1.unit_id) == 1)
	_check("替换后存活的是最新那个模块", _has_module(scene, second))
	scene.session.register_reaction(second)
	_check("同一实例重复登记是幂等的（实际 %d 个）" % _overwatch_count(scene, u1.unit_id),
		_overwatch_count(scene, u1.unit_id) == 1)
	scene.session.register_reaction(other)
	_check("不同单位各自保留自己的模块（u1=%d u2=%d）" % [
		_overwatch_count(scene, u1.unit_id), _overwatch_count(scene, u2.unit_id)],
		_overwatch_count(scene, u1.unit_id) == 1 and _overwatch_count(scene, u2.unit_id) == 1)
	_check("总登记数 = 2（每单位一条）", scene.session.reaction_modules().size() == 2)


# ---------------------------------------------------------------- ② 被拒的触发不许演
## 插入点之后目标倒下（模拟被另一个监视者打死）→ 结算 target_invalid。
## 这一枪**没打出去**：不许广播 OVERWATCH_TRIGGERED，表现层自然也就不会飞子弹。
func _test_rejected_trigger_is_not_presented(scene) -> void:
	var shooter: UnitState = null
	var weapon: WeaponState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER or not unit.is_active():
			continue
		var w: WeaponState = scene.scenario.main_weapon_of(unit.unit_id)
		if w == null or w.definition == null:
			continue
		if scene.scenario.reaction_registry().can_use(unit, w, &"overwatch"):
			shooter = unit
			weapon = w
			break
	var mover: UnitState = null
	for unit2: UnitState in scene.scenario.units:
		if shooter != null and unit2.side != shooter.side and unit2.is_active():
			mover = unit2
			break
	_check("找到监视者与被监视的移动者", shooter != null and mover != null)
	if shooter == null or mover == null:
		return
	shooter.set_on_overwatch(true)
	var module: ReactionModule = scene.scenario.reaction_registry().build(
		&"overwatch", shooter, weapon)
	module.events = scene.session.event_sink()
	var trigger_cell: Vector2i = _find_trigger_cell(scene, module, mover)
	_check("存在能触发监视的落点（%s）" % str(trigger_cell), trigger_cell.x >= 0)
	if trigger_cell.x < 0:
		return
	scene.grid.remove_unit(mover.unit_id)
	scene.grid.place_unit(mover.unit_id, trigger_cell)
	scene._sync_view()
	await scene._sync_unit_positions()
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, mover.unit_id, trigger_cell, trigger_cell, -1)
	var actions: Array = module.poll(context)
	_check("门禁放行，产出 1 个监视行动", actions.size() == 1)
	if actions.is_empty():
		return
	var action: BattleAction = actions[0] as BattleAction
	# 插入点之后、真正执行之前：目标倒下
	mover.apply_damage(999.0)
	var before: int = scene.session.event_sink().size()
	action.step()
	var result = action.get("result")
	_check("结算被拒（%s）" % str(result.rejected_reason if result != null else "<null>"),
		result != null and not result.rejected_reason.is_empty())
	var kinds: Array[String] = []
	for i: int in range(before, scene.session.event_sink().size()):
		kinds.append(BattleEvent.kind_name((scene.session.event_sink()[i] as BattleEvent).kind))
	_check("没打出去就不许广播 OVERWATCH_TRIGGERED（实际 %s）" % str(kinds),
		not kinds.has("OVERWATCH_TRIGGERED"))
	_check("监视保留（等下一次机会）", shooter.is_on_overwatch())
	# 表现层：把事件真的播一遍，断言没有弹道
	_bullets = 0
	if not scene.fx.child_entered_tree.is_connected(_on_fx_child):
		scene.fx.child_entered_tree.connect(_on_fx_child)
	scene.presentation_log.clear()
	await scene.presenter.play_events()
	await _wait(0.4)
	_check("被拒的触发放到表现层也不飞子弹（实际 %d 枚）" % _bullets, _bullets == 0)
	_check("被拒的触发不播监视演出（日志 %s）" % str(scene.presentation_log),
		not scene.presentation_log.has("overwatch_shot"))


# ---------------------------------------------------------------- ③ 真实入口：一次监视一条弹道
## 真实鼠标/技能入口开两次监视（跨两轮），再让敌人真的走进监视圈：
## 只允许出现 1 次监视演出、1 枚子弹、1 次齐射。
func _test_one_press_one_volley(scene) -> void:
	var watcher: UnitState = null
	for _attempt: int in 12:
		var cur: UnitState = scene.session.current_unit()
		if cur == null or scene.session.is_over():
			break
		if cur.side == UnitState.Side.PLAYER and _has_overwatch(scene, cur):
			watcher = cur
			break
		scene._request_end_turn()
		await scene._advance_until_player_turn()
	_check("推进到一个有监视的我方单位", watcher != null)
	if watcher == null:
		return
	scene.intents.on_skill_pressed(SkillCatalog.OVERWATCH)
	await _wait(0.3)
	_check("第 1 次开启监视生效（on_overwatch=%s）" % str(watcher.is_on_overwatch()),
		watcher.is_on_overwatch())
	# 等到它自己的下一个回合，再开第二次（旧实现会在这里叠出第二个模块）
	for _attempt: int in 12:
		var cur2: UnitState = scene.session.current_unit()
		if cur2 != null and cur2.unit_id == watcher.unit_id and watcher.is_active():
			break
		if scene.session.is_over():
			break
		scene._request_end_turn()
		await scene._advance_until_player_turn()
	await _wait(0.2)
	_check("第二轮又轮到这个单位", scene.session.current_unit() != null \
		and scene.session.current_unit().unit_id == watcher.unit_id)
	if scene.session.current_unit() == null or scene.session.current_unit().unit_id != watcher.unit_id:
		return
	scene.intents.on_skill_pressed(SkillCatalog.OVERWATCH)
	await _wait(0.3)
	_check("两次开启后该单位仍然只有 1 个监视模块（实际 %d）" % _overwatch_count(scene, watcher.unit_id),
		_overwatch_count(scene, watcher.unit_id) == 1)

	# 让一个敌人真的走进监视圈（真实 MoveAction 提交给会话 → 导演插入监视行动）
	var mover: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != watcher.side and unit.is_active():
			mover = unit
			break
	_check("找到一个敌方移动者", mover != null)
	if mover == null:
		return
	var start_cell: Vector2i = _place_mover_near(scene, watcher, mover)
	var path: Array[Vector2i] = scene.pathfinder.find_path(start_cell, start_cell + Vector2i(3, 0), false)
	if path.size() < 2:
		path = scene.pathfinder.find_path(start_cell, start_cell + Vector2i(0, 3), false)
	_check("找到一条 3 格移动路径（%s）" % str(path), path.size() >= 2)
	if path.size() < 2:
		return
	scene._sync_view()
	await scene._sync_unit_positions()

	_bullets = 0
	if not scene.fx.child_entered_tree.is_connected(_on_fx_child):
		scene.fx.child_entered_tree.connect(_on_fx_child)
	scene.presentation_log.clear()
	var move: MoveAction = MoveCommit.build(mover, path, scene.grid, scene.pathfinder)
	scene.session.submit(move)
	await scene._advance_until_player_turn()
	await _wait(0.6)

	var shots: int = 0
	for step: String in scene.presentation_log:
		if step == "overwatch_shot":
			shots += 1
	_check("一次监视只播一次开火演出（实际 %d 次）" % shots, shots == 1)
	_check("一次监视只飞一枚子弹（实际 %d 枚）" % _bullets, _bullets == 1)
	var results: int = 0
	for module in scene.session.reaction_modules():
		if module is ReactionModule and (module as ReactionModule).owner_unit() != null \
				and (module as ReactionModule).owner_unit().unit_id == watcher.unit_id:
			results += (module.get("results") as Array).size() if module.get("results") != null else 0
	_check("一次监视只结算一次齐射（实际 %d 次）" % results, results == 1)


# ---------------------------------------------------------------- 工具
func _overwatch_count(scene, unit_id: int) -> int:
	var count: int = 0
	for module in scene.session.reaction_modules():
		if not (module is ReactionModule):
			continue
		var reaction: ReactionModule = module
		var owner: UnitState = reaction.owner_unit()
		if owner != null and owner.unit_id == unit_id and reaction.module_id() == "overwatch":
			count += 1
	return count


func _has_module(scene, module) -> bool:
	return scene.session.reaction_modules().has(module)


func _has_overwatch(scene, unit: UnitState) -> bool:
	var w: WeaponState = scene.scenario.main_weapon_of(unit.unit_id)
	if w == null or w.definition == null:
		return false
	var registry: ReactionRegistry = scene.scenario.reaction_registry()
	return registry != null and registry.can_use(unit, w, &"overwatch")


func _find_trigger_cell(scene, module: ReactionModule, mover: UnitState) -> Vector2i:
	var size: Vector2i = scene.grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var cell: Vector2i = Vector2i(x, y)
			if scene.grid.get_occupant(cell) >= 0:
				continue
			var context: InterruptContext = InterruptContext.make(
				InterruptContext.Point.MOVE_TILE, mover.unit_id, cell, cell, -1)
			if module.can_trigger(context):
				return cell
	return Vector2i(-1, -1)


func _place_mover_near(scene, watcher: UnitState, mover: UnitState) -> Vector2i:
	var origin: Vector2i = scene.grid.get_cell_of(watcher.unit_id)
	for radius: int in range(2, 8):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = origin + Vector2i(dx, dy)
				if not scene.grid.is_inside(cell) or not scene.grid.is_terrain_walkable(cell):
					continue
				if scene.grid.get_occupant(cell) >= 0:
					continue
				scene.grid.remove_unit(mover.unit_id)
				scene.grid.place_unit(mover.unit_id, cell)
				return cell
	return scene.grid.get_cell_of(mover.unit_id)


func _on_fx_child(node: Node) -> void:
	if node.has_method("heading_degrees") and node.has_method("tick"):
		_bullets += 1


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
