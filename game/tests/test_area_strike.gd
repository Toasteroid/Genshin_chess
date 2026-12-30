extends SceneTree
## T4 vol3 公用机制：延迟区域轰炸（燃烧羽翼）—— 预警状态 + 下个自己回合开始时落弹。
## 口径（2026-12-19 用户）：以任意我方单位所在格为中心（全图）；炮手的下一个自己回合开始时立即落弹；
## 范围内所有单位（敌我）都吃伤害，不可被攻击的幽灵不受影响；炮手死 → 预警/落弹取消；
## 12 点必中但正常走减伤/护甲（攻击方 DMGMUL/DMGPLUS 照常，军事演习 -1 计入）。
## 运行：godot --headless --path game -s res://tests/test_area_strike.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const HediffDefinition = preload("res://scripts/systems/combat/hediff_definition.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const CombatDamage = preload("res://scripts/systems/combat/damage.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const AreaStrikeFormula = preload("res://scripts/systems/combat/area_strike_formula.gd")
const AreaStrikeAction = preload("res://scripts/core/area_strike_action.gd")
const AreaWarningLayer = preload("res://scripts/ui/battle/area_warning_layer.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== 延迟区域轰炸自测 ===")
	_balance = CombatBalance.load_from()
	_test_pattern()
	_test_formula()
	_test_pending_state_and_serialization()
	_test_action_hits_all_and_spares_untargetable()
	_test_death_cancels()
	_test_session_turn_start_executes()
	_test_warning_layer()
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


func _unit(p_id: int, p_side: int, hp: int = 30, extra: Dictionary = {}) -> UnitState:
	var config: Dictionary = {
		"id": "test_area_%d" % p_id,
		"level1": {"HP": hp, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	for section: String in extra.keys():
		var part: Dictionary = config[section] as Dictionary
		for key: String in (extra[section] as Dictionary).keys():
			part[key] = (extra[section] as Dictionary)[key]
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, config)
	return unit


func _test_pattern() -> void:
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(5, 5), 2, true)
	_check("5x5 去四角 = 21 格（实际 %d）" % cells.size(), cells.size() == 21)
	_check("四角不在区域内", not cells.has(Vector2i(3, 3)) and not cells.has(Vector2i(7, 7))
		and not cells.has(Vector2i(3, 7)) and not cells.has(Vector2i(7, 3)))
	_check("中心与边中点在区域内", cells.has(Vector2i(5, 5)) and cells.has(Vector2i(5, 3)) and cells.has(Vector2i(7, 5)))
	# 翔风剑行列带（模块清单 §3.3）：纯几何，行/列的选择策略在调用方
	var band: Array = AreaStrikeFormula.band_cells(6, 4, [1], [4])
	_check("行列带：第 1 行(6) + 第 4 列(4) − 交叉 1 = 9 格（实际 %d）" % band.size(), band.size() == 9)
	_check("行列带含交叉格、行首与列尾", band.has(Vector2i(4, 1)) and band.has(Vector2i(0, 1)) and band.has(Vector2i(4, 3)))
	_check("行列带不含其它格（(0,0) 不在）", not band.has(Vector2i(0, 0)))
	_check("越界的行/列被忽略", AreaStrikeFormula.band_cells(6, 4, [99], [99]).is_empty())
	# 翔风剑的行列选择策略（§3.3）：随机 50% + 不连续 3 行/列 + 确定性
	var sel: Dictionary = AreaStrikeFormula.sword_band_selection(12, 10, 20261231)
	var sel_rows: Array = sel.get("rows", []) as Array
	var sel_cols: Array = sel.get("cols", []) as Array
	_check("行列选择非空（rows=%d cols=%d）" % [sel_rows.size(), sel_cols.size()],
		sel_rows.size() >= 1 and sel_cols.size() >= 1)
	var no_three: bool = true
	for seq: Array in [sel_rows, sel_cols]:
		for index: int in range(2, seq.size()):
			if int(seq[index]) == int(seq[index - 1]) + 1 and int(seq[index - 1]) == int(seq[index - 2]) + 1:
				no_three = false
	_check("没有连续 3 行 / 3 列被同时选中", no_three)
	_check("同 seed 结果一致（确定性）",
		str(AreaStrikeFormula.sword_band_selection(12, 10, 20261231)) == str(sel))
	_check("选中的行/列都落在图内",
		sel_rows.all(func(r: Variant) -> bool: return int(r) >= 0 and int(r) < 10)
		and sel_cols.all(func(c: Variant) -> bool: return int(c) >= 0 and int(c) < 12))
	_check("选出的行列交给 band_cells 得到非空格子集",
		AreaStrikeFormula.band_cells(12, 10, sel_rows, sel_cols).size() > 0)
	# 偏差打击 / 刀光（§3.3）：以 origin→target 为轴 ±45° 两条射线
	var rays: Array = AreaStrikeFormula.slash_ray_cells(Vector2i(5, 5), Vector2i(9, 5), 3)
	_check("刀光 = 两个落弹区，各 3 格", rays.size() == 2
		and (rays[0] as Array).size() == 3 and (rays[1] as Array).size() == 3)
	_check("朝东的目标 → 两条 45° 射线是东北与东南：%s / %s" % [str(rays[0]), str(rays[1])],
		(rays[0] as Array).has(Vector2i(6, 4)) and (rays[0] as Array).has(Vector2i(7, 3))
		and (rays[1] as Array).has(Vector2i(6, 6)) and (rays[1] as Array).has(Vector2i(7, 7)))
	_check("length<=0 或 origin==target → 没有射线",
		AreaStrikeFormula.slash_ray_cells(Vector2i(5, 5), Vector2i(9, 5), 0).is_empty()
		and AreaStrikeFormula.slash_ray_cells(Vector2i(5, 5), Vector2i(5, 5), 3).is_empty())
	# 视差轰炸（§3.3）：两个 9×9 去四角 = 77 格 × 2
	var par: Array = AreaStrikeFormula.parallax_zones(Vector2i(6, 6), Vector2i(10, 10))
	_check("视差 = 两个 9×9 去四角（各 77 格，实际 %d / %d）" % [(par[0] as Array).size(), (par[1] as Array).size()],
		par.size() == 2 and (par[0] as Array).size() == 77 and (par[1] as Array).size() == 77)
	_check("视差四角被去掉（(2,2) 不在第一区）", not (par[0] as Array).has(Vector2i(2, 2)))


func _test_formula() -> void:
	var attacker: UnitState = _unit(1, UnitState.Side.ENEMY, 30, {"level2": {"DMGPLUS": -1}})
	var defender: UnitState = _unit(2, UnitState.Side.PLAYER, 30, {"level2": {"SHOOT_DIM": 0.2, "ARMOR": 4}})
	var plain_def: UnitState = _unit(3, UnitState.Side.PLAYER, 30)
	var d_plain: float = AreaStrikeFormula.damage(12.0, 0.0, -1.0, 0.0, 0.0, _balance.damage_floor)
	_check("军事演习 -1 计入必中轰炸（12 → 11，实际 %.2f）" % d_plain, absf(d_plain - 11.0) < 0.001)
	var expected: float = CombatDamage.final_damage(12.0, 0.0, -1.0, 0.2, 4.0, _balance.damage_floor)
	var d_def: float = AreaStrikeFormula.damage(12.0, 0.0, -1.0, 0.2, 4.0, _balance.damage_floor)
	_check("必中但正常过 SHOOT_DIM + ARMOR（期望 %.2f，实际 %.2f）" % [expected, d_def], absf(d_def - expected) < 0.001)
	_check("防御后确实低于 11（%.2f < 11）" % d_def, d_def < 11.0)


func _test_pending_state_and_serialization() -> void:
	var caster: UnitState = _unit(4, UnitState.Side.ENEMY)
	_check("初始没有待落弹", not caster.has_area_strike())
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(3, 3), 2, true)
	caster.add_area_strike(Vector2i(3, 3), cells, 12, "burning_wings")
	_check("登记后 has_area_strike = true", caster.has_area_strike())
	var strike: Dictionary = caster.area_strikes()[0]
	_check("状态含 21 格 / 12 伤害 / label", (strike.get("cells", []) as Array).size() == 21
		and int(strike.get("damage", 0)) == 12 and str(strike.get("label", "")) == "burning_wings")
	var data: Dictionary = caster.to_dict()
	_check("存档含 area_strikes 列表段（1 条）", data.get("area_strikes", []) is Array and (data.get("area_strikes", []) as Array).size() == 1)
	var restored: UnitState = UnitState.new()
	restored.load_from_dict(data, Callable())
	var rs: Dictionary = restored.area_strikes()[0]
	_check("读档后仍是 21 格 Vector2i + 中心 + 伤害",
		(rs.get("cells", []) as Array).size() == 21 and (rs.get("cells", []) as Array)[0] is Vector2i
		and (rs.get("center", Vector2i(-1, -1)) as Vector2i) == Vector2i(3, 3) and int(rs.get("damage", 0)) == 12)
	caster.clear_area_strikes()
	_check("清除后 has_area_strike = false", not caster.has_area_strike())


func _test_action_hits_all_and_spares_untargetable() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var caster: UnitState = _unit(10, UnitState.Side.ENEMY, 30)
	var ally: UnitState = _unit(11, UnitState.Side.ENEMY, 30)
	var player: UnitState = _unit(12, UnitState.Side.PLAYER, 30)
	var outside: UnitState = _unit(13, UnitState.Side.PLAYER, 30)
	var ghost: UnitState = _unit(14, UnitState.Side.ENEMY, 30)
	grid.place_unit(10, Vector2i(5, 5))    # 炮手自己在区域内 → 也吃友伤
	grid.place_unit(11, Vector2i(6, 6))    # 友军在区域内
	grid.place_unit(12, Vector2i(5, 6))    # 我方在区域内
	grid.place_unit(13, Vector2i(1, 1))    # 区域外
	grid.place_unit(14, Vector2i(4, 5))    # 区域内但幽灵隐现（不可被攻击）
	ghost.apply_hediff(HediffDefinition.from_dict({"id": "t4_veil", "max_stacks": 1, "duration_turns": 99,
		"advance_on_turn": false, "untargetable": true}))
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(5, 5), 2, true)
	caster.add_area_strike(Vector2i(5, 5), cells, 12, "burning_wings")
	var events: Array = []
	var action: AreaStrikeAction = AreaStrikeAction.new(caster, [caster, ally, player, outside, ghost], grid, events, _balance)
	action.step()
	_check("炮手自己（未装备增伤）被友伤 12：HP 30→18", caster.get_hp() == 18)
	_check("范围内友军被友伤 12：HP 30→18", ally.get_hp() == 18)
	_check("范围内我方被炸 12：HP 30→18", player.get_hp() == 18)
	_check("范围外单位不受伤：HP 30", outside.get_hp() == 30)
	_check("不可被攻击的幽灵不受影响：HP 30", ghost.get_hp() == 30)
	_check("落弹后清空待落弹状态", not caster.has_area_strike())
	var has_strike_event: bool = false
	var damage_events: int = 0
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.AREA_STRIKE:
			has_strike_event = true
			_check("AREA_STRIKE 事件携带 21 格", (e.cells as Array).size() == 21)
		if e.kind == BattleEvent.Kind.DAMAGE_DEALT:
			damage_events += 1
	_check("发出 AREA_STRIKE 事件", has_strike_event)
	_check("3 个有效命中各发 DAMAGE_DEALT（实际 %d）" % damage_events, damage_events == 3)


func _test_death_cancels() -> void:
	var caster: UnitState = _unit(20, UnitState.Side.ENEMY)
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(5, 5), 2, true)
	caster.add_area_strike(Vector2i(5, 5), cells, 12, "burning_wings")
	caster.apply_damage(999.0)
	_check("炮手死亡 → 待落弹被取消（预警一起消失）", not caster.has_area_strike() and caster.is_dead())
	var retreat: UnitState = _unit(21, UnitState.Side.ENEMY)
	retreat.add_area_strike(Vector2i(5, 5), cells, 12, "burning_wings")
	retreat.begin_retreat()
	_check("炮手离场/撤退 → 待落弹被取消", not retreat.has_area_strike())


func _test_session_turn_start_executes() -> void:
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t4_area_turn_start", "grid_size": [10, 10], "seed": 5,
		"clear": {"type": "annihilation", "gate": "story_start"},
		"units": [
			{"unit_id": 1, "config": "fatui_guerrilla", "side": "ENEMY", "cell": [6, 6], "main_weapon": "fatui_rifle"},
			{"unit_id": 2, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"},
		],
	}, _balance, registry)
	_check("参考场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session: Object = scenario.make_session()
	var caster: UnitState = scenario.unit_by_id(1)
	var victim: UnitState = scenario.unit_by_id(2)
	var hp_before: int = victim.get_hp()
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(2, 2), 2, true)
	caster.add_area_strike(Vector2i(2, 2), cells, 12, "burning_wings")
	session.advance()
	var events: Array = session.drain_events()
	var saw_area: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.AREA_STRIKE and e.unit_id == 1:
			saw_area = true
	_check("炮手自己的回合开始前自动落弹（AREA_STRIKE 事件）", saw_area)
	_check("落弹造成伤害（HP %d → %d）" % [hp_before, victim.get_hp()], victim.get_hp() < hp_before)
	_check("落弹后炮手的状态已清空", not caster.has_area_strike())


func _test_warning_layer() -> void:
	var caster: UnitState = _unit(30, UnitState.Side.ENEMY)
	var cells: Array[Vector2i] = AreaStrikeFormula.cells_for(Vector2i(5, 5), 2, true)
	caster.add_area_strike(Vector2i(5, 5), cells, 12, "burning_wings")
	var layer: AreaWarningLayer = AreaWarningLayer.new()
	layer.setup([caster])
	layer.refresh()
	_check("预警层显示 21 格", layer.warning_cells().size() == 21 and layer.is_showing())
	caster.clear_area_strikes()
	layer.refresh()
	_check("炮手死亡/取消后预警层清空", layer.warning_cells().is_empty() and not layer.is_showing())
	layer.free()
