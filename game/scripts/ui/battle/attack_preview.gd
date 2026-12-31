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
##
## 探身（R-46/R-47）**不在这里实现**：判定位置由 `CombatPeek` + `AttackResolver._prepare()` 决定，
## 本类只是把 `attacker_peeked` / `attacker_cell` 摊出来给 UI 画箭头。
##      `preview_volley()` 只做合法性与数值链，不看 AP；`AttackAction` 的默认代价是
##      `ApEconomy.all_remaining()`，本类保持一致。

var legal: bool = false
var reject_reason: String = ""
var distance: int = 0
var is_melee: bool = false
var shots: int = 0
var hit_chance: float = 0.0
## 2026-12-31：不计掩体时的命中率（仅用于瞄准预览 78%(98%) 的括号值；与正式命中链同源）
var hit_chance_without_cover: float = 0.0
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

## 探身（R-46/R-47）：单位站的那格 vs 实际用来结算的「判定位置」。
## UI 用这两格画探身箭头；`used_peek == false` 时两者相同。
var attack_from_cell: Vector2i = Vector2i(-1, -1)
var judgement_cell: Vector2i = Vector2i(-1, -1)
var used_peek: bool = false
## 目标是否正在探身（监视中）：它的判定位置会露出掩体
var target_peeking: bool = false
## 目标的**判定位置**（R-47）。监视中它 ≠ 实际站位：攻击是冲着这一格来的，
## 所以瞄准线应画到这里，否则会出现「线被掩体挡住（红）却照样命中」。
var target_judgement_cell: Vector2i = Vector2i(-1, -1)

## 本次用的武器信息（用户 2026-11-21 要求）：不写清楚就没法解释「为什么贴脸还 out_of_range」
var weapon_name: String = ""
var weapon_max_range: int = 0
var weapon_is_melee: bool = false
## UI-18：本枪的子弹贴图（来自武器定义；空 = 近战或无弹道）
var projectile_path: String = ""
## 两个**实际站位**之间的欧氏距离（判定位置可能不同，这里只用于显示）
var grid_distance: int = 0

## UI-11 数值来源（只抄 resolver 的原值，不在这里重算公式）
var cover_cell: Vector2i = Vector2i(-1, -1)
var cover_kind: int = 0
var cover_bonus: float = 0.0
var defense_value: float = 0.0
var def_pen: float = 0.0
var defense_softness: float = 0.0
var shoot_value: float = 0.0
var free_range: int = 0
## 武器基础攻击与防御方减伤（用于伤害来源标注）
var weapon_attack: float = 0.0
var defense_dim: float = 0.0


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
	out.hit_chance_without_cover = preview.hit_chance_no_cover
	out.evasion = preview.evasion
	out.range_multiplier = preview.range_multiplier
	out.damage_per_hit = preview.damage_per_hit
	out.armor_snapshot = preview.armor_snapshot
	out.expected_damage = preview.hit_chance * float(preview.shots) * preview.damage_per_hit
	out.attack_from_cell = grid.get_cell_of(attacker.unit_id)
	var defender_cell: Vector2i = grid.get_cell_of(defender.unit_id)
	out.grid_distance = BoardMetrics.euclidean_tiles(out.attack_from_cell, defender_cell)
	if weapon != null and weapon.definition != null:
		out.weapon_name = weapon.definition.display_name
		out.weapon_max_range = weapon.definition.max_range
		out.weapon_is_melee = weapon.definition.is_melee()
		out.projectile_path = weapon.definition.projectile
	out.judgement_cell = preview.attacker_cell
	out.used_peek = preview.attacker_peeked
	out.target_peeking = preview.defender_peeked
	out.target_judgement_cell = preview.defender_los_cell
	out.cover_cell = preview.cover_cell
	out.cover_kind = preview.cover_kind
	out.cover_bonus = preview.cover_bonus
	out.defense_value = preview.defense_value
	out.def_pen = preview.def_pen
	out.defense_softness = preview.defense_softness
	out.shoot_value = preview.shoot_value
	out.free_range = preview.free_range
	if weapon != null and weapon.definition != null:
		out.weapon_attack = weapon.definition.attack
	out.defense_dim = preview.defense_dim

	# AP：preview 不管这一项，这里补上（与 AttackAction 默认代价保持一致）
	out.ap_cost = p_ap_cost if p_ap_cost != null else ApEconomy.all_remaining()
	out.affordable = ApEconomy.can_purchase(attacker.get_ap(), out.ap_cost)
	if out.legal and not out.affordable:
		out.legal = false
		out.reject_reason = "no_ap"
	return out


## 拒绝原因的中文说法。**HUD 不许直接显示 `out_of_range` 这种英文枚举**：
## 用户 2026-11-21 就是因为看到一行英文 `out of range` 而以为是 bug（其实是拿短剑打 4 格外的敌人）。
static func reason_text(reason: String) -> String:
	match reason:
		"no_line_of_sight":
			return "视线被挡"
		"out_of_range":
			return "射程外"
		"no_ap":
			return "AP 不足"
		"no_ammo":
			return "没有弹药"
		"target_invalid":
			return "目标不可选"
		"no_weapon":
			return "没有武器"
		"attacker_inactive":
			return "单位无法行动"
		_:
			return "不可开火"


## 是否真的吃了掩体惩罚：有掩体加成本且不计掩体会更高（近战不吃掩体）。
func has_cover_penalty() -> bool:
	return not is_melee and cover_bonus > 0.0 and hit_chance_without_cover > hit_chance + 0.0001


## 瞄准预览的统一文本：吃掩体时 78%(98%)，否则 78%。
func hit_chance_display() -> String:
	var actual: int = int(round(hit_chance * 100.0))
	if has_cover_penalty():
		return "%d%%(%d%%)" % [actual, int(round(hit_chance_without_cover * 100.0))]
	return "%d%%" % actual


## 武器的简短说明：`单手剑｜近战 1 格` / `西风猎弓｜12 格`。
func weapon_text() -> String:
	if weapon_name.is_empty() and weapon_max_range <= 0:
		return "未知武器"
	var range_text: String = "近战 %d 格" % weapon_max_range if weapon_is_melee \
		else "%d 格" % weapon_max_range
	return "%s，%s" % [weapon_name, range_text]


## UI-11：把「这个数字是怎么来的」逐项写出来。**只读**，不参与任何计算。
## 用户 2026-11-21：「可以在游戏界面里把每一项的来源标注出来」。
func sources_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	var defense_evasion: float = 0.0
	if defense_value > 0.0 and defense_value + defense_softness > 0.0:
		defense_evasion = defense_value / (defense_value + defense_softness)
	var cover_name: String = "无"
	if cover_kind == CellKind.Type.IMPASSABLE_COVER:
		cover_name = "不可通过掩体 %s" % str(cover_cell)
	elif cover_kind == CellKind.Type.PASSABLE_COVER:
		cover_name = "可通过掩体 %s" % str(cover_cell)
	out.append("闪避 %.1f%% ＝ DEF %.0f/(%.0f+%.0f)=%.2f%% ＋ 掩体 %.1f%%[%s] － 穿透 %.1f%%" % [
		evasion * 100.0, defense_value, defense_value, defense_softness,
		defense_evasion * 100.0, cover_bonus * 100.0, cover_name, def_pen * 100.0])
	if is_melee:
		out.append("命中 %.1f%% ＝ STRIKE × (1 － 闪避 %.1f%%)" % [hit_chance * 100.0, evasion * 100.0])
	else:
		var over: int = maxi(0, distance - free_range)
		var range_text: String = "必中区 %d 格内 → 1.000" % free_range if over == 0 \
			else "超出必中区 %d 格 → SHOOT %.2f 的 %d 次方" % [over, shoot_value, over]
		out.append("距离系数 %.3f（%s）" % [range_multiplier, range_text])
		out.append("命中 %.1f%% ＝ 距离系数 %.3f × (1 － 闪避 %.1f%%)" % [
			hit_chance * 100.0, range_multiplier, evasion * 100.0])
	out.append("每发伤害 %.2f（武器攻击 %.1f，护甲 %.1f，防御减伤 %.0f%%）" % [
		damage_per_hit, weapon_attack, armor_snapshot, defense_dim * 100.0])
	if has_cover_penalty():
		out.append("不计掩体命中率 %.1f%%（掩体加成 +%.0f%%，实际 %.1f%%）" % [
			hit_chance_without_cover * 100.0, cover_bonus * 100.0, hit_chance * 100.0])
	if used_peek:
		out.append("判定位置 %s（探身，来自站位 %s）" % [str(judgement_cell), str(attack_from_cell)])
	return out


## 供信息面板显示的分行文本（本步只用来打日志/HUD，UI-10 再做正式排版）。
func describe() -> PackedStringArray:
	var lines: PackedStringArray = []
	if not legal:
		# 把「哪把武器、射程多少、实际几格」一起说出来，否则玩家无法理解为什么打不到
		lines.append("不可开火：%s（%s，当前 %d 格）" % [
			reason_text(reject_reason), weapon_text(), grid_distance])
		return lines
	# 连击射击是 0 AP 且不结束回合：必须写在预判首行，否则玩家不知道这一枪为什么能打
	if ap_cost != null and ap_cost.ap == 0 and not ap_cost.consumes_all:
		lines.append("连击射击：0 AP，不结束回合")
	var peek_note: String = ""
	if used_peek:
		peek_note = "（探身至 (%d,%d)）" % [judgement_cell.x, judgement_cell.y]
	lines.append("距离 %d 格，命中 %s，发数 %d%s，%s" % [
		distance, hit_chance_display(), shots, peek_note, weapon_text()])
	lines.append("每发伤害 %.1f，护甲 %.1f，总闪避 %.0f%%" % [damage_per_hit, armor_snapshot, evasion * 100.0])
	lines.append("期望伤害 %.1f" % expected_damage)
	return lines
