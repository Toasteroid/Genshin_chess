class_name AttackCommit
extends RefCounted
## 表现层：把「确认开火」变成一条**可提交**的 AttackAction（UI-06）。
##
## 四条红线：
##   1. 合法性 / 命中链的唯一真相仍是 `AttackResolver`（A-21）—— 本类不算任何公式；
##   2. **rng 必须用 `session.rng`**（R-34：单一全局确定性流），绝不许自己 new 一个；
##   3. AP 代价走 `ApEconomy`（`AttackAction` 默认 `all_remaining()`，R-27），不写死数字；
##   4. 探身推导复用 `AttackPreview.defender_exposed()`（R-13 唯一处），不重复实现。
##
## 连击（R-10）走 `build_combo`：0 AP、不结束回合、**不能循环**（内层 allow_combo = false）。
## 普通开火仍然 `allow_combo = false` —— 只有「欠账」存在时才会构造连击行动，避免同一枪双重计欠。
## 士气广播必须挂上：`on_damage` 传 `session.broadcast_damage_will`，否则受伤不会掉队友意志（R-19/R-20）。


## 构造一次开火。任一必要参数缺失、或调用方传来的成本不合法时返回 null。
static func build(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	grid: GridState,
	balance: CombatBalance,
	rng: DeterministicRng,
	events: Array,
	on_damage: Callable = Callable(),
	p_cost: ApEconomy.Cost = null,
	candidates: Array = []
) -> AttackAction:
	if attacker == null or defender == null or weapon == null \
			or grid == null or balance == null or rng == null:
		return null
	var attack: AttackAction = AttackAction.new(
		attacker, defender, weapon,
		grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id),
		AttackPreview.defender_exposed(defender),
		Callable(grid, "cell_kind_at"),
		balance, rng, events,
		p_cost,           # null → AttackAction 自己取 ApEconomy.all_remaining()
		true              # allow_combo：命中且武器带连击特效、且还有弹药 -> 欠一次免费射击（R-10）
	)
	if on_damage.is_valid():
		attack.on_damage = on_damage
	# 【一心三用】：攻击者带这个被动时再挑 N-1 个额外目标（挑目标唯一入口 = AttackAction.select_multi_targets）。
	# 普通单位 multi_shot_targets()=1 → 返回空数组，行为与以前完全一致。
	attack.extra_targets = AttackAction.select_multi_targets(
		attacker, defender, weapon, grid.get_cell_of(attacker.unit_id), grid, balance,
		Callable(AttackPreview, "defender_exposed"), candidates)
	return attack


## 连击（R-10）：0 AP、不结束回合、不能循环。合法性（欠账 / 弹药）由
## ComboShotAction 与 AttackResolver 各自校验，本类只做装配。
static func build_combo(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	grid: GridState,
	balance: CombatBalance,
	rng: DeterministicRng,
	events: Array,
	on_damage: Callable = Callable()
) -> ComboShotAction:
	if attacker == null or defender == null or weapon == null \
			or grid == null or balance == null or rng == null:
		return null
	var combo: ComboShotAction = ComboShotAction.build(
		attacker, defender, weapon,
		grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id),
		AttackPreview.defender_exposed(defender),
		Callable(grid, "cell_kind_at"),
		balance, rng, events
	)
	if combo != null and on_damage.is_valid():
		combo.set_on_damage(on_damage)
	return combo
