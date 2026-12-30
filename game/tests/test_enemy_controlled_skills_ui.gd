extends SceneTree
## 真实入口：受控敌人技能全量适配。
## ① 端到端：沃雅妮莎【伴尔共沦】真实点击心控塔卫 → 塔卫成为玩家可操作当前单位 →
##    真实点击【如流星一般】【如磐石一般】【钢铁般的至冬人】；盾击出现绿色虚线候选并真实击退。
## ② 其余全部敌人主动技能：受控后由玩家真实点击技能图标/绿圈目标：
##    异变者（龟裂皮肤/明媚的春光）、幽灵（藏匿）、游击兵（精确瞄准·I）、
##    第七近卫军队长（防御强化·I）、纵火者（纵火狂方向模式）、暴风雪炮手（燃烧羽翼延迟轰炸）。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 受控敌人技能：心控塔卫端到端 + 其余全部敌人主动技能真实点击 ===")
	await _test_e2e()
	await _test_mutant()
	await _test_ghost()
	await _test_guerrilla()
	await _test_captain()
	await _test_arsonist()
	await _test_artillery()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _wait_idle(battle: Node, max_frames: int = 500) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			return true
	return false


func _wait_input(battle: Node, unit_id: int, max_frames: int = 500) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _wait_input_not(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0 \
				and battle.input_unit_id != unit_id:
			return true
	return false


func _click_skill(battle: Node, driver: Node, id: StringName) -> bool:
	var ok: bool = await driver._click_skill_button(str(id))
	await _frames(3)
	if battle.hud.character_skill_host != null and battle.hud.character_skill_host.visible:
		await driver._click_control(battle.hud.character_skill_toggle)
		await _frames(3)
	return ok


func _test_e2e() -> void:
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/charm_towerguard_bash.json"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	await _wait_input(battle, 1)
	_check("真实场景装配后轮到 u1 沃雅妮莎（input=%d，errors=%s）" % [battle.input_unit_id, str(battle.scenario.errors)],
		battle.input_unit_id == 1 and battle.scenario.errors.is_empty())
	var tower: UnitState = battle.scenario.unit_by_id(11)
	var target: UnitState = battle.scenario.unit_by_id(12)
	var charm_clicked: bool = await _click_skill(battle, driver, &"vodyanitsa_charm")
	_check("点击【伴尔共沦】进入选择模式", charm_clicked and battle.selection.mode == SelectionState.Mode.SKILL_TARGET)
	await driver._click_world(Vector2i(5, 5))
	await _frames(4)
	await _click_skill(battle, driver, &"vodyanitsa_charm")
	var got_tower: bool = await _wait_input(battle, 11)
	_check("心控成功后轮到塔卫 u11 由玩家操作（input=%d，controlled=%s，side=%d）" % [
		battle.input_unit_id, str(tower.is_controlled()), tower.side],
		got_tower and tower.is_controlled() and tower.side == UnitState.Side.PLAYER
		and battle.session.current_unit() != null and battle.session.current_unit().unit_id == 11)

	var ap_before: int = tower.get_ap()
	var meteor_ok: bool = await _click_skill(battle, driver, &"fatui_towerguard_meteor_speed")
	_check("真实点击【如流星一般】：挂 Hediff、CD3、AP 不变、仍是塔卫回合（ap=%d→%d，cd=%d，input=%d）" % [
		ap_before, tower.get_ap(), tower.get_skill_cd(&"fatui_towerguard_meteor_speed"), battle.input_unit_id],
		meteor_ok and tower.has_hediff("towerguard_mobility")
		and tower.get_ap() == ap_before and tower.get_skill_cd(&"fatui_towerguard_meteor_speed") == 3
		and battle.input_unit_id == 11)
	var rock_ok: bool = await _click_skill(battle, driver, &"fatui_towerguard_rock_defense")
	_check("真实点击【如磐石一般】：挂 Hediff、CD3、AP 不变、仍是塔卫回合（ap=%d，cd=%d）" % [
		tower.get_ap(), tower.get_skill_cd(&"fatui_towerguard_rock_defense")],
		rock_ok and tower.has_hediff("towerguard_bulwark")
		and tower.get_ap() == ap_before and tower.get_skill_cd(&"fatui_towerguard_rock_defense") == 3
		and battle.input_unit_id == 11)

	var bash_ok: bool = await _click_skill(battle, driver, &"fatui_towerguard_steel_bash")
	await _frames(4)
	var candidates: Array = battle.board_view.skill_candidate_cells()
	_check("真实点击【钢铁般的至冬人】：进入 SKILL_TARGET，绿色虚线候选只含正交相邻敌人 (6,5)（实际 %s，HUD=%s）" % [
		str(candidates), str(battle.hud_label.text)],
		bash_ok and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"fatui_towerguard_steel_bash"
		and candidates.size() == 1 and candidates.has(Vector2i(6, 5))
		and str(battle.hud_label.text).contains("盾击"))
	await driver._click_world(Vector2i(6, 5))
	await _frames(2)
	var moved_cell: Vector2i = battle.grid.get_cell_of(12)
	var cd_now: int = tower.get_skill_cd(&"fatui_towerguard_steel_bash")
	var mode_out: bool = battle.selection.mode != SelectionState.Mode.SKILL_TARGET
	var pending_out: StringName = battle.selection.pending_skill_id
	var idle_ok: bool = await _wait_idle(battle)
	await _frames(4)
	_check("点击绿圈目标 (6,5) 施放盾击：目标沿 +X 击退到 %s；塔卫 CD=%d、退出选择=%s；随后正常推进（idle=%s）" % [
		str(moved_cell), cd_now, str(mode_out and pending_out == &""), str(idle_ok)],
		moved_cell.x > 6 and moved_cell.y == 5 and cd_now == 3 and mode_out and pending_out == &"" and idle_ok)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(3)


func _open_scene(path: String) -> Array:
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = path
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	await _wait_input(battle, 1)
	var caster: UnitState = battle.scenario.unit_by_id(1)
	# 测试夹具里敌人配置以 PLAYER 侧入场，这里显式标记为受控（真实心控路径见 _test_e2e）
	if caster != null:
		caster.set_controlled_by(99)
	return [battle, driver, caster]


func _close_scene(battle: Node, driver: Node) -> void:
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(3)


func _test_mutant() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_mutant.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	_check("受控异变者场景就绪：u1 当前行动、is_controlled=%s、side=%d、errors=%s" % [
		str(caster.is_controlled()), caster.side, str(battle.scenario.errors)],
		battle.input_unit_id == 1 and caster.is_controlled() and caster.side == UnitState.Side.PLAYER
		and battle.scenario.errors.is_empty())
	var ap0: int = caster.get_ap()
	var skin_ok: bool = await _click_skill(battle, driver, &"fatui_mutant_cracked_skin")
	await _frames(3)
	_check("真实点击【龟裂皮肤】：SHIELD %.1f、AP 不变(%d→%d)、CD1、仍可行动（input=%d）" % [
		caster.get_shield(), ap0, caster.get_ap(), battle.input_unit_id],
		skin_ok and caster.get_shield() >= 1.99 and caster.get_ap() == ap0
		and caster.get_skill_cd(&"fatui_mutant_cracked_skin") == 1 and battle.input_unit_id == 1)
	var rocket_ok: bool = await _click_skill(battle, driver, &"fatui_mutant_spring_rocket")
	await _frames(4)
	var candidates: Array = battle.board_view.skill_candidate_cells()
	_check("真实点击【明媚的春光】：进入 SKILL_TARGET，绿圈候选含敌方 (8,5)/(10,5)，不含友军 (2,3)/自己 (3,5)/空格（实际 %s）" % str(candidates),
		rocket_ok and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"fatui_mutant_spring_rocket"
		and candidates.has(Vector2i(8, 5)) and candidates.has(Vector2i(10, 5))
		and not candidates.has(Vector2i(2, 3)) and not candidates.has(Vector2i(3, 5))
		and not candidates.has(Vector2i(6, 5)))
	await driver._click_world(Vector2i(8, 5))
	var idle_ok: bool = await _wait_input_not(battle, 1)
	await _frames(4)
	_check("点选绿圈敌人 (8,5) 施放火箭：每场次数用完（剩 %d）、退出选择并轮到友军（input=%d，idle=%s）" % [
		caster.skill_uses_left(&"fatui_mutant_spring_rocket"), battle.input_unit_id, str(idle_ok)],
		caster.skill_uses_left(&"fatui_mutant_spring_rocket") == 0
		and battle.selection.mode != SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"" and idle_ok and battle.input_unit_id == 2)
	await _close_scene(battle, driver)


func _test_ghost() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_ghost.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	var ap0: int = caster.get_ap()
	var hide_ok: bool = await _click_skill(battle, driver, &"fatui_ghost_hide")
	var idle_ok: bool = await _wait_input_not(battle, 1)
	await _frames(4)
	_check("受控幽灵真实点击【藏匿】：挂幽灵隐现（%s）、AP %d→%d、CD4、结束回合轮到友军（input=%d，idle=%s）" % [
		str(caster.has_hediff("ghost_veil")), ap0, caster.get_ap(), battle.input_unit_id, str(idle_ok)],
		hide_ok and caster.has_hediff("ghost_veil") and caster.get_ap() < ap0
		and caster.get_skill_cd(&"fatui_ghost_hide") == 4 and idle_ok and battle.input_unit_id == 2)
	await _close_scene(battle, driver)


func _test_guerrilla() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_guerrilla.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	var ap0: int = caster.get_ap()
	var aim_ok: bool = await _click_skill(battle, driver, &"fatui_guerrilla_aim")
	await _frames(4)
	_check("受控游击兵真实点击【精确瞄准·I】：挂精准瞄准（%s）、AP 不变(%d→%d)、CD5、不结束回合（input=%d）" % [
		str(caster.has_hediff("fatui_aim")), ap0, caster.get_ap(), battle.input_unit_id],
		aim_ok and caster.has_hediff("fatui_aim") and caster.get_ap() == ap0
		and caster.get_skill_cd(&"fatui_guerrilla_aim") == 5
		and battle.input_unit_id == 1 and battle.selection.mode != SelectionState.Mode.SKILL_TARGET)
	await _close_scene(battle, driver)


func _test_captain() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_captain.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	var ally_near: UnitState = battle.scenario.unit_by_id(2)
	var ally_far: UnitState = battle.scenario.unit_by_id(3)
	var foe: UnitState = battle.scenario.unit_by_id(11)
	var ap0: int = caster.get_ap()
	var def_ok: bool = await _click_skill(battle, driver, &"fatui_7thguard_defense")
	var idle_ok: bool = await _wait_input_not(battle, 1)
	await _frames(4)
	_check("受控队长真实点击【防御强化·I】：自身+最近同阵营 u2 得护盾外 DEF buff（%s/%s），更远 u3 与敌人不中（%s/%s）；AP %d→%d、CD5、结束回合（input=%d，idle=%s）" % [
		str(caster.has_hediff("fatui_defense")), str(ally_near.has_hediff("fatui_defense")),
		str(ally_far.has_hediff("fatui_defense")), str(foe.has_hediff("fatui_defense")),
		ap0, caster.get_ap(), battle.input_unit_id, str(idle_ok)],
		def_ok and caster.has_hediff("fatui_defense") and ally_near.has_hediff("fatui_defense")
		and not ally_far.has_hediff("fatui_defense") and not foe.has_hediff("fatui_defense")
		and caster.get_ap() < ap0 and caster.get_skill_cd(&"fatui_7thguard_defense") == 5
		and idle_ok and battle.input_unit_id == 2)
	await _close_scene(battle, driver)


func _test_arsonist() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_arsonist.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	var e11: UnitState = battle.scenario.unit_by_id(11)
	var e12: UnitState = battle.scenario.unit_by_id(12)
	var e13: UnitState = battle.scenario.unit_by_id(13)
	var burn_ok: bool = await _click_skill(battle, driver, &"fatui_7thguard_ignite")
	await _frames(4)
	var dir_cells: Array = battle.board._skill_direction_cells()
	_check("受控纵火者真实点击【纵火狂】：进入 SKILL_DIRECTION，方向候选含 (4,5)/(5,5)/远处 (6,5)（实际 %d 格）" % dir_cells.size(),
		burn_ok and battle.selection.mode == SelectionState.Mode.SKILL_DIRECTION
		and battle.selection.pending_skill_id == &"fatui_7thguard_ignite"
		and dir_cells.has(Vector2i(4, 5)) and dir_cells.has(Vector2i(5, 5)) and dir_cells.has(Vector2i(6, 5)))
	await driver._click_world(Vector2i(6, 5))
	var idle_ok: bool = await _wait_input_not(battle, 1)
	await _frames(4)
	_check("点远处格 (6,5) 归一化为向右：正前方 3 格内 u11(4,5)/u12(5,5) 燃烧（%s/%s），线外 u13 不中（%s）；CD4、结束回合（input=%d，idle=%s）" % [
		str(e11.has_hediff("burning")), str(e12.has_hediff("burning")), str(e13.has_hediff("burning")),
		battle.input_unit_id, str(idle_ok)],
		e11.has_hediff("burning") and e12.has_hediff("burning") and not e13.has_hediff("burning")
		and caster.get_skill_cd(&"fatui_7thguard_ignite") == 4
		and battle.input_unit_id == 2 and idle_ok)
	await _close_scene(battle, driver)


func _test_artillery() -> void:
	var res: Array = await _open_scene("res://tests/fixtures/enemy_control_artillery.json")
	var battle: Node = res[0]
	var driver: Node = res[1]
	var caster: UnitState = res[2]
	var strike_ok: bool = await _click_skill(battle, driver, &"fatui_artillery_burning_wings")
	await _frames(4)
	var candidates: Array = battle.board_view.skill_candidate_cells()
	_check("受控炮手真实点击【燃烧羽翼】：进入 SKILL_TARGET，绿圈候选只含敌方格 (8,5)/(8,6)/(10,5)，不含友军 (2,3)/自己 (3,5)（实际 %s）" % str(candidates),
		strike_ok and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"fatui_artillery_burning_wings"
		and candidates.has(Vector2i(8, 5)) and candidates.has(Vector2i(8, 6)) and candidates.has(Vector2i(10, 5))
		and not candidates.has(Vector2i(2, 3)) and not candidates.has(Vector2i(3, 5)))
	await driver._click_world(Vector2i(8, 5))
	var idle_ok: bool = await _wait_input_not(battle, 1)
	await _frames(4)
	var strike: Dictionary = caster.area_strikes()[0]
	_check("点绿圈敌人 (8,5) 施放燃烧羽翼：登记延迟轰炸（center=%s，格数=%d，伤害=%d）、退出选择、轮到友军（input=%d，idle=%s）" % [
		str(strike.get("center", Vector2i(-1, -1))), (strike.get("cells", []) as Array).size(),
		int(strike.get("damage", 0)), battle.input_unit_id, str(idle_ok)],
		caster.has_area_strike() and strike.get("center", Vector2i(-1, -1)) == Vector2i(8, 5)
		and (strike.get("cells", []) as Array).size() == 21 and int(strike.get("damage", 0)) == 12
		and battle.selection.mode != SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"" and idle_ok and battle.input_unit_id == 2)
	await _close_scene(battle, driver)
