extends SceneTree
## P3：不同 tactical 数据/角色/指令下的可观测站位差异与协同原语纯函数契约。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const Cons = preload("res://scripts/core/ai/ai_tactical_considerations.gd")

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry
var _weights: AiWeights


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


func _unit(p_id: int, p_side: int, hp: int = 60) -> UnitState:
    var unit: UnitState = UnitState.new()
    unit.setup(p_id, p_side, {
        "level1": {"HP": hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.8, "STRIKE": 0.5, "SPEED": 6},
        "level2": {"DEF": 2, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
    })
    unit.begin_turn(2)
    return unit


func _tactical_of_unit(file_id: String) -> Dictionary:
    var raw: String = FileAccess.get_file_as_string("res://data/units/" + file_id + ".json")
    var parsed: Variant = JSON.parse_string(raw)
    if parsed is Dictionary:
        return ((parsed as Dictionary).get("tactical", {}) as Dictionary).duplicate(true)
    return {}


func _ctx(actor: UnitState, cell: Vector2i, weapon_id: String, target: UnitState, target_cell: Vector2i,
        tactical: Dictionary, role_id: String, primitives: Dictionary, directive: String = "",
        intent_mult: Dictionary = {}, plan: Dictionary = {}) -> Ctx:
    var grid: GridState = GridState.new()
    grid.set_grid_size(Vector2i(32, 12))
    grid.place_unit(actor.unit_id, cell)
    grid.place_unit(target.unit_id, target_cell)
    var c: Ctx = Ctx.new()
    c.actor = actor
    c.actor_cell = cell
    c.weapon = _registry.create_state(weapon_id)
    c.targets = [target]
    c.allies = [actor]
    c.grid = grid
    c.cell_kind_of = Callable(grid, "cell_kind_at")
    c.balance = CombatBalance.load_from()
    c.weights = _weights
    c.tactical = tactical
    c.role_id = role_id
    c.primitives = primitives
    c.directive = directive
    c.intent_mult = intent_mult
    c.squad_plan = plan
    return c


func _run() -> void:
    print("=== P3 tactical 风格差异与协同原语契约 ===")
    _registry = WeaponRegistry.new()
    _check("武器表加载", _registry.load_all())
    _weights = AiWeights.load_from()
    _check("权重包含 P3 协同权重", _weights.screen_bonus > 0.0 and _weights.anchor_bonus > 0.0
        and _weights.crossfire_bonus > 0.0 and _weights.focus_bonus > 0.0)

    # 1) 线列军（远程射程带）vs 哈士奇（近战冲锋）
    var line_tac: Dictionary = _tactical_of_unit("fatui_line_infantry")
    var husky_tac: Dictionary = _tactical_of_unit("fatui_husky")
    var line: UnitState = _unit(101, 0)
    var husky: UnitState = _unit(102, 0)
    var enemy: UnitState = _unit(900, 1)
    var line_ctx: Ctx = _ctx(line, Vector2i(1, 5), "fatui_rifle", enemy, Vector2i(13, 5), line_tac,
        "fire_support", {"FocusFire": 1.0}, "FOCUS")
    var reach: int = line_ctx.weapon.definition.max_range
    var edge_cell: Vector2i = Vector2i(13 - reach + 1, 5)
    var close_cell: Vector2i = Vector2i(12, 5)
    var far_cell: Vector2i = Vector2i(1, 5)
    _check("线列军远程：射程带外沿（%d 格）站位分高于贴脸" % reach,
        Cons.band_value(line_ctx, edge_cell) > Cons.band_value(line_ctx, close_cell))
    _check("线列军远程：超出射程（%d 格）被扣分" % BoardMetrics.chebyshev(far_cell, Vector2i(13, 5)),
        Cons.band_value(line_ctx, edge_cell) > Cons.band_value(line_ctx, far_cell))
    var husky_ctx: Ctx = _ctx(husky, Vector2i(1, 5), "longsword", enemy, Vector2i(8, 5), husky_tac,
        "vanguard", {"Charge": 1.0, "FocusFire": 1.0, "CoverShare": 1.0})
    _check("哈士奇近战：贴脸站位分高于远处（charge_pull 驱动）",
        Cons.band_value(husky_ctx, Vector2i(7, 5)) > Cons.band_value(husky_ctx, Vector2i(2, 5)))

    # 2) 炮兵：高自保/风筝应更远离敌人（profile flee_distance 生效）
    var art_tac: Dictionary = _tactical_of_unit("fatui_blizzard_artillery")
    var art: UnitState = _unit(103, 0)
    var art_weights: AiWeights = AiWeights.load_from()
    art_weights.flee_distance = 8
    art_weights.flee_per_tile = 3.0
    var art_ctx: Ctx = _ctx(art, Vector2i(2, 5), "fatui_rifle", enemy, Vector2i(20, 5), art_tac,
        "artillery", {"Kite": 1.0, "SelfPreserve": 1.0, "FocusFire": 1.0, "Deny": 1.0})
    art_ctx.weights = art_weights
    _check("炮兵：远处（9 格）分高于贴脸（1 格）",
        Cons.band_value(art_ctx, Vector2i(11, 5)) > Cons.band_value(art_ctx, Vector2i(19, 5)))

    # 3) 纵火狂/锚点：anchor_value 偏好锚点与原地并惩罚移动
    var arson_tac: Dictionary = _tactical_of_unit("fatui_7thguard_arsonist")
    var arson: UnitState = _unit(104, 0)
    var anchor_plan: Dictionary = {"anchor_cells": {104: [5, 5]}}
    var arson_ctx: Ctx = _ctx(arson, Vector2i(5, 5), "fatui_rifle", enemy, Vector2i(15, 5), arson_tac,
        "anchor", {"Anchor": 1.0, "Deny": 1.0, "CoverShare": 1.0, "FocusFire": 1.0}, "HOLD", {}, anchor_plan)
    _check("纵火狂/锚点：锚点格（原地）获得 Anchor 加成",
        Cons.anchor_value(arson_ctx, Vector2i(5, 5), 0) > Cons.anchor_value(arson_ctx, Vector2i(9, 5), 3))
    _check("HOLD 指令 guard 乘数 > PUSH（锚点行为更保守）",
        float(Coord.multipliers_of_plan({"weight_mul": {"guard": 1.5}})["guard"]) > 1.0)

    # 4) 塔卫：高冲锋/侧翼，邻近与侧后站位优先
    var tower_tac: Dictionary = _tactical_of_unit("fatui_towerguard")
    var tower: UnitState = _unit(105, 0)
    var tower_ctx: Ctx = _ctx(tower, Vector2i(5, 5), "fatui_rifle", enemy, Vector2i(10, 5), tower_tac,
        "flanker", {"Flank": 1.0, "Charge": 1.0, "FocusFire": 1.0, "CoverShare": 1.0}, "FLANK",
        {}, {"flank_target_id": 900})
    _check("塔卫：贴脸站位分高于远离（charge_pull≥0.65 以近身接触为上限）",
        Cons.band_value(tower_ctx, Vector2i(9, 5)) > Cons.band_value(tower_ctx, Vector2i(6, 5)))
    _check("塔卫：侧后相邻格获得 Flank 加成（相对原点方向不同）",
        Cons.flank_value(tower_ctx, Vector2i(10, 4)) > Cons.flank_value(tower_ctx, Vector2i(8, 5)))

    # 5) 原语纯函数：Screen / CoverShare / Crossfire / FocusFire / Protect 目标加分
    var hvt: UnitState = _unit(106, 0)
    var protector: UnitState = _unit(107, 0)
    var threat: UnitState = _unit(901, 1)
    var scr_ctx: Ctx = _ctx(protector, Vector2i(2, 5), "fatui_rifle", threat, Vector2i(8, 5),
        _tactical_of_unit("fatui_line_infantry"), "protector", {"Screen": 1.0, "Protect": 1.0, "FocusFire": 1.0},
        "ESCORT", {}, {"focus_target_id": 901, "protect_target_ids": [106]})
    scr_ctx.grid.place_unit(106, Vector2i(4, 5))
    hvt.set_meta("cell", Vector2i(4, 5))
    scr_ctx.allies = [protector, hvt]
    var protect_units: Array = [hvt]
    _check("Screen：护卫站在 HVT 与威胁之间获得加分（%s vs %s）" % [
        str(Vector2i(5, 5)), str(Vector2i(1, 5))],
        Cons.screen_value(scr_ctx, Vector2i(5, 5), protect_units) > Cons.screen_value(scr_ctx, Vector2i(1, 5), protect_units))
    var crowd_ctx: Ctx = _ctx(protector, Vector2i(2, 5), "fatui_rifle", threat, Vector2i(8, 5),
        _tactical_of_unit("fatui_line_infantry"), "fire_support", {"CoverShare": 1.0})
    crowd_ctx.grid.place_unit(106, Vector2i(3, 5))
    crowd_ctx.allies = [protector, hvt]
    _check("CoverShare：贴近队友的格位被扣分", Cons.cover_share_value(crowd_ctx, Vector2i(3, 4)) < 0.0
        and is_equal_approx(Cons.cover_share_value(crowd_ctx, Vector2i(7, 5)), 0.0))
    var cf_ctx: Ctx = _ctx(protector, Vector2i(2, 5), "fatui_rifle", threat, Vector2i(8, 5),
        _tactical_of_unit("fatui_line_infantry"), "fire_support", {"Crossfire": 1.0})
    cf_ctx.grid.place_unit(106, Vector2i(12, 5))
    cf_ctx.allies = [protector, hvt]
    _check("Crossfire：对侧夹击格获得加成，同侧为 0",
        Cons.crossfire_value(cf_ctx, Vector2i(3, 5), threat) > 0.0
        and is_equal_approx(Cons.crossfire_value(cf_ctx, Vector2i(12, 4), threat), 0.0))
    var bonuses: Dictionary = Cons.target_bonuses(scr_ctx, threat, protect_units)
    _check("FocusFire/Protect：集火目标与威胁 HVT 的目标加分", float(bonuses["focus"]) > 0.0 and float(bonuses["protect"]) > 0.0)

    print("")
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
