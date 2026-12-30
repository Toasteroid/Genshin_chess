extends SceneTree
## vol5 恐惧（模块清单 §3.7）：被【冷峻无情的至冬人】施加【恐惧】的目标，自己的下一个回合开始前不受控乱跑，
## 1 回合后解除。随机走 session.rng（同 seed 同结果）。
## 数据面 = hediff fear（duration_turns 1）+ 政委技能（targets hostiles / max_targets 1 / effect ally_buff）。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const FearActionClass = preload("res://scripts/core/fear_move_action.gd")

const SKILL_ID: String = "fatui_commissar_cold_winter"
const HEDIFF_ID: String = "fear"

var _counts: Array = [0, 0]
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	print("=== vol5 恐惧（目标下个自己回合开始不受控乱跑，1 回合后解除）===")
	_test_data()
	_test_behaviour()
	_test_ai_cast()
	_finish()


func _test_data() -> void:
	var path: String = "res://data/skills/%s.json" % SKILL_ID
	_check("技能数据存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json(path)
	_check("冷峻无情的至冬人数据：hostiles / max_targets 1 / ally_buff / hediff fear / CD6 / 结束回合",
		str(raw.get("targets", "")) == "hostiles" and int(raw.get("max_targets", 0)) == 1
		and str(raw.get("effect", "")) == "ally_buff" and str(raw.get("hediff", "")) == HEDIFF_ID
		and int(raw.get("cd", 0)) == 6 and bool(raw.get("end_turn", false)))
	var h: Dictionary = ConfigLoader.read_json("res://data/hediffs/%s.json" % HEDIFF_ID)
	_check("恐惧 Hediff：1 回合 / is_debuff", int(h.get("duration_turns", 0)) == 1 and bool(h.get("is_debuff", false)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_commissar.json")
	_check("政委挂上【冷峻无情的至冬人】", (cfg.get("skills", []) as Array).has(SKILL_ID))


func _test_behaviour() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var u: UnitState = _unit(2, UnitState.Side.PLAYER, grid, Vector2i(5, 5))
	# 没恐惧 → 拒绝
	var ev0: Array = []
	FearActionClass.new(u, [u], grid, ev0, DeterministicRng.new(7)).step()
	_check("没有恐惧 → rejected no_fear", u != null and grid.get_cell_of(2) == Vector2i(5, 5))
	var definition: HediffDefinition = _hediffs.get_definition(HEDIFF_ID)
	_check("恐惧 Hediff 定义可查", definition != null)
	if definition == null:
		return
	u.apply_hediff(definition)
	_check("施加后 has_hediff(fear) = true", u.has_hediff(HEDIFF_ID))
	var ev1: Array = []
	FearActionClass.new(u, [u], grid, ev1, DeterministicRng.new(12345)).step()
	var after: Vector2i = grid.get_cell_of(2)
	var moved_event: bool = false
	for raw: Variant in ev1:
		var e: BattleEvent = raw as BattleEvent
		if e != null and e.kind == BattleEvent.Kind.MOVED:
			moved_event = true
	_check("回合开始前乱跑：位置变了（(5,5) → %s）、发了 MOVED 事件" % str(after),
		after != Vector2i(5, 5) and moved_event)
	_check("乱跑落在 4 格内（%s）" % str(after),
		absi(after.x - 5) <= 4 and absi(after.y - 5) <= 4)


func _test_ai_cast() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_fear_case", "grid_size": [16, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": "fatui_commissar", "side": "ENEMY", "cell": [3, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 5], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	# 政委的 action_cycle 为空（不是 BOSS）→ 自由 AI；只关心它会不会放恐惧（或别的技能）
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var cast_seen: bool = false
	for step: int in 80:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and str(ev.text) == SKILL_ID:
				cast_seen = true
		if cast_seen:
			break
		if state == BattleSession.State.BATTLE_OVER or state != BattleSession.State.WAITING_INPUT:
			continue
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("AI 政委施放【冷峻无情的至冬人】（cast=%s）" % str(cast_seen), cast_seen)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_counts[0], _counts[1]])
	quit(1 if int(_counts[1]) > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_counts[0] = int(_counts[0]) + 1
	if ok:
		print("  OK   " + label)
	else:
		_counts[1] = int(_counts[1]) + 1
		print("  FAIL " + label)


func _unit(p_id: int, p_side: int, grid: GridState, cell: Vector2i) -> UnitState:
	var config: Dictionary = {
		"id": "test_fear_%d" % p_id,
		"level1": {"HP": 40, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, p_side, config)
	grid.place_unit(p_id, cell)
	return u
