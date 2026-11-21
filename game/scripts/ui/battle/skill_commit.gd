class_name SkillCommit
extends RefCounted
## 表现层：把「按了某个技能」变成可提交的行动（UI-08）。
##
## 只做「装配」：参数从哪来、规则怎么算都不在这里 —— 那是 core 的事。
## 三条纪律与 AttackCommit 一致：rng 用 `session.rng`（R-34）、代价走 `ApEconomy`、
## 不复制任何公式。


## 监视：全 AP 付清 + 结束回合（R-32）；模块化反应（A-02）。
static func build_overwatch(
	unit: UnitState,
	weapon: WeaponState,
	grid: GridState,
	balance: CombatBalance,
	rng: DeterministicRng,
	unit_lookup: Callable,
	register_reaction: Callable,
	events: Array
) -> BattleAction:
	if unit == null or weapon == null or grid == null or balance == null or rng == null:
		return null
	return OverwatchModule.OverwatchAction.new(
		unit, weapon, grid, balance, rng, unit_lookup, register_reaction, events)


## 换弹：1 AP、不结束回合（R-39）。满匣 / 无限弹药 / AP 不足由 ReloadAction 自己拒绝且不白花 AP。
static func build_reload(unit: UnitState, weapon: WeaponState, events: Array) -> BattleAction:
	if unit == null or weapon == null:
		return null
	return ReloadAction.new(unit, weapon, events)
