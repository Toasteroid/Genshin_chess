class_name AiSquadCoordinator
extends RefCounted
## P3：小队协调器（唯一的小队指令/角色/共享黑板入口）。
## 纯读取场景/棋盘/注册表，结果写入 BattleScenario.ai_state.squad_plan（唯一持久所有者）。
## 不引用 UI；核心层文件，可读 core 类型与 systems/ai 注册表（core -> systems 方向合法）。

const RoleRegistryClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const DirectiveRegistryClass = preload("res://scripts/systems/ai/ai_directive_registry.gd")
const ROLE_ORDER: Array[String] = ["vanguard", "fire_support", "flanker", "anchor", "protector", "artillery"]
const SCHEMA_VERSION: int = 1


## 小队计划同步入口：签名没变复用既有缓存；变化时重算并写入 AiTacticalState。
## 预览与执行必须走同一入口（AiDriver.preview_inputs / submit_one）。
static func ensure_plan(scenario, grid, side: int, round_number: int, balance = null,
        mission_tags: Array = [], fixed_directive: String = "") -> Dictionary:
    if scenario == null or grid == null:
        return {}
    var roles: AiRoleRegistry = RoleRegistryClass.new()
    if not roles.load_default():
        push_error("AiSquadCoordinator: 角色注册表加载失败：%s" % str(roles.errors))
        return {}
    var directives: AiDirectiveRegistry = DirectiveRegistryClass.new()
    if not directives.load_default(roles):
        push_error("AiSquadCoordinator: 指令注册表加载失败：%s" % str(directives.errors))
        return {}
    var units: Array = squad_units_of(scenario, side)
    var ids: Array = []
    for unit: UnitState in units:
        ids.append(unit.unit_id)
    var enemy_ids: Array = []
    for raw_enemy: Variant in scenario.units:
        var enemy: UnitState = raw_enemy as UnitState
        if enemy == null or enemy.side == side or enemy.is_dead() or enemy.is_gone() or enemy.is_retreating():
            continue
        if enemy.is_scripted_idle():
            continue
        enemy_ids.append(enemy.unit_id)
    enemy_ids.sort()
    var fragile_ids: Array = fragile_ids_of(scenario, side)
    var signature: String = plan_signature(round_number, side, ids, enemy_ids, fragile_ids)
    var state = scenario.get("ai_state")
    if state != null and int(state.round) != round_number:
        state.round = round_number
    if state != null:
        var existing: Dictionary = state.squad_plan_of(side)
        if not existing.is_empty() and str(existing.get("sync_signature", "")) == signature:
            return existing
    var context: Dictionary = build_context(scenario, grid, side, mission_tags)
    var selection: Dictionary = select_directive(context, directives, fixed_directive)
    var directive_id: String = str(selection.get("directive", "PUSH"))
    var directive: Dictionary = directives.directive(directive_id)
    var assigned: Dictionary = assign_roles(units, directive, context, roles, scenario)
    var focus: Dictionary = focus_target(scenario, grid, side, units, context, balance)
    var anchor_cells: Dictionary = {}
    var roles_map: Dictionary = assigned.get("roles", {}) as Dictionary
    for unit: UnitState in units:
        if role_id_of({"roles": roles_map}, unit.unit_id) == "anchor":
            var cell: Vector2i = grid.get_cell_of(unit.unit_id)
            if cell.x >= 0 and cell.y >= 0:
                anchor_cells[unit.unit_id] = [cell.x, cell.y]
    var flank_target_id: int = int(focus.get("target_id", -1))
    var plan: Dictionary = {
        "schema_version": SCHEMA_VERSION,
        "side": side,
        "round": round_number,
        "sync_signature": signature,
        "directive": directive_id,
        "directive_display": str(directive.get("display_name", directive_id)),
        "directive_reason": str(selection.get("reason", "")),
        "directive_source": str(selection.get("source", "rule")),
        "weight_mul": (directive.get("weight_mul", {}) as Dictionary).duplicate(true),
        "slot_demands": assigned.get("slot_demands", {}) as Dictionary,
        "roles": roles_map,
        "role_reasons": assigned.get("reasons", {}) as Dictionary,
        "primitives": assigned.get("primitives", {}) as Dictionary,
        "focus_target_id": int(focus.get("target_id", -1)),
        "focus_reason": str(focus.get("reason", "none")),
        "protect_target_ids": fragile_ids.duplicate(),
        "flank_target_id": flank_target_id,
        "anchor_cells": anchor_cells,
        "context": context.duplicate(true),
    }
    if state != null:
        state.set_squad_plan(side, plan)
    return plan


static func role_id_of(plan: Dictionary, unit_id: int) -> String:
    var roles_raw: Variant = plan.get("roles", {})
    if not (roles_raw is Dictionary):
        return ""
    var roles: Dictionary = roles_raw as Dictionary
    if roles.has(unit_id):
        return str(roles[unit_id])
    if roles.has(str(unit_id)):
        return str(roles[str(unit_id)])
    return ""


static func squad_units_of(scenario, side: int) -> Array:
    var out: Array = []
    for raw: Variant in scenario.units:
        var unit: UnitState = raw as UnitState
        if unit == null or unit.side != side:
            continue
        if unit.is_dead() or unit.is_gone() or unit.is_retreating():
            continue
        if unit.is_scripted_idle():
            continue
        var weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)
        if weapon == null and scenario.character_skills_of(unit.unit_id).is_empty():
            continue
        out.append(unit)
    out.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
    return out


static func tactical_values_of(scenario, unit_id: int) -> Dictionary:
    if scenario == null or not scenario.has_method("tactical_of"):
        return {}
    var data: Dictionary = scenario.tactical_of(unit_id)
    var raw: Variant = data.get("values", {})
    return raw as Dictionary if raw is Dictionary else {}


static func role_fit_of(scenario, unit: UnitState, role_id: String) -> float:
    var values: Dictionary = tactical_values_of(scenario, unit.unit_id)
    var fits: Variant = values.get("role_fit", {})
    if not (fits is Dictionary):
        return 0.0
    var raw: Variant = (fits as Dictionary).get(role_id, (fits as Dictionary).get("role." + role_id, 0.0))
    return clampf(float(raw), 0.0, 1.0) if raw != null else 0.0


static func behavior_of(scenario, unit: UnitState, key: String) -> float:
    var values: Dictionary = tactical_values_of(scenario, unit.unit_id)
    var behaviors: Variant = values.get("behaviors", {})
    if behaviors is Dictionary:
        return float((behaviors as Dictionary).get(key, 0.0))
    return 0.0


static func tags_of(scenario, unit_id: int) -> Array:
    var values: Dictionary = tactical_values_of(scenario, unit_id)
    var raw: Variant = values.get("tags", [])
    return raw as Array if raw is Array else []


static func fragile_ids_of(scenario, side: int) -> Array:
    var out: Array = []
    for raw: Variant in scenario.units:
        var unit: UnitState = raw as UnitState
        if unit == null or unit.side != side or unit.is_dead() or unit.is_gone() or unit.is_retreating():
            continue
        if tags_of(scenario, unit.unit_id).has("fragile_high_value"):
            out.append(unit.unit_id)
    out.sort()
    return out


static func build_context(scenario, grid, side: int, mission_tags: Array = []) -> Dictionary:
    var cells = []
    var squad: Array = squad_units_of(scenario, side)
    var enemies: Array = []
    var total_hp: float = 0.0
    var total_max_hp: float = 0.0
    var fragile: Array = []
    var flankers: int = 0
    var supports: int = 0
    for unit: UnitState in squad:
        var c: Vector2i = grid.get_cell_of(unit.unit_id)
        if c.x >= 0:
            cells.append({"cell": c, "unit": unit, "weapon": scenario.main_weapon_of(unit.unit_id)})
        total_hp += float(unit.get_hp())
        total_max_hp += float(maxi(1, unit.get_max_hp()))
        if tags_of(scenario, unit.unit_id).has("fragile_high_value"):
            fragile.append(unit.unit_id)
        if role_fit_of(scenario, unit, "flanker") >= 0.5:
            flankers += 1
        if role_fit_of(scenario, unit, "fire_support") >= 0.5:
            supports += 1
    for raw: Variant in scenario.units:
        var unit: UnitState = raw as UnitState
        if unit == null or unit.side == side or unit.is_dead() or unit.is_gone() or unit.is_retreating():
            continue
        if unit.is_scripted_idle():
            continue
        enemies.append(unit)
    var max_reach: int = 1
    for entry_weapon: Dictionary in cells:
        var w: WeaponState = entry_weapon["weapon"] as WeaponState
        if w != null and w.definition != null:
            max_reach = maxi(max_reach, maxi(1, w.definition.max_range))
    var visible: int = 0
    for enemy: UnitState in enemies:
        var ec: Vector2i = grid.get_cell_of(enemy.unit_id)
        if ec.x < 0:
            continue
        for entry_cell: Dictionary in cells:
            var sc: Vector2i = entry_cell["cell"] as Vector2i
            if BoardMetrics.chebyshev(sc, ec) <= max_reach:
                visible += 1
                break
    var hp_ratio: float = 1.0 if total_max_hp <= 0.0 else clampf(total_hp / total_max_hp, 0.0, 1.0)
    fragile.sort()
    return {
        "squad_count": squad.size(),
        "enemy_count": enemies.size(),
        "enemies_visible": visible,
        "outnumbered": enemies.size() > squad.size(),
        "has_fragile_high_value": not fragile.is_empty(),
        "hp_ratio": hp_ratio,
        "mission_tags": mission_tags.duplicate(),
        "squad_flankers": flankers,
        "squad_supports": supports,
        "fragile_ids": fragile,
    }


static func plan_signature(round_number: int, side: int, squad_ids: Array, enemy_ids: Array, fragile_ids: Array) -> String:
    var ids: Array = squad_ids.duplicate()
    ids.sort()
    var eids: Array = enemy_ids.duplicate()
    eids.sort()
    var fids: Array = fragile_ids.duplicate()
    fids.sort()
    var ctx: HashingContext = HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    var text: String = "round=%d|side=%d|squad=%s|enemies=%s|fragile=%s" % [round_number, side, str(ids), str(eids), str(fids)]
    ctx.update(text.to_utf8_buffer())
    return ctx.finish().hex_encode()


static func condition_matches(when: Dictionary, context: Dictionary) -> bool:
    for key: Variant in when.keys():
        var cond: String = str(key)
        var raw: Variant = when[key]
        match cond:
            "enemies_visible_min":
                if int(context.get("enemies_visible", 0)) < int(raw):
                    return false
            "outnumbered":
                if bool(context.get("outnumbered", false)) != bool(raw):
                    return false
            "has_fragile_high_value":
                if bool(context.get("has_fragile_high_value", false)) != bool(raw):
                    return false
            "hp_ratio_below":
                if float(context.get("hp_ratio", 1.0)) >= float(raw):
                    return false
            "mission_tags_any":
                var tags: Array = context.get("mission_tags", []) as Array
                var matched: bool = false
                for tag: Variant in (raw as Array):
                    if tags.has(str(tag)):
                        matched = true
                        break
                if not matched:
                    return false
            "squad_flankers_min":
                if int(context.get("squad_flankers", 0)) < int(raw):
                    return false
            "squad_supports_min":
                if int(context.get("squad_supports", 0)) < int(raw):
                    return false
            _:
                return false
    return true


static func select_directive(context: Dictionary, directives: AiDirectiveRegistry, fixed_directive: String = "") -> Dictionary:
    if not fixed_directive.is_empty() and directives.has_directive(fixed_directive):
        return {"directive": fixed_directive, "reason": "fixed_override", "source": "fixed"}
    var candidates: Array = []
    for did: String in directives.directive_ids():
        var entry: Dictionary = directives.directive(did)
        var rules: Array = entry.get("rules", []) as Array
        for rule: Variant in rules:
            if rule is Dictionary:
                var r: Dictionary = rule as Dictionary
                var when: Variant = r.get("when", {})
                if when is Dictionary and condition_matches(when as Dictionary, context):
                    candidates.append({"directive": did, "priority": int(r.get("priority", 0)),
                        "reason": "rule:" + str(when), "index": candidates.size()})
    if candidates.is_empty():
        return {"directive": "PUSH", "reason": "fallback", "source": "fallback"}
    candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
        if int(a["priority"]) != int(b["priority"]):
            return int(a["priority"]) > int(b["priority"])
        return int(a["index"]) < int(b["index"]))
    var best: Dictionary = candidates[0] as Dictionary
    return {"directive": str(best["directive"]), "reason": str(best["reason"]), "source": "rule"}


static func _affinity_bonus(scenario, unit: UnitState, role_id: String) -> float:
    match role_id:
        "vanguard":
            return behavior_of(scenario, unit, "charge_pull")
        "flanker":
            return behavior_of(scenario, unit, "flank_affinity")
        "anchor":
            return behavior_of(scenario, unit, "anchor_affinity")
        "artillery":
            return behavior_of(scenario, unit, "self_preservation")
        "protector":
            return behavior_of(scenario, unit, "protect_priority")
        _:
            return 0.0


static func assign_roles(units: Array, directive: Dictionary, context: Dictionary, roles: AiRoleRegistry, scenario) -> Dictionary:
    var raw_demands: Variant = directive.get("slot_demands", {})
    var demands: Dictionary = {}
    if raw_demands is Dictionary:
        for role_id: Variant in (raw_demands as Dictionary).keys():
            var count: int = int((raw_demands as Dictionary)[role_id])
            if count > 0:
                demands[str(role_id)] = count
    if bool(context.get("has_fragile_high_value", false)) and int(demands.get("protector", 0)) <= 0:
        demands["protector"] = 1
    var unassigned: Array = units.duplicate()
    var roles_map: Dictionary = {}
    var reasons: Dictionary = {}
    var primitives_map: Dictionary = {}
    for role_id: String in ROLE_ORDER:
        var count: int = int(demands.get(role_id, 0))
        for _slot: int in count:
            if unassigned.is_empty():
                break
            var best_idx: int = -1
            var best_score: float = -1.0
            var best_fit: float = -1.0
            for i: int in unassigned.size():
                var unit: UnitState = unassigned[i] as UnitState
                var fit: float = role_fit_of(scenario, unit, role_id)
                var affinity: float = _affinity_bonus(scenario, unit, role_id)
                var score: float = fit * 100.0 + affinity * 10.0
                if score > best_score + 0.0001 or (is_equal_approx(score, best_score) and (best_idx < 0 or unit.unit_id < (unassigned[best_idx] as UnitState).unit_id)):
                    best_score = score
                    best_fit = fit
                    best_idx = i
            if best_idx < 0:
                continue
            var chosen: UnitState = unassigned[best_idx] as UnitState
            unassigned.remove_at(best_idx)
            roles_map[chosen.unit_id] = role_id
            reasons[chosen.unit_id] = "slot:%s fit=%.2f affinity=%.2f" % [role_id, best_fit, _affinity_bonus(scenario, chosen, role_id)]
    for unit_raw: Variant in unassigned:
        var unit: UnitState = unit_raw as UnitState
        var best_role: String = _fallback_role(scenario, unit)
        var best_fit: float = -1.0
        for role_id: String in ROLE_ORDER:
            var fit: float = role_fit_of(scenario, unit, role_id)
            if fit > best_fit + 0.0001:
                best_fit = fit
                best_role = role_id
        roles_map[unit.unit_id] = best_role
        reasons[unit.unit_id] = "leftover:%s fit=%.2f" % [best_role, maxf(best_fit, 0.0)]
    for unit_id: Variant in roles_map.keys():
        var uid: int = int(unit_id)
        var role_id: String = str(roles_map[unit_id])
        primitives_map[uid] = primitives_for(scenario, uid, role_id, roles)
    return {"roles": roles_map, "reasons": reasons, "slot_demands": demands, "primitives": primitives_map}


static func _fallback_role(scenario, unit: UnitState) -> String:
    var weapon: WeaponState = scenario.main_weapon_of(unit.unit_id)
    if weapon != null and weapon.definition != null and weapon.definition.is_melee():
        return "vanguard"
    return "fire_support"


static func primitives_for(scenario, unit_id: int, role_id: String, roles: AiRoleRegistry) -> Dictionary:
    var out: Dictionary = {}
    var entry: Dictionary = roles.role(role_id) if roles != null and roles.has_method("role") else {}
    if entry.is_empty() and roles != null:
        entry = roles.roles.get(role_id, {}) as Dictionary
    var enabled: Variant = entry.get("enabled_primitives", [])
    if enabled is Array:
        for p: Variant in (enabled as Array):
            out[str(p)] = 1.0
    var values: Dictionary = tactical_values_of(scenario, unit_id)
    var explicit: Variant = values.get("enabled_primitives", {})
    if explicit is Dictionary:
        for p: Variant in (explicit as Dictionary).keys():
            out[str(p)] = float((explicit as Dictionary)[p])
    return out


static func focus_target(scenario, grid, side: int, units: Array, context: Dictionary, balance = null) -> Dictionary:
    if units.is_empty():
        return {"target_id": -1, "reason": "none", "expected_damage": 0.0}
    var enemies: Array = []
    for raw: Variant in scenario.units:
        var u: UnitState = raw as UnitState
        if u != null and u.side != side and u.can_be_targeted() and not u.is_dead() and not u.is_gone():
            if not u.is_scripted_idle():
                enemies.append(u)
    enemies.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
    if enemies.is_empty():
        return {"target_id": -1, "reason": "none", "expected_damage": 0.0}
    var actor: UnitState = units[0] as UnitState
    var actor_cell: Vector2i = grid.get_cell_of(actor.unit_id)
    var weapon: WeaponState = scenario.main_weapon_of(actor.unit_id)
    var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
    if balance == null or weapon == null or actor_cell.x < 0:
        return _focus_fallback(enemies, grid)
    var best_kill: Dictionary = {}
    var best_kill_overkill: float = 1e20
    var best_weak: Dictionary = {}
    var best_weak_hp: float = 1e20
    var best_weak_damage: float = -1.0
    for raw: Variant in enemies:
        var target: UnitState = raw as UnitState
        var target_cell: Vector2i = grid.get_cell_of(target.unit_id)
        if target_cell.x < 0:
            continue
        var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
            actor, target, weapon, actor_cell, target_cell,
            target.is_on_overwatch(), cell_kind_of, balance)
        if not preview.legal:
            continue
        var shield: float = target.get_shield()
        var hp_damage: float = preview.expected_hp_damage(shield)
        var needed: float = float(target.get_hp()) + maxf(0.0, shield)
        var candidate: Dictionary = {"target_id": target.unit_id, "expected_damage": hp_damage, "reason": "weakest", "needed": needed, "hp_damage": hp_damage}
        if hp_damage >= needed and needed > 0.0:
            candidate["reason"] = "kill_now"
            var overkill: float = hp_damage - needed
            if best_kill.is_empty() or overkill < best_kill_overkill - 0.0001 or (is_equal_approx(overkill, best_kill_overkill) and _better_tiebreak(candidate, best_kill, actor_cell, target_cell, grid)):
                best_kill = candidate
                best_kill_overkill = overkill
            continue
        var effective_hp: float = needed
        var better: bool = false
        if best_weak.is_empty():
            better = true
        elif effective_hp < best_weak_hp - 0.0001:
            better = true
        elif is_equal_approx(effective_hp, best_weak_hp):
            if hp_damage > best_weak_damage + 0.0001:
                better = true
            elif is_equal_approx(hp_damage, best_weak_damage):
                better = _better_tiebreak(candidate, best_weak, actor_cell, target_cell, grid)
        if better:
            best_weak = candidate
            best_weak_hp = effective_hp
            best_weak_damage = hp_damage
    if not best_kill.is_empty():
        return best_kill
    if not best_weak.is_empty():
        return best_weak
    return _focus_fallback(enemies, grid)


static func _focus_fallback(enemies: Array, grid) -> Dictionary:
    var best: UnitState = enemies[0] as UnitState
    var best_hp: float = 1e20
    for raw: Variant in enemies:
        var u: UnitState = raw as UnitState
        var hp: float = float(u.get_hp()) + maxf(0.0, float(u.get_shield()))
        if hp < best_hp - 0.0001 or (is_equal_approx(hp, best_hp) and u.unit_id < best.unit_id):
            best = u
            best_hp = hp
    return {"target_id": best.unit_id, "reason": "weakest_fallback", "expected_damage": 0.0}


static func _better_tiebreak(candidate: Dictionary, current: Dictionary, actor_cell: Vector2i, candidate_cell: Vector2i, grid) -> bool:
    if current.is_empty():
        return true
    var current_cell: Vector2i = grid.get_cell_of(int(current.get("target_id", -1)))
    if current_cell.x < 0:
        return true
    var d_new: int = BoardMetrics.chebyshev(actor_cell, candidate_cell)
    var d_old: int = BoardMetrics.chebyshev(actor_cell, current_cell)
    if d_new != d_old:
        return d_new < d_old
    return int(candidate.get("target_id", -1)) < int(current.get("target_id", -1))


## 从计划里的 weight_mul 生成评分乘数（缺失键 1.0）。
static func multipliers_of_plan(plan: Dictionary) -> Dictionary:
    var raw: Variant = plan.get("weight_mul", {})
    var out: Dictionary = {
        "approach": 1.0, "guard": 1.0, "fire": 1.0, "focus": 1.0, "flank": 1.0,
        "protect": 1.0, "anchor": 1.0, "retreat": 1.0, "overwatch": 1.0, "band": 1.0,
    }
    if raw is Dictionary:
        for key: Variant in (raw as Dictionary).keys():
            out[str(key)] = float((raw as Dictionary)[key])
    out["overwatch"] = float(out.get("guard", 1.0))
    return out


## 指令权重乘数（缺失键 1.0）：供 TacticalPosition/Considerations 使用。
static func directive_multipliers(plan: Dictionary, directive: Dictionary) -> Dictionary:
    var raw: Variant = directive.get("weight_mul", {})
    var out: Dictionary = {
        "approach": 1.0, "guard": 1.0, "fire": 1.0, "focus": 1.0, "flank": 1.0,
        "protect": 1.0, "anchor": 1.0, "retreat": 1.0, "overwatch": 1.0, "band": 1.0,
    }
    if raw is Dictionary:
        for key: Variant in (raw as Dictionary).keys():
            out[str(key)] = float((raw as Dictionary)[key])
    out["overwatch"] = float(out.get("guard", 1.0))
    return out
