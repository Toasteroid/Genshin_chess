extends SceneTree
## vol5 愚人众工程兵【火力支援】：以 3 名我方（玩家方）作战人员为中心，各自标定 3×3 轰炸区；
## 施放者的下一个自己回合开始时，对所有轰炸区内的人员造成 12 点必中伤害。CD6，立刻结束回合。
## 根因（审计 P0-2）：待落弹状态在 UnitState 里是「单数」，而需求是「复数」（3 个各自有身份的落弹区）。
## 口径来源：新增敌人单位（小型）.md 第 175 行；「3 名我方作战人员」的选点沿用同段相邻【信息支援】的既有口径。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")

const SKILL_ID: String = "fatui_meteorology_fire_support"
const UNIT_ID: String = "fatui_meteorology"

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
	print("=== vol5 火力支援（3 个 3×3 落弹区）===")
	_test_data()
	_test_shape()
	_test_pending_list_state()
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


func _test_data() -> void:
	var path: String = "res://data/skills/%s.json" % SKILL_ID
	_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	if not FileAccess.file_exists(ProjectSettings.globalize_path(path)):
		return
	var raw: Dictionary = ConfigLoader.read_json(path)
	_check("火力支援数据：hostiles / max_targets 3 / area_strike / radius 1 / 3×3（skip_corners=false） / 12 伤害 / CD6 / 结束回合",
		str(raw.get("targets", "")) == "hostiles" and int(raw.get("max_targets", 0)) == 3
		and str(raw.get("effect", "")) == "area_strike" and int(raw.get("radius", 0)) == 1
		and raw.get("skip_corners", true) == false and int(raw.get("damage", 0)) == 12
		and int(raw.get("cd", 0)) == 6 and bool(raw.get("end_turn", false)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("工程兵挂上【火力支援】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


func _test_shape() -> void:
	var nine: Array = AreaStrikeFormulaClass.cells_for(Vector2i(5, 5), 1, false)
	_check("3×3 不去角 = 9 格（实际 %d）" % nine.size(), nine.size() == 9)
	_check("3×3 是实心方形（含四角）", nine.has(Vector2i(4, 4)) and nine.has(Vector2i(6, 6))
		and nine.has(Vector2i(4, 6)) and nine.has(Vector2i(6, 4)))


## 待落弹状态：一个施放者可以同时挂 N 个落弹区，每个区都有自己的中心 / 格 / 伤害。
func _test_pending_list_state() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.ENEMY, cfg)
	_check("初始没有待落弹区", unit.area_strikes().is_empty())
	var centers: Array[Vector2i] = [Vector2i(4, 4), Vector2i(9, 4), Vector2i(9, 9)]
	for c: Vector2i in centers:
		unit.add_area_strike(c, AreaStrikeFormulaClass.cells_for(c, 1, false), 12, "fire_support")
	var zones: Array = unit.area_strikes()
	_check("登记 3 个落弹区后仍是 3 个（实际 %d）" % zones.size(), zones.size() == 3)
	var kept_centers: Array = []
	var all_nine: bool = true
	for raw: Variant in zones:
		var z: Dictionary = raw as Dictionary
		kept_centers.append(z.get("center", Vector2i(-1, -1)))
		if (z.get("cells", []) as Array).size() != 9 or int(z.get("damage", 0)) != 12 \
				or str(z.get("label", "")) != "fire_support":
			all_nine = false
	_check("每个区各自保留中心 / 9 格 / 12 伤害 / label（%s）" % str(kept_centers),
		all_nine and kept_centers == centers)
	_check("has_area_strike() 对列表也成立", unit.has_area_strike())
	var data: Dictionary = unit.to_dict()
	var restored: UnitState = UnitState.new()
	restored.load_from_dict(data, Callable())
	var back: Array = restored.area_strikes()
	var back_centers: Array = []
	for raw2: Variant in back:
		back_centers.append((raw2 as Dictionary).get("center", Vector2i(-1, -1)))
	_check("存档回读后仍是 3 个区、中心逐项一致（%s）" % str(back_centers),
		back.size() == 3 and back_centers == centers)
	unit.clear_area_strikes()
	_check("清除后 area_strikes 为空且 has_area_strike=false",
		unit.area_strikes().is_empty() and not unit.has_area_strike())


## 真实入口：AI 工程兵放火力支援 → 3 个落弹区的中心 = 3 名玩家单位所在格 →
## 下一个自己回合开始，3 名玩家单位各吃 12 点必中伤害。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_fire_support_case", "grid_size": [16, 12], "seed": 17, "units": [
			{"unit_id": 1, "config": UNIT_ID, "side": "ENEMY", "cell": [3, 5]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [12, 5], "level1_override": {"HP": 40}},
			{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [12, 7], "level1_override": {"HP": 40}},
			{"unit_id": 4, "config": "anisya", "side": "PLAYER", "cell": [12, 9], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var cast_seen: bool = false
	var zone_centers: Array = []
	var hp_before: Array = []
	for step: int in 400:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.text == SKILL_ID:
				cast_seen = true
				for z: Variant in s.unit_by_id(1).area_strikes():
					zone_centers.append((z as Dictionary).get("center", Vector2i(-1, -1)))
				for uid: int in [2, 3, 4]:
					hp_before.append(s.unit_by_id(uid).get_hp())
		if cast_seen and hp_before.size() == 3 and s.unit_by_id(2).get_hp() < int(hp_before[0]):
			break
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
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
	_check("AI 真的放了火力支援（SKILL_USED=%s）" % str(cast_seen), cast_seen)
	var expected_centers: Array = [Vector2i(12, 5), Vector2i(12, 7), Vector2i(12, 9)]
	zone_centers.sort()
	expected_centers.sort()
	_check("3 个落弹区的中心 = 3 名玩家单位所在格（%s）" % str(zone_centers), zone_centers == expected_centers)
	var dropped: Array = []
	for i: int in range(hp_before.size()):
		var uid2: int = [2, 3, 4][i]
		dropped.append(int(hp_before[i]) - s.unit_by_id(uid2).get_hp())
	_check("下个自己回合开始，3 名单位各吃 12 点必中伤害（掉血 %s）" % str(dropped), dropped == [12, 12, 12])
