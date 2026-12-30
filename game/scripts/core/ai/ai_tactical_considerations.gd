class_name AiTacticalConsiderations
extends RefCounted
## P3：通用战术原语与角色/小队协同评分（只读纯函数，无状态、不写棋盘、不建 Action）。
## 所有原语都从 AiEvalContext 的 tactical/squad_plan/role/primitives/intent_mult 读取，不写单位特例。

const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")


static func _prim(ctx, name: String) -> float:
    if ctx == null or not (ctx.primitives is Dictionary):
        return 0.0
    return float((ctx.primitives as Dictionary).get(name, 0.0))


static func _behavior(ctx, key: String) -> float:
    if ctx == null or not (ctx.tactical is Dictionary):
        return 0.0
    var b: Variant = (ctx.tactical as Dictionary).get("behaviors", {})
    if b is Dictionary:
        return float((b as Dictionary).get(key, 0.0))
    return 0.0


static func _prefer_band(ctx) -> Array:
    if ctx != null and ctx.tactical is Dictionary:
        var b: Variant = (ctx.tactical as Dictionary).get("behaviors", {})
        if b is Dictionary:
            var raw: Variant = (b as Dictionary).get("prefer_band", [])
            if raw is Array and (raw as Array).size() == 2:
                return [float((raw as Array)[0]), float((raw as Array)[1])]
    return [0.35, 1.0]


static func _mult(ctx, key: String) -> float:
    if ctx == null or not (ctx.intent_mult is Dictionary):
        return 1.0
    return float((ctx.intent_mult as Dictionary).get(key, 1.0))


static func _nearest_euclidean(cell: Vector2i, targets: Array, grid) -> int:
    var nearest: int = 1 << 30
    for raw: Variant in targets:
        var target: UnitState = raw as UnitState
        if target == null or not target.is_active():
            continue
        var tc: Vector2i = grid.get_cell_of(target.unit_id)
        if tc.x < 0:
            continue
        nearest = mini(nearest, BoardMetrics.euclidean_tiles(cell, tc))
    return nearest


static func _nearest_chebyshev(cell: Vector2i, targets: Array, grid) -> int:
    var nearest: int = 1 << 30
    for raw: Variant in targets:
        var target: UnitState = raw as UnitState
        if target == null or not target.is_active():
            continue
        var tc: Vector2i = grid.get_cell_of(target.unit_id)
        if tc.x < 0:
            continue
        nearest = mini(nearest, BoardMetrics.chebyshev(cell, tc))
    return nearest


## 站位主项：统一射程带/冲锋/自保风筝（Kite/SelfPreserve/Charge/Flank 影响）。
static func band_value(ctx, cell: Vector2i, route_steps: int = 0, blind: bool = false) -> float:
    if ctx == null or ctx.weapon == null or ctx.weights == null or ctx.grid == null:
        return 0.0
    var weights = ctx.weights
    var weapon: WeaponState = ctx.weapon
    var reach: int = 1
    if weapon.definition != null:
        reach = maxi(1, weapon.definition.max_range)
    var charge: float = _behavior(ctx, "charge_pull")
    var self_pres: float = _behavior(ctx, "self_preservation")
    var is_melee: bool = weapon.definition != null and weapon.definition.is_melee()
    var nearest: int = 1 << 30
    if is_melee or charge >= 0.65:
        nearest = route_steps if route_steps > 0 else _nearest_chebyshev(cell, ctx.targets, ctx.grid)
        if nearest >= (1 << 30):
            return 0.0
        # 高冲锋行为（如塔卫盾击位）以近身接触为目标，而不是停在远程武器射程边缘
        var reach_eff: int = 1 if charge >= 0.65 else reach
        if nearest <= reach_eff:
            return weights.melee_reach_bonus * (0.6 + charge * 0.8) * _mult(ctx, "approach")
        return -weights.charge_pull * (0.4 + charge) * float(nearest - reach_eff) * _mult(ctx, "approach")
    # 远程/支援：prefer_band + 过近/过远 + 自保风筝
    if blind and route_steps > 0:
        nearest = route_steps
    elif route_steps > 0:
        nearest = route_steps
    else:
        nearest = _nearest_euclidean(cell, ctx.targets, ctx.grid)
    if nearest >= (1 << 30):
        return 0.0
    var band: Array = _prefer_band(ctx)
    var lo: int = maxi(1, int(round(float(reach) * float(band[0]))))
    var hi: int = maxi(lo + 1, int(round(float(reach) * float(band[1]))))
    hi = mini(hi, reach)
    if hi <= lo:
        hi = mini(reach, lo + 1)
    var score: float = 0.0
    if nearest > reach:
        score = -weights.too_far_penalty * float(nearest - reach) * _mult(ctx, "approach")
    elif nearest < lo:
        score = -weights.too_close_penalty * float(lo - nearest) * (1.0 + self_pres) * _mult(ctx, "guard")
    elif nearest <= hi:
        var t: float = 0.0 if hi <= lo else float(nearest - lo) / float(hi - lo)
        score = weights.band_bonus * (0.4 + 0.6 * t) * _mult(ctx, "band")
    else:
        var falloff: float = 0.0 if reach <= hi else float(reach - nearest) / float(reach - hi)
        score = weights.band_bonus * 0.5 * falloff * _mult(ctx, "band")
    # Kite / SelfPreserve：高自保单位远离敌人（炮手/幽灵 profile 的 flee_distance/per_tile 仍生效）
    if self_pres >= 0.5 and weights.flee_distance > 0 and weights.flee_per_tile > 0.0:
        var eu: int = _nearest_euclidean(cell, ctx.targets, ctx.grid)
        if eu < (1 << 30):
            score += weights.flee_per_tile * float(mini(eu, weights.flee_distance)) * self_pres
            if eu <= 2:
                score -= weights.too_close_penalty * float(3 - eu) * (0.5 + self_pres)
    return score


## Anchor：锚点位/原地/低移动；无 Anchor 原语返回 0。
static func anchor_value(ctx, cell: Vector2i, steps: int = 0) -> float:
    if ctx == null or ctx.weights == null or ctx.grid == null:
        return 0.0
    var w: float = _prim(ctx, "Anchor")
    var affinity: float = _behavior(ctx, "anchor_affinity")
    if w <= 0.0 and (ctx.role_id != "anchor" or affinity <= 0.0):
        return 0.0
    if affinity <= 0.0 and ctx.role_id != "anchor":
        return 0.0
    var weights = ctx.weights
    var scale: float = (w if w > 0.0 else 0.5) * (0.4 + affinity * 0.6) * _mult(ctx, "anchor")
    var score: float = 0.0
    var anchor_cell: Vector2i = Vector2i(-1, -1)
    if ctx.squad_plan is Dictionary:
        var anchors: Variant = (ctx.squad_plan as Dictionary).get("anchor_cells", {})
        if anchors is Dictionary:
            var raw: Variant = (anchors as Dictionary).get(ctx.actor.unit_id, (anchors as Dictionary).get(str(ctx.actor.unit_id), null))
            if raw is Array and (raw as Array).size() == 2:
                anchor_cell = Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
    if anchor_cell.x >= 0 and cell == anchor_cell:
        score += weights.anchor_bonus * scale
    if cell == ctx.actor_cell:
        score += weights.anchor_bonus * 0.25 * scale
    if steps > 0:
        score -= weights.anchor_bonus * 0.18 * scale * float(steps)
    return score


## Flank：相对目标的侧/背面位置；flank_affinity 与 Flank 原语驱动。
static func flank_value(ctx, cell: Vector2i) -> float:
    if ctx == null or ctx.weights == null or ctx.grid == null or ctx.actor == null:
        return 0.0
    var w: float = _prim(ctx, "Flank")
    var affinity: float = _behavior(ctx, "flank_affinity")
    if w <= 0.0 and (ctx.role_id != "flanker" or affinity <= 0.0):
        return 0.0
    if affinity <= 0.0 and ctx.role_id != "flanker":
        return 0.0
    var target_id: int = -1
    if ctx.squad_plan is Dictionary:
        target_id = int((ctx.squad_plan as Dictionary).get("flank_target_id", -1))
    if target_id < 0 or target_id == ctx.actor.unit_id:
        return 0.0
    var target: UnitState = null
    for raw: Variant in ctx.targets:
        var u: UnitState = raw as UnitState
        if u != null and u.unit_id == target_id:
            target = u
            break
    if target == null:
        return 0.0
    var tc: Vector2i = ctx.grid.get_cell_of(target.unit_id)
    if tc.x < 0:
        return 0.0
    # 已贴身时不再追侧翼站位分：避免近战单位绕着目标转圈而放弃攻击
    if BoardMetrics.chebyshev(ctx.actor_cell, tc) <= 1:
        return 0.0
    var charge_behavior: float = _behavior(ctx, "charge_pull")
    var max_flank_dist: int = 1 if charge_behavior >= 0.65 else 4
    if BoardMetrics.chebyshev(cell, tc) > max_flank_dist:
        return 0.0
    var v_new: Vector2i = cell - tc
    var v_actor: Vector2i = ctx.actor_cell - tc
    var same_side: bool = (v_new.x * v_actor.x + v_new.y * v_actor.y) > 0
    var score: float = 0.0
    var scale: float = (w if w > 0.0 else 0.5) * (0.5 + affinity * 0.5) * _mult(ctx, "flank")
    if not same_side:
        score += ctx.weights.flank_bonus * scale
    elif v_actor == Vector2i.ZERO and v_new != Vector2i.ZERO:
        score += ctx.weights.flank_bonus * 0.5 * scale
    return score


## Screen：护卫站位在高价值目标与最近威胁之间/附近（需 Screen 原语或 protector 角色）。
static func screen_value(ctx, cell: Vector2i, protect_units: Array) -> float:
    if ctx == null or ctx.weights == null or ctx.grid == null:
        return 0.0
    var w: float = _prim(ctx, "Screen")
    if w <= 0.0 and ctx.role_id != "protector":
        return 0.0
    if protect_units.is_empty():
        return 0.0
    var protect_priority: float = _behavior(ctx, "protect_priority")
    var scale: float = (w if w > 0.0 else 0.5) * (0.4 + protect_priority * 0.6) * _mult(ctx, "protect")
    var score: float = 0.0
    for raw: Variant in protect_units:
        var hvt: UnitState = raw as UnitState
        if hvt == null or hvt.unit_id == ctx.actor.unit_id or not hvt.is_active():
            continue
        var hc: Vector2i = ctx.grid.get_cell_of(hvt.unit_id)
        if hc.x < 0:
            continue
        if BoardMetrics.chebyshev(cell, hc) > 2:
            continue
        var nearest_threat_cell: Vector2i = Vector2i(-1, -1)
        var best: int = 1 << 30
        for e_raw: Variant in ctx.targets:
            var enemy: UnitState = e_raw as UnitState
            if enemy == null or not enemy.is_active():
                continue
            var ec: Vector2i = ctx.grid.get_cell_of(enemy.unit_id)
            if ec.x < 0:
                continue
            var d: int = BoardMetrics.chebyshev(hc, ec)
            if d < best:
                best = d
                nearest_threat_cell = ec
        if best >= (1 << 30):
            continue
        if cell == hc:
            continue
        var d_hvt: int = BoardMetrics.chebyshev(cell, hc)
        var d_threat: int = BoardMetrics.chebyshev(cell, nearest_threat_cell)
        var d_threat_hvt: int = BoardMetrics.chebyshev(hc, nearest_threat_cell)
        if d_threat < d_threat_hvt or d_hvt <= 1:
            score += ctx.weights.screen_bonus * scale
    return score


## CoverShare：不挤占队友（与其它友军贴身拥挤扣分；CoverShare 原语）。
static func cover_share_value(ctx, cell: Vector2i) -> float:
    if ctx == null or ctx.weights == null or ctx.grid == null or ctx.actor == null:
        return 0.0
    var w: float = _prim(ctx, "CoverShare")
    if w <= 0.0:
        return 0.0
    var crowd: int = 0
    for raw: Variant in ctx.allies:
        var ally: UnitState = raw as UnitState
        if ally == null or ally.unit_id == ctx.actor.unit_id or not ally.is_active():
            continue
        var ac: Vector2i = ctx.grid.get_cell_of(ally.unit_id)
        if ac.x < 0:
            continue
        if BoardMetrics.chebyshev(cell, ac) <= 1:
            crowd += 1
    if crowd <= 0:
        return 0.0
    return -ctx.weights.cover_share_penalty * w * float(crowd) * _mult(ctx, "guard")


## Crossfire：与友军从不同方向攻击同一目标（Crossfire 原语）。
static func crossfire_value(ctx, cell: Vector2i, target: UnitState) -> float:
    if ctx == null or ctx.weights == null or ctx.grid == null or ctx.actor == null or target == null:
        return 0.0
    var w: float = _prim(ctx, "Crossfire")
    if w <= 0.0:
        return 0.0
    var tc: Vector2i = ctx.grid.get_cell_of(target.unit_id)
    if tc.x < 0:
        return 0.0
    var v_new: Vector2i = cell - tc
    if v_new == Vector2i.ZERO:
        return 0.0
    for raw: Variant in ctx.allies:
        var ally: UnitState = raw as UnitState
        if ally == null or ally.unit_id == ctx.actor.unit_id or not ally.is_active():
            continue
        var ac: Vector2i = ctx.grid.get_cell_of(ally.unit_id)
        if ac.x < 0:
            continue
        var v_ally: Vector2i = ac - tc
        if v_ally == Vector2i.ZERO:
            continue
        if v_new.x * v_ally.x + v_new.y * v_ally.y <= 0:
            return ctx.weights.crossfire_bonus * w
    return 0.0


## 目标偏好：集火/保护威胁源/侧翼目标/威胁优先（供 TacticalPosition 目标选择与解释）。
static func target_bonuses(ctx, target: UnitState, protect_units: Array = []) -> Dictionary:
    var out: Dictionary = {"focus": 0.0, "protect": 0.0, "flank": 0.0, "threat": 0.0}
    if ctx == null or ctx.weights == null or target == null:
        return out
    var weights = ctx.weights
    var plan: Dictionary = ctx.squad_plan as Dictionary if ctx.squad_plan is Dictionary else {}
    var focus_id: int = int(plan.get("focus_target_id", -1))
    var focus_w: float = _prim(ctx, "FocusFire")
    if focus_w <= 0.0:
        focus_w = 1.0 if plan.has("focus_target_id") else 0.0
    if target.unit_id == focus_id and focus_id >= 0 and focus_w > 0.0:
        out["focus"] = weights.focus_bonus * focus_w * _mult(ctx, "focus")
    var flank_id: int = int(plan.get("flank_target_id", -1))
    var flank_w: float = _prim(ctx, "Flank")
    if target.unit_id == flank_id and flank_id >= 0 and flank_w > 0.0:
        out["flank"] = weights.flank_target_bonus * flank_w * _mult(ctx, "flank")
    var protect_w: float = maxf(_prim(ctx, "Protect"), _prim(ctx, "Screen"))
    if protect_w > 0.0 and not protect_units.is_empty():
        for raw: Variant in protect_units:
            var hvt: UnitState = raw as UnitState
            if hvt == null or hvt.unit_id == ctx.actor.unit_id or not hvt.is_active():
                continue
            var hc: Vector2i = ctx.grid.get_cell_of(hvt.unit_id)
            var tc: Vector2i = ctx.grid.get_cell_of(target.unit_id)
            if hc.x < 0 or tc.x < 0:
                continue
            var reach: int = 1 << 30
            var target_weapon: WeaponState = null
            if ctx.scenario != null:
                target_weapon = ctx.scenario.main_weapon_of(target.unit_id)
            if target_weapon != null and target_weapon.definition != null:
                reach = maxi(1, target_weapon.definition.max_range)
            if BoardMetrics.chebyshev(tc, hc) <= reach                     and CombatTargeting.can_be_targeted(hc, tc, ctx.cell_kind_of):
                var protect_priority: float = _behavior(ctx, "protect_priority")
                out["protect"] = maxf(float(out["protect"]), weights.protect_threat_bonus * protect_w
                    * (0.4 + protect_priority * 0.6) * _mult(ctx, "protect"))
                break
    if ctx.scenario != null:
        var tv: Dictionary = Coord.tactical_values_of(ctx.scenario, target.unit_id)
        var tp: float = float(tv.get("threat_priority", 0.5))
        out["threat"] = weights.threat_priority_bonus * (tp - 0.5) * 2.0
    return out


static func target_bonus_total(bonuses: Dictionary) -> float:
    var total: float = 0.0
    for key: Variant in bonuses.keys():
        total += float(bonuses[key])
    return total
