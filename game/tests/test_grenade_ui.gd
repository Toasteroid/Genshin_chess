extends SceneTree
## 毒气弹/燃烧弹真实入口：真实点击技能栏 → 选格模式 → 绿虚线候选 → 点墙被拒 → 点合法格投掷；
## 3×3 敌我单位获得 Hediff、持续特效挂在小人身上、燃烧弹空地格地块特效；AP/次数消耗正确。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 毒气弹 / 燃烧弹：真实点击与特效 ===")
	await _test_real_click()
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


func _wait_input(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _fx_nodes_with_kind(battle: Node, kind: String) -> Array:
	var out: Array = []
	if battle.effect_layer == null:
		return out
	for child: Node in battle.effect_layer.get_children():
		if child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == kind and is_instance_valid(child):
			out.append(child)
	return out


func _test_real_click() -> void:
	# 小道具池：两件新道具都可选（不修改任何角色默认配装）
	var gear_ids: Array[String] = PartySelectWidgets.equipment_ids("gear")
	_check("小道具池含毒气弹/燃烧弹（%s）" % str(gear_ids),
		gear_ids.has("poison_gas_bomb") and gear_ids.has("incendiary_bomb") and gear_ids.has("bandage"))

	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/grenade_ui_click.json"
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
	var ready1: bool = await _wait_input(battle, 1)
	_check("真实场景装配后轮到 u1（input=%d，错误=%s）" % [battle.input_unit_id, str(battle.scenario.errors)],
		ready1 and battle.scenario.errors.is_empty() and battle.session.current_unit() != null
		and battle.session.current_unit().unit_id == 1)

	var u1: UnitState = battle.scenario.unit_by_id(1)
	var u2: UnitState = battle.scenario.unit_by_id(2)
	var e11: UnitState = battle.scenario.unit_by_id(11)
	var e12: UnitState = battle.scenario.unit_by_id(12)
	var e13: UnitState = battle.scenario.unit_by_id(13)
	# 障碍格（prop）不能投：候选高亮排除；真实点它 → 拒绝、留痕、仍保持选格模式
	battle.grid.mark_prop(Vector2i(5, 6))
	var armed: bool = await driver._click_skill_button("poison_gas_bomb")
	await _frames(4)
	var candidates: Array = battle.board_view.skill_candidate_cells()
	_check("真实点击【毒气弹】：进入 GEAR_TARGET 选格模式（mode=%s，候选 %d 格，含 (7,5)，不含墙 (5,6)）" % [
		battle.selection.mode_name(), candidates.size()],
		armed and battle.selection.mode == SelectionState.Mode.GEAR_TARGET
		and candidates.has(Vector2i(7, 5)) and not candidates.has(Vector2i(5, 6)))
	var rejects_before: int = Reject.recent().size()
	await driver._click_world(Vector2i(5, 6))
	await _frames(6)
	_check("真实点击墙格 (5,6)：被拒（Reject +%d，HUD=%s），AP 仍 2、次数仍 1、仍停在 GEAR_TARGET" % [
		Reject.recent().size() - rejects_before, str(battle.hud_label.text)],
		Reject.recent().size() > rejects_before and str(battle.hud_label.text).contains("不能投墙或障碍格")
		and u1.get_ap() == 2 and u1.skill_uses_left(&"poison_gas_bomb") == 1
		and battle.selection.mode == SelectionState.Mode.GEAR_TARGET
		and not e11.has_hediff("poison_iii"))
	# 真实点击合法落点 (7,5)：3×3 命中 u11/u12
	await driver._click_world(Vector2i(7, 5))
	await _frames(20)
	_check("真实点击合法落点 (7,5)：u1 消耗 1 AP/1 次（AP=%d，次数=%d），退出选格模式" % [
		u1.get_ap(), u1.skill_uses_left(&"poison_gas_bomb")],
		u1.get_ap() == 1 and u1.skill_uses_left(&"poison_gas_bomb") == 0
		and battle.selection.mode != SelectionState.Mode.GEAR_TARGET
		and battle.selection.pending_skill_id == &""
		and battle.input_unit_id == 1 and battle.session.current_unit() != null
		and battle.session.current_unit().unit_id == 1)
	_check("毒气弹 3×3：u11(7,5)/u12(8,6) 获得中毒·III；范围外 u13 与施法者 u1 不中",
		e11.has_hediff("poison_iii") and e12.has_hediff("poison_iii")
		and not e13.has_hediff("poison_iii") and not u1.has_hediff("poison_iii"))
	# 持续特效：挂在小人身上的 poison_iii 节点，跟随单位生命周期
	await _frames(4)
	var fx_ok: bool = battle.effect_layer != null and battle.fx_director != null
	var p11: Node = battle.fx_director.hediff_effects.get("11:poison_iii", null) if fx_ok else null
	var p12: Node = battle.fx_director.hediff_effects.get("12:poison_iii", null) if fx_ok else null
	_check("中毒特效：u11/u12 身上各挂 1 个 poison_iii 循环特效（fx_director=%s，u11=%s，u12=%s）" % [
		str(fx_ok), str(p11 != null), str(p12 != null)],
		fx_ok and p11 != null and p12 != null and is_instance_valid(p11)
		and str(p11.get_meta("fx_kind", "")) == "hediff" and str(p11.get_meta("fx_effect", "")) == "poison_iii"
		and battle.fx_director.hediff_effects.size() == 2)

	# 结束 u1 回合，轮到 u2；真实点击燃烧弹并向 (7,5) 投掷（3×3 内已有中毒敌人也要中燃烧）
	var ended: bool = await driver._click_skill_button("end_turn")
	await _frames(4)
	var ready2: bool = await _wait_input(battle, 2)
	_check("u1 结束回合后轮到 u2（input=%d，end_click=%s）" % [battle.input_unit_id, str(ended)], ended and ready2)
	await driver._select_actor(2)
	await _frames(2)
	var armed2: bool = await driver._click_skill_button("incendiary_bomb")
	await _frames(4)
	_check("真实点击【燃烧弹】：进入 GEAR_TARGET，候选含 (7,5)",
		armed2 and battle.selection.mode == SelectionState.Mode.GEAR_TARGET
		and battle.board_view.skill_candidate_cells().has(Vector2i(7, 5)))
	await driver._click_world(Vector2i(7, 5))
	await _frames(6)
	# 立刻抓地块燃烧特效（1.2 秒后会自动消失）：7 个空地格，被占用的 (7,5)/(8,4) 不铺地面
	var area_nodes: Array = _fx_nodes_with_kind(battle, "area")
	var area_cells: Array[Vector2i] = []
	for node: Node in area_nodes:
		if str(node.get_meta("fx_effect", "")) == "burn_ground_fx":
			area_cells.append(BoardInteraction.cell_of((node as Node2D).global_position))
	var no_ground_on_units: bool = not area_cells.has(Vector2i(7, 5)) and not area_cells.has(Vector2i(8, 6))
	_check("燃烧弹 3×3：u11/u12 新增燃烧·III（与中毒·III 独立共存），u2 AP=1/次数=0",
		e11.has_hediff("burning_iii") and e12.has_hediff("burning_iii")
		and e11.has_hediff("poison_iii") and e12.has_hediff("poison_iii")
		and u2.get_ap() == 1 and u2.skill_uses_left(&"incendiary_bomb") == 0)
	_check("燃烧弹地块特效：7 个空地格 burn_ground_fx（fx_kind=area，共 %d 个：%s），被单位占用格不铺地面（%s）" % [
		area_cells.size(), str(area_cells), str(no_ground_on_units)],
		area_cells.size() == 7 and no_ground_on_units
		and area_cells.has(Vector2i(6, 4)) and area_cells.has(Vector2i(6, 6)))
	# 单位燃烧持续特效：u11/u12 同时有 poison_iii 与 burning_iii 两个节点
	await _frames(4)
	var b11: Node = battle.fx_director.hediff_effects.get("11:burning_iii", null)
	var b12: Node = battle.fx_director.hediff_effects.get("12:burning_iii", null)
	_check("燃烧特效：u11/u12 身上各挂 1 个 burning_iii 循环特效，且中毒特效仍在（共 %d 个 Hediff 特效）" % battle.fx_director.hediff_effects.size(),
		b11 != null and b12 != null and is_instance_valid(b11)
		and str(b11.get_meta("fx_kind", "")) == "hediff" and str(b11.get_meta("fx_effect", "")) == "burning_iii"
		and battle.fx_director.hediff_effects.has("11:poison_iii")
		and battle.fx_director.hediff_effects.has("12:poison_iii"))
	# 蹲伏清燃烧 → 燃烧持续特效收掉、中毒特效保留（表现层断言）
	e11.apply_hediff(battle.hediff_registry.get_definition("burning"))
	await _frames(4)
	var burn_before: bool = battle.fx_director.hediff_effects.has("11:burning")
	e11.clear_hediffs_by_crouch()
	await _frames(4)
	_check("蹲伏清燃烧：u11 的 burning_iii 特效被收掉、poison_iii 特效保留（旧燃烧特效存在过=%s）" % str(burn_before),
		not battle.fx_director.hediff_effects.has("11:burning_iii")
		and battle.fx_director.hediff_effects.has("11:poison_iii"))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(3)