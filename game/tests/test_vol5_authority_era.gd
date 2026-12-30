extends SceneTree
## vol5 巴格拉米扬元帅【威权时代】（角色技能 / 被动）—— doc/关卡说明/复仇者们/新增敌人单位（大型）.md 第 32 行：
##   被动。自身 HP 每次下降时，立刻在本次其他单位行动后获得自己的 1 个回合，
##   且该回合的 2 点 AP 全部用于移动（不能用于其他任何操作）。优先寻找我方最少单位数量具有 LoS 的掩体后阵位。
## 另：【有限自卫】= 剧情专属演出（决战章 wait unit_dead 等元帅阵亡 + 演出），不是角色技能（无 data/skills 文件）。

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
	print("=== vol5 威权时代（元帅被动）===")
	_test_data()
	_test_hp_drop_marks()
	_test_marker_not_added()
	await _test_session_extra_turn()
	_test_snapshot()
	_test_ai_move_only()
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
	var path: String = "res://data/skills/fatui_marshal_authority_era.json"
	_check("技能数据文件存在 %s" % path.get_file(), FileAccess.file_exists(ProjectSettings.globalize_path(path)))
	var skill: Dictionary = ConfigLoader.read_json(path)
	_check("威权时代数据：passive / effect=authority_era / ap=2（%s/%s/%s）" % [str(skill.get("kind", "")), str(skill.get("effect", "")), str(skill.get("ap", ""))],
		str(skill.get("kind", "")) == "passive" and str(skill.get("effect", "")) == "authority_era" and int(skill.get("ap", 0)) == 2)
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics_marshal.json")
	var skills: Array = cfg.get("skills", []) as Array
	_check("元帅单位数据登记了 fatui_marshal_authority_era（%s）" % str(skills), skills.has("fatui_marshal_authority_era"))
	_check("【有限自卫】不是角色技能：data/skills 下没有 marshal 的 limited_defense 技能文件",
		not FileAccess.file_exists(ProjectSettings.globalize_path("res://data/skills/fatui_marshal_limited_defense.json")))


func _test_hp_drop_marks() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics_marshal.json")
	var u: UnitState = UnitState.new()
	u.setup(9, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	_check("入场后带 authority_era 被动标记", u.has_passive("authority_era"))
	_check("初始待兑现次数 = 0", u.authority_era_turns() == 0)
	u.apply_damage(5.0)
	_check("只打掉护盾（HP 没掉）→ 不涨（shield=%d hp=%d turns=%d）" % [int(u.get_shield()), u.get_hp(), u.authority_era_turns()],
		u.authority_era_turns() == 0)
	u.apply_direct_hp_loss(3)
	_check("HP 掉 3 → 待兑现 +1（%d）" % u.authority_era_turns(), u.authority_era_turns() == 1)
	u.apply_direct_hp_loss(2)
	_check("HP 再掉 2 → 待兑现 +1（%d，每次下降都算）" % u.authority_era_turns(), u.authority_era_turns() == 2)
	u.consume_authority_era_turn()
	_check("消费 1 次 → 剩 1（%d）" % u.authority_era_turns(), u.authority_era_turns() == 1)


func _test_marker_not_added() -> void:
	var plain_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics.json")
	var plain: UnitState = UnitState.new()
	plain.setup(10, UnitState.Side.ENEMY, plain_cfg)
	PassiveSkills.apply(plain, plain_cfg)
	plain.apply_direct_hp_loss(3)
	_check("普通灵能士兵没有 authority_era，掉血不涨（%d）" % plain.authority_era_turns(),
		not plain.has_passive("authority_era") and plain.authority_era_turns() == 0)


func _scenario() -> BattleScenario:
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "vol5_authority_era_case", "grid_size": [14, 14], "seed": 23, "units": [
			{"unit_id": 1, "config": "anisya", "side": "PLAYER", "cell": [5, 5], "level1_override": {"HP": 999}},
			{"unit_id": 2, "config": "fatui_psychics_marshal", "side": "ENEMY", "cell": [2, 2]},
		]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	return s


func _test_session_extra_turn() -> void:
	var s: BattleScenario = _scenario()
	_check("真流程场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var grid: GridState = session.grid
	session.begin()
	var st: int = session.advance()
	_check("先轮到 6 速的 anisya（current=u%d state=%d）" % [session.current_unit().unit_id if session.current_unit() != null else -1, st],
		st == BattleSession.State.WAITING_INPUT and session.current_unit() != null and session.current_unit().unit_id == 1)
	var marshal: UnitState = s.unit_by_id(2)
	# anisya 的回合里 marshal 掉血（HP 下降）→ 记 1 次待兑现
	marshal.apply_direct_hp_loss(3)
	_check("掉血后待兑现 1 次（%d）" % marshal.authority_era_turns(), marshal.authority_era_turns() == 1)
	var on_enter: Callable = func(u: int, c: Vector2i) -> void:
		grid.place_unit(u, c)
	var is_alive: Callable = func(u: int) -> bool:
		return (s.unit_by_id(u) as UnitState).is_active()
	var anisya: UnitState = s.unit_by_id(1)
	var anisya_ap_before: int = anisya.get_ap()
	var move: MoveAction = MoveAction.new(1, [Vector2i(5, 4)] as Array[Vector2i], on_enter, is_alive, 0.0,
		ApEconomy.move_cost(1, 6), Callable(anisya, "spend_ap"))
	_check("提交 anisya 移动成功", session.submit(move))
	session.advance()
	_check("marshal 立刻插队获得额外回合（current=u%d）" % [session.current_unit().unit_id if session.current_unit() != null else -1],
		session.current_unit() != null and session.current_unit().unit_id == 2 and session.is_extra_turn_active())
	_check("额外回合 AP=2 / 只能移动 / 标记已设（ap=%d move_only=%s）" % [marshal.get_ap(), str(marshal.is_move_only_turn())],
		marshal.get_ap() == 2 and marshal.is_move_only_turn())
	_check("anisya 的 AP 已扣 1（%d→%d），回合被暂停而不是结束" % [anisya_ap_before, anisya.get_ap()],
		anisya.get_ap() == anisya_ap_before - 1 and session.current_unit().unit_id == 2)
	# 只能移动：其他动作被拒 + 留日志（AGENTS §11）
	var weapon: WeaponState = s.main_weapon_of(2)
	var reload_action: ReloadAction = ReloadAction.new(marshal, weapon, [])
	var rejected: bool = not session.submit(reload_action)
	_check("AP 不能用于换弹：ReloadAction 被拒", rejected)
	_check("被拒后当前仍是 marshal 的额外回合、AP 未动（ap=%d）" % marshal.get_ap(),
		session.current_unit().unit_id == 2 and marshal.get_ap() == 2)
	# 两步移动（每步 1 AP）把 2 点 AP 全用在移动上
	var on_enter2: Callable = func(u: int, c: Vector2i) -> void:
		grid.place_unit(u, c)
	var is_alive2: Callable = func(u: int) -> bool:
		return (s.unit_by_id(u) as UnitState).is_active()
	var m1: MoveAction = MoveAction.new(2, [Vector2i(2, 3), Vector2i(2, 4)] as Array[Vector2i], on_enter2, is_alive2, 0.0,
		ApEconomy.move_cost(2, 3), Callable(marshal, "spend_ap"))
	_check("提交 marshal 移动（2 步）成功", session.submit(m1))
	session.advance()
	_check("走完后额外回合仍在（AP 1 / current=u%d）" % [session.current_unit().unit_id if session.current_unit() != null else -1],
		marshal.get_ap() == 1 and session.current_unit() != null and session.current_unit().unit_id == 2 and session.is_extra_turn_active())
	var m2: MoveAction = MoveAction.new(2, [Vector2i(2, 5)] as Array[Vector2i], on_enter2, is_alive2, 0.0,
		ApEconomy.move_cost(1, 3), Callable(marshal, "spend_ap"))
	_check("提交 marshal 第二次移动成功", session.submit(m2))
	session.advance()
	_check("AP 用完 → 额外回合收尾、回到被插队的 anisya（current=u%d extra=%s）" % [
		session.current_unit().unit_id if session.current_unit() != null else -1, str(session.is_extra_turn_active())],
		session.current_unit() != null and session.current_unit().unit_id == 1 and not session.is_extra_turn_active())
	_check("收尾后 marshal：move_only 已清、AP 0、待兑现 0（%s/%d/%d）" % [str(marshal.is_move_only_turn()), marshal.get_ap(), marshal.authority_era_turns()],
		not marshal.is_move_only_turn() and marshal.get_ap() == 0 and marshal.authority_era_turns() == 0)
	_check("marshal 真的走动了（现在在 (2,5)：%s）" % str(grid.get_cell_of(2)), grid.get_cell_of(2) == Vector2i(2, 5))
	_check("anisya 的回合恢复正常（AP 仍是 %d）" % anisya.get_ap(), anisya.get_ap() == anisya_ap_before - 1)
	await process_frame


func _test_snapshot() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_psychics_marshal.json")
	var u: UnitState = UnitState.new()
	u.setup(9, UnitState.Side.ENEMY, cfg)
	PassiveSkills.apply(u, cfg)
	u.apply_direct_hp_loss(3)
	u.set_move_only_turn(true)
	var saved: Dictionary = u.to_dict()
	_check("快照写出 authority_era_turns=1 / move_only_turn=true（%s / %s）" % [str(saved.get("authority_era_turns", "-")), str(saved.get("move_only_turn", "-"))],
		int(saved.get("authority_era_turns", -1)) == 1 and bool(saved.get("move_only_turn", false)))
	var restored: UnitState = UnitState.new()
	restored.setup(9, UnitState.Side.ENEMY, cfg)
	var ok: bool = restored.load_from_dict(saved, func(_id: String) -> Variant: return null)
	_check("快照回读后仍是 1 / true（ok=%s）" % str(ok),
		ok and restored.authority_era_turns() == 1 and restored.is_move_only_turn())

func _test_ai_move_only() -> void:
	var s: BattleScenario = _scenario()
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var grid: GridState = session.grid
	var pf: BattlePathfinder = s.make_pathfinder()
	var marshal: UnitState = s.unit_by_id(2)
	var anisya: UnitState = s.unit_by_id(1)
	var weapon: WeaponState = s.main_weapon_of(2)
	var weights: AiWeights = AiWeightsClass.load_from()
	var kind_of: Callable = Callable(grid, "cell_kind_at")
	marshal.set_move_only_turn(true)
	var decision: AiDecision = AiBrain.decide(marshal, grid.get_cell_of(2), weapon, pf, [anisya], grid,
		kind_of, _balance, weights, [], [], &"", null, {}, null, s)
	_check("威权时代回合：AI 只给 MOVE（kind=%s reason=%s）" % [AiDecision.kind_name(decision.kind), decision.reason],
		decision.kind == AiDecision.Kind.MOVE and decision.reason == "authority_era_cover")
	_check("落点不是原地、路径非空（dest=%s steps=%d）" % [str(decision.dest_cell), decision.path.size()],
		not decision.path.is_empty() and decision.dest_cell != grid.get_cell_of(2))
	marshal.set_move_only_turn(false)
	var normal: AiDecision = AiBrain.decide(marshal, grid.get_cell_of(2), weapon, pf, [anisya], grid,
		kind_of, _balance, weights, [], [], &"", null, {}, null, s)
	_check("关闭 move_only 后不再是 authority_era 决策（%s）" % AiDecision.kind_name(normal.kind),
		normal.reason != "authority_era_cover")
