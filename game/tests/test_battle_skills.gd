extends SceneTree
## UI-20 / UI-21 / UI-22 合并验收：蹲伏、协助撤退、副武器开火。
##
## 三个都在同一批上线（用户 2026-11-21 要求「一起做、一起验收」），
## 所以放在同一个套件里，共用一份装配。

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _hediffs: HediffRegistry = null


func _initialize() -> void:
	print("=== UI-20/21/22：蹲伏 / 协助撤退 / 副武器开火 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_crouch()
	_test_assist_retreat()
	_test_side_fire()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- UI-20 蹲伏

func _test_crouch() -> void:
	print("--- 蹲伏（R-26）---")
	var unit: UnitState = _make_unit(1, {"HP": 16, "DEF": 3}, 2)
	var bow: WeaponState = _registry.create_state("bow_01")
	var definition: HediffDefinition = _hediffs.get_definition("crouch_other")
	_check("蹲伏 Hediff 定义可读", definition != null)
	if definition == null:
		return

	# 武器 -> Hediff 的选择：数据驱动（主武器带 shield 特效才是持盾版）
	_check("拿弓 -> 用 crouch_other", CrouchAction.hediff_id_for(bow) == "crouch_other")
	_check("没有主武器 -> 也是 crouch_other", CrouchAction.hediff_id_for(null) == "crouch_other")

	var events: Array = []
	var action: CrouchAction = CrouchAction.new(unit, definition, events)
	_check("初始没有蹲伏", not unit.is_crouched())
	var context: InterruptContext = action.step()
	_check("蹲伏成功", action.crouched)
	_check("蹲完 AP 清零（消耗全部剩余）", unit.get_ap() == 0)
	_check("蹲伏是 ACTION_END 插入点",
		context != null and context.point == InterruptContext.Point.ACTION_END)
	_check("真的挂上了蹲伏（is_crouched）", unit.is_crouched())
	_check("蹲伏后 DEF = 13（基础 3 + 10）",
		is_equal_approx(unit.attributes.get_final(AttributeSet.DEF), 13.0))
	_check("发出了 crouch 事件（%s）" % str(events.size()), events.size() >= 1)

	# 已经蹲着 -> 拒绝，且不白花 AP
	var again_unit: UnitState = _make_unit(2, {"HP": 16}, 1)
	var again: CrouchAction = CrouchAction.new(again_unit, definition, [])
	again.step()
	again_unit.set_ap(1)
	var rejected: CrouchAction = CrouchAction.new(again_unit, definition, [])
	rejected.step()
	_check("已蹲伏时再次蹲伏被拒", rejected.rejected_reason == "already_crouched")
	_check("被拒时不扣 AP（AP 仍为 1）", again_unit.get_ap() == 1)

	# AP=0 -> no_ap
	var no_ap_unit: UnitState = _make_unit(3, {"HP": 16}, 0)
	var no_ap: CrouchAction = CrouchAction.new(no_ap_unit, definition, [])
	no_ap.step()
	_check("AP=0 时蹲伏被拒（no_ap）", no_ap.rejected_reason == "no_ap" and not no_ap.crouched)


# ---------------------------------------------------------------- UI-21 协助撤退

func _test_assist_retreat() -> void:
	print("--- 协助撤退（R-17）---")
	var helper: UnitState = _make_unit(11, {"HP": 12}, 2, UnitState.Side.PLAYER)
	var victim: UnitState = _make_unit(12, {"HP": 9}, 0, UnitState.Side.PLAYER)
	victim.apply_direct_hp_loss(999)   # 我方 HP 归零 -> 倒地
	_check("测试前置：队友已倒地", victim.is_downed())
	var events: Array = []
	var action: AssistRetreatAction = AssistRetreatAction.new(
		helper, victim, Vector2i(2, 2), Vector2i(3, 3), events)
	var context: InterruptContext = action.step()
	_check("协助撤退成功", action.evacuated)
	_check("目标永久离场（is_retreating）", victim.is_retreating())
	_check("不再算倒地", not victim.is_downed())
	_check("算存活（不是永久死亡）", not victim.is_dead())
	_check("协助者 AP 清零", helper.get_ap() == 0)
	_check("是 ACTION_END 插入点",
		context != null and context.point == InterruptContext.Point.ACTION_END)
	_check("发出了 UNIT_EVACUATED 事件", _has_event(events, BattleEvent.Kind.UNIT_EVACUATED))

	# 不相邻 -> 拒绝
	var helper2: UnitState = _make_unit(13, {"HP": 12}, 2, UnitState.Side.PLAYER)
	var victim2: UnitState = _make_unit(14, {"HP": 9}, 0, UnitState.Side.PLAYER)
	victim2.apply_direct_hp_loss(999)
	var far: AssistRetreatAction = AssistRetreatAction.new(
		helper2, victim2, Vector2i(2, 2), Vector2i(5, 5), [])
	far.step()
	_check("不相邻时拒绝（not_adjacent）", far.rejected_reason == "not_adjacent")
	_check("被拒时目标没被撤走", not victim2.is_retreating())

	# 目标没倒地 -> 拒绝
	var healthy: UnitState = _make_unit(15, {"HP": 12}, 2, UnitState.Side.PLAYER)
	var ally: UnitState = _make_unit(16, {"HP": 12}, 0, UnitState.Side.PLAYER)
	var not_downed: AssistRetreatAction = AssistRetreatAction.new(
		helper, ally, Vector2i(2, 2), Vector2i(3, 2), [])
	not_downed.step()
	_check("目标没倒地时拒绝（target_not_downed）",
		not_downed.rejected_reason == "target_not_downed")

	# 敌方目标 -> 拒绝
	var foe: UnitState = _make_unit(17, {"HP": 9}, 0, UnitState.Side.ENEMY)
	foe.apply_direct_hp_loss(999)
	var wrong_side: AssistRetreatAction = AssistRetreatAction.new(
		helper, foe, Vector2i(2, 2), Vector2i(3, 2), [])
	wrong_side.step()
	_check("不能撤退敌对目标（wrong_side）", wrong_side.rejected_reason == "wrong_side")

	# AP=0 -> 拒绝
	var broke: UnitState = _make_unit(18, {"HP": 12}, 0, UnitState.Side.PLAYER)
	var victim3: UnitState = _make_unit(19, {"HP": 9}, 0, UnitState.Side.PLAYER)
	victim3.apply_direct_hp_loss(999)
	var no_ap: AssistRetreatAction = AssistRetreatAction.new(
		broke, victim3, Vector2i(2, 2), Vector2i(3, 2), [])
	no_ap.step()
	_check("协助者 AP=0 时拒绝（no_ap）", no_ap.rejected_reason == "no_ap")


# ---------------------------------------------------------------- UI-22 副武器开火

func _test_side_fire() -> void:
	print("--- 副武器开火（R-27）---")
	# 副武器射击是「1 AP、不结束回合」，所以代价必须走 minor_action_cost()
	var cost: ApEconomy.Cost = ApEconomy.minor_action_cost()
	_check("副武器代价 = 1 AP", cost.ap == 1)
	_check("副武器不结束回合", not cost.ends_turn)
	_check("主武器代价是「全部剩余并结束回合」",
		ApEconomy.all_remaining().ends_turn)

	var unit: UnitState = _make_unit(21, {"HP": 12, "SHOOT": 0.95}, 2)
	var gun: WeaponState = _registry.create_state("burst_rifle")
	var preview: AttackPreview = AttackPreview.compute(
		unit, _make_unit(22, {"HP": 12}, 0, UnitState.Side.ENEMY), gun, _make_grid(), _balance)
	_check("副武器能算出一份合法预判（%s）" % str(preview.legal), preview.legal)

	# 1 AP 的副武器射击之后：AP 只剩 1，回合不结束
	_check("扣完副武器代价还剩 AP（2 -> 1）",
		ApEconomy.ap_after(2, cost) == 1)
	_check("AP=1 时仍可购买副武器射击", ApEconomy.can_purchase(1, cost))
	_check("AP=0 时不能购买", not ApEconomy.can_purchase(0, cost))


# ---------------------------------------------------------------- 工具


func _make_unit(id: int, level1: Dictionary, ap: int, side: int = UnitState.Side.PLAYER) -> UnitState:
	var config: Dictionary = {
		"level1": {"HP": 12, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.9, "STRIKE": 0.6, "SPEED": 5},
		"level2": {"DEF": 3, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	}
	for key: String in level1.keys():
		(config["level1"] as Dictionary)[key] = level1[key]
	var unit: UnitState = UnitState.new()
	unit.setup(id, side, config)
	unit.set_ap(ap)
	return unit



func _make_grid() -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	for y: int in 10:
		for x: int in 10:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	return grid



func _has_event(events: Array, kind: int) -> bool:
	for event: BattleEvent in events:
		if event.kind == kind:
			return true
	return false



func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
