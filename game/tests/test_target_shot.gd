extends SceneTree
## 射击靶子：TargetShotAction（AP/事件/拒因）+ ClickRouter 把靶子格路由成 TARGET_PROP。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 射击靶子 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "target_test", "grid_size": [12, 8], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "vodyanitsa", "side": "PLAYER", "cell": [3, 2], "main_weapon": "burst_rifle"},
		],
		"targets": [{"cell": [6, 2], "hp": 1}, {"cell": [7, 2], "hp": 2}],
	}, balance, registry)
	_check("战场装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("靶子进场景状态", scenario.targets != null and scenario.targets.remaining() == 2)

	var grid: GridState = scenario.grid
	_check("靶子格里没有单位", grid.get_occupant(Vector2i(6, 2)) == -1)

	# ClickRouter：点靶子格 → TARGET_PROP（优先于选中/移动）
	var selection: SelectionState = SelectionState.new()
	var move_range: MoveRange = MoveRange.new()
	var query: Callable = func(c: Vector2i) -> String:
		return "target" if scenario.targets.has(c) else ""
	var routed: ClickRouter.Result = ClickRouter.decide(Vector2i(6, 2), grid, scenario, selection, move_range, query)
	_check("点到靶子格路由成 INTERACT/target（%s/%s）" % [str(routed.pick), routed.interactable],
		routed.pick == ClickRouter.Pick.INTERACT and routed.interactable == "target")
	var routed_empty: ClickRouter.Result = ClickRouter.decide(Vector2i(10, 6), grid, scenario, selection, move_range, query)
	_check("点空地仍然是原来的语义", routed_empty.pick != ClickRouter.Pick.INTERACT)
	# 没有注入查询时，路由完全不认识靶子（去特性化）
	var routed_plain: ClickRouter.Result = ClickRouter.decide(Vector2i(6, 2), grid, scenario, selection, move_range)
	_check("不注入查询时路由不产生 INTERACT", routed_plain.pick != ClickRouter.Pick.INTERACT)

	# 会话里执行：射击 → AP 用完 → 靶子被打掉 → TARGET_DESTROYED 事件
	var session: BattleSession = scenario.make_session()
	session.set_victory_enabled(false)   # 教学关没有敌人，胜利由剧本决定
	session.begin()
	session.advance()
	var actor: UnitState = session.current_unit()
	_check("轮到我方（u%d）" % (actor.unit_id if actor != null else -1), actor != null and actor.side == UnitState.Side.PLAYER)
	var events: Array = []
	var shot: TargetShotAction = TargetShotAction.new(actor, Vector2i(6, 2), scenario.targets, events,
		ApEconomy.all_remaining(), "main", scenario.main_weapon_of(actor.unit_id),
		scenario.grid.get_cell_of(actor.unit_id), Callable(scenario.grid, "cell_kind_at"))
	session.submit(shot)
	session.advance()
	_check("射击成功", shot.fired and shot.rejected_reason.is_empty())
	_check("靶子被打掉", shot.destroyed_now and scenario.targets.remaining() == 1)
	var shooter: UnitState = scenario.unit_by_id(1)
	_check("射击者 AP 消耗掉（剩 %d）" % shooter.get_ap(), shooter.get_ap() == 0)
	var kinds: Array = []
	for event: BattleEvent in events:
		kinds.append(BattleEvent.kind_name(event.kind))
	var destroyed_text: String = ""
	for event2: BattleEvent in events:
		if event2.kind == BattleEvent.Kind.TARGET_DESTROYED:
			destroyed_text = event2.text
	_check("事件流含 ACTION + TARGET_DESTROYED（%s）" % str(kinds),
		kinds.has("ACTION") and kinds.has("TARGET_DESTROYED"))
	_check("销毁事件带明确的格子文本（%s）" % destroyed_text, destroyed_text == "target@6,2")
	_check("AP 上限可查（%d）" % shooter.get_max_ap(), shooter.get_max_ap() == 2)

	# 打不存在的靶子：拒绝且不静默（有 rejected_reason + 事件）
	var reject_events: Array = []
	var bad: TargetShotAction = TargetShotAction.new(actor, Vector2i(9, 9), scenario.targets, reject_events)
	bad.step()
	_check("打空格被拒（%s）" % bad.rejected_reason, bad.rejected_reason == "no_target" and not bad.fired)
	_check("拒绝也留事件（%d 条）" % reject_events.size(), reject_events.size() == 1)

	# AP 不足：拒绝
	var poor: UnitState = scenario.unit_by_id(1)
	poor.spend_ap(ApEconomy.Cost.new(2, false))
	var no_ap_events: Array = []
	var shot2: TargetShotAction = TargetShotAction.new(poor, Vector2i(7, 2), scenario.targets, no_ap_events)
	shot2.step()
	_check("AP 不足被拒（%s）" % shot2.rejected_reason, shot2.rejected_reason == "no_ap" and not shot2.fired)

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
