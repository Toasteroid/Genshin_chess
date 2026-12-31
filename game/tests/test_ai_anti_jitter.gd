extends SceneTree
## 2026-12-31 反抖动守卫：
##   ① 权重数据：revisit_cell_penalty / revisit_window_rounds / revisit_memory_limit 可读、可往返、缺省回落；
##   ② 状态记忆：最近落点去重/上限/回合窗口/快照往返，非法入参显式拒绝；
##   ③ 规划：最近落点吃高额 revisit_penalty；关掉惩罚能复现原落点；无新鲜落点（强制例外）时不惩罚、不瘫痪。

const StateClass = preload("res://scripts/core/ai/ai_tactical_state.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const CoordClass = preload("res://scripts/core/ai/ai_squad_coordinator.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _weights: AiWeights


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_weights = AiWeightsClass.load_from()
	print("=== 2026-12-31 AI 反抖动（近期落点高惩罚 + 强制例外） ===")
	_test_weights_data()
	_test_state_memory()
	_test_planner_penalty()
	_test_forced_exception()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _test_weights_data() -> void:
	var raw: Dictionary = ConfigLoader.read_json("res://data/ai/weights.json")
	_check("weights.json 含三个反抖动字段（80 / 3 / 4）",
		is_equal_approx(float(raw.get("revisit_cell_penalty", -1.0)), 80.0)
		and int(raw.get("revisit_window_rounds", -1)) == 3 and int(raw.get("revisit_memory_limit", -1)) == 4)
	_check("AiWeights.load_from 读到默认高惩罚", is_equal_approx(_weights.revisit_cell_penalty, 80.0) and _weights.revisit_window_rounds == 3 and _weights.revisit_memory_limit == 4)
	var w: AiWeights = AiWeightsClass.from_dict({"revisit_cell_penalty": 123.5, "revisit_window_rounds": 7, "revisit_memory_limit": 9})
	_check("from_dict 覆盖三个字段", is_equal_approx(w.revisit_cell_penalty, 123.5) and w.revisit_window_rounds == 7 and w.revisit_memory_limit == 9)
	var roundtrip: AiWeights = AiWeightsClass.from_dict(w.to_dict())
	_check("to_dict/from_dict 往返保留三个字段", is_equal_approx(roundtrip.revisit_cell_penalty, 123.5) and roundtrip.revisit_window_rounds == 7 and roundtrip.revisit_memory_limit == 9)
	var dflt: AiWeights = AiWeightsClass.from_dict({})
	_check("缺字段时回落内置默认（80 / 3 / 4）", is_equal_approx(dflt.revisit_cell_penalty, 80.0) and dflt.revisit_window_rounds == 3 and dflt.revisit_memory_limit == 4)


func _test_state_memory() -> void:
	var st: AiTacticalState = StateClass.new()
	_check("记录落点 (1,1) r0 / (2,2) r1 / 再次 (1,1) r1（去重刷新）",
		st.append_recent_cell(1, Vector2i(1, 1), 0, 4) and st.append_recent_cell(1, Vector2i(2, 2), 1, 4)
		and st.append_recent_cell(1, Vector2i(1, 1), 1, 4))
	var mem: Dictionary = st.unit_memory_of(1)
	var list: Array = mem.get("recent_cells", []) as Array
	_check("同格去重且保留最新回合（%s）" % str(list), list.size() == 2 and int(list[0][0]) == 2 and int(list[1][0]) == 1 and int(list[1][2]) == 1)
	_check("窗口内返回两个最近落点（r=1, window=3）", st.recent_cells_of(1, 1, 3).size() == 2)
	_check("窗口过期后不返回旧落点（r=10, window=3）", st.recent_cells_of(1, 10, 3).is_empty())
	# 上限裁剪
	var st2: AiTacticalState = StateClass.new()
	for i: int in 5:
		st2.append_recent_cell(3, Vector2i(i, 0), 2, 4)
	var l2: Array = (st2.unit_memory_of(3).get("recent_cells", []) as Array)
	_check("超过 limit 时淘汰最旧（保留 1..4）", l2.size() == 4 and int(l2[0][0]) == 1 and int(l2[3][0]) == 4)
	# 往返与非法输入
	var loaded: AiTacticalState = StateClass.new()
	_check("recent_cells 随 to_dict/load_from_dict 往返", loaded.load_from_dict(st.to_dict()) and str(loaded.unit_memory_of(1)) == str(st.unit_memory_of(1)))
	var before: Dictionary = st.to_dict()
	_check("非法入参显式拒绝且不改状态", not st.append_recent_cell(-1, Vector2i(1, 1), 1, 4) and not st.append_recent_cell(1, Vector2i(-1, 1), 1, 4) and not st.append_recent_cell(1, Vector2i(1, 1), 1, 0) and st.to_dict() == before)
	# 合并其它记忆字段
	var st3: AiTacticalState = StateClass.new()
	st3.set_unit_memory(5, {"role_id": "protector"})
	st3.append_recent_cell(5, Vector2i(3, 4), 2, 4)
	_check("追加最近落点不覆盖 units 里其它记忆字段", str(st3.unit_memory_of(5).get("role_id", "")) == "protector")


func _make_scenario() -> BattleScenario:
	var units: Array = [
		{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 6]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [13, 6], "level1_override": {"HP": 999}},
		{"unit_id": 11, "config": "vodyanitsa", "side": "PLAYER", "cell": [13, 8], "level1_override": {"HP": 999}},
	]
	var s: BattleScenario = BattleScenario.from_dict({"id": "jitter_case", "grid_size": [20, 14], "seed": 4, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return null
	s.make_session()
	return s


func _decide(s: BattleScenario, actor: UnitState, targets: Array, w: AiWeights) -> AiDecision:
	var pf: BattlePathfinder = s.make_pathfinder()
	return TacticalAi.decide(actor, s.grid.get_cell_of(actor.unit_id), s.main_weapon_of(actor.unit_id),
		pf, targets, s.grid, Callable(s.grid, "cell_kind_at"), _balance, w,
		[], [], {}, null, {}, null, s)


func _test_planner_penalty() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		_check("反抖动集成场景装配", false)
		return
	var actor: UnitState = s.unit_by_id(1)
	var t10: UnitState = s.unit_by_id(10)
	var t11: UnitState = s.unit_by_id(11)
	t10.set_ap(0)
	t11.set_ap(0)
	actor.set_ap(2)
	var targets: Array = [t10, t11]
	var origin: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var w_off: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_off.revisit_cell_penalty = 0.0
	var w_on: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_on.revisit_cell_penalty = 80.0
	w_on.revisit_window_rounds = 3
	w_on.revisit_memory_limit = 4
	s.ai_state.round = 1
	var base: AiDecision = _decide(s, actor, targets, w_off)
	_check("无惩罚基线：敌人会为接敌/站位而移动（实际 %s，reason=%s，落点 %s，分 %.1f）" % [AiDecision.kind_name(base.kind), str(base.reason), str(base.dest_cell), base.score],
		base.kind == AiDecision.Kind.MOVE and base.dest_cell.x >= 0 and base.dest_cell != origin)
	if base.kind != AiDecision.Kind.MOVE:
		return
	var recent_dest: Vector2i = base.dest_cell
	# 模拟上一 AP/上一回合：从 origin 走到 recent_dest
	_check("成功后记忆写入 origin + dest（两格）",
		s.ai_state.append_recent_cell(actor.unit_id, origin, 1, 4) and s.ai_state.append_recent_cell(actor.unit_id, recent_dest, 1, 4))
	var recent: Array[Vector2i] = s.ai_state.recent_cells_of(actor.unit_id, 1, 3)
	_check("窗口内读到最近落点（含原落点 %s）" % str(recent_dest), recent.has(recent_dest) and recent.has(origin))
	var base_again: AiDecision = _decide(s, actor, targets, w_off)
	_check("关掉惩罚（0.0）时相同最近记忆仍选原落点（%s）" % str(base_again.dest_cell), base_again.kind == AiDecision.Kind.MOVE and base_again.dest_cell == recent_dest)
	var penalized: AiDecision = _decide(s, actor, targets, w_on)
	_check("开启高惩罚后不再选最近落点（%s -> %s）" % [str(recent_dest), AiDecision.kind_name(penalized.kind) + ":" + str(penalized.dest_cell)],
		not (penalized.kind == AiDecision.Kind.MOVE and penalized.dest_cell == recent_dest))
	_check("高惩罚后仍产出合法决策（非 invalid_context/no_candidates，实际 %s）" % AiDecision.kind_name(penalized.kind),
		penalized.kind != AiDecision.Kind.END_TURN or (penalized.reason != "invalid_context" and penalized.reason != "no_candidates"))


func _test_forced_exception() -> void:
	var s: BattleScenario = _make_scenario()
	if s == null:
		return
	var actor: UnitState = s.unit_by_id(1)
	s.unit_by_id(10).set_ap(0)
	s.unit_by_id(11).set_ap(0)
	actor.set_ap(2)
	var targets: Array = [s.unit_by_id(10), s.unit_by_id(11)]
	var origin: Vector2i = s.grid.get_cell_of(actor.unit_id)
	var pf: BattlePathfinder = s.make_pathfinder()
	var speed: int = maxi(0, actor.attributes.get_final_int(AttributeSet.SPEED))
	var slots: Array = TacticalPosition.gather(actor, origin, pf, s.grid, speed)
	var all_recent: Array = []
	for raw: Variant in slots:
		var slot: TacticalPosition.Slot = raw as TacticalPosition.Slot
		if slot != null and slot.cell != origin:
			all_recent.append([slot.cell.x, slot.cell.y, 1])
	s.ai_state.set_unit_memory(actor.unit_id, {"recent_cells": all_recent})
	s.ai_state.round = 1
	var w_off: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_off.revisit_cell_penalty = 0.0
	var w_on: AiWeights = AiWeightsClass.from_dict(_weights.to_dict())
	w_on.revisit_cell_penalty = 80.0
	var base: AiDecision = _decide(s, actor, targets, w_off)
	var forced: AiDecision = _decide(s, actor, targets, w_on)
	_check("强制例外：所有可达格都在最近记忆里时，惩罚不施加、决策与无惩罚一致（%s:%s）" % [AiDecision.kind_name(forced.kind), str(forced.dest_cell)],
		all_recent.size() > 0 and forced.kind == base.kind and forced.dest_cell == base.dest_cell)
