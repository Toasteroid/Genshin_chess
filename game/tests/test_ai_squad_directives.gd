extends SceneTree
## P3：小队指令数据与条件选择契约（AiDirectiveRegistry + AiSquadCoordinator.select_directive）。

const RolesClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const DirectivesClass = preload("res://scripts/systems/ai/ai_directive_registry.gd")
const Coord = preload("res://scripts/core/ai/ai_squad_coordinator.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
    _run.call_deferred()


func _check(label: String, ok: bool) -> void:
    _checks += 1
    if ok:
        print("  OK   " + label)
    else:
        _failures += 1
        print("  [FAIL] " + label)


func _run() -> void:
    print("=== P3 小队指令条件与覆盖契约 ===")
    var roles: AiRoleRegistry = RolesClass.new()
    _check("角色注册表加载", roles.load_default() and roles.roles.size() == 6)
    var directives: AiDirectiveRegistry = DirectivesClass.new()
    _check("指令注册表加载（7 指令）", directives.load_default(roles) and directives.directive_ids().size() == 7)
    var probe_cond_errors: Array[String] = []
    for did: String in ["PUSH", "HOLD", "FOCUS", "FLANK", "ESCORT", "RETREAT", "BOSS_PHASE"]:
        var d: Dictionary = directives.directive(did)
        if d.is_empty():
            probe_cond_errors.append(did)
    _check("七条指令均有数据", probe_cond_errors.is_empty())

    # 条件选择：每个条件独立可触发
    var base: Dictionary = {"enemies_visible": 1, "enemy_count": 1, "squad_count": 3, "outnumbered": false,
        "has_fragile_high_value": false, "hp_ratio": 1.0, "mission_tags": [], "squad_flankers": 0, "squad_supports": 0}
    _check("普通可见敌人 + 无编制特征 -> PUSH", str(Coord.select_directive(base, directives)["directive"]) == "PUSH")
    var hold: Dictionary = base.duplicate(true); hold["outnumbered"] = true; hold["enemy_count"] = 5
    _check("人数劣势 -> HOLD（优先级高于 FOCUS/FLANK）", str(Coord.select_directive(hold, directives)["directive"]) == "HOLD")
    var escort: Dictionary = base.duplicate(true); escort["has_fragile_high_value"] = true
    _check("高价值存活 -> ESCORT", str(Coord.select_directive(escort, directives)["directive"]) == "ESCORT")
    var retreat: Dictionary = base.duplicate(true); retreat["hp_ratio"] = 0.2; retreat["has_fragile_high_value"] = true; retreat["outnumbered"] = true
    _check("残血优先 -> RETREAT 覆盖 HOLD/ESCORT", str(Coord.select_directive(retreat, directives)["directive"]) == "RETREAT")
    var focus: Dictionary = base.duplicate(true); focus["squad_supports"] = 2
    _check("2 名火力支援 -> FOCUS", str(Coord.select_directive(focus, directives)["directive"]) == "FOCUS")
    var flank: Dictionary = base.duplicate(true); flank["squad_flankers"] = 2; flank["squad_supports"] = 2
    _check("2 名侧翼（优先 40 > 集火 30）-> FLANK", str(Coord.select_directive(flank, directives)["directive"]) == "FLANK")
    var boss: Dictionary = base.duplicate(true); boss["mission_tags"] = ["boss_phase"]
    _check("BOSS_PHASE 任务标签 -> BOSS_PHASE", str(Coord.select_directive(boss, directives)["directive"]) == "BOSS_PHASE")
    var visible0: Dictionary = base.duplicate(true); visible0["enemies_visible"] = 0
    _check("无可见敌人 -> 兜底 PUSH（不空指令）", str(Coord.select_directive(visible0, directives)["directive"]) == "PUSH" and str(Coord.select_directive(visible0, directives)["source"]) == "fallback")
    var fixed: Dictionary = Coord.select_directive(retreat, directives, "HOLD")
    _check("固定覆盖优先于规则（fixed_override）", str(fixed["directive"]) == "HOLD" and str(fixed["source"]) == "fixed")

    # 权重乘数：HOLD 更保守 / PUSH 更激进
    var push_mult: Dictionary = Coord.directive_multipliers({}, directives.directive("PUSH"))
    var hold_mult: Dictionary = Coord.directive_multipliers({}, directives.directive("HOLD"))
    _check("PUSH approach 放大 / guard 缩小", float(push_mult["approach"]) > 1.0 and float(push_mult["guard"]) < 1.0)
    _check("HOLD guard 放大 / approach 缩小", float(hold_mult["guard"]) >= 1.5 - 0.001 and float(hold_mult["approach"]) < 1.0)
    _check("缺失权重键默认 1.0（retreat 等）", is_equal_approx(float(push_mult["retreat"]), 1.0))

    # 确定性：相同输入多次结果一致
    var a: String = str(Coord.select_directive(flank, directives)["directive"])
    var b: String = str(Coord.select_directive(flank, directives)["directive"])
    _check("指令选择确定性（%s == %s）" % [a, b], a == b)

    print("")
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
