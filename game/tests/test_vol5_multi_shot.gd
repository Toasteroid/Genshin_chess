extends SceneTree
## vol5【一心三用】的开火链接线：一次普攻对 3 个目标各走一遍**现有**开火链
##（CombatFireService → AttackResolver → VolleyEvents），不新写命中/伤害链。
## 依据 doc/关卡说明/复仇者们/第五章模块清单与复用边界.md §3.1。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	print("=== vol5 一心三用（多目标开火）===")
	_test_select()
	_test_fire_chain()
	_test_real_session()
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


func _unit(id: int, side: int, hp: int = 20) -> UnitState:
	var u: UnitState = UnitState.new()
	u.setup(id, side, {"level1": {"HP": hp, "DEF": 0, "SPEED": 4, "SHOOT": 0.5, "STRIKE": 0.5, "WILL": 30}, "level2": {}})
	u.set_ap(2)
	return u


func _marshal() -> UnitState:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics_marshal.json")
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	u.set_ap(2)
	return u


func _exposed(u: UnitState) -> bool:
	return u.is_on_overwatch()


func _test_select() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(16, 10))
	var marshal: UnitState = _marshal()
	var p1: UnitState = _unit(2, UnitState.Side.PLAYER)
	var p2: UnitState = _unit(3, UnitState.Side.PLAYER)
	var p3: UnitState = _unit(4, UnitState.Side.PLAYER)
	var far: UnitState = _unit(5, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(2, Vector2i(6, 5))
	grid.place_unit(3, Vector2i(6, 6))
	grid.place_unit(4, Vector2i(6, 7))
	grid.place_unit(5, Vector2i(14, 9))
	var weapon: WeaponState = _weapons.create_state("Chosen_DisruptorRifle")
	var candidates: Array = [marshal, p1, p2, p3, far]
	var extras: Array = AttackAction.select_multi_targets(marshal, p1, weapon, Vector2i(2, 5), grid,
		_balance, Callable(self, "_exposed"), candidates)
	_check("元帅（multi_shot_targets=%d）对 1 个主目标再挑 2 个额外目标（实际 %d）" % [
		marshal.multi_shot_targets(), extras.size()], extras.size() == 2)
	var ids: Array = []
	for raw: Variant in extras:
		ids.append((raw as Dictionary).get("unit", null))
	_check("额外目标 = 最近的两个（u3 / u4，不含主目标 u2、不含超射程的 u5）：%s" % str(ids.map(func(u): return (u as UnitState).unit_id)),
		ids.size() == 2 and (ids[0] as UnitState).unit_id == 3 and (ids[1] as UnitState).unit_id == 4)
	# 没有这个被动的攻击者 → 不挑额外目标
	var plain: UnitState = _unit(9, UnitState.Side.ENEMY)
	plain.set_ap(2)
	grid.place_unit(9, Vector2i(2, 5))
	var none: Array = AttackAction.select_multi_targets(plain, p1, weapon, Vector2i(2, 5), grid,
		_balance, Callable(self, "_exposed"), [plain, p1, p2, p3])
	_check("普通单位（multi_shot_targets=1）不挑额外目标（%d）" % none.size(), none.is_empty())


## 真开火链：同一个 AttackAction 里主目标 + 额外目标各走一遍 CombatFireService/AttackResolver。
func _test_fire_chain() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(16, 10))
	var marshal: UnitState = _marshal()
	var p1: UnitState = _unit(2, UnitState.Side.PLAYER)
	var p2: UnitState = _unit(3, UnitState.Side.PLAYER)
	var p3: UnitState = _unit(4, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(2, 5))
	grid.place_unit(2, Vector2i(6, 5))
	grid.place_unit(3, Vector2i(6, 6))
	grid.place_unit(4, Vector2i(6, 7))
	var weapon: WeaponState = _weapons.create_state("Chosen_DisruptorRifle")
	var rng: DeterministicRng = DeterministicRng.new(4242)
	var events: Array = []
	var attack: AttackAction = AttackAction.new(marshal, p1, weapon, Vector2i(2, 5), Vector2i(6, 5), false,
		Callable(grid, "cell_kind_at"), _balance, rng, events)
	attack.extra_targets = AttackAction.select_multi_targets(marshal, p1, weapon, Vector2i(2, 5), grid,
		_balance, Callable(self, "_exposed"), [marshal, p1, p2, p3])
	var ap_before: int = marshal.get_ap()
	attack.step()
	var shot_targets: Dictionary = {}
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.kind == BattleEvent.Kind.SHOT_RESOLVED:
			shot_targets[ev.other_id] = true
	_check("三个目标各走了一遍现有开火链（逐发出 SHOT_RESOLVED 的目标数 = %d）" % shot_targets.size(),
		shot_targets.size() == 3 and shot_targets.has(2) and shot_targets.has(3) and shot_targets.has(4))
	_check("一次普攻只花一次 AP（AP %d → %d）" % [ap_before, marshal.get_ap()], marshal.get_ap() < ap_before)
	_check("额外目标也进了伤害结算（三个目标 HP 之和 %d < 60）" % (p1.get_hp() + p2.get_hp() + p3.get_hp()),
		p1.get_hp() + p2.get_hp() + p3.get_hp() < 60)


## 真实入口（§14.4）：AiDriver 决策 → BattleSession 提交 → 元帅的一次普攻真的打到 3 个我方单位。
func _test_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_multi_shot_case", "grid_size": [16, 10], "seed": 17, "units": [
			{"unit_id": 1, "config": "fatui_psychics_marshal", "side": "ENEMY", "cell": [6, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [10, 5], "level1_override": {"HP": 40}},
			{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [10, 6], "level1_override": {"HP": 40}},
			{"unit_id": 4, "config": "anisya", "side": "PLAYER", "cell": [10, 7], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var shot_targets: Dictionary = {}
	for step: int in 240:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SHOT_RESOLVED:
				shot_targets[ev.other_id] = true
		if state == BattleSession.State.BATTLE_OVER or state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		if actor == null:
			break
		if actor.side == UnitState.Side.PLAYER:
			session.end_turn()
			continue
		var decision: AiDecision = driver.submit_one(session, s, pf)
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	_check("真流程：AI 元帅的普攻一共打到 3 个我方单位（%s）" % str(shot_targets.keys()),
		shot_targets.size() == 3 and shot_targets.has(2) and shot_targets.has(3) and shot_targets.has(4))
