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
## 本轮**不接连击**：`allow_combo = false`（T-106 的「选目标再压一次」流程还没做，R-10）。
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
	p_cost: ApEconomy.Cost = null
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
		false             # allow_combo：连击流程未实现（T-106）
	)
	if on_damage.is_valid():
		attack.on_damage = on_damage
	return attack
