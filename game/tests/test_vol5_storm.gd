extends SceneTree
## vol5 BOSS【暴风】：除施放者外场上所有活跃单位向地图正下方强制失衡位移 9~12 格，不造成伤害，结束自身回合。
## 用户 2026-12-31 bug：薇斯纳 Alter 免疫自己的【暴风】（自己不会位移）。
## 依据 doc/关卡说明/复仇者们/新增敌人单位（大型）.md 第 78 行 + 第五章模块清单 §3.4。
## 复用 Displacement + ImbalanceField（不另写击退）。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const StormActionClass = preload("res://scripts/core/storm_action.gd")

const SKILL_ID: String = "vesna_alter_storm"
const BOSS_ID: String = "Vesna_alter"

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
	print("=== vol5 暴风（全场向下失衡位移）===")
	_test_data()
	_test_action()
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


func _boss() -> UnitState:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % BOSS_ID)
	var u: UnitState = UnitState.new()
	u.setup(1, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	u.set_ap(2)
	return u


func _test_data() -> void:
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/units/%s.json" % BOSS_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("暴风数据：effect=storm / 9~12 格 / 结束回合 / 向下（%s）" % str(raw.get("effect", "")),
		str(raw.get("effect", "")) == "storm" and int(raw.get("min_steps", 0)) == 9
		and int(raw.get("max_steps", 0)) == 12 and bool(raw.get("end_turn", false))
		and str(raw.get("direction", "")) == "down")
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % BOSS_ID)
	var l1: Dictionary = cfg.get("level1", {}) as Dictionary
	var l2: Dictionary = cfg.get("level2", {}) as Dictionary
	var eq: Dictionary = cfg.get("equipment", {}) as Dictionary
	_check("BOSS 属性：BOSS / HP42 / SPEED14 / SHOOT0.85 / STRIKE0.85 / MOTIVE164 / WILL999（%s）" % str(cfg.get("rank", "")),
		str(cfg.get("rank", "")) == "BOSS" and int(l1.get("HP", 0)) == 42 and int(l1.get("SPEED", 0)) == 14
		and absf(float(l1.get("SHOOT", 0.0)) - 0.85) < 0.001 and absf(float(l1.get("STRIKE", 0.0)) - 0.85) < 0.001
		and int(l1.get("MOTIVE", 0)) == 164 and int(l1.get("WILL", 0)) == 999)
	_check("BOSS 减伤：DEF8 / SHOOT_DIM0.15 / STRIKE_DIM0.15 / ARMOR1 / SHIELD7",
		int(l2.get("DEF", 0)) == 8 and absf(float(l2.get("SHOOT_DIM", 0.0)) - 0.15) < 0.001
		and absf(float(l2.get("STRIKE_DIM", 0.0)) - 0.15) < 0.001 and int(l2.get("ARMOR", 0)) == 1 and int(l2.get("SHIELD", 0)) == 7)
	_check("BOSS 武器：主 fatui_inscribed_lasergun / 副 fatui_inscribed_sword（%s）" % str(eq),
		str(eq.get("main", "")) == "fatui_inscribed_lasergun" and str(eq.get("side", "")) == "fatui_inscribed_sword")
	_check("BOSS 挂上【暴风】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


## 纯逻辑：除施放者外场上所有活跃单位（不分敌我）向下 9~12 格、无伤害、结束自身回合。
## 施放者自己免疫（用户 2026-12-31 bug：薇斯纳 Alter 施放暴风时自己不会位移）。
func _test_action() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 24))
	var boss: UnitState = _boss()
	var ally: UnitState = _unit(2, UnitState.Side.ENEMY)
	var foe: UnitState = _unit(3, UnitState.Side.PLAYER)
	var far: UnitState = _unit(4, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(2, 2))
	grid.place_unit(2, Vector2i(5, 3))
	grid.place_unit(3, Vector2i(8, 4))
	grid.place_unit(4, Vector2i(11, 1))
	var units: Array = [boss, ally, foe, far]
	var events: Array = []
	var rng: DeterministicRng = DeterministicRng.new(20261230)
	var action: StormAction = StormActionClass.new(boss, grid, units, rng, null, events, StringName(SKILL_ID), 0, 9, 12)
	action.step()
	var moved_ok: bool = true
	var detail: String = ""
	var other_total: int = 0
	for u: UnitState in [boss, ally, foe, far]:
		var cell: Vector2i = grid.get_cell_of(u.unit_id)
		var dy: int = cell.y - (1 if u == far else (2 if u == boss else (3 if u == ally else 4)))
		detail += "u%d:dy=%d " % [u.unit_id, dy]
		if u == boss:
			if dy != 0:
				moved_ok = false
		else:
			other_total += dy
			if dy < 9 or dy > 12:
				moved_ok = false
	_check("除施放者外三个单位都被向下推了 9~12 格（%s）" % detail, moved_ok)
	_check("施放者免疫自己的【暴风】：BOSS 留在原位 (2,2)（实际 %s）" % str(grid.get_cell_of(boss.unit_id)),
		grid.get_cell_of(boss.unit_id) == Vector2i(2, 2))
	_check("统计只算被推的 3 人（pushed_units=%d / moved_total=%d == %d）" % [action.pushed_units, action.moved_total, other_total],
		action.pushed_units == 3 and action.moved_total == other_total)
	_check("不造成伤害（HP 42/40/40/40 = %d/%d/%d/%d）" % [boss.get_hp(), ally.get_hp(), foe.get_hp(), far.get_hp()],
		boss.get_hp() == 42 and ally.get_hp() == 40 and foe.get_hp() == 40 and far.get_hp() == 40)
	var saw_storm: bool = false
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.text == "storm":
			saw_storm = true
	_check("留下 storm 事件（表现层据此播特效）", saw_storm)
	_check("花掉全部 AP（AP %d）" % boss.get_ap(), boss.get_ap() == 0)


## 真实入口：AiDriver 决策 → BattleSession 提交 → 我方单位被向下推走。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_storm_case", "grid_size": [20, 24], "seed": 17, "units": [
			{"unit_id": 1, "config": BOSS_ID, "side": "ENEMY", "cell": [2, 2]},
			{"unit_id": 2, "config": "anisya", "side": "PLAYER", "cell": [8, 3], "level1_override": {"HP": 40}},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	# BOSS 自第 26 轮起带固定行动循环（§3.12：第 1 回合是翔风剑）—— 本测试只验「暴风」本身，
	# 先把循环清空让它走自由 AI（循环顺序另有守卫 test_vol5_boss_cycle）。
	var boss_unit: UnitState = s.unit_by_id(1)
	if boss_unit != null:
		boss_unit.action_cycle.clear()
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf = s.make_pathfinder()
	var foe: UnitState = s.unit_by_id(2)
	var start_cell: Vector2i = s.grid.get_cell_of(2)
	var boss_start_cell: Vector2i = s.grid.get_cell_of(1)
	var saw_storm: bool = false
	var first_storm_delta: int = -1
	for step: int in 200:
		var before: Vector2i = s.grid.get_cell_of(2)
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.text == "storm":
				saw_storm = true
				if first_storm_delta < 0:
					first_storm_delta = s.grid.get_cell_of(2).y - before.y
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
	var end_cell: Vector2i = s.grid.get_cell_of(2)
	_check("AI 真的放了【暴风】（storm 事件=%s）" % str(saw_storm), saw_storm)
	_check("第一次暴风把我方单位向下推了 9~12 格（Δy=%d）" % first_storm_delta,
		first_storm_delta >= 9 and first_storm_delta <= 12)
	_check("反复施放累计推到底（%s → %s，Δy=%d）" % [str(start_cell), str(end_cell), end_cell.y - start_cell.y],
		end_cell.y - start_cell.y >= 9 and end_cell.y <= 23)
	_check("被推走也没有掉血（HP %d）" % foe.get_hp(), foe.get_hp() == 40)
	_check("真实 AI 流程里 BOSS 自己免疫暴风：始终留在 %s（实际 %s）" % [str(boss_start_cell), str(s.grid.get_cell_of(1))],
		s.grid.get_cell_of(1) == boss_start_cell)
