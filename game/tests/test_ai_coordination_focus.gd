extends SceneTree
## P3：协调器集火目标选择语义（从旧 AiSquadPlanner 等价迁移，不降级）。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const Cons = preload("res://scripts/core/ai/ai_tactical_considerations.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


class FakeScenario extends RefCounted:
    var units: Array = []
    var weapons: Dictionary = {}
    func tactical_of(_unit_id: int) -> Dictionary:
        return {"values": {}, "sources": {}}
    func main_weapon_of(unit_id: int) -> WeaponState:
        return weapons.get(unit_id, null) as WeaponState
    func side_weapon_of(_unit_id: int) -> WeaponState:
        return null
    func character_skills_of(_unit_id: int) -> Array:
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


func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
    var unit: UnitState = UnitState.new()
    unit.setup(p_id, p_side, {
        "level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.95, "STRIKE": 0.60, "SPEED": 5},
        "level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
    })
    unit.begin_turn(2)
    return unit


func _grid(size: Vector2i = Vector2i(22, 12)) -> GridState:
    var grid: GridState = GridState.new()
    grid.set_grid_size(size)
    return grid


func _scenario(shooter_cell: Vector2i, enemies: Array, weapon_id: String) -> Dictionary:
    var grid: GridState = _grid()
    var shooter: UnitState = _unit(1, 0, 90)
    grid.place_unit(1, shooter_cell)
    var sc: FakeScenario = FakeScenario.new()
    sc.units.append(shooter)
    sc.weapons[1] = _registry.create_state(weapon_id)
    var cells: Array = []
    for raw: Variant in enemies:
        var item: Dictionary = raw as Dictionary
        var unit: UnitState = item["unit"] as UnitState
        var cell: Vector2i = item["cell"] as Vector2i
        grid.place_unit(unit.unit_id, cell)
        sc.units.append(unit)
        cells.append(cell)
    return {"sc": sc, "grid": grid, "shooter": shooter}


func _run() -> void:
    print("=== P3 协调器集火选择语义 ===")
    _balance = CombatBalance.load_from()
    _registry = WeaponRegistry.new()
    _check("武器表加载", _registry.load_all())

    # 1) 能打死优先，且最省过量伤害
    var items: Array = [{"unit": _unit(11, 1, 3), "cell": Vector2i(10, 5)},
        {"unit": _unit(12, 1, 40), "cell": Vector2i(12, 5)}]
    var made: Dictionary = _scenario(Vector2i(2, 5), items, "sniper_01")
    var focus: Dictionary = Coord.focus_target(made["sc"], made["grid"], 0, [made["shooter"]], {}, _balance)
    _check("能一击打死时选残血（focus=u%d/%s）" % [int(focus["target_id"]), str(focus["reason"])],
        int(focus["target_id"]) == 11 and str(focus["reason"]) == "kill_now")

    # 2) 都打不死选有效血量最低
    items = [{"unit": _unit(11, 1, 30), "cell": Vector2i(10, 5)},
        {"unit": _unit(12, 1, 80), "cell": Vector2i(12, 5)}]
    made = _scenario(Vector2i(2, 5), items, "bow_01")
    focus = Coord.focus_target(made["sc"], made["grid"], 0, [made["shooter"]], {}, _balance)
    _check("都打不死时选有效血量最低（focus=u%d/%s）" % [int(focus["target_id"]), str(focus["reason"])],
        int(focus["target_id"]) == 11 and str(focus["reason"]) == "weakest")

    # 3) 打不到（墙挡 LoS）的残血不参与
    items = [{"unit": _unit(11, 1, 1), "cell": Vector2i(2, 9)},
        {"unit": _unit(12, 1, 40), "cell": Vector2i(10, 5)}]
    made = _scenario(Vector2i(2, 5), items, "sniper_01")
    var g: GridState = made["grid"]
    for x: int in range(0, 22):
        if x != 10:
            g.set_cell_kind(Vector2i(x, 7), CellKind.Type.IMPASSABLE_COVER)
    focus = Coord.focus_target(made["sc"], g, 0, [made["shooter"]], {}, _balance)
    _check("打不到的残血不参与集火（focus=u%d）" % int(focus["target_id"]), int(focus["target_id"]) == 12)

    # 4) 确定性：更近优先，再 unit_id 升序，与输入顺序无关
    var a: UnitState = _unit(21, 1, 40)
    var b: UnitState = _unit(22, 1, 40)
    items = [{"unit": a, "cell": Vector2i(8, 4)}, {"unit": b, "cell": Vector2i(8, 6)}]
    made = _scenario(Vector2i(2, 5), items, "sniper_01")
    var f1: Dictionary = Coord.focus_target(made["sc"], made["grid"], 0, [made["shooter"]], {}, _balance)
    var made_rev: Dictionary = _scenario(Vector2i(2, 5), [{"unit": b, "cell": Vector2i(8, 6)}, {"unit": a, "cell": Vector2i(8, 4)}], "sniper_01")
    var f2: Dictionary = Coord.focus_target(made_rev["sc"], made_rev["grid"], 0, [made_rev["shooter"]], {}, _balance)
    _check("同分时更近的优先（focus=u%d）" % int(f1["target_id"]), int(f1["target_id"]) == 21)
    _check("与输入顺序无关（确定性）：%d == %d" % [int(f1["target_id"]), int(f2["target_id"])],
        int(f1["target_id"]) == int(f2["target_id"]))

    # 5) 角色/原语/指令的 target_bonuses 保持集火加分（纯函数层）
    var cons: Array = [{"unit": _unit(11, 1, 3), "cell": Vector2i(10, 5)},
        {"unit": _unit(12, 1, 60), "cell": Vector2i(10, 9)}]
    made = _scenario(Vector2i(2, 5), cons, "sniper_01")
    var enemy_near: UnitState = (cons[0] as Dictionary)["unit"] as UnitState
    var enemy_far: UnitState = (cons[1] as Dictionary)["unit"] as UnitState
    var tac: Dictionary = {"tags": ["ranged"], "role_fit": {"fire_support": 1.0},
        "behaviors": {"prefer_band": [0.35, 0.95], "charge_pull": 0.0, "flank_affinity": 0.0,
            "anchor_affinity": 0.0, "self_preservation": 0.3, "protect_priority": 0.0}, "threat_priority": 0.5}
    var ctx: AiEvalContext = AiEvalContext.make(made["shooter"], Vector2i(2, 5), made["sc"].main_weapon_of(1),
        [enemy_near, enemy_far], made["grid"], Callable(made["grid"], "cell_kind_at"), _balance,
        AiWeights.load_from(), null, {}, null, [made["shooter"]], tac,
        {"focus_target_id": 11}, "fire_support", "FOCUS", {"FocusFire": 1.0}, made["sc"])
    var b_near: Dictionary = Cons.target_bonuses(ctx, enemy_near, [])
    var b_far: Dictionary = Cons.target_bonuses(ctx, enemy_far, [])
    _check("命中集火目标才加 focus 分（命中 %.1f / 未命中 %.1f）" % [float(b_near["focus"]), float(b_far["focus"])],
        float(b_near["focus"]) > 0.0 and is_equal_approx(float(b_far["focus"]), 0.0))

    print("")
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
