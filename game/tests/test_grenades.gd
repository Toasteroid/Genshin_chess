extends SceneTree
## 毒气弹 / 燃烧弹：装备 grants、Hediff 条件真实伤害与同族替换、ThrowItemAction 几何/AP/次数/3×3 敌我/事件。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 毒气弹 / 燃烧弹：规则层 ===")
	_test_hediff_data()
	_test_throw_actions()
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


func _test_hediff_data() -> void:
	var hediffs: HediffRegistry = HediffRegistry.new()
	_check("Hediff 表加载", hediffs.load_all())
	var poison: HediffDefinition = hediffs.get_definition("poison_iii")
	var burn3: HediffDefinition = hediffs.get_definition("burning_iii")
	var burn: HediffDefinition = hediffs.get_definition("burning")
	_check("中毒·III / 燃烧·III 数据存在且持续 3 回合",
		poison != null and burn3 != null and poison.duration_turns == 3 and burn3.duration_turns == 3)
	_check("名字与同族键（中毒·III→中毒 / 燃烧·III→燃烧 / 燃烧→燃烧）",
		poison != null and poison.display_name == "中毒·III" and poison.family_key() == "中毒"
		and burn3 != null and burn3.display_name == "燃烧·III" and burn3.family_key() == "燃烧"
		and burn != null and burn.family_key() == "燃烧")
	_check("中毒：无盾无甲 4，有盾或有甲 2（结算条件数据）",
		poison.tick_damage_for(1, 0.0, 0.0) == 4
		and poison.tick_damage_for(1, 0.0, 5.0) == 2 and poison.tick_damage_for(1, 3.0, 0.0) == 2
		and poison.tick_damage_for(1, 3.0, 5.0) == 2)
	_check("燃烧：无盾无甲 2，有盾或有甲 4（结算条件数据）",
		burn3.tick_damage_for(1, 0.0, 0.0) == 2
		and burn3.tick_damage_for(1, 0.0, 5.0) == 4 and burn3.tick_damage_for(1, 3.0, 0.0) == 4
		and burn3.tick_damage_for(1, 3.0, 5.0) == 4)
	_check("所有燃烧都可被蹲伏清除（旧 burning / 新 burning_iii），中毒不可",
		burn.cleared_by_crouch and burn3.cleared_by_crouch and not poison.cleared_by_crouch)

	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "grenade_hediff_test", "grid_size": [12, 8], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "vesna", "side": "PLAYER", "cell": [2, 2], "gear": "poison_gas_bomb"},
			{"unit_id": 2, "config": "jeremia", "side": "PLAYER", "cell": [2, 3], "gear": "incendiary_bomb"},
			{"unit_id": 3, "config": "vesna", "side": "PLAYER", "cell": [6, 1]},
			{"unit_id": 4, "config": "vesna", "side": "PLAYER", "cell": [4, 4]},
			{"unit_id": 5, "config": "vesna", "side": "PLAYER", "cell": [5, 5]},
			{"unit_id": 11, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2]},
			{"unit_id": 12, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 3]},
			{"unit_id": 13, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [8, 2]},
		],
	}, balance, registry)
	scenario.hediff_lookup = Callable(hediffs, "get_definition")
	_check("场景装配无错误（%s）" % str(scenario.errors), scenario.errors.is_empty())
	var p1: UnitState = scenario.unit_by_id(1)
	var p2: UnitState = scenario.unit_by_id(2)
	var ally: UnitState = scenario.unit_by_id(3)
	_check("小道具加入装备池并授予 throw 技能（毒气弹/燃烧弹）",
		p1.gear_id() == "poison_gas_bomb" and p1.skill_grants().has(&"poison_gas_bomb")
		and str(p1.skill_grants()[&"poison_gas_bomb"].get("kind", "")) == "throw"
		and p2.gear_id() == "incendiary_bomb" and p2.skill_grants().has(&"incendiary_bomb")
		and int(p1.skill_uses_left(&"poison_gas_bomb")) == 1)

	# 同族新顶旧 + 同 id 只刷新持续时间（不叠层）
	var u: UnitState = ally
	u.apply_hediff(burn)
	u.apply_hediff(burn3)
	_check("燃烧族新顶旧：已有旧【燃烧】，施加【燃烧·III】后只剩燃烧·III（%s）" % str(_hediff_ids(u)),
		u.has_hediff("burning_iii") and not u.has_hediff("burning") and u.get_hediff("burning_iii").stacks == 1)
	u.apply_hediff(burn)
	_check("燃烧族新顶旧（反向）：已有【燃烧·III】，施加旧【燃烧】后只剩旧【燃烧】",
		u.has_hediff("burning") and not u.has_hediff("burning_iii"))
	u.apply_hediff(burn3)
	u.get_hediff("burning_iii").remaining_turns = 1
	u.apply_hediff(burn3)
	_check("同 id 重复命中只刷新到 3 回合、不叠层",
		u.has_hediff("burning_iii") and not u.has_hediff("burning")
		and u.get_hediff("burning_iii").remaining_turns == 3 and u.get_hediff("burning_iii").stacks == 1)
	# 通用规则：同名不同后缀（不只是既有两条）也自动同族新顶旧
	var burn2: HediffDefinition = HediffDefinition.from_dict({
		"id": "burning_ii_test", "name": "燃烧·II", "duration_turns": 2, "tick_damage": 2})
	var burn4: HediffDefinition = HediffDefinition.from_dict({
		"id": "burning_iv_test", "name": "燃烧·IV", "duration_turns": 4, "tick_damage": 2})
	u.apply_hediff(burn2)
	u.apply_hediff(burn4)
	_check("通用规则：同名不同后缀新顶旧（燃烧·IV 顶掉燃烧·II，family=%s）" % burn4.family_key(),
		u.has_hediff("burning_iv_test") and not u.has_hediff("burning_ii_test")
		and not u.has_hediff("burning_iii") and burn4.family_key() == "燃烧")

	# 3 次自身回合开始结算 + 真实伤害 + 条件每次按当下盾/甲
	var u_shield: UnitState = scenario.unit_by_id(4)
	var u_armor: UnitState = scenario.unit_by_id(5)
	u.apply_hediff(poison)
	var hp0: int = u.get_hp()
	var d1: int = _tick_one_hediff(u, "poison_iii")
	var d2: int = _tick_one_hediff(u, "poison_iii")
	var d3: int = _tick_one_hediff(u, "poison_iii")
	_check("中毒·III 无盾无甲：3 次结算各 4 真实伤害、HP %d→%d、第 3 次后移除" % [hp0, u.get_hp()],
		d1 == 4 and d2 == 4 and d3 == 4 and u.get_hp() == hp0 - 12 and not u.has_hediff("poison_iii"))

	# 有护盾：条件变成 2，且真实伤害不消耗护盾；护盾仍在时继续 2
	u_shield.apply_hediff(poison)
	u_shield.set_shield(5.0)
	var hp_shield: int = u_shield.get_hp()
	var ds: int = _tick_one_hediff(u_shield, "poison_iii")
	_check("中毒·III 有护盾：结算 2（条件按当下），真实伤害不扣盾（护盾仍 %.1f，HP %d→%d）" % [
		u_shield.get_shield(), hp_shield, u_shield.get_hp()],
		ds == 2 and u_shield.get_hp() == hp_shield - 2 and is_equal_approx(u_shield.get_shield(), 5.0))
	# 护盾被清掉后，下一次结算立刻回到 4（条件每次判断）
	u_shield.set_shield(0.0)
	var hp_after_shield: int = u_shield.get_hp()
	var ds2: int = _tick_one_hediff(u_shield, "poison_iii")
	_check("中毒·III 护盾清掉后下一次结算立刻变回 4（HP %d→%d）" % [hp_after_shield, u_shield.get_hp()],
		ds2 == 4 and u_shield.get_hp() == hp_after_shield - 4)
	u_shield.remove_hediff("poison_iii")
	u_shield.set_shield(0.0)

	# 有护甲：燃烧 4，且不扣护甲；清掉护甲后变回 2
	u_armor.apply_equipment_modifier("test:armor", {AttributeSet.ARMOR: 4.0}, {}, {})
	u_armor.apply_hediff(burn3)
	var hp_armor: int = u_armor.get_hp()
	var d_armor: int = _tick_one_hediff(u_armor, "burning_iii")
	_check("燃烧·III 有护甲：结算 4 且不扣护甲（护甲 %.1f，HP %d→%d）" % [
		u_armor.attributes.get_final(AttributeSet.ARMOR), hp_armor, u_armor.get_hp()],
		d_armor == 4 and u_armor.get_hp() == hp_armor - 4
		and is_equal_approx(u_armor.attributes.get_final(AttributeSet.ARMOR), 4.0))
	u_armor.attributes.remove_modifier("test:armor")
	u_armor.apply_hediff(poison)
	var d_no_guard: int = _tick_one_hediff(u_armor, "burning_iii")
	# 燃烧仍是同一实例（apply_hediff(poison) 不同族不清除）；无甲后这一跳应为 2
	_check("燃烧·III 护甲清掉后下一次结算立刻变回 2（实际=%d）" % d_no_guard, d_no_guard == 2)
	# 蹲伏：所有燃烧立即清除（旧燃烧 / 燃烧·III），中毒保留
	u_armor.apply_hediff(burn)
	u_armor.clear_hediffs_by_crouch()
	_check("蹲伏立刻清除燃烧族（旧/新），保留中毒",
		not u_armor.has_hediff("burning") and not u_armor.has_hediff("burning_iii") and u_armor.has_hediff("poison_iii"))


func _hediff_ids(unit: UnitState) -> Array[String]:
	var out: Array[String] = []
	for hediff: HediffInstance in unit.get_hediffs():
		out.append(hediff.definition.id)
	return out


## 直接结算指定 Hediff 一次（走 UnitState.settle_hediff_at 这个唯一 tick 入口）。
func _tick_one_hediff(unit: UnitState, hediff_id: String) -> int:
	for i: int in unit.hediff_count():
		if String(unit.hediff_id_at(i)) == hediff_id:
			return unit.settle_hediff_at(i)
	return -1


func _test_throw_actions() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "grenade_throw_test", "grid_size": [12, 8], "seed": 11,
		"units": [
			{"unit_id": 1, "config": "vesna", "side": "PLAYER", "cell": [2, 2], "gear": "poison_gas_bomb"},
			{"unit_id": 2, "config": "jeremia", "side": "PLAYER", "cell": [2, 3], "gear": "incendiary_bomb"},
			{"unit_id": 3, "config": "alyosha", "side": "PLAYER", "cell": [6, 1]},
			{"unit_id": 11, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2]},
			{"unit_id": 12, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [6, 3]},
			{"unit_id": 13, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [8, 2]},
		],
	}, balance, registry)
	scenario.hediff_lookup = Callable(hediffs, "get_definition")
	var grid: GridState = scenario.grid
	var u1: UnitState = scenario.unit_by_id(1)
	var u2: UnitState = scenario.unit_by_id(2)
	var u3: UnitState = scenario.unit_by_id(3)
	var e11: UnitState = scenario.unit_by_id(11)
	var e12: UnitState = scenario.unit_by_id(12)
	var e13: UnitState = scenario.unit_by_id(13)
	var poison: HediffDefinition = hediffs.get_definition("poison_iii")
	var burn3: HediffDefinition = hediffs.get_definition("burning_iii")
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(1, false)

	# 射程几何：复用 SkillGeometry 的圆-格相交；欧氏 8 格边界含 (10,2)，不含 (11,2)；含施法者格
	var reach: Array[Vector2i] = ThrowItemAction.target_cells(Vector2i(2, 2), 8.0, grid)
	_check("可投掷格：圆-格相交含中心距 8 的 (10,2)、不含 (11,2)、含施法者自己格 (2,2)（%s）" % str([reach.has(Vector2i(10, 2)), reach.has(Vector2i(11, 2)), reach.has(Vector2i(2, 2))]),
		reach.has(Vector2i(10, 2)) and not reach.has(Vector2i(11, 2)) and reach.has(Vector2i(2, 2)))
	var corner: Array[Vector2i] = ThrowItemAction.area_cells(Vector2i(0, 0), 1, grid)
	_check("3×3 落点在图角时只取图内格（(0,0) → %d 格：%s）" % [corner.size(), str(corner)],
		corner.size() == 4 and corner.has(Vector2i(0, 0)) and corner.has(Vector2i(1, 1)))
	# 墙/障碍格（prop）不可投
	grid.mark_prop(Vector2i(6, 2))
	reach = ThrowItemAction.target_cells(Vector2i(2, 2), 8.0, grid)
	var wall_rejected: String = _reason(ThrowItemAction.new(
		u1, Vector2i(6, 2), scenario.units, grid, poison, &"poison_gas_bomb", cost, []))
	_check("墙/障碍格不可投（候选不含 (6,2)，动作拒绝 target_not_standable=%s）" % wall_rejected,
		not reach.has(Vector2i(6, 2)) and wall_rejected == "target_not_standable")
	grid.clear_prop(Vector2i(6, 2))
	# 超射程拒绝
	var far_rejected: String = _reason(ThrowItemAction.new(
		u1, Vector2i(11, 2), scenario.units, grid, poison, &"poison_gas_bomb", cost, []))
	_check("超射程不可投（(11,2) 与圆心最近距离 8.5>8 → target_out_of_range=%s）" % far_rejected,
		far_rejected == "target_out_of_range")

	# 毒气弹：3×3 内所有活跃单位（敌我，含友军）获得中毒·III；范围外/施法者不中；空地格进事件 cells
	u1.set_ap(2)
	var events: Array = []
	var action: ThrowItemAction = ThrowItemAction.new(
		u1, Vector2i(5, 2), scenario.units, grid, poison, &"poison_gas_bomb", cost, events)
	_check("毒气弹落点合法、步骤前无拒绝原因（%s）" % action.reject_reason(), action.reject_reason().is_empty())
	var ctx: InterruptContext = action.step()
	_check("毒气弹执行：1 AP、次数 1→0（AP=%d 次数=%d）" % [u1.get_ap(), u1.skill_uses_left(&"poison_gas_bomb")],
		u1.get_ap() == 1 and u1.skill_uses_left(&"poison_gas_bomb") == 0 and ctx != null)
	_check("毒气弹 3×3 内所有单位获得中毒·III：敌人 u11/u12 + 友军 u3；范围外 u13 与施法者 u1 不中",
		e11.has_hediff("poison_iii") and e12.has_hediff("poison_iii") and u3.has_hediff("poison_iii")
		and not e13.has_hediff("poison_iii") and not u1.has_hediff("poison_iii"))
	var ev: BattleEvent = events[events.size() - 1] as BattleEvent
	_check("毒气弹事件：text=skill:poison_gas_bomb，cells=不含已占单位格的 6 个空地格（%d 格）" % ev.cells.size(),
		ev.kind == BattleEvent.Kind.ACTION_PERFORMED and ev.text == "skill:poison_gas_bomb"
		and ev.cells.size() == 6 and not ev.cells.has(Vector2i(5, 2))
		and not ev.cells.has(Vector2i(6, 1)) and not ev.cells.has(Vector2i(6, 3))
		and ev.cells.has(Vector2i(4, 1)) and ev.cells.has(Vector2i(6, 2)))
	# 次数已耗尽：即使 AP 足够也拒绝，且不扣 AP / 不影响单位
	var events2: Array = []
	var action2: ThrowItemAction = ThrowItemAction.new(
		u1, Vector2i(5, 2), scenario.units, grid, poison, &"poison_gas_bomb", cost, events2)
	var reason2: String = action2.reject_reason()
	action2.step()
	_check("每场 1 次：第二次投掷被拒 no_uses_left=%s，AP 仍 1，仅一条 rejected 事件" % reason2,
		reason2 == "no_uses_left" and u1.get_ap() == 1
		and events2.size() == 1 and (events2[0] as BattleEvent).text == "rejected:no_uses_left")

	# 燃烧弹：3×3 不分敌我 + 可以炸自己（施法者自己格）；空出 8 个地块格事件 cells
	u2.set_ap(2)
	var events3: Array = []
	var fire: ThrowItemAction = ThrowItemAction.new(
		u2, Vector2i(2, 3), scenario.units, grid, burn3, &"incendiary_bomb", cost, events3)
	_check("燃烧弹可投自己所在格（合法原因空=%s）" % fire.reject_reason(), fire.reject_reason().is_empty())
	fire.step()
	_check("燃烧弹炸自己：施法者 u2 与在 3×3 内的友军 u1 都获得燃烧·III，AP=1、次数=0",
		u2.has_hediff("burning_iii") and u1.has_hediff("burning_iii")
		and u2.get_ap() == 1 and u2.skill_uses_left(&"incendiary_bomb") == 0)
	var fev: BattleEvent = events3[events3.size() - 1] as BattleEvent
	_check("燃烧弹事件：text=skill:incendiary_bomb，cells 为 3×3 内 7 个无单位空地格（u1/u2 所在格不铺地面）",
		fev.text == "skill:incendiary_bomb" and fev.cells.size() == 7
		and not fev.cells.has(Vector2i(2, 3)) and not fev.cells.has(Vector2i(2, 2))
		and fev.cells.has(Vector2i(1, 2)) and fev.cells.has(Vector2i(3, 4)))
	# AP 不足：新单位/独立场景未施放前 AP=0 应被拒
	u2.set_ap(0)
	var fresh_thrower: UnitState = scenario.unit_by_id(1)
	# u1 已无次数，先补 1 次看 AP 校验
	fresh_thrower.skill_grants()[&"poison_gas_bomb"]["uses_left"] = 1
	fresh_thrower.set_ap(0)
	var no_ap: String = _reason(ThrowItemAction.new(
		fresh_thrower, Vector2i(5, 2), scenario.units, grid, poison, &"poison_gas_bomb", cost, []))
	_check("AP 不足被拒 no_ap=%s" % no_ap, no_ap == "no_ap")

	# 事件规则数据存在（燃烧弹 → 地块燃烧特效）
	var mapping: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skill_effects.json"))
	var has_rule: bool = false
	if mapping is Dictionary:
		for raw_rule: Variant in ((mapping as Dictionary).get("_event_rules", []) as Array):
			var rule: Dictionary = raw_rule as Dictionary
			if str(rule.get("kind", "")) == "ACTION" and str(rule.get("text", "")) == "skill:incendiary_bomb" 					and str(rule.get("effect", "")) == "burn_ground_fx" and str(rule.get("primitive", "")) == "area":
				has_rule = true
	_check("skill_effects：燃烧弹 ACTION 规则 → burn_ground_fx area 存在", has_rule)


func _reason(action: ThrowItemAction) -> String:
	return action.reject_reason()
