extends SceneTree
## 纵火狂【纵火狂】底层是一次远程射击：逐个目标过正常远程命中链（DEF/掩体/最终闪避/飞行/命中乘数）。
## 本测试守卫：① 命中率随目标 DEF/闪避下降（不再固定 100%）；② 命中→旧燃烧+挂身特效、单位格不铺地面；
## ③ 未命中且未带燃烧的单位格仍播地块燃烧；④ 未命中但已带旧燃烧→挂身特效且不铺地块；
## ⑤ 地块燃烧只落在无单位或未命中/未带旧燃烧的格。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 纵火狂：远程射击命中（防御/闪避）+ 正前方 3 格燃烧特效 ===")
	await _test_ignite_fx()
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


func _find_seed(first_hit: bool, second_hit: bool, chance1: float, chance2: float) -> int:
	for seed: int in range(1, 600):
		var rng: DeterministicRng = DeterministicRng.new(seed)
		var a: bool = rng.roll_chance(chance1)
		var b: bool = rng.roll_chance(chance2)
		if a == first_hit and b == second_hit:
			return seed
	return -1


func _clear_area_fx(battle: Node) -> void:
	if battle.effect_layer == null:
		return
	for child: Node in battle.effect_layer.get_children():
		if child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == "area":
			child.queue_free()
	await _frames(3)


func _area_cells(battle: Node) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if battle.effect_layer == null:
		return out
	for child: Node in battle.effect_layer.get_children():
		if child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == "area" \
				and str(child.get_meta("fx_effect", "")) == "burn_ground_fx" and is_instance_valid(child):
			out.append(BoardInteraction.cell_of((child as Node2D).global_position))
	return out


func _chance(battle: Node, arsonist: UnitState, unit: UnitState) -> float:
	var hit: Dictionary = AttackResolver.ranged_hit_breakdown(
		arsonist, CombatTarget.for_unit(unit), battle.grid.get_cell_of(arsonist.unit_id),
		battle.grid.get_cell_of(unit.unit_id), false, Callable(battle.grid, "cell_kind_at"),
		battle.balance, 0.0, [])
	return float(hit.get("shot_chance", 0.0))


func _test_ignite_fx() -> void:
	var mapping: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skill_effects.json")) as Dictionary
	var burn_entry: Dictionary = mapping.get("burning", {}) as Dictionary
	var burn_img: Dictionary = (burn_entry.get("persistent", {}) as Dictionary).get("image", {}) as Dictionary
	_check("skill_effects：旧 burning 配置 hediff_persistent + 挂身图存在",
		bool(burn_entry.get("hediff_persistent", false)) and FileAccess.file_exists(str(burn_img.get("path", ""))))
	var has_rule: bool = false
	for raw_rule: Variant in (mapping.get("_event_rules", []) as Array):
		var rule: Dictionary = raw_rule as Dictionary
		if str(rule.get("kind", "")) == "ACTION" and str(rule.get("text", "")) == "skill:ignite" \
				and str(rule.get("effect", "")) == "burn_ground_fx" and str(rule.get("primitive", "")) == "area":
			has_rule = true
	_check("skill_effects：纵火狂 ACTION 规则 → burn_ground_fx area 存在", has_rule)

	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/ignite_fx.json"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	_check("真实场景装配无错误（%s）" % str(battle.scenario.errors),
		battle.scenario != null and battle.scenario.errors.is_empty() and battle.fx_director != null)
	var grid: GridState = battle.grid
	var units: Array = battle.scenario.units
	var arsonist: UnitState = battle.scenario.unit_by_id(11)
	var u1: UnitState = battle.scenario.unit_by_id(1)
	var u2: UnitState = battle.scenario.unit_by_id(2)
	var burn_def: HediffDefinition = battle.hediff_registry.get_definition("burning")
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(1, true)

	# 命中率 = 正常远程射击：目标有 DEF/闪避 → 低于 100%；提高 DEF 后命中率进一步下降
	var chance1: float = _chance(battle, arsonist, u1)
	var chance2: float = _chance(battle, arsonist, u2)
	u1.apply_equipment_modifier("test:def_high", {AttributeSet.DEF: 20.0}, {}, {})
	var chance1_high: float = _chance(battle, arsonist, u1)
	u1.attributes.remove_modifier("test:def_high")
	_check("命中率走远程射击链：目标有 DEF 时命中率 <1（u1=%.3f，u2=%.3f），目标 DEF +20 后下降（%.3f）" % [
		chance1, chance2, chance1_high],
		chance1 > 0.0 and chance1 < 0.999 and chance2 > 0.0 and chance2 < 0.999
		and chance1_high < chance1)
	# 选取种子：u1 命中 / u2 未命中
	var seed1: int = _find_seed(true, false, chance1, chance2)
	_check("确定性种子存在：u1 命中、u2 未命中（seed=%d）" % seed1, seed1 > 0)
	arsonist.set_ap(2)
	var events: Array = []
	var action: IgniteAction = IgniteAction.new(
		arsonist, grid, units, Vector2i(1, 0), burn_def, cost,
		DeterministicRng.new(seed1), events, &"fatui_7thguard_ignite", 4, battle.balance)
	action.step()
	var u1_hit: bool = u1.has_hediff("burning")
	var u2_hit: bool = u2.has_hediff("burning")
	var ev: BattleEvent = events[events.size() - 1] as BattleEvent
	_check("远程射击结算：u1 命中得旧燃烧 / u2 未命中无燃烧；事件 cells=[空地 (7,5), 未命中单位格 (8,5)]，不含命中格 (6,5)（%s）" % str(ev.cells),
		u1_hit and not u2_hit and ev.kind == BattleEvent.Kind.ACTION_PERFORMED and ev.text == "skill:ignite"
		and ev.cells.size() == 2 and ev.cells.has(Vector2i(7, 5)) and ev.cells.has(Vector2i(8, 5))
		and not ev.cells.has(Vector2i(6, 5)))
	battle._fx_on_event(ev)
	battle._sync_flying_effects()
	await _frames(4)
	var area1: Array[Vector2i] = _area_cells(battle)
	var fx1: Node = battle.fx_director.hediff_effects.get("1:burning", null)
	_check("表现：u1 命中→挂旧 burning 持续特效不铺地面；u2 未命中→(8,5) 与空地 (7,5) 播地块燃烧（实际 %s）" % str(area1),
		fx1 != null and is_instance_valid(fx1) and str(fx1.get_meta("fx_kind", "")) == "hediff"
		and str(fx1.get_meta("fx_effect", "")) == "burning"
		and not battle.fx_director.hediff_effects.has("2:burning")
		and area1.size() == 2 and area1.has(Vector2i(7, 5)) and area1.has(Vector2i(8, 5)))
	# 蹲伏清燃烧 → 挂身特效收掉
	u1.clear_hediffs_by_crouch()
	battle._sync_flying_effects()
	await _frames(4)
	_check("蹲伏清旧燃烧：u1 的 burning 挂身特效被收掉", not battle.fx_director.hediff_effects.has("1:burning"))

	# 场景二：u1 未命中且未带燃烧；u2 未命中但已带旧燃烧（已带燃烧 → 挂单位特效不铺地面）
	await _clear_area_fx(battle)
	u1.remove_hediff("burning")
	u2.apply_hediff(burn_def)
	await _frames(4)
	var seed2: int = _find_seed(false, false, chance1, chance2)
	_check("确定性种子存在：u1 未命中、u2 未命中（seed=%d）" % seed2, seed2 > 0)
	arsonist.set_ap(2)
	var events2: Array = []
	var action2: IgniteAction = IgniteAction.new(
		arsonist, grid, units, Vector2i(1, 0), burn_def, cost,
		DeterministicRng.new(seed2), events2, &"fatui_7thguard_ignite", 4, battle.balance)
	action2.step()
	var ev2: BattleEvent = events2[events2.size() - 1] as BattleEvent
	_check("结算：u1 未命中无燃烧 / u2 未命中但保留旧燃烧；事件 cells=[未命中无燃烧 (6,5), 空地 (7,5)]，不含已带燃烧的 (8,5)（%s）" % str(ev2.cells),
		not u1.has_hediff("burning") and u2.has_hediff("burning")
		and ev2.cells.size() == 2 and ev2.cells.has(Vector2i(6, 5)) and ev2.cells.has(Vector2i(7, 5))
		and not ev2.cells.has(Vector2i(8, 5)))
	battle._fx_on_event(ev2)
	battle._sync_flying_effects()
	await _frames(4)
	var area2: Array[Vector2i] = _area_cells(battle)
	_check("表现：u1 无燃烧特效且 (6,5) 播地块；u2 已带燃烧挂身且 (8,5) 不播地块（地块 %s，u2 特效=%s）" % [
		str(area2), str(battle.fx_director.hediff_effects.has("2:burning"))],
		not battle.fx_director.hediff_effects.has("1:burning")
		and battle.fx_director.hediff_effects.has("2:burning")
		and area2.size() == 2 and area2.has(Vector2i(6, 5)) and area2.has(Vector2i(7, 5))
		and not area2.has(Vector2i(8, 5)))
	battle.queue_free()
	await _frames(3)
