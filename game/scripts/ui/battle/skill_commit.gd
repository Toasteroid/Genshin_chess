class_name SkillCommit
extends RefCounted
## 表现层：把「按了某个技能」变成可提交的行动（UI-08）。
##
## 只做「装配」：参数从哪来、规则怎么算都不在这里 —— 那是 core 的事。
## 三条纪律与 AttackCommit 一致：rng 用 `session.rng`（R-34）、代价走 `ApEconomy`、
## 不复制任何公式。


## 监视：全 AP 付清 + 结束回合（R-32）；模块化反应（A-02）。
## registry 是反应来源（A-04：角色配置 + 武器定义）。传 null 属于装配错误 ——
## 构造出来的行动会在 step 里拒绝并报错（A-20 禁止静默降级），不会悄悄变成「没有监视」。
static func build_overwatch(
	unit: UnitState,
	weapon: WeaponState,
	grid: GridState,
	balance: CombatBalance,
	rng: DeterministicRng,
	unit_lookup: Callable,
	register_reaction: Callable,
	events: Array,
	registry: ReactionRegistry
) -> BattleAction:
	if unit == null or weapon == null or grid == null or balance == null or rng == null:
		return null
	return OverwatchModule.OverwatchAction.new(
		unit, weapon, grid, balance, rng, unit_lookup, register_reaction, events, registry)


## 换弹：1 AP、不结束回合（R-39）。满匣 / 无限弹药 / AP 不足由 ReloadAction 自己拒绝且不白花 AP。
static func build_reload(unit: UnitState, weapon: WeaponState, events: Array) -> BattleAction:
	if unit == null or weapon == null:
		return null
	return ReloadAction.new(unit, weapon, events)
## 蹲伏（UI-20）：全部剩余 AP + 结束回合（R-26）。
## 用哪份 Hediff 由 `CrouchAction.hediff_id_for()` 决定（数据驱动），这里只负责取定义。
static func build_crouch(
	unit: UnitState,
	main_weapon: WeaponState,
	registry: HediffRegistry,
	events: Array
) -> BattleAction:
	if unit == null or registry == null:
		return null
	var hediff_id: String = CrouchAction.hediff_id_for(main_weapon)
	var definition: HediffDefinition = registry.get_definition(hediff_id)
	if definition == null:
		push_error("SkillCommit.build_crouch: 找不到蹲伏定义 %s" % hediff_id)
		return null
	return CrouchAction.new(unit, definition, events)


## 协助撤退（UI-21）：相邻 8 格内的倒地队友 -> 永久离场但算存活（R-17）。
## 目标由调用方挑好（场景负责找相邻倒地者）。
static func build_assist_retreat(
	helper: UnitState,
	target: UnitState,
	grid: GridState,
	events: Array,
	p_cost: ApEconomy.Cost = null
) -> BattleAction:
	if helper == null or target == null or grid == null:
		return null
	return AssistRetreatAction.new(
		helper, target,
		grid.get_cell_of(helper.unit_id), grid.get_cell_of(target.unit_id),
		events, p_cost)
