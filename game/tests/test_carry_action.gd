extends SceneTree
## 抱起（第二关救援的公用模块，2026-12-07 开工批次 B0）：
##   ① 规则层：正交 4 格、只认倒地、0 AP、放下落到相邻空格、被抱者离开棋盘；
##   ② 真实入口：点技能 -> 绿框高亮可施放格 -> 点幸存者 -> 抱起来（画面也抱起来）->
##      再点一次技能放下 -> 回到盘面格心；
##   ③ 存档：抱人关系写在 UnitState（唯一所有者），to_dict / load_from_dict 带得过去。
## 换回旧代码必红：旧实现只有演出原语（CinematicRunner 直接调 UnitView.carry），
## 没有 CarryAction、没有倒地友方目标、也没有 carried_by 状态。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 抱起：公用动作 + 绿框高亮 + 视图同步 + 存档 ===")
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(8)

	var carrier: UnitState = _first_player(scene, -1)
	var target: UnitState = _first_player(scene, carrier.unit_id if carrier != null else -1)
	_check("找到抱起者与我方目标", carrier != null and target != null)
	if carrier == null or target == null:
		scene.queue_free()
		_quit()
		return

	# 目标改成「倒地的幸存者」，放到抱起者正下方 2 格
	target.enter_downed(6)
	var from_cell: Vector2i = scene.grid.get_cell_of(target.unit_id)
	var carrier_cell: Vector2i = scene.grid.get_cell_of(carrier.unit_id)
	var far_cell: Vector2i = _free_orth(scene, carrier_cell, 2)
	_check("抱起者正下方 2 格是空的（%s）" % str(far_cell), far_cell.x >= 0)
	if far_cell.x < 0:
		scene.queue_free()
		_quit()
		return
	scene.grid.remove_unit(target.unit_id)
	scene.grid.place_unit(target.unit_id, far_cell)
	if scene.pathfinder != null:
		scene.pathfinder.sync_cells([from_cell, far_cell])
	_check("目标已倒地且离开原格", target.is_downed() and scene.grid.get_cell_of(target.unit_id) == far_cell)
	_check("被抱前没有抱人关系", carrier.carrying_id() < 0 and target.carried_by_id() < 0)

	# 技能 fixture（真实数据在 vol2 的关卡里授予，本套件只验公用机制）
	var skill: CharacterSkill = CharacterSkill.from_dict({
		"id": "test_carry",
		"name": "抱起",
		"kind": "active",
		"ap": 0,
		"end_turn": false,
		"targets": "downed_ally",
		"range": 4,
		"effect": "carry",
	})
	_check("carry 已登记为已实现机制", CharacterSkill.KNOWN_EFFECTS.has("carry") and skill.implemented)
	_check("射程从技能数据读（4）", CarryAction.range_from_skill(skill) == 4)

	# ① 规则层：斜角 / 太远 / 活着的人都抱不动
	var diagonal: Vector2i = _free_diag(scene, carrier_cell, 1)
	if diagonal.x >= 0:
		_move_unit(scene, target, diagonal)
		var diag_check: Dictionary = CarryAction.can_pick_up(carrier, target, scene.grid, 4)
		_check("斜角抱不动（%s）" % str(diag_check["reason"]), not bool(diag_check["ok"]))
	var far5: Vector2i = _free_orth(scene, carrier_cell, 5)
	if far5.x >= 0:
		_move_unit(scene, target, far5)
		var far_check: Dictionary = CarryAction.can_pick_up(carrier, target, scene.grid, 4)
		_check("超出 4 格抱不动（%s）" % str(far_check["reason"]), not bool(far_check["ok"]))
	_move_unit(scene, target, far_cell)
	var alive_peer: UnitState = _first_player(scene, carrier.unit_id)
	if alive_peer != null and alive_peer.unit_id != target.unit_id:
		var alive_check: Dictionary = CarryAction.can_pick_up(carrier, alive_peer, scene.grid, 4)
		_check("活人不用救（%s）" % str(alive_check["reason"]), not bool(alive_check["ok"]))
	var ok_check: Dictionary = CarryAction.can_pick_up(carrier, target, scene.grid, 4)
	_check("正下方 2 格可以抱（ok=%s）" % str(ok_check["ok"]), bool(ok_check["ok"]))

	# ② 真实入口：技能栏 -> 选目标 -> 绿框 -> 点幸存者 -> 抱起来
	scene.selection.begin_skill_target(carrier.unit_id, &"test_carry", 4, 1, false, true)
	scene._sync_view()
	await _frames(2)
	var highlighted: Array[Vector2i] = scene.board_view.skill_candidate_cells()
	_check("倒地幸存者格被绿框高亮（%s）" % str(highlighted), highlighted.has(far_cell))

	var pick: ClickRouter.Result = ClickRouter.decide(far_cell, scene.grid, scene.scenario,
		scene.selection, null, Callable(), scene.session.corpses)
	_check("点幸存者解析为 SKILL_TARGET（pick=%d unit=%d）" % [pick.pick, pick.unit_id],
		pick.pick == ClickRouter.Pick.SKILL_TARGET and pick.unit_id == target.unit_id)

	# 让场景认这门技能（真实数据由关卡授予；这里直接注入，等价于技能栏里有这一项）
	var injected: Array = scene.scenario._character_skills.get(carrier.unit_id, [])
	if injected.is_empty():
		injected = []
	injected.append(skill)
	scene.scenario._character_skills[carrier.unit_id] = injected
	scene.session.turn_manager.restore_snapshot({
		"round": scene.session.round_number(),
		"order": [carrier.unit_id],
		"pending_wait": false,
		"recent_units": [],
	})
	carrier.set_ap(2)
	await _frames(2)
	var ap_before: int = carrier.get_ap()

	scene.intents.handle_skill_target(far_cell, target.unit_id)
	await _frames(10)

	_check("抱起来了（carrier.carrying_id=%d）" % carrier.carrying_id(),
		carrier.carrying_id() == target.unit_id and target.carried_by_id() == carrier.unit_id)
	_check("被抱者离开棋盘（不挡路）", not scene.grid.has_unit(target.unit_id))
	_check("0 AP：没有扣行动点（%d -> %d）" % [ap_before, carrier.get_ap()], carrier.get_ap() == ap_before)
	_check("0 AP：回合没有结束（当前单位仍是抱起者）",
		scene.session.current_unit() != null and scene.session.current_unit().unit_id == carrier.unit_id)
	var carrier_view: UnitView = scene.unit_views.views.get(carrier.unit_id, null)
	var target_view: UnitView = scene.unit_views.views.get(target.unit_id, null)
	_check("视图也抱上了（carry_target）",
		carrier_view != null and target_view != null and carrier_view.carry_target() == target_view)
	_check("被抱者不画血条（表现层）", target_view != null and target_view.is_carried())

	# ③ 存档：关系写在 UnitState，to_dict / load_from_dict 带得过去
	var saved: Dictionary = carrier.to_dict()
	var reloaded: UnitState = UnitState.new()
	reloaded.load_from_dict(saved, func(_id: String) -> HediffDefinition: return null)
	_check("存档带得走抱人关系（%d）" % reloaded.carrying_id(), reloaded.carrying_id() == target.unit_id)
	var target_saved: Dictionary = target.to_dict()
	var target_reloaded: UnitState = UnitState.new()
	target_reloaded.load_from_dict(target_saved, func(_id: String) -> HediffDefinition: return null)
	_check("存档带得走被抱关系与原始格（%s）" % str(target_reloaded.carried_from_cell()),
		target_reloaded.carried_by_id() == carrier.unit_id and target_reloaded.carried_from_cell() == far_cell)

	# ④ 再点一次技能 = 放下（真实入口：cast_character_skill 分发）
	scene.intents.skill_caster.cast_character_skill(carrier, skill)
	await _frames(10)
	_check("放下了（双方关系清空）", carrier.carrying_id() < 0 and target.carried_by_id() < 0)
	_check("放下的幸存者回到盘面", scene.grid.has_unit(target.unit_id))
	var landed: Vector2i = scene.grid.get_cell_of(target.unit_id)
	_check("落在抱起者相邻格（%s）" % str(landed),
		landed.x >= 0 and maxi(absi(landed.x - carrier_cell.x), absi(landed.y - carrier_cell.y)) == 1)
	var landed_view: UnitView = scene.unit_views.views.get(target.unit_id, null)
	_check("放下后视图归位到格心（表现层）",
		landed_view != null and not landed_view.is_carried()
			and landed_view.position.is_equal_approx(BoardInteraction.cell_center(landed)))

	scene.queue_free()
	await _frames(1)
	_quit()


func _move_unit(scene, unit: UnitState, cell: Vector2i) -> void:
	var from_cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
	scene.grid.remove_unit(unit.unit_id)
	scene.grid.place_unit(unit.unit_id, cell)
	if scene.pathfinder != null:
		scene.pathfinder.sync_cells([from_cell, cell])


func _free_orth(scene, center: Vector2i, steps: int) -> Vector2i:
	for direction: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var cell: Vector2i = center + direction * steps
		if _standable(scene, cell):
			return cell
	return Vector2i(-1, -1)


func _free_diag(scene, center: Vector2i, steps: int) -> Vector2i:
	for direction: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var cell: Vector2i = center + direction * steps
		if _standable(scene, cell):
			return cell
	return Vector2i(-1, -1)


func _standable(scene, cell: Vector2i) -> bool:
	return scene.grid.is_inside(cell) and scene.grid.get_occupant(cell) == -1 \
		and scene.grid.is_terrain_walkable(cell) and not scene.grid.is_door(cell)


func _first_player(scene, skip_id: int) -> UnitState:
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER:
			continue
		if unit.unit_id == skip_id or unit.is_gone() or unit.is_scripted_idle():
			continue
		if scene.grid.get_cell_of(unit.unit_id).x < 0:
			continue
		return unit
	return null


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
