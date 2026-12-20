extends SceneTree
## T3 vol3 公用机制：幽灵系通用能力（不可被攻击 / 显形 / 无实体固定伤害）。
## 口径（2026-12-19 用户）：我方单位位于幽灵周围 8 格（切比雪夫 ≤1）内时幽灵显形；
## 不可被攻击时任何伤害都影响不到它；显形 = 移除「隐现」Hediff（之后需【藏匿】重新施加）。
## 运行：godot --headless --path game -s res://tests/test_ghost_veil.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const HediffDefinition = preload("res://scripts/systems/combat/hediff_definition.gd")
const RevealRule = preload("res://scripts/core/reveal_rule.gd")
const UnitView = preload("res://scripts/ui/battle/unit_view.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 幽灵隐现 / 无实体 / 显形自测 ===")
	_test_definition_fields()
	_test_untargetable_blocks_damage()
	_test_fixed_incoming_damage()
	_test_reveal_rule_distance()
	_test_reveal_rule_diagonal_and_sides()
	_test_session_advance_reveals_and_event()
	_test_unit_view_tint()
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


func _unit(p_id: int, p_side: int, hp: int = 10) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"id": "test_ghost_%d" % p_id,
		"level1": {"HP": hp, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	})
	return unit


func _veil() -> HediffDefinition:
	return HediffDefinition.from_dict({
		"id": "test_ghost_veil",
		"name": "幽灵隐现",
		"max_stacks": 1,
		"duration_turns": 999,
		"advance_on_turn": false,
		"untargetable": true,
		"reveal_enemy_within": 1,
	})


func _nobody() -> HediffDefinition:
	return HediffDefinition.from_dict({
		"id": "test_nobody",
		"name": "无实体",
		"max_stacks": 1,
		"duration_turns": 999,
		"advance_on_turn": false,
		"incoming_damage_fixed": 1,
	})


func _test_definition_fields() -> void:
	var veil: HediffDefinition = _veil()
	var nobody: HediffDefinition = _nobody()
	_check("HediffDefinition 读入 untargetable = true", veil.untargetable)
	_check("HediffDefinition 读入 reveal_enemy_within = 1", veil.reveal_enemy_within == 1)
	_check("HediffDefinition 读入 incoming_damage_fixed = 1", nobody.incoming_damage_fixed == 1)
	var plain: HediffDefinition = HediffDefinition.from_dict({"id": "test_plain", "max_stacks": 1, "duration_turns": 1})
	_check("缺省字段不改变现有 Hediff", not plain.untargetable and plain.reveal_enemy_within == 0 and plain.incoming_damage_fixed == 0)


func _test_untargetable_blocks_damage() -> void:
	var ghost: UnitState = _unit(1, UnitState.Side.ENEMY)
	ghost.apply_hediff(_veil())
	_check("隐现中：can_be_targeted = false", not ghost.can_be_targeted())
	_check("隐现中：is_untargetable = true", ghost.is_untargetable())
	_check("隐现中：仍是活跃单位（可移动/有回合）", ghost.is_active())
	var r1: UnitState.DamageOutcome = ghost.apply_damage(5.0)
	_check("隐现中：apply_damage(5) 完全无效", r1.hp_damage == 0 and ghost.get_hp() == 10)
	var r2: UnitState.DamageOutcome = ghost.apply_direct_hp_loss(5)
	_check("隐现中：apply_direct_hp_loss(5) 完全无效（燃烧/地形等也一样）", r2.hp_damage == 0 and ghost.get_hp() == 10)
	ghost.remove_hediff("test_ghost_veil")
	_check("移除隐现后：can_be_targeted = true", ghost.can_be_targeted())


func _test_fixed_incoming_damage() -> void:
	var ghost: UnitState = _unit(2, UnitState.Side.ENEMY)
	ghost.apply_hediff(_nobody())
	var r1: UnitState.DamageOutcome = ghost.apply_damage(9.0)
	_check("无实体：9 点伤害只掉 1 HP", r1.hp_damage == 1 and ghost.get_hp() == 9)
	var r2: UnitState.DamageOutcome = ghost.apply_direct_hp_loss(9)
	_check("无实体：直接扣血 9 也只掉 1", r2.hp_damage == 1 and ghost.get_hp() == 8)
	var normal: UnitState = _unit(3, UnitState.Side.ENEMY)
	var r3: UnitState.DamageOutcome = normal.apply_damage(9.0)
	_check("对照：没有无实体的普通单位照常掉 9", r3.hp_damage == 9 and normal.get_hp() == 1)


func _test_reveal_rule_distance() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var ghost: UnitState = _unit(1, UnitState.Side.ENEMY)
	var player: UnitState = _unit(2, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(7, 5))   # 距离 2：不显形
	ghost.apply_hediff(_veil())
	var units: Array = [ghost, player]
	var none: Array = RevealRule.apply_reveals(grid, units)
	_check("距离 2 不显形：0 条显形记录", none.is_empty())
	_check("距离 2：隐现仍在", ghost.has_hediff("test_ghost_veil") and not ghost.can_be_targeted())
	grid.place_unit(2, Vector2i(6, 5))   # 距离 1：显形
	var hits: Array = RevealRule.apply_reveals(grid, units)
	_check("距离 1 显形：返回 1 条记录", hits.size() == 1 and int(hits[0].get("unit_id", -1)) == 1)
	_check("显形后隐现被移除（永久失效，直到藏匿）", not ghost.has_hediff("test_ghost_veil"))
	_check("显形后可被攻击", ghost.can_be_targeted())


func _test_reveal_rule_diagonal_and_sides() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var ghost: UnitState = _unit(4, UnitState.Side.ENEMY)
	var ally: UnitState = _unit(5, UnitState.Side.ENEMY)
	var player: UnitState = _unit(6, UnitState.Side.PLAYER)
	grid.place_unit(4, Vector2i(5, 5))
	grid.place_unit(5, Vector2i(6, 6))   # 同阵营相邻：不应显形
	grid.place_unit(6, Vector2i(2, 2))   # 远
	ghost.apply_hediff(_veil())
	var none: Array = RevealRule.apply_reveals(grid, [ghost, ally, player])
	_check("同阵营相邻不显形", none.is_empty() and ghost.has_hediff("test_ghost_veil"))
	# 先挪走同阵营，避免同格冲突
	grid.place_unit(5, Vector2i(8, 8))
	grid.place_unit(6, Vector2i(6, 6))   # 玩家斜向相邻（周围 8 格之一）
	var hits: Array = RevealRule.apply_reveals(grid, [ghost, ally, player])
	_check("斜向相邻（周围 8 格）显形", hits.size() == 1 and not ghost.has_hediff("test_ghost_veil"))


func _test_session_advance_reveals_and_event() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t3_ghost_reveal", "grid_size": [10, 10], "seed": 3,
		"clear": {"type": "annihilation", "gate": "story_start"},
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [3, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session: BattleSession = scenario.make_session()
	var ghost: UnitState = scenario.unit_by_id(2)
	ghost.apply_hediff(_veil())
	_check("推进前：幽灵不可被攻击", not ghost.can_be_targeted())
	session.advance()
	var events: Array = session.drain_events()
	var revealed: bool = false
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.REVEALED and e.unit_id == 2:
			revealed = true
	_check("BattleSession.advance 自动显形并发出 REVEALED 事件", revealed and not ghost.has_hediff("test_ghost_veil"))
	_check("自动显形后幽灵可被攻击", ghost.can_be_targeted())


func _test_unit_view_tint() -> void:
	var ghost: UnitState = _unit(7, UnitState.Side.ENEMY)
	ghost.apply_hediff(_veil())
	var view: UnitView = UnitView.new()
	view.unit = ghost
	var tint_hidden: Color = view.pawn_tint()
	_check("表现层：隐现中 tint 半透明（alpha %.2f < 1）" % tint_hidden.a, tint_hidden.a < 0.999)
	ghost.remove_hediff("test_ghost_veil")
	var tint_visible: Color = view.pawn_tint()
	_check("表现层：显形后 tint 恢复不透明（alpha %.2f = 1）" % tint_visible.a, absf(tint_visible.a - 1.0) < 0.001)
	view.free()
