class_name AttackPreview
extends RefCounted
## 表现层：把「我要打他」整理成能显示的东西（UI-05）。
##
## 三条纪律：
##   1. **不复制任何公式**：命中/闪避/伤害链的唯一真相是 `AttackResolver._prepare()`（A-21），
##      本类只调 `AttackResolver.preview_volley()` 并把结果摊平。
##   2. **探身推导只在这里写一次**：`defender_is_exposed = 目标正在监视`（R-13），
##      别的地方不许再推导一遍。
##   3. **补上 preview 不管的那一项：AP 是否付得起**（R-27 / AGENTS §3.4 先验后扣）。
##      `preview_volley()` 只做合法性与数值链，不看 AP；`AttackAction` 的默认代价是
##      `ApEconomy.all_remaining()`，本类保持一致。

var legal: bool = false
var reject_reason: String = ""
var distance: int = 0
var is_melee: bool = false
var shots: int = 0
var hit_chance: float = 0.0
## 总闪避率（DEF + 掩体 - 穿透），供右栏「为什么打不中」展示
var evasion: float = 0.0
var range_multiplier: float = 1.0
var damage_per_hit: float = 0.0
var armor_snapshot: float = 0.0
## 期望总量 = 每发命中率 × 发数 × 每发伤害（不扣护甲碎甲，仅用于排序参考）
var expected_damage: float = 0.0
var ap_cost: ApEconomy.Cost = null
var affordable: bool = false
var attacker_id: int = -1
var defender_id: int = -1


## R-13：**探身 == 该单位正处于监视状态**。这是全项目唯一一处推导，
## `AttackPreview` 与 `AttackCommit` 都必须走它，禁止各写一遍。
static func defender_exposed(defender: UnitState) -> bool:
	return defender != null and defender.is_on_overwatch()


## 算一次预判。p_ap_cost 为空时按主武器开火规则取 `all_remaining()`。
static func compute(
	attacker: UnitState,
	defender: UnitState,
	weapon: WeaponState,
	grid: GridState,
	balance: CombatBalance,
	p_ap_cost: ApEconomy.Cost = null
) -> AttackPreview:
	var out: AttackPreview = AttackPreview.new()
	if attacker == null or defender == null or grid == null or balance == null:
		out.reject_reason = "attacker_inactive"
		return out
	out.attacker_id = attacker.unit_id
	out.defender_id = defender.unit_id

	var defender_is_exposed: bool = defender_exposed(defender)
	var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, weapon,
		grid.get_cell_of(attacker.unit_id), grid.get_cell_of(defender.unit_id),
		defender_is_exposed,
		Callable(grid, "cell_kind_at"),
		balance
	)
	out.legal = preview.legal
	out.reject_reason = preview.reject_reason
	out.distance = preview.distance
	out.is_melee = preview.is_melee
	out.shots = preview.shots
	out.hit_chance = preview.hit_chance
	out.evasion = preview.evasion
	out.range_multiplier = preview.range_multiplier
	out.damage_per_hit = preview.damage_per_hit
	out.armor_snapshot = preview.armor_snapshot
	out.expected_damage = preview.hit_chance * float(preview.shots) * preview.damage_per_hit

	# AP：preview 不管这一项，这里补上（与 AttackAction 默认代价保持一致）
	out.ap_cost = p_ap_cost if p_ap_cost != null else ApEconomy.all_remaining()
	out.affordable = ApEconomy.can_purchase(attacker.get_ap(), out.ap_cost)
	if out.legal and not out.affordable:
		out.legal = false
		out.reject_reason = "no_ap"
	return out


## 供信息面板显示的分行文本（本步只用来打日志/HUD，UI-10 再做正式排版）。
func describe() -> PackedStringArray:
	var lines: PackedStringArray = []
	if not legal:
		lines.append("不可开火：%s" % reject_reason)
		return lines
	lines.append("距离 %d 格｜命中 %.0f%%｜发数 %d" % [distance, hit_chance * 100.0, shots])
	lines.append("每发伤害 %.1f｜护甲 %.1f｜总闪避 %.0f%%" % [damage_per_hit, armor_snapshot, evasion * 100.0])
	lines.append("期望伤害 %.1f" % expected_damage)
	return lines
