extends SceneTree
## vol5 指挥官【权能法度】：近战攻击 3 连击，无视近战武器原本的连击次数（CD2，立刻结束自身回合）。
## 依据 doc/关卡说明/复仇者们/新增敌人单位（小型）.md 第 3–37 行 + 模块清单 §3.5。
## 实现：WeaponState.available_shots(burst_override) → AttackResolver → CombatFireService → AttackAction.burst_override。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

const SKILL_ID: String = "fatui_commander_authority"
const UNIT_ID: String = "fatui_commander"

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
	print("=== vol5 权能法度（近战 3 连击）===")
	_test_data()
	_test_burst_override()
	_test_ai_real_session()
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


func _unit(id: int, side: int, hp: int = 40) -> UnitState:
	var u: UnitState = UnitState.new()
	u.setup(id, side, {"level1": {"HP": hp, "DEF": 0, "SPEED": 4, "SHOOT": 0.5, "STRIKE": 0.5, "WILL": 30, "MOTIVE": 100}, "level2": {}})
	u.set_ap(2)
	return u


func _commander() -> UnitState:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	u.set_ap(2)
	return u


func _test_data() -> void:
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/units/%s.json" % UNIT_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("权能法度数据：effect=melee_burst / burst 3 / CD2 / 结束回合（%s）" % str(raw.get("effect", "")),
		str(raw.get("effect", "")) == "melee_burst" and int(raw.get("burst", 0)) == 3
		and int(raw.get("cd", 0)) == 2 and bool(raw.get("end_turn", false)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var l1: Dictionary = cfg.get("level1", {}) as Dictionary
	var l2: Dictionary = cfg.get("level2", {}) as Dictionary
	var eq: Dictionary = cfg.get("equipment", {}) as Dictionary
	_check("指挥官属性：Inscribed / HP19 / SPEED4 / SHOOT0.58 / STRIKE0.63 / MOTIVE164 / WILL92（%s）" % str(cfg.get("rank", "")),
		str(cfg.get("rank", "")) == "Inscribed" and int(l1.get("HP", 0)) == 19 and int(l1.get("SPEED", 0)) == 4
		and absf(float(l1.get("SHOOT", 0.0)) - 0.58) < 0.001 and absf(float(l1.get("STRIKE", 0.0)) - 0.63) < 0.001
		and int(l1.get("MOTIVE", 0)) == 164 and int(l1.get("WILL", 0)) == 92)
	_check("指挥官减伤：DEF7 / SHOOT_DIM0.10 / STRIKE_DIM0.10 / ARMOR1 / SHIELD5",
		int(l2.get("DEF", 0)) == 7 and absf(float(l2.get("SHOOT_DIM", 0.0)) - 0.10) < 0.001
		and absf(float(l2.get("STRIKE_DIM", 0.0)) - 0.10) < 0.001 and int(l2.get("ARMOR", 0)) == 1 and int(l2.get("SHIELD", 0)) == 5)
	_check("指挥官武器：主 heavysmg / 副 longsword（%s）" % str(eq),
		str(eq.get("main", "")) == "heavysmg" and str(eq.get("side", "")) == "longsword")
	_check("指挥官挂上【权能法度】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


## 连击数覆盖：只影响这一次开火，武器数据不变。
func _test_burst_override() -> void:
	var sword: WeaponState = _weapons.create_state("longsword")
	var base: int = sword.definition.burst
	_check("longsword 原连击数 %d，覆盖成 3 后 available_shots(3)=%d、available_shots(0)=%d" % [base, sword.available_shots(3), sword.available_shots(0)],
		sword.available_shots(3) == 3 and sword.available_shots(0) == base and sword.definition.burst == base)
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 12))
	var cmd: UnitState = _commander()
	var foe: UnitState = _unit(2, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(5, 5))
	grid.place_unit(2, Vector2i(6, 5))
	var weapon: WeaponState = _weapons.create_state("longsword")
	var rng: DeterministicRng = DeterministicRng.new(777)
	var events: Array = []
	var attack: AttackAction = AttackAction.new(cmd, foe, weapon, Vector2i(5, 5), Vector2i(6, 5), false,
		Callable(grid, "cell_kind_at"), _balance, rng, events, null, false)
	attack.burst_override = 3
	attack.step()
	var shots: int = 0
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.kind == BattleEvent.Kind.SHOT_RESOLVED:
			shots += 1
	_check("一次权能法度打出 3 发（SHOT_RESOLVED = %d）" % shots, shots == 3)
	# 不加覆盖时按武器自己的连击数（AP 重新给满，否则会被 no_ap 拒）
	cmd.set_ap(2)
	var events2: Array = []
	var rng2: DeterministicRng = DeterministicRng.new(777)
	var plain: AttackAction = AttackAction.new(cmd, foe, weapon, Vector2i(5, 5), Vector2i(6, 5), false,
		Callable(grid, "cell_kind_at"), _balance, rng2, events2, null, false)
	plain.step()
	var shots2: int = 0
	for raw2: Variant in events2:
		var ev2: BattleEvent = raw2 as BattleEvent
		if ev2 != null and ev2.kind == BattleEvent.Kind.SHOT_RESOLVED:
			shots2 += 1
	_check("普通近战仍按武器自己的连击数（SHOT_RESOLVED = %d，武器 burst = %d）" % [shots2, base], shots2 == base)


## 真实入口：AI 指挥官与相邻我方单位 → 施放权能法度 → 3 发齐射 + CD2。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_authority_case", "grid_size": [12, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [5, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [6, 5], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var sword: WeaponState = s.melee_weapon_of(1)
	_check("场景里指挥官的近战武器 = longsword（%s）" % str(sword.definition.id if sword != null else "null"),
		sword != null and sword.definition.id == "longsword")
	_check("没有这个单位的武器 → melee_weapon_of = null（u99）", s.melee_weapon_of(99) == null)
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var shots: int = 0
	var cast_seen: bool = false
	for step: int in 120:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev == null:
				continue
			if ev.kind == BattleEvent.Kind.SKILL_USED and ev.text == SKILL_ID:
				cast_seen = true
			if ev.kind == BattleEvent.Kind.SHOT_RESOLVED and cast_seen:
				shots += 1
		if cast_seen:
			break   # 只观察第一次施放：本拍里的事件就是这次权能法度的齐射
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
	var commander: UnitState = s.unit_by_id(1)
	_check("AI 真的放了权能法度（SKILL_USED=%s）" % str(cast_seen), cast_seen)
	_check("这次施放打出 3 发（SHOT_RESOLVED = %d）" % shots, shots == 3)
	_check("技能进入 CD2（get_skill_cd = %d）" % commander.get_skill_cd(SKILL_ID),
		commander.get_skill_cd(SKILL_ID) == 2)
