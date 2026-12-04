extends SceneTree
## 靶场 LoS：规则唯一入口是 TargetShotAction；没有视线时动作本身必须拒绝。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 靶场 LoS（动作层统一判定） ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "target_los", "grid_size": [12, 8], "seed": 11,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2],
				"main_weapon": "sniper_01", "side_weapon": "standard_pistol"},
		],
		"targets": [{"cell": [6, 2], "hp": 9}],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session: BattleSession = scenario.make_session()
	session.set_victory_enabled(false)
	session.begin(); session.advance()
	var actor: UnitState = session.current_unit()
	var selection: SelectionState = SelectionState.new()
	selection.pick_unit(actor)
	var target_cell: Vector2i = Vector2i(6, 2)
	# 贴身后全身掩体：必须走探身判定，而不是 raw 直线 LoS。
	scenario.grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	var peek_plan: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], false)
	_check("贴身后全身掩体可以探身射击（%s）" % str(peek_plan.get("reason", "")),
		bool(peek_plan["ok"]))
	var peek_preview: AttackResolver.VolleyPreview = peek_plan.get("preview") as AttackResolver.VolleyPreview
	_check("探身预判使用判定位置", peek_preview != null and peek_preview.attacker_peeked
		and peek_preview.attacker_cell != scenario.grid.get_cell_of(actor.unit_id))
	scenario.grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.OPEN)
	var clear_main: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], false)
	_check("无遮挡可规划主武器", bool(clear_main["ok"]))
	var clear_action: TargetShotAction = clear_main["action"] as TargetShotAction
	clear_action.step()
	_check("无遮挡主武器真实开火成功", clear_action.fired and clear_action.rejected_reason.is_empty())

	# 重置 AP/靶子，放墙
	actor.set_ap(2)
	var hp_before: int = scenario.targets.hp(target_cell)
	scenario.grid.set_cell_kind(Vector2i(4, 2), CellKind.Type.IMPASSABLE_COVER)
	var blocked_main: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], false)
	_check("隔墙主武器在 UI 预检就被拒（%s）" % str(blocked_main.get("reason", "")),
		not bool(blocked_main["ok"]) and str(blocked_main.get("reason", "")) == "没有视线")
	_check("隔墙主武器不生成动作", blocked_main.get("action") == null)
	# 直接构造动作也必须拒绝：规则在动作层，不依赖 UI 预检。
	var main_action: TargetShotAction = TargetShotAction.new(
		actor, target_cell, scenario.targets, [], ApEconomy.free_action(), "main",
		scenario.main_weapon_of(1), scenario.grid.get_cell_of(1),
		Callable(scenario.grid, "cell_kind_at"))
	main_action.step()
	_check("直接构造动作也被动作层拒绝（%s）" % main_action.rejected_reason,
		not main_action.fired and main_action.rejected_reason == "没有视线")
	var blocked_side: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], true)
	_check("隔墙副武器在 UI 预检就被拒（%s）" % str(blocked_side.get("reason", "")),
		not bool(blocked_side["ok"]) and str(blocked_side.get("reason", "")) == "没有视线")
	_check("隔墙副武器不生成动作", blocked_side.get("action") == null)
	_check("被拒后没有扣 AP（%d）" % actor.get_ap(), actor.get_ap() == 2)
	_check("被拒后靶子 HP 未变（%d）" % scenario.targets.hp(target_cell),
		scenario.targets.hp(target_cell) == hp_before)

	scenario.grid.set_cell_kind(Vector2i(4, 2), CellKind.Type.OPEN)
	actor.set_ap(2)
	var reopen: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], false)
	var reopen_action: TargetShotAction = reopen["action"] as TargetShotAction
	reopen_action.step()
	_check("移除遮挡后真实开火成功", reopen_action.fired and reopen_action.rejected_reason.is_empty())

	actor.set_ap(0)
	var no_ap: Dictionary = TargetShotIntent.plan(session, scenario, selection, target_cell, [], false)
	_check("AP 不足由动作层统一拒绝（%s）" % str(no_ap.get("reason", "")),
		not bool(no_ap["ok"]) and str(no_ap.get("reason", "")) == "no_ap")
	_check("AP 不足不生成动作", no_ap.get("action") == null)
	_check("AP 不足有玩家可见提示", str(no_ap.get("hud", "")).contains("AP"))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
