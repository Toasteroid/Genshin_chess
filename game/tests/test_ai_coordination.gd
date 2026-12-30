extends SceneTree
## P3：小队协同契约（高价值死亡重分配、集火一致性、保护/角色协同、BOSS 边界）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const Cons = preload("res://scripts/core/ai/ai_tactical_considerations.gd")
const TacticalState = preload("res://scripts/core/ai/ai_tactical_state.gd")

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry


class FakeScenario extends RefCounted:
    var units: Array = []
    var tactical: Dictionary = {}
    var weapons: Dictionary = {}
    var ai_state: AiTacticalState = null
    func tactical_of(unit_id: int) -> Dictionary:
        return {"values": (tactical.get(unit_id, {}) as Dictionary).duplicate(true), "sources": {}}
    func main_weapon_of(unit_id: int) -> WeaponState:
        return weapons.get(unit_id, null) as WeaponState
    func side_weapon_of(_unit_id: int) -> WeaponState:
        return null
    func character_skills_of(_unit_id: int) -> Array:
        return []


class Ctx extends RefCounted:
    var actor: UnitState = null
    var actor_cell: Vector2i = Vector2i(-1, -1)
    var weapon: WeaponState = null
    var targets: Array = []
    var allies: Array = []
    var grid: GridState = null
    var cell_kind_of: Callable = Callable()
    var balance: CombatBalance = null
    var weights: AiWeights = null
    var danger = null
    var intent_mult: Dictionary = {}
    var field = null
    var tactical: Dictionary = {}
    var squad_plan: Dictionary = {}
    var role_id: String = ""
    var directive: String = ""
    var primitives: Dictionary = {}
    var scenario = null
    func protect_units() -> Array:
        return []


func _check(label: String, ok: bool) -> void:
    _checks += 1
    if ok:
        print("  OK   " + label)
    else:
        _failures += 1
        print("  [FAIL] " + label)


func _initialize() -> void:
    _run.call_deferred()


func _unit(p_id: int, p_side: int) -> UnitState:
    var unit: UnitState = UnitState.new()
    unit.setup(p_id, p_side, {
        "level1": {"HP": 60, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.8, "STRIKE": 0.5, "SPEED": 5},
        "level2": {"DEF": 2, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
    })
    unit.begin_turn(2)
    return unit


func _tac(fits: Dictionary, tags: Array = []) -> Dictionary:
    return {"tags": tags, "role_fit": fits, "behaviors": {"prefer_band": [0.35, 0.95], "charge_pull": 0.0,
        "flank_affinity": float(fits.get("flanker", 0.0)), "anchor_affinity": float(fits.get("anchor", 0.0)),
        "self_preservation": 0.3, "protect_priority": float(fits.get("protector", 0.0))}, "threat_priority": 0.5}


func _scenario(ids: Array, tactical: Dictionary, flags: Dictionary = {}) -> FakeScenario:
    var sc: FakeScenario = FakeScenario.new()
    sc.ai_state = TacticalState.new()
    var grid: GridState = GridState.new()
    grid.set_grid_size(Vector2i(24, 12))
    var x: int = 1
    for uid: int in ids:
        var unit: UnitState = _unit(uid, int(flags.get(str(uid) + ":side", 0)))
        sc.units.append(unit)
        sc.tactical[uid] = tactical.get(uid, {}) as Dictionary
        sc.weapons[uid] = _registry.create_state("fatui_rifle")
        grid.place_unit(uid, Vector2i(x, 2))
        x += 2
    sc.set_meta("grid", grid)
    return sc


func _kill(sc: FakeScenario, uid: int) -> void:
    for i: int in range(sc.units.size() - 1, -1, -1):
        if (sc.units[i] as UnitState).unit_id == uid:
            sc.units.remove_at(i)
    (_grid_of(sc) as GridState).remove_unit(uid)


func _grid_of(sc: FakeScenario) -> GridState:
    return sc.get_meta("grid") as GridState


func _run() -> void:
    print("=== P3 小队协同契约 ===")
    _registry = WeaponRegistry.new()
    _check("武器表加载", _registry.load_all())

    var tac: Dictionary = {
        1: _tac({"artillery": 1.0, "fire_support": 0.2}, ["ranged", "artillery", "fragile_high_value"]),
        2: _tac({"protector": 0.9, "anchor": 0.6}),
        3: _tac({"fire_support": 0.8, "anchor": 0.5}),
        4: _tac({"vanguard": 0.9, "flanker": 0.4}),
        10: _tac({"fire_support": 0.6}),
        11: _tac({"fire_support": 0.5}),
    }
    # 1) 高价值存活：ESCORT + 保护目标 + protector 槽位/角色
    var sc: FakeScenario = _scenario([1, 2, 3, 4, 10, 11], tac, {"10:side": 1, "11:side": 1})
    var plan1: Dictionary = Coord.ensure_plan(sc, _grid_of(sc), 0, 1, null, [], "")
    var roles1: Dictionary = plan1.get("roles", {}) as Dictionary
    var protectors: Array = []
    for uid: Variant in roles1.keys():
        if str(roles1[uid]) == "protector":
            protectors.append(int(uid))
    _check("高价值存活 -> ESCORT 指令（实际 %s）" % str(plan1.get("directive", "")),
        str(plan1.get("directive", "")) == "ESCORT")
    _check("保护黑板列出 high_value 单位 u1", (plan1.get("protect_target_ids", []) as Array).has(1))
    _check("ESCORT 槽位分配出 protector 角色（%s）" % str(protectors), not protectors.is_empty())
    _check("同一计划 focus_target_id 唯一且来自敌方",
        int(plan1.get("focus_target_id", -1)) == 10 or int(plan1.get("focus_target_id", -1)) == 11)
    # 2) 集火一致性：target_bonuses 只给黑板目标 focus 加分
    var actor: UnitState = sc.units[1] as UnitState  # u2 protector
    var ctx: Ctx = Ctx.new()
    ctx.actor = actor
    ctx.actor_cell = _grid_of(sc).get_cell_of(actor.unit_id)
    ctx.weapon = sc.main_weapon_of(actor.unit_id)
    ctx.targets = [sc.units[4], sc.units[5]]
    ctx.allies = sc.units.slice(0, 4)
    ctx.grid = _grid_of(sc)
    ctx.cell_kind_of = Callable(ctx.grid, "cell_kind_at")
    ctx.weights = AiWeights.load_from()
    ctx.tactical = sc.tactical_of(actor.unit_id).get("values", {}) as Dictionary
    ctx.squad_plan = plan1
    ctx.role_id = "protector"
    ctx.directive = "ESCORT"
    ctx.primitives = ((plan1.get("primitives", {}) as Dictionary).get(actor.unit_id, {}) as Dictionary)
    ctx.scenario = sc
    var focus_id: int = int(plan1.get("focus_target_id", -1))
    var focus_target: UnitState = null
    var other_target: UnitState = null
    for raw: Variant in ctx.targets:
        var u: UnitState = raw as UnitState
        if u.unit_id == focus_id:
            focus_target = u
        else:
            other_target = u
    var b_focus: Dictionary = Cons.target_bonuses(ctx, focus_target, [sc.units[0]])
    var b_other: Dictionary = Cons.target_bonuses(ctx, other_target, [sc.units[0]])
    _check("集火黑板一致：focus 目标得分 %.1f > 非目标 %.1f" % [float(b_focus["focus"]), float(b_other["focus"])],
        float(b_focus["focus"]) > float(b_other["focus"]))
    # 3) 高价值死亡 -> 保护黑板/角色/指令即时回收
    _kill(sc, 1)
    var plan2: Dictionary = Coord.ensure_plan(sc, _grid_of(sc), 0, 2, null, [], "")
    _check("HVT 死亡后 protect_target_ids 清空", (plan2.get("protect_target_ids", []) as Array).is_empty())
    _check("HVT 死亡后不再固定 ESCORT（实际 %s）" % str(plan2.get("directive", "")),
        str(plan2.get("directive", "")) != "ESCORT")
    _check("HVT 死亡后计划签名/轮次变化并重算",
        str(plan2.get("sync_signature", "")) != str(plan1.get("sync_signature", "")) and int(plan2.get("round", 0)) == 2)
    var ctx2: Ctx = ctx
    ctx2.squad_plan = plan2
    var b_focus2: Dictionary = Cons.target_bonuses(ctx2, focus_target, [sc.units[0]] if not sc.units.is_empty() else [])
    _check("HVT 死亡后 Protect 目标加分归零", is_equal_approx(float(b_focus2["protect"]), 0.0))
    # 4) HOLD 人数劣势 & 固定覆盖优先级
    var hold_ctx: Dictionary = {"enemies_visible": 1, "enemy_count": 9, "squad_count": 2, "outnumbered": true,
        "has_fragile_high_value": false, "hp_ratio": 1.0, "mission_tags": [], "squad_flankers": 0, "squad_supports": 0}
    var roles: AiRoleRegistry = AiRoleRegistry.new()
    roles.load_default()
    var dirs: AiDirectiveRegistry = AiDirectiveRegistry.new()
    dirs.load_default(roles)
    var hold_sel: Dictionary = Coord.select_directive(hold_ctx, dirs)
    _check("人数劣势触发 HOLD", str(hold_sel.get("directive", "")) == "HOLD")
    var fixed_sel: Dictionary = Coord.select_directive(hold_ctx, dirs, "FOCUS")
    _check("固定 squad_directive 覆盖规则", str(fixed_sel.get("directive", "")) == "FOCUS" and str(fixed_sel.get("source", "")) == "fixed")
    # 5) BOSS 固定循环硬边界：数据仍保留 action_cycle，协调器不写 action_cycle
    var boss_raw: String = FileAccess.get_file_as_string("res://data/units/Vesna_alter.json")
    var boss_data: Variant = JSON.parse_string(boss_raw)
    var boss_ok: bool = boss_data is Dictionary and ((boss_data as Dictionary).get("tactical", {}) as Dictionary).has("tags")
    var boss_tac: Dictionary = ((boss_data as Dictionary).get("tactical", {}) as Dictionary)
    _check("BOSS 数据保留 tactical 且不参与循环字段改写（Vesna_alter）", boss_ok and boss_tac.has("role_fit"))
    _check("BOSS 边界：角色/保护只从协调器读取，action_cycle 不在 plan 字段中",
        not plan1.has("action_cycle") and not plan2.has("action_cycle"))

    print("")
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
