extends SceneTree
## P3：角色分配 / 协调器计划 / 数据迁移契约。

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")
const TacticalState = preload("res://scripts/core/ai/ai_tactical_state.gd")

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry


class FakeScenario extends RefCounted:
    var units: Array = []
    var tactical: Dictionary = {}
    var weapons: Dictionary = {}
    var ai_state: AiTacticalState = null
    var errors: Array = []

    func tactical_of(unit_id: int) -> Dictionary:
        return {"values": (tactical.get(unit_id, {}) as Dictionary).duplicate(true), "sources": {}}

    func main_weapon_of(unit_id: int) -> WeaponState:
        return weapons.get(unit_id, null) as WeaponState

    func side_weapon_of(_unit_id: int) -> WeaponState:
        return null

    func character_skills_of(_unit_id: int) -> Array:
        return []

    func has_errors() -> bool:
        return not errors.is_empty()


func _initialize() -> void:
    _run.call_deferred()


func _check(label: String, ok: bool) -> void:
    _checks += 1
    if ok:
        print("  OK   " + label)
    else:
        _failures += 1
        print("  [FAIL] " + label)


func _unit(p_id: int, p_side: int, weapon_id: String = "fatui_rifle") -> UnitState:
    var unit: UnitState = UnitState.new()
    unit.setup(p_id, p_side, {
        "level1": {"HP": 60, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.8, "STRIKE": 0.5, "SPEED": 5},
        "level2": {"DEF": 2, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
    })
    unit.begin_turn(2)
    return unit


func _tactical(fits: Dictionary, tags: Array = [], band: Array = [0.35, 0.95]) -> Dictionary:
    return {"tags": tags, "role_fit": fits, "behaviors": {"prefer_band": band, "charge_pull": 0.0,
        "flank_affinity": float(fits.get("flanker", 0.0)), "anchor_affinity": float(fits.get("anchor", 0.0)),
        "self_preservation": 0.3, "protect_priority": float(fits.get("protector", 0.0))},
        "threat_priority": 0.5}


func _scenario(ids: Array, tactical: Dictionary, flags: Dictionary = {}) -> FakeScenario:
    var sc: FakeScenario = FakeScenario.new()
    sc.ai_state = TacticalState.new()
    var grid: GridState = GridState.new()
    grid.set_grid_size(Vector2i(24, 12))
    var x: int = 1
    for uid: int in ids:
        var side: int = int(flags.get(str(uid) + ":side", UnitState.Side.PLAYER))
        var unit: UnitState = _unit(uid, side)
        if bool(flags.get(str(uid) + ":idle", false)):
            unit.set_scripted_idle(true)
        sc.units.append(unit)
        sc.tactical[uid] = tactical.get(uid, {}) as Dictionary
        sc.weapons[uid] = _registry.create_state("fatui_rifle")
        grid.place_unit(uid, Vector2i(x, 1))
        x += 2
    sc.set_meta("grid", grid)
    return sc


func _grid_of(sc: FakeScenario) -> GridState:
    return sc.get_meta("grid") as GridState


func _run() -> void:
    print("=== P3 角色分配 / 协调器计划 / 数据迁移契约 ===")
    _registry = WeaponRegistry.new()
    _check("武器表加载", _registry.load_all())

    # 数据迁移：所有 side_hint=enemy 的单位都带 tactical
    var missing: Array = []
    var enemy_count: int = 0
    for file_name: String in DirAccess.get_files_at("res://data/units"):
        if not file_name.ends_with(".json"):
            continue
        var path: String = "res://data/units/" + file_name
        var f: FileAccess = FileAccess.open(path, FileAccess.READ)
        if f == null:
            continue
        var parsed: Variant = JSON.parse_string(f.get_as_text())
        f.close()
        if not (parsed is Dictionary):
            continue
        var j: Dictionary = parsed as Dictionary
        if str(j.get("side_hint", "")) == "enemy" or str(j.get("rank", "")) == "BOSS":
            enemy_count += 1
            var tac: Variant = j.get("tactical", null)
            if not (tac is Dictionary) or (tac as Dictionary).is_empty():
                missing.append(file_name)
    _check("全部敌方单位（%d 个）已迁移 tactical 块（缺失：%s）" % [enemy_count, str(missing)], enemy_count >= 15 and missing.is_empty())
    var cv_errors: Array[String] = ContentValidator.validate_all()
    if not cv_errors.is_empty():
        print("    ContentValidator errors: " + str(cv_errors.slice(0, 4)))
    _check("ContentValidator.validate_all() 0 错误", cv_errors.is_empty())

    # 同一兵种在不同指令/编队下角色不同
    var tac: Dictionary = {
        1: _tactical({"fire_support": 0.8, "anchor": 0.5}),
        2: _tactical({"fire_support": 0.7, "flanker": 0.7, "anchor": 0.4}),
        3: _tactical({"vanguard": 0.9, "flanker": 0.5, "protector": 0.4}),
    }
    var sc_flank: FakeScenario = _scenario([1, 2, 3], tac, {"1:side": 0, "2:side": 0, "3:side": 0})
    var plan_flank: Dictionary = Coord.ensure_plan(sc_flank, _grid_of(sc_flank), 0, 1, null, [], "FLANK")
    var sc_hold: FakeScenario = _scenario([1, 2, 3], tac, {"1:side": 0, "2:side": 0, "3:side": 0})
    var plan_hold: Dictionary = Coord.ensure_plan(sc_hold, _grid_of(sc_hold), 0, 1, null, [], "HOLD")
    var r2_flank: String = Coord.role_id_of(plan_flank, 2)
    var r2_hold: String = Coord.role_id_of(plan_hold, 2)
    _check("同一单位跨编队角色可不同（u2 FLANK=%s / HOLD=%s）" % [r2_flank, r2_hold],
        r2_flank == "flanker" and r2_hold == "anchor" and r2_flank != r2_hold)
    _check("指令写入计划（FLANK / HOLD）", str(plan_flank.get("directive", "")) == "FLANK" and str(plan_hold.get("directive", "")) == "HOLD")
    _check("协调器写入 ai_state.squad_plan", sc_flank.ai_state.squad_plan_of(0).get("sync_signature", "") == plan_flank.get("sync_signature", ""))

    # 确定性：输入顺序不同结果一致（sync_signature 与 roles）
    var ids_rev: Array = [3, 2, 1]
    var sc_rev: FakeScenario = _scenario(ids_rev, tac, {"1:side": 0, "2:side": 0, "3:side": 0})
    var plan_rev: Dictionary = Coord.ensure_plan(sc_rev, _grid_of(sc_rev), 0, 1, null, [], "FLANK")
    _check("角色分配与输入顺序无关（确定性）", JSON.stringify(plan_flank.get("roles", {})) == JSON.stringify(plan_rev.get("roles", {}))
        and str(plan_flank.get("sync_signature", "")) == str(plan_rev.get("sync_signature", "")))
    var cached: Dictionary = Coord.ensure_plan(sc_flank, _grid_of(sc_flank), 0, 1, null, [], "FLANK")
    _check("同 round 相同签名复用已存计划", JSON.stringify(cached) == JSON.stringify(plan_flank))

    # 高价值单位存在 -> 自动补 protector 槽位并产出保护目标
    var tac_hvt: Dictionary = {
        1: _tactical({"fire_support": 0.2, "artillery": 1.0}, ["fragile_high_value"]),
        2: _tactical({"anchor": 0.8, "protector": 0.6}),
        3: _tactical({"protector": 0.9, "anchor": 0.6}),
        4: _tactical({"fire_support": 0.8, "protector": 0.5}),
        5: _tactical({"vanguard": 0.9, "protector": 0.4}),
    }
    var sc_hvt: FakeScenario = _scenario([1, 2, 3, 4, 5], tac_hvt, {"1:side": 0, "2:side": 0, "3:side": 0, "4:side": 0, "5:side": 0})
    var plan_hvt: Dictionary = Coord.ensure_plan(sc_hvt, _grid_of(sc_hvt), 0, 1, null, [], "PUSH")
    var has_protector: bool = false
    for uid: Variant in (plan_hvt.get("roles", {}) as Dictionary).keys():
        if str((plan_hvt.get("roles", {}) as Dictionary)[uid]) == "protector":
            has_protector = true
        if str(uid) == "1":
            # u1 是 HVT 但仍按角色分配合法（不搞单位特例）
            pass
    _check("高价值存活时指令槽位自动补 protector 并分配", has_protector and int((plan_hvt.get("slot_demands", {}) as Dictionary).get("protector", 0)) >= 1)
    _check("保护目标黑板包含 fragile 单位 u1", (plan_hvt.get("protect_target_ids", []) as Array).has(1))
    _check("锚点黑板为 anchor 角色记录格位", not (plan_hvt.get("anchor_cells", {}) as Dictionary).is_empty())

    # scripted_idle 不参与角色分配
    var sc_idle: FakeScenario = _scenario([1, 2, 3], tac, {"1:side": 0, "2:side": 0, "3:side": 0, "3:idle": true})
    var plan_idle: Dictionary = Coord.ensure_plan(sc_idle, _grid_of(sc_idle), 0, 1, null, [], "FLANK")
    _check("scripted_idle 单位不进入角色分配", not (plan_idle.get("roles", {}) as Dictionary).has(3) and not (plan_idle.get("roles", {}) as Dictionary).has("3"))
    _check("scripted_idle 剔除后小队计数正确", int((plan_idle.get("context", {}) as Dictionary).get("squad_count", 0)) == 2)

    # 集火目标确定性：同一输入两次一致，目标为存活敌方
    var tac_focus: Dictionary = {
        1: _tactical({"fire_support": 0.8}),
        2: _tactical({"vanguard": 0.9}),
        10: _tactical({"fire_support": 0.5}),
        11: _tactical({"fire_support": 0.5}),
    }
    var sc_f: FakeScenario = _scenario([1, 2, 10, 11], tac_focus, {"1:side": 0, "2:side": 0, "10:side": 1, "11:side": 1})
    var p1: Dictionary = Coord.ensure_plan(sc_f, _grid_of(sc_f), 0, 1, null, [], "FOCUS")
    var p2: Dictionary = Coord.ensure_plan(sc_f, _grid_of(sc_f), 0, 1, null, [], "FOCUS")
    _check("集火目标存在且确定性（u%d/%s）" % [int(p1.get("focus_target_id", -1)), str(p1.get("focus_reason", ""))],
        int(p1.get("focus_target_id", -1)) >= 10 and int(p1.get("focus_target_id", -1)) == int(p2.get("focus_target_id", -1)))
    _check("集火目标来自敌方且非我方", not (p1.get("roles", {}) as Dictionary).has(int(p1.get("focus_target_id", -1))))

    print("")
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
