extends SceneTree
## 第六章「作乱」三个通用动作（纯逻辑，不启场景）：
##   TargetDestroyAction   —— 无视 HP 摧毁身旁 8 格内 1 个可破坏道具/高价值物品（【狂野打击】）
##   TargetAreaDamageAction—— 对身旁 8 格内所有可破坏道具造成固定伤害（【范围扫击】5 点）
##   CoverBreakAction      —— 打碎身旁 8 格内所有全身掩体 + 对可破坏道具造成固定伤害（【破坏打击】1 点）
## 复用 TargetState 唯一账本（score/tier）、GridState.break_cover 唯一写入口、ValuableDestroyedEvents 事件出口。

const DestroyActionClass = preload("res://scripts/core/target_destroy_action.gd")
const SweepActionClass = preload("res://scripts/core/target_area_damage_action.gd")
const CoverActionClass = preload("res://scripts/core/cover_break_action.gd")
const ScenarioReaderClass = preload("res://scripts/systems/assembly/scenario_reader.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 第六章作乱动作（狂野打击 / 范围扫击 / 破坏打击） ===")
	_test_target_destroy()
	_test_target_sweep()
	_test_cover_break()
	_test_reader()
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


func _unit(id: int, ap: int = 2) -> UnitState:
	var u: UnitState = UnitState.new()
	u.setup(id, UnitState.Side.PLAYER, {"level1": {"HP": 20, "DEF": 0, "SPEED": 4,
		"SHOOT": 0.5, "STRIKE": 0.5, "WILL": 30, "MOTIVE": 100}, "level2": {}})
	u.set_ap(ap)
	return u


func _grid_with(caster_cell: Vector2i) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	grid.place_unit(1, caster_cell)
	return grid


func _valuables() -> TargetState:
	var targets: TargetState = TargetState.new()
	targets.setup([
		{"cell": [4, 4], "hp": 10, "tier": "A", "score": 13},
		{"cell": [6, 5], "hp": 7, "tier": "B", "score": 9},
		{"cell": [5, 6], "hp": 2, "tier": "D", "score": 3},
		{"cell": [4, 5], "hp": 4, "tier": "C", "score": 5},
		{"cell": [5, 8], "hp": 1, "tier": "E", "score": 2},
	])
	return targets


func _test_target_destroy() -> void:
	var caster: UnitState = _unit(1)
	var grid: GridState = _grid_with(Vector2i(5, 5))
	var targets: TargetState = _valuables()
	var events: Array = []
	var cost: ApEconomy.Cost = ApEconomy.fixed_cost(1, true)
	# 非相邻格（距离 2 / 2）拒绝且不扣 AP
	var far_action = DestroyActionClass.new(caster, Vector2i(5, 8), grid, targets, events, cost, "riot_wild_strike")
	var far_ic = far_action.step()
	_check("狂野打击：不相邻目标被拒（%s）且不扣 AP" % far_action.rejected_reason,
		far_action.rejected_reason == "not_adjacent" and caster.get_ap() == 2 and far_ic == null)
	# 非目标的相邻格拒绝
	var empty_action = DestroyActionClass.new(caster, Vector2i(5, 4), grid, targets, [], cost, "riot_wild_strike")
	empty_action.step()
	_check("狂野打击：相邻空洞被拒（%s）" % empty_action.rejected_reason,
		empty_action.rejected_reason == "no_target" and caster.get_ap() == 2)
	# 相邻 A 级（HP10）无视 HP 直接摧毁
	var action = DestroyActionClass.new(caster, Vector2i(4, 4), grid, targets, events, cost, "riot_wild_strike")
	var ic = action.step()
	_check("狂野打击：相邻 A 级无视 10 点 HP 直接摧毁", not targets.has(Vector2i(4, 4)) and targets.score() == 13)
	_check("狂野打击：扣 1 AP 并返回 ACTION_END（ap=%d）" % caster.get_ap(), caster.get_ap() == 1 and ic != null)
	var valuable_ev: Array = []
	var target_ev: Array = []
	for e: BattleEvent in events:
		if e.kind == BattleEvent.Kind.VALUABLE_DESTROYED:
			valuable_ev.append(e)
		elif e.kind == BattleEvent.Kind.TARGET_DESTROYED:
			target_ev.append(e)
	_check("狂野打击：发 TARGET_DESTROYED + VALUABLE_DESTROYED（%d/%d）" % [target_ev.size(), valuable_ev.size()],
		target_ev.size() == 1 and valuable_ev.size() == 1)
	if valuable_ev.size() == 1:
		var ev: BattleEvent = valuable_ev[0]
		_check("VALUABLE_DESTROYED：amount=13 / text=A / tag=riot_wild_strike（%s/%s/%s）" % [str(ev.amount), ev.text, ev.tag],
			int(ev.amount) == 13 and ev.text == "A" and ev.tag == "riot_wild_strike"
			and BattleEvent.kind_name(ev.kind) == "VALUABLE_DESTROYED")
	# 其余目标未受影响
	_check("狂野打击：只毁 1 个，其余 4 个还在（%d）" % targets.remaining(), targets.remaining() == 4)


func _test_target_sweep() -> void:
	var caster: UnitState = _unit(1)
	var grid: GridState = _grid_with(Vector2i(5, 5))
	var targets: TargetState = _valuables()
	var events: Array = []
	var action = SweepActionClass.new(caster, grid, targets, events, ApEconomy.fixed_cost(1, true),
		"riot_sweep", 5, 1, false)
	var ic = action.step()
	_check("范围扫击：命中 4 件相邻（%s）" % str(action.hit_cells), action.hit_cells.size() == 4 and not action.hit_cells.has(Vector2i(5, 8)))
	_check("范围扫击：A 10→5 未毁（%d）" % targets.hp(Vector2i(4, 4)), targets.hp(Vector2i(4, 4)) == 5 and targets.has(Vector2i(4, 4)))
	_check("范围扫击：B 7→2 未毁（%d）" % targets.hp(Vector2i(6, 5)), targets.hp(Vector2i(6, 5)) == 2 and targets.has(Vector2i(6, 5)))
	_check("范围扫击：D(2) / C(4) 被 5 伤打掉（score=%d）" % targets.score(),
		not targets.has(Vector2i(5, 6)) and not targets.has(Vector2i(4, 5)) and targets.score() == 8)
	_check("范围扫击：远处 E 不受影响（%d）" % targets.hp(Vector2i(5, 8)), targets.hp(Vector2i(5, 8)) == 1)
	_check("范围扫击：扣 1 AP 并返回 ACTION_END", caster.get_ap() == 1 and ic != null)
	_check("范围扫击：无相邻目标时拒绝且不扣 AP",
		_run_sweep_reject())
	# 周围没有道具的格：新棋盘上直接施放
	_check("范围扫击：事件含 2 条 VALUABLE_DESTROYED", _count_kind(events, BattleEvent.Kind.VALUABLE_DESTROYED) == 2)
	_check("范围扫击：事件含 target_sweep 动作记录", _has_text(events, "target_sweep"))


func _run_sweep_reject() -> bool:
	var caster: UnitState = _unit(1)
	var grid: GridState = _grid_with(Vector2i(1, 1))
	var targets: TargetState = _valuables()
	var events: Array = []
	var action = SweepActionClass.new(caster, grid, targets, events, ApEconomy.fixed_cost(1, true),
		"riot_sweep", 5, 1, false)
	var ic = action.step()
	return action.rejected_reason == "no_target_in_area" and caster.get_ap() == 2 and ic == null and targets.score() == 0


func _test_cover_break() -> void:
	var caster: UnitState = _unit(1)
	var grid: GridState = _grid_with(Vector2i(5, 5))
	grid.set_cell_kind(Vector2i(4, 5), CellKind.Type.IMPASSABLE_COVER)   # 全身掩体 1
	grid.set_cell_kind(Vector2i(5, 4), CellKind.Type.IMPASSABLE_COVER)   # 全身掩体 2
	grid.set_cell_kind(Vector2i(6, 5), CellKind.Type.PASSABLE_COVER)     # 半身掩体：不可打碎
	grid.set_cell_kind(Vector2i(4, 3), CellKind.Type.IMPASSABLE_COVER)   # 距离 2：不在 8 格内
	grid.set_cell_kind(Vector2i(6, 6), CellKind.Type.IMPASSABLE_COVER)
	grid.set_door(Vector2i(6, 6), CellKind.Type.IMPASSABLE_COVER)        # 门：不可打碎
	var targets: TargetState = TargetState.new()
	targets.setup([
		{"cell": [4, 4], "hp": 2, "tier": "D", "score": 3},
		{"cell": [6, 4], "hp": 1, "tier": "E", "score": 2},
	])
	var events: Array = []
	var broken_signal: Array = []
	grid.cover_destroyed.connect(func(cell: Vector2i) -> void: broken_signal.append(cell))
	var action = CoverActionClass.new(caster, grid, targets, events, ApEconomy.fixed_cost(1, true),
		"riot_sabotage", 1)
	var ic = action.step()
	_check("破坏打击：打碎 2 格相邻全身掩体（%s）" % str(action.broken_cells),
		action.broken_cells.size() == 2 and grid.get_cell_kind(Vector2i(4, 5)) == CellKind.Type.OPEN
		and grid.get_cell_kind(Vector2i(5, 4)) == CellKind.Type.OPEN)
	_check("破坏打击：cover_destroyed 信号发 2 次（%s）" % str(broken_signal), broken_signal.size() == 2)
	_check("破坏打击：半身掩体不动（%d）" % grid.get_cell_kind(Vector2i(6, 5)),
		grid.get_cell_kind(Vector2i(6, 5)) == CellKind.Type.PASSABLE_COVER)
	_check("破坏打击：门不动（kind=%d is_door=%s）" % [grid.get_cell_kind(Vector2i(6, 6)), str(grid.is_door(Vector2i(6, 6)))],
		grid.get_cell_kind(Vector2i(6, 6)) == CellKind.Type.IMPASSABLE_COVER and grid.is_door(Vector2i(6, 6)))
	_check("破坏打击：距离 2 的掩体不动", grid.get_cell_kind(Vector2i(4, 3)) == CellKind.Type.IMPASSABLE_COVER)
	_check("破坏打击：相邻 D 级 2→1 未毁（%d）" % targets.hp(Vector2i(4, 4)), targets.hp(Vector2i(4, 4)) == 1 and targets.has(Vector2i(4, 4)))
	_check("破坏打击：相邻 E 级 1→0 被毁并 +2 分（score=%d）" % targets.score(),
		not targets.has(Vector2i(6, 4)) and targets.score() == 2)
	_check("破坏打击：扣 1 AP 并返回 ACTION_END", caster.get_ap() == 1 and ic != null)
	_check("破坏打击：事件含 2 条 cover_broken + 1 条 VALUABLE_DESTROYED",
		_count_text(events, "cover_broken") == 2 and _count_kind(events, BattleEvent.Kind.VALUABLE_DESTROYED) == 1)
	# 无掩体且无道具：拒绝且不扣 AP
	var caster2: UnitState = _unit(2)
	var grid2: GridState = _grid_with(Vector2i(1, 1))
	grid2.remove_unit(1)
	grid2.place_unit(2, Vector2i(1, 1))
	var empty = CoverActionClass.new(caster2, grid2, TargetState.new(), [], ApEconomy.fixed_cost(1, true), "riot_sabotage", 1)
	var empty_ic = empty.step()
	_check("破坏打击：无掩体无道具被拒（%s）且不扣 AP" % empty.rejected_reason,
		empty.rejected_reason == "nothing_to_break" and caster2.get_ap() == 2 and empty_ic == null)


func _test_reader() -> void:
	var ok: Dictionary = ScenarioReaderClass.read_targets([
		{"cell": [1, 2], "hp": 10, "tier": "A", "score": 13},
		{"cell": [3, 4], "hp": 1},
	])
	_check("ScenarioReader：读取 tier/score（%s）" % str(ok.get("errors", [])),
		(ok.get("errors", []) as Array).is_empty()
		and str((ok.get("targets", [])[0] as Dictionary).get("tier", "")) == "A"
		and int((ok.get("targets", [])[0] as Dictionary).get("score", 0)) == 13
		and str((ok.get("targets", [])[1] as Dictionary).get("tier", "?")) == "")
	var bad: Dictionary = ScenarioReaderClass.read_targets([
		{"cell": [1, 2], "tier": 5},
		{"cell": [3, 4], "score": -1},
	])
	_check("ScenarioReader：非法 tier/score 被报错（%s）" % str(bad.get("errors", [])),
		(bad.get("errors", []) as Array).size() == 2 and (bad.get("targets", []) as Array).is_empty())


func _count_kind(events: Array, kind: int) -> int:
	var n: int = 0
	for e: BattleEvent in events:
		if e.kind == kind:
			n += 1
	return n


func _count_text(events: Array, text: String) -> int:
	var n: int = 0
	for e: BattleEvent in events:
		if e.text == text:
			n += 1
	return n


func _has_text(events: Array, text: String) -> bool:
	return _count_text(events, text) > 0
