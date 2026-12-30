extends SceneTree
## vol5 工程兵【信息支援】：为我方（玩家方）3 名作战人员附加【标记】（被命中率 +15%，3 回合，蹲伏解除），CD6 结束回合。
## 数据面 = targets=hostiles + max_targets（与【教条】的 allies 同族，共用 HediffAlliesAction / 同一条 picker 分支）。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

const SKILL_ID: String = "fatui_meteorology_info_support"
const HEDIFF_ID: String = "info_mark"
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
	print("=== vol5 信息支援（3 名我方单位被标记：被命中率 +15%）===")
	_test_data()
	_test_hit_chance_sign()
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
	for path: String in ["res://data/skills/%s.json" % SKILL_ID, "res://data/hediffs/%s.json" % HEDIFF_ID]:
		_check("数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % SKILL_ID)
	_check("信息支援数据：hostiles / max_targets 3 / CD6 / 结束回合 / 3 AP?（ap=%s）" % str(raw.get("ap", "?")),
		str(raw.get("targets", "")) == "hostiles" and int(raw.get("max_targets", 0)) == 3
		and int(raw.get("cd", 0)) == 6 and bool(raw.get("end_turn", false))
		and str(raw.get("hediff", "")) == HEDIFF_ID and str(raw.get("effect", "")) == "ally_buff")
	var h: Dictionary = ConfigLoader.read_json("res://data/hediffs/%s.json" % HEDIFF_ID)
	_check("标记 Hediff：HIT_TAKEN +0.15（flat）/ 3 回合 / 蹲伏解除 / 是 debuff",
		is_equal_approx(float((h.get("flat_per_stack", {}) as Dictionary).get("HIT_TAKEN", 0.0)), 0.15)
		and int(h.get("duration_turns", 0)) == 3 and bool(h.get("cleared_by_crouch", false))
		and bool(h.get("is_debuff", false)))
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % UNIT_ID)
	_check("工程兵挂上【信息支援】（%s）" % str(cfg.get("skills", [])), (cfg.get("skills", []) as Array).has(SKILL_ID))


## 正负号验证：给防守方贴上标记后，攻击方对它的命中率必须【上升】（负的 SHOOT_DIM = 更容易被打中）。
func _test_hit_chance_sign() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(14, 12))
	var attacker: UnitState = _make("fatui_psychics", 1, UnitState.Side.ENEMY)
	var defender: UnitState = _make("anisya", 2, UnitState.Side.PLAYER)
	grid.place_unit(1, Vector2i(3, 5))
	grid.place_unit(2, Vector2i(9, 5))
	var weapon: WeaponState = _weapons.create_state("heavysmg")
	var before: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, weapon, Vector2i(3, 5), Vector2i(9, 5), false,
		Callable(grid, "cell_kind_at"), _balance)
	_check("基线可开火（legal=%s, hit=%.3f）" % [str(before.legal), before.hit_chance], before.legal)
	if not before.legal:
		return
	var definition: HediffDefinition = _hediffs.get_definition(HEDIFF_ID)
	_check("标记定义可查（%s）" % str(definition.id if definition != null else "null"), definition != null)
	if definition == null:
		return
	defender.apply_hediff(definition)
	var after: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, weapon, Vector2i(3, 5), Vector2i(9, 5), false,
		Callable(grid, "cell_kind_at"), _balance)
	# 第 20 轮：新增属性面 HIT_TAKEN（AttackResolver 命中链 ×(1+HIT_TAKEN)）——「被命中率 +15%」按字面生效。
	var taken: float = defender.attributes.get_final(AttributeSet.HIT_TAKEN)
	_check("贴标记后防守方 HIT_TAKEN = %.2f" % taken, is_equal_approx(taken, 0.15))
	_check("命中率上升 %.3f → %.3f（×1.15）" % [before.hit_chance, after.hit_chance],
		after.hit_chance > before.hit_chance)
	_check("增幅正好是 ×1.15（期望 %.4f，实际 %.4f）" % [minf(1.0, before.hit_chance * 1.15), after.hit_chance],
		absf(after.hit_chance - minf(1.0, before.hit_chance * 1.15)) < 0.0005)


func _make(config_id: String, unit_id: int, side: int) -> UnitState:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % config_id)
	var u: UnitState = UnitState.new()
	u.setup(unit_id, side, cfg)
	PassiveSkills.apply(u, cfg)
	u.set_ap(2)
	return u


## 真实入口：AI 工程兵放信息支援 → 玩家方 3 名单位带【标记】 → 工程兵自己不带 → CD6。
func _test_ai_real_session() -> void:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_info_support_case", "grid_size": [16, 12], "seed": 17, "units": [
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
	var cd_at_cast: int = -1
	for step: int in 60:
		var state: int = session.advance()
		for raw: Variant in session.drain_events():
			var ev: BattleEvent = raw as BattleEvent
			if ev != null and ev.kind == BattleEvent.Kind.SKILL_USED and ev.text == SKILL_ID:
				cast_seen = true
				cd_at_cast = s.unit_by_id(1).get_skill_cd(SKILL_ID)
		if cast_seen:
			break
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
	_check("AI 真的放了信息支援（SKILL_USED=%s）" % str(cast_seen), cast_seen)
	var marked: Array = []
	for uid: int in [2, 3, 4]:
		var u: UnitState = s.unit_by_id(uid)
		if u != null and u.has_hediff(HEDIFF_ID):
			marked.append(uid)
	_check("玩家方 3 名单位都带上标记（%s）" % str(marked), marked.size() == 3)
	_check("工程兵自己不带标记（has_hediff=%s）" % str(s.unit_by_id(1).has_hediff(HEDIFF_ID)),
		not s.unit_by_id(1).has_hediff(HEDIFF_ID))
	_check("施放当刻进入 CD（cd_at_cast = %d，6 减去本回合开始的那一次 tick）" % cd_at_cast, cd_at_cast >= 5 and cd_at_cast <= 6)
