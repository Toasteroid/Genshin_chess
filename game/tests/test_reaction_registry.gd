extends SceneTree
## T-103 验收：反应（回合外行动）由**配置**注册，而不是代码里写死。
##
## 覆盖：
##   ① data/reactions 能加载、定义字段完整（插入点 / AP 政策 / 条件）
##   ② 授予来源 = 角色配置的 reactions ∪ 武器定义的 reactions（A-04）
##   ③ 没被授予 -> can_use 为 false（技能该置灰），build_for 不产出模块
##   ④ 条件闸门接到模块上：条件不成立就不触发、成立就触发（ARCHITECTURE §10）
##   ⑤ 配置写错只记 errors、不崩（未知 id / 未知模块种类）
##   ⑥ 真实场景端到端：从 skirmish_3v3.json 装配后，单位确实被授予监视
##
## 运行：godot --headless --path game -s res://tests/test_reaction_registry.gd

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	print("=== T-103 反应模块的配置化注册 ===")
	_balance = CombatBalance.load_from()
	_check("平衡参数加载", _balance != null)
	_test_table()
	_test_grants()
	_test_condition_gate()
	_test_ap_policy_override()
	_test_bad_config()
	_test_real_scenario()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 定义表
func _test_table() -> void:
	var registry: ReactionRegistry = _registry(_world())
	_check("反应表加载无错：%s" % str(registry.errors), registry.load_all())
	var definition: ReactionDefinition = registry.definition(&"overwatch")
	_check("监视定义存在", definition != null)
	_check("监视关心 MOVE_TILE 插入点",
		definition != null and definition.points == [InterruptContext.Point.MOVE_TILE])
	_check("监视的 AP 政策是 NONE（开启时已付清，R-32）",
		definition != null and definition.ap_policy == ReactionModule.ApPolicy.NONE)
	_check("监视带条件（条件语言，ARCHITECTURE §10）",
		definition != null and definition.condition != null)
	_check("配置里的条件是合法的",
		definition != null and ConditionRule.validate(definition.condition).is_empty())
	

# ---------------------------------------------------------------- ② 授予来源
func _test_grants() -> void:
	var world: Dictionary = _world()
	var registry: ReactionRegistry = _registry(world)
	registry.load_all()
	var shooter: UnitState = world["shooter"] as UnitState
	var bow: WeaponState = world["bow"] as WeaponState
	_check("角色配置授予了监视", registry.can_use(shooter, bow, &"overwatch"))
	_check("granted_ids 含 overwatch", registry.granted_ids(shooter, bow).has(&"overwatch"))

	# 用户 2026-12-30 第 2 轮 bug 1：监视的激活条件 = 配备任意远程武器（数据面 requires_ranged_weapon）。
	# 不再依赖角色 JSON 手写 reactions:["overwatch"] —— 装备弓箭的单位都授予。
	var no_reaction: UnitState = world["plain"] as UnitState
	_check("没有 reactions 的单位只要装备远程武器（弓）就能用监视",
		registry.can_use(no_reaction, bow, &"overwatch"))
	_check("没有 reactions 的单位装备远程武器也产出监视模块",
		not registry.build_for(no_reaction, bow).is_empty())

	# 近战武器（即使单位/武器配置写了 overwatch）不授予监视
	var via_weapon: UnitState = world["plain"] as UnitState
	var melee_def: WeaponDefinition = WeaponDefinition.new()
	melee_def.id = "test_sword"
	melee_def.kind = WeaponDefinition.Kind.MELEE
	melee_def.reactions = ["overwatch"]
	var melee_state: WeaponState = WeaponState.new()
	melee_state.definition = melee_def
	_check("近战武器不能触发监视（requires_ranged_weapon 门禁）",
		not registry.can_use(via_weapon, melee_state, &"overwatch"))
	_check("近战武器不产出监视模块", registry.build_for(via_weapon, melee_state).is_empty())


# ---------------------------------------------------------------- ③ 条件闸门
func _test_condition_gate() -> void:
	var world: Dictionary = _world()
	var registry: ReactionRegistry = _registry(world)
	registry.load_all()
	var shooter: UnitState = world["shooter"] as UnitState
	var mover: UnitState = world["plain"] as UnitState
	var bow: WeaponState = world["bow"] as WeaponState
	var module: ReactionModule = registry.build(&"overwatch", shooter, bow)
	_check("按配置建出模块", module != null)
	_check("模块带上了配置 id", module != null and module.definition_id == &"overwatch")
	_check("模块带上了配置条件", module != null and module.condition != null)

	# 把条件换成「血量 <= 30%」，验证闸门真的拦住
	module.condition = {"fact": "hp_ratio", "op": "<=", "value": 0.30}
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, mover.unit_id, Vector2i(2, 2), Vector2i(4, 2), mover.unit_id)
	_check("血量健康时条件不成立 -> 不触发", not module.conditions_met(context))
	shooter.apply_damage(float(shooter.get_max_hp()) - 1.0)
	_check("血量掉到 1 点 -> 条件成立 -> 触发", module.conditions_met(context))

	# 没有条件 = 永远成立（配置里不写 condition 的老行为）
	module.condition = null
	_check("没有条件时闸门恒开", module.conditions_met(context))


# ---------------------------------------------------------------- ④ AP 政策可配
func _test_ap_policy_override() -> void:
	var world: Dictionary = _world()
	var registry: ReactionRegistry = _registry(world)
	registry.load_all()
	var module: ReactionModule = registry.build(&"overwatch", world["shooter"], world["bow"])
	_check("默认 AP 政策来自配置（NONE）", module.effective_ap_policy() == ReactionModule.ApPolicy.NONE)
	module.ap_policy_override = ReactionModule.ApPolicy.REQUIRE_FULL
	_check("配置可以覆盖成 REQUIRE_FULL（A-03）",
		module.effective_ap_policy() == ReactionModule.ApPolicy.REQUIRE_FULL)
	_check("覆盖后满 AP 才放行", module.ap_policy_allows())
	(world["shooter"] as UnitState).set_ap(1)
	_check("AP=1 时 REQUIRE_FULL 不放行", not module.ap_policy_allows())
	_check("配置也能覆盖插入点", module.effective_points() == [InterruptContext.Point.MOVE_TILE])


# ---------------------------------------------------------------- ⑤ 配置写错不崩
func _test_bad_config() -> void:
	var world: Dictionary = _world()
	var registry: ReactionRegistry = _registry(world)
	registry.load_all()
	var missing: ReactionModule = registry.build(&"no_such_reaction", world["shooter"], world["bow"])
	_check("未知反应 id 返回 null 而不是崩", missing == null)
	_check("未知反应 id 记进 errors", not registry.errors.is_empty())
	_check("未知 id 不会被 can_use 误判为可用",
		not registry.can_use(world["shooter"], world["bow"], &"no_such_reaction"))


# ---------------------------------------------------------------- ⑥ 端到端
func _test_real_scenario() -> void:
	var weapons: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", weapons.load_all())
	var scenario: BattleScenario = BattleScenario.from_json(
		"res://data/maps/skirmish_3v3.json", _balance, weapons)
	_check("场景装配无错：%s" % str(scenario.errors), scenario.errors.is_empty())
	var session: BattleSession = scenario.make_session()
	var registry: ReactionRegistry = scenario.reaction_registry()
	_check("会话建立后拿到反应注册表", registry != null)
	_check("反应注册没有引入装配错误：%s" % str(scenario.errors), scenario.errors.is_empty())
	var unit: UnitState = scenario.units[0]
	var weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)
	_check("真实单位被授予监视", registry.can_use(unit, weapon, &"overwatch"))
	_check("真实单位能建出监视模块", registry.build(&"overwatch", unit, weapon) != null)


# ---------------------------------------------------------------- 辅助
func _registry(world: Dictionary) -> ReactionRegistry:
	var registry: ReactionRegistry = ReactionRegistry.new()
	registry.setup(world["grid"], _balance, Rng.new(11), _lookup(world))
	return registry


func _lookup(world: Dictionary) -> Callable:
	return func(unit_id: int) -> UnitState:
		for unit: UnitState in world["units"]:
			if unit.unit_id == unit_id:
				return unit
		return null


func _world() -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 8))
	for y: int in 8:
		for x: int in 12:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	var shooter: UnitState = _unit(1, UnitState.Side.PLAYER, 40, true)
	var plain: UnitState = _unit(2, UnitState.Side.ENEMY, 40, false)
	grid.place_unit(1, Vector2i(2, 2))
	grid.place_unit(2, Vector2i(6, 2))
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	return {
		"grid": grid,
		"shooter": shooter,
		"plain": plain,
		"units": [shooter, plain],
		"bow": weapons.create_state("bow_01"),
	}


func _unit(p_id: int, p_side: int, p_hp: int, with_reactions: bool) -> UnitState:
	var config: Dictionary = {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.9, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	}
	if with_reactions:
		config["reactions"] = ["overwatch"]
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, config)
	unit.begin_turn(2)
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
