extends SceneTree
## vol5 控制泛化（公用机制）：同一份 ControlAction / ControlFormula 同时服务
##   · 沃雅妮莎【伴尔共沦】（玩家控敌人：115% 基础 / 无限持续 / 补满 HP / 加冕+仆从 Hediff）
##   · 愚人众【心灵的终结】（敌人控我方：90% 或 100% 基础 / 持续 1 回合 / 不补血 / 无 Hediff）
## 依据：doc/关卡说明/复仇者们/新增敌人单位（小型）.md（灵能士兵）、（大型）.md（元帅）、
##       第五章模块清单 §3.2（扩展点，不新建第二个心控模块）。

const ControlFormula = preload("res://scripts/systems/combat/control_formula.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const ControlAction = preload("res://scripts/core/control_action.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

const ENEMY_CFG: String = "res://data/units/fatui_psychics.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== vol5 控制泛化（伴尔共沦 / 心灵的终结 共用一份心控） ===")
	_test_formula()
	_test_unit_control_state()
	_test_action_params()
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


func _unit(unit_id: int, side: int, hp: int = 10, will: int = 0) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, {
		"id": "test_u%d" % unit_id,
		"name": "测试单位",
		"level1": {"HP": hp, "SPEED": 5, "SHOOT": 0.5, "STRIKE": 0.5, "WILL": will, "MOTIVE": 100},
		"level2": {"DEF": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "ARMOR": 0, "SHIELD": 0,
			"DMGMUL": 0, "DMGPLUS": 0},
	})
	return unit


func _test_formula() -> void:
	_check("伴尔共沦口径不变：WILL 46 → 69%%（%.2f）" % ControlFormula.success_chance(46.0),
		absf(ControlFormula.success_chance(46.0) - 0.69) < 0.001)
	_check("心灵的终结 90% 基础：WILL 0 → 0.90 / WILL 30 → 0.60",
		absf(ControlFormula.success_chance(0.0, 0.90) - 0.90) < 0.001
		and absf(ControlFormula.success_chance(30.0, 0.90) - 0.60) < 0.001)
	_check("心灵的终结 90%% 基础：高意志目标被夹到 0（WILL 92 → %.2f）" % ControlFormula.success_chance(92.0, 0.90),
		absf(ControlFormula.success_chance(92.0, 0.90)) < 0.001)
	_check("心灵的终结·I 100% 基础：WILL 0 → 1.00 / WILL 46 → 0.54",
		absf(ControlFormula.success_chance(0.0, 1.00) - 1.00) < 0.001
		and absf(ControlFormula.success_chance(46.0, 1.00) - 0.54) < 0.001)


func _test_unit_control_state() -> void:
	var victim: UnitState = _unit(2, UnitState.Side.PLAYER, 10, 46)
	victim.set_controlled_by(9, UnitState.Side.ENEMY, 1)
	_check("敌方心控我方：被控 / 阵营仍是我方 / 标记为敌方心控 / 剩余 1 回合",
		victim.is_controlled() and victim.side == UnitState.Side.PLAYER
		and victim.is_enemy_controlled() and victim.control_turns_left() == 1)
	_check("被控单位的回合结束 → 到期解除（tick=true）", victim.tick_control_turn())
	_check("解除后：不再被控 / 阵营仍是我方 / 不是敌方心控",
		not victim.is_controlled() and victim.side == UnitState.Side.PLAYER
		and not victim.is_enemy_controlled())

	var pet: UnitState = _unit(3, UnitState.Side.PLAYER, 10, 0)
	pet.set_controlled_by(9, UnitState.Side.ENEMY, 2)
	_check("持续 2 回合：第一次回合结束还剩 1 回合（不解除）",
		not pet.tick_control_turn() and pet.is_controlled() and pet.control_turns_left() == 1)
	_check("第二次回合结束才解除", pet.tick_control_turn() and not pet.is_controlled())

	var forever: UnitState = _unit(4, UnitState.Side.ENEMY, 10, 0)
	forever.set_controlled_by(1)
	_check("伴尔共沦旧语义不变：敌方被玩家控 → side=PLAYER / 无限持续 / 不算敌方心控",
		forever.side == UnitState.Side.PLAYER and forever.control_turns_left() == 0
		and not forever.is_enemy_controlled())
	_check("无限持续的控制不会被回合结束倒计时解除", not forever.tick_control_turn() and forever.is_controlled())
	forever.clear_controlled()
	_check("旧语义保留：clear_controlled 不改阵营（%s）—— 与海为敌自杀不算敌人击杀靠它" % str(forever.side),
		not forever.is_controlled() and forever.side == UnitState.Side.PLAYER)


func _test_action_params() -> void:
	var psychic: UnitState = _unit(9, UnitState.Side.ENEMY, 8, 46)
	var victim: UnitState = _unit(2, UnitState.Side.PLAYER, 10, 0)
	victim.apply_damage(7.0)   # 掉到 3 点血，用来验证「不补血」
	var events: Array = []
	var rng: DeterministicRng = DeterministicRng.new(20261231)
	var action: ControlAction = ControlAction.new(psychic, [victim], null, rng, null, null, events, null,
		{"chance_base": 1.0, "duration_turns": 1, "heal_to_full": false})
	action.step()
	_check("100%% 基础控制必中：目标被敌方心控（turns=%d）" % victim.control_turns_left(),
		victim.is_controlled() and victim.is_enemy_controlled() and victim.control_turns_left() == 1)
	_check("不补血（heal_to_full=false）：HP 仍是 3（%d）" % victim.get_hp(), victim.get_hp() == 3)
	_check("战报记下 control:ok（chance=%.2f）" % _chance_of(events, "control:ok"),
		absf(_chance_of(events, "control:ok") - 1.0) < 0.001)

	# 90% 基础：事件里的成功率就是 0.90（WILL 0）
	var victim2: UnitState = _unit(5, UnitState.Side.PLAYER, 10, 0)
	var events2: Array = []
	var action2: ControlAction = ControlAction.new(psychic, [victim2], null, DeterministicRng.new(7), null, null,
		events2, null, {"chance_base": 0.90, "duration_turns": 1, "heal_to_full": true})
	action2.step()
	var chance2: float = _chance_of(events2, "control:ok")
	if chance2 < 0.0:
		chance2 = _chance_of(events2, "control:fail")
	_check("90%% 基础：掷骰用的成功率 = 0.90（%.2f）" % chance2, absf(chance2 - 0.90) < 0.001)

	# 控制免疫（意志如钢）：无效化，不掷骰
	var immune: UnitState = _unit(6, UnitState.Side.PLAYER, 10, 0)
	immune.add_passive("control_immune")
	var events3: Array = []
	ControlAction.new(psychic, [immune], null, DeterministicRng.new(1), null, null, events3, null,
		{"chance_base": 1.0, "duration_turns": 1}).step()
	_check("控制免疫（意志如钢）无效化：未被控 + 战报 control:immune",
		not immune.is_controlled() and _chance_of(events3, "control:immune") >= 0.0)

	# 伴尔共沦（玩家控敌人）默认参数：补满 HP + 无限持续 + side 变 PLAYER
	var vody: UnitState = _unit(1, UnitState.Side.PLAYER, 10, 0)
	var enemy: UnitState = _unit(7, UnitState.Side.ENEMY, 10, 0)
	enemy.apply_damage(8.0)   # 掉到 2 点血，用来验证伴尔共沦补满 HP
	var skill: Dictionary = ConfigLoader.read_json("res://data/skills/vodyanitsa_charm.json")
	ControlAction.new(vody, [enemy], null, DeterministicRng.new(3), null, null, [], null, skill).step()
	_check("伴尔共沦（读技能 JSON 参数）：敌方被控 → side=PLAYER / 无限持续 / HP 补满",
		enemy.is_controlled() and enemy.side == UnitState.Side.PLAYER
		and enemy.control_turns_left() == 0 and enemy.get_hp() == 10)
	_check("伴尔共沦技能数据显式声明两份 Hediff 与 115% 基础概率",
		str(skill.get("servant_hediff", "")) == "control_servant"
		and str(skill.get("crown_hediff", "")) == "control_crown"
		and absf(float(skill.get("chance_base", 0.0)) - 1.15) < 0.001
		and int(skill.get("duration_turns", -1)) == 0)
	_check("灵能士兵配置存在（心灵的终结的施法者数据）",
		not ConfigLoader.read_json(ENEMY_CFG).is_empty())


## 事件里某条 text 的成功率（amount）；找不到返回 -1。
func _chance_of(events: Array, text: String) -> float:
	for raw: Variant in events:
		var ev: BattleEvent = raw as BattleEvent
		if ev != null and ev.text == text:
			return ev.amount
	return -1.0
