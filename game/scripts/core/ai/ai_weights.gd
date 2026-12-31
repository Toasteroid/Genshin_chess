class_name AiWeights
extends RefCounted
## 数据层视图：AI 的全部可调权重（data/ai/weights.json）。
##
## 立场：AI 的行为倾向也是「可调数值」，所以和战斗平衡一样放配置，
## 代码里不留魔法数字（AGENTS.md §3.2 的同一精神）。
## 本类不认识任何单位 / 棋盘，只负责把 JSON 变成强类型字段。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const DEFAULT_PATH: String = "res://data/ai/weights.json"

## 每点期望 HP 伤害值多少分
var hp_damage: float = 1.0
## 每点期望护盾伤害值多少分（打盾有价值，但不如打血）
var shield_damage: float = 0.35
## 期望能打掉目标全部 HP 时的一次性奖励
var lethal: float = 30.0
## 目标越残血越优先：×(1 − hp/max_hp)
var low_hp: float = 6.0
## 落点「从这里能开火」的奖励（决定 AI 是否愿意为了射击去移动）
var move_fire_bonus: float = 40.0
## 掩体闪避百分比 × 此值（例如 +20% 掩体 = 20×0.3 分）
var cover_scale: float = 12.0
## 每个「打不到我」的敌人给的奖励（站在挡视线的地形后面）
var safe_from_enemy: float = 8.0
## 每接近最近敌人 1 格的奖励（保证 AI 会主动缩短距离，战斗不会僵持）
var approach_scale: float = 1.5
## 每走 1 格的成本（省 AP、少走弯路）
var travel_penalty: float = 0.5
## T-108 AI 治疗：自己血量低于这个比例就给自己包扎（0.5 = 50%）
var heal_self_below: float = 0.5
## 队友血量低于这个比例才值得用掉自己的绷带
var heal_ally_below: float = 0.5
## 只救这个距离（切比雪夫格数）内的队友
var heal_ally_radius: int = 8
## T-111：**为了更好射击位置而移动**要高出「原地开火」多少比例才值得走（0.15 = 15%）
## 太小会让 AI 为了零点几分的差别反复走位，太大则永远不动（退化成 v1）。
var reposition_margin: float = 0.15

# ---------------------------------------------------------------- v2 战术站位

## 远程「过近区」起点 = 射程 × 这个比例。低于它就往后撤（把敌人卡在射程边缘）。
var band_low_ratio: float = 0.35
## 站在射程带的**外沿**给的最大奖励（按 [lo, max_range] 线性增长）。
var band_bonus: float = 4.0
## 每深入过近区 1 格的扣分（驱动「往后跳」）。
var too_close_penalty: float = 3.0
## 每超出射程 1 格的扣分（驱动「拉近距离」）。
var too_far_penalty: float = 3.0

## 能开火本身的奖励（从该格至少打得到一个目标）。没有它，AI 会躲在打不到人的房间里。
var fire_bonus: float = 25.0

## 敌人处于「监视」时，威胁权重放大：进入它的射界会被反应射击（反应射击也算站位成本）。
var overwatch_threat_mult: float = 1.6
## 我方站位能覆盖（视线+射程内）的敌人越多，越适合落地开监视：每个敌人给的加分。
var overwatch_cover_bonus: float = 0.6

## 近战贴到武器射程内的奖励（冲脸到位）。
var melee_reach_bonus: float = 6.0
## 近战每差 1 格的扣分（驱动主动冲脸）。
var charge_pull: float = 4.0

## 威胁图：拿不到敌人武器时的默认射程（格）。
var danger_default_reach: int = 12
## 威胁权重参考值：权重 = clamp(武器 attack / 本值, 0.5, 2.0)，重火力更吓人。
var threat_attack_ref: float = 8.0

## 威胁半径：只把这么多格内的敌人算作「会打到我」（避免对远处敌人过度躲藏）。
var threat_radius: int = 10
## 每个「能打到我」的敌人扣的暴露分。
var exposure_penalty: float = 2.5
## 完全打不到我（视线被挡）时的奖励。只做并列裁决，不能盖过「能不能开火」。
var unseen_bonus: float = 2.0

## 走位的绝对门槛：新落点至少要比原地高这么多分才值得动。
var min_improvement: float = 0.5

## 编队集火：命中本回合集火目标时的目标选择加分（小队协调器黑板）。
var focus_bonus: float = 6.0
## P3 协同原语权重（角色/指令/原语统一从数据读取）
var screen_bonus: float = 6.0
var protect_threat_bonus: float = 6.0
var anchor_bonus: float = 5.0
var cover_share_penalty: float = 2.0
var crossfire_bonus: float = 3.0
var threat_priority_bonus: float = 3.0
var flank_target_bonus: float = 3.0

# ---------------------------------------------------------------- 特殊风格可选权重（默认 0 = 关闭，不影响既有 AI）

## 逃跑/保持距离类风格（炮手/幽灵）：希望的与我方最近距离（格，0=关闭）
var flee_distance: int = 0
## 每离最近我方单位 1 格（不超过 flee_distance）的加分
var flee_per_tile: float = 0.0
## 显形逃跑/走位时距最近我方单位的最大切比雪夫距离（格，0=关闭）。
## 幽灵 profile 用 6：失去隐身状态后不会跑到我方 6 格之外。
var flee_leash_distance: int = 0
## 与最近友军保持不太远：允许的最大距离（格，0=关闭）
var ally_spacing_radius: int = 0
## 超过 ally_spacing_radius 后每格的扣分
var ally_spacing_penalty: float = 0.0
## 塔卫：站到目标后侧（把目标推向其他我方单位）的加分
var flank_bonus: float = 4.0
## P2.1：近战武器偏好权重（tactical.behaviors.melee_bias × 本值，加到近战武器期望收益上）
var melee_bias_bonus: float = 18.0

# ---------------------------------------------------------------- P2.2 统一动作候选评分
## 技能候选相对最高站位/攻击分的固定加分（默认让技能保持较高优先级；统一评分，可由数据调整）
var skill_candidate_bonus: float = 10.0
var skill_heal_bonus: float = 8.0
var skill_summon_bonus: float = 10.0
var skill_buff_bonus: float = 6.0
var skill_control_bonus: float = 6.0
var skill_attack_bonus: float = 5.0
var skill_shield_bonus: float = 4.0
var skill_other_bonus: float = 4.0
## 兜底候选基础分（统一与攻击/移动/技能比较，不是优先级硬编码）
var reload_candidate_bonus: float = 30.0
var overwatch_candidate_bonus: float = 8.0
var flee_candidate_bonus: float = 9.5
var approach_candidate_bonus: float = 12.0
var open_door_candidate_bonus: float = 0.0
var crouch_candidate_bonus: float = 2.0

# ---------------------------------------------------------------- P2.3 承诺与滞后
## 保持已承诺目标的加分；新目标原始分必须超过「旧分 + switch_threshold」才算明显更好。
var target_commit_bonus: float = 6.0
var target_switch_threshold: float = 4.0
## 保持已承诺站位/锚点的加分；切换阈值同理。
var position_commit_bonus: float = 3.0
var position_switch_threshold: float = 2.0
## 跨 AP 计划保持加分与承诺 TTL（回合数，current_round <= expires_round 有效）。
var plan_commit_bonus: float = 3.0
var commitment_ttl_rounds: int = 3

# ---------------------------------------------------------------- 2026-12-31 反抖动：近期落点惩罚
## 候选落点是最近走过/站过的格子时扣的高额分（不硬禁止；撤退/无目标接敌/无其他路时走强制例外）。
var revisit_cell_penalty: float = 80.0
## 近期落点记忆回看窗口（回合数，含当前回合；round >= current_round - window 有效）。
var revisit_window_rounds: int = 3
## 每单位最多记忆多少个最近落点（去重、保留最新）。
var revisit_memory_limit: int = 4

static func from_dict(data: Dictionary) -> AiWeights:
	var weights: AiWeights = AiWeights.new()
	weights.hp_damage = float(data.get("hp_damage", weights.hp_damage))
	weights.shield_damage = float(data.get("shield_damage", weights.shield_damage))
	weights.lethal = float(data.get("lethal", weights.lethal))
	weights.low_hp = float(data.get("low_hp", weights.low_hp))
	weights.move_fire_bonus = float(data.get("move_fire_bonus", weights.move_fire_bonus))
	weights.cover_scale = float(data.get("cover_scale", weights.cover_scale))
	weights.safe_from_enemy = float(data.get("safe_from_enemy", weights.safe_from_enemy))
	weights.approach_scale = float(data.get("approach_scale", weights.approach_scale))
	weights.travel_penalty = float(data.get("travel_penalty", weights.travel_penalty))
	weights.reposition_margin = float(data.get("reposition_margin", weights.reposition_margin))
	weights.band_low_ratio = float(data.get("band_low_ratio", weights.band_low_ratio))
	weights.band_bonus = float(data.get("band_bonus", weights.band_bonus))
	weights.too_close_penalty = float(data.get("too_close_penalty", weights.too_close_penalty))
	weights.too_far_penalty = float(data.get("too_far_penalty", weights.too_far_penalty))
	weights.overwatch_threat_mult = float(data.get("overwatch_threat_mult", weights.overwatch_threat_mult))
	weights.overwatch_cover_bonus = float(data.get("overwatch_cover_bonus", weights.overwatch_cover_bonus))
	weights.fire_bonus = float(data.get("fire_bonus", weights.fire_bonus))
	weights.melee_reach_bonus = float(data.get("melee_reach_bonus", weights.melee_reach_bonus))
	weights.charge_pull = float(data.get("charge_pull", weights.charge_pull))
	weights.danger_default_reach = int(data.get("danger_default_reach", weights.danger_default_reach))
	weights.threat_attack_ref = float(data.get("threat_attack_ref", weights.threat_attack_ref))
	weights.threat_radius = int(data.get("threat_radius", weights.threat_radius))
	weights.exposure_penalty = float(data.get("exposure_penalty", weights.exposure_penalty))
	weights.unseen_bonus = float(data.get("unseen_bonus", weights.unseen_bonus))
	weights.min_improvement = float(data.get("min_improvement", weights.min_improvement))
	weights.focus_bonus = float(data.get("focus_bonus", weights.focus_bonus))
	weights.screen_bonus = float(data.get("screen_bonus", weights.screen_bonus))
	weights.protect_threat_bonus = float(data.get("protect_threat_bonus", weights.protect_threat_bonus))
	weights.anchor_bonus = float(data.get("anchor_bonus", weights.anchor_bonus))
	weights.cover_share_penalty = float(data.get("cover_share_penalty", weights.cover_share_penalty))
	weights.crossfire_bonus = float(data.get("crossfire_bonus", weights.crossfire_bonus))
	weights.threat_priority_bonus = float(data.get("threat_priority_bonus", weights.threat_priority_bonus))
	weights.flank_target_bonus = float(data.get("flank_target_bonus", weights.flank_target_bonus))
	weights.flee_distance = int(data.get("flee_distance", weights.flee_distance))
	weights.flee_per_tile = float(data.get("flee_per_tile", weights.flee_per_tile))
	weights.flee_leash_distance = int(data.get("flee_leash_distance", weights.flee_leash_distance))
	weights.ally_spacing_radius = int(data.get("ally_spacing_radius", weights.ally_spacing_radius))
	weights.ally_spacing_penalty = float(data.get("ally_spacing_penalty", weights.ally_spacing_penalty))
	weights.flank_bonus = float(data.get("flank_bonus", weights.flank_bonus))
	weights.melee_bias_bonus = float(data.get("melee_bias_bonus", weights.melee_bias_bonus))
	weights.skill_candidate_bonus = float(data.get("skill_candidate_bonus", weights.skill_candidate_bonus))
	weights.skill_heal_bonus = float(data.get("skill_heal_bonus", weights.skill_heal_bonus))
	weights.skill_summon_bonus = float(data.get("skill_summon_bonus", weights.skill_summon_bonus))
	weights.skill_buff_bonus = float(data.get("skill_buff_bonus", weights.skill_buff_bonus))
	weights.skill_control_bonus = float(data.get("skill_control_bonus", weights.skill_control_bonus))
	weights.skill_attack_bonus = float(data.get("skill_attack_bonus", weights.skill_attack_bonus))
	weights.skill_shield_bonus = float(data.get("skill_shield_bonus", weights.skill_shield_bonus))
	weights.skill_other_bonus = float(data.get("skill_other_bonus", weights.skill_other_bonus))
	weights.reload_candidate_bonus = float(data.get("reload_candidate_bonus", weights.reload_candidate_bonus))
	weights.overwatch_candidate_bonus = float(data.get("overwatch_candidate_bonus", weights.overwatch_candidate_bonus))
	weights.flee_candidate_bonus = float(data.get("flee_candidate_bonus", weights.flee_candidate_bonus))
	weights.approach_candidate_bonus = float(data.get("approach_candidate_bonus", weights.approach_candidate_bonus))
	weights.open_door_candidate_bonus = float(data.get("open_door_candidate_bonus", weights.open_door_candidate_bonus))
	weights.crouch_candidate_bonus = float(data.get("crouch_candidate_bonus", weights.crouch_candidate_bonus))
	weights.target_commit_bonus = float(data.get("target_commit_bonus", weights.target_commit_bonus))
	weights.target_switch_threshold = float(data.get("target_switch_threshold", weights.target_switch_threshold))
	weights.position_commit_bonus = float(data.get("position_commit_bonus", weights.position_commit_bonus))
	weights.position_switch_threshold = float(data.get("position_switch_threshold", weights.position_switch_threshold))
	weights.plan_commit_bonus = float(data.get("plan_commit_bonus", weights.plan_commit_bonus))
	weights.commitment_ttl_rounds = int(data.get("commitment_ttl_rounds", weights.commitment_ttl_rounds))
	weights.revisit_cell_penalty = float(data.get("revisit_cell_penalty", weights.revisit_cell_penalty))
	weights.revisit_window_rounds = int(data.get("revisit_window_rounds", weights.revisit_window_rounds))
	weights.revisit_memory_limit = int(data.get("revisit_memory_limit", weights.revisit_memory_limit))
	var heal: Dictionary = data.get("heal", {}) as Dictionary
	weights.heal_self_below = float(heal.get("self_hp_ratio_below", weights.heal_self_below))
	weights.heal_ally_below = float(heal.get("ally_hp_ratio_below", weights.heal_ally_below))
	weights.heal_ally_radius = int(heal.get("ally_radius", weights.heal_ally_radius))
	return weights


## 读不到配置时退回类内默认值（不静默失败：会 push_error 提示）。
static func load_from(path: String = DEFAULT_PATH) -> AiWeights:
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("AiWeights: 权重配置读取失败，使用内置默认值：%s" % path)
		return AiWeights.new()
	return from_dict(data)


func to_dict() -> Dictionary:
	return {
		"hp_damage": hp_damage,
		"shield_damage": shield_damage,
		"lethal": lethal,
		"low_hp": low_hp,
		"move_fire_bonus": move_fire_bonus,
		"cover_scale": cover_scale,
		"safe_from_enemy": safe_from_enemy,
		"approach_scale": approach_scale,
		"travel_penalty": travel_penalty,
		"reposition_margin": reposition_margin,
		"band_low_ratio": band_low_ratio,
		"band_bonus": band_bonus,
		"too_close_penalty": too_close_penalty,
		"too_far_penalty": too_far_penalty,
		"overwatch_threat_mult": overwatch_threat_mult,
		"overwatch_cover_bonus": overwatch_cover_bonus,
		"fire_bonus": fire_bonus,
		"melee_reach_bonus": melee_reach_bonus,
		"charge_pull": charge_pull,
		"danger_default_reach": danger_default_reach,
		"threat_attack_ref": threat_attack_ref,
		"threat_radius": threat_radius,
		"exposure_penalty": exposure_penalty,
		"unseen_bonus": unseen_bonus,
		"min_improvement": min_improvement,
		"focus_bonus": focus_bonus,
		"screen_bonus": screen_bonus,
		"protect_threat_bonus": protect_threat_bonus,
		"anchor_bonus": anchor_bonus,
		"cover_share_penalty": cover_share_penalty,
		"crossfire_bonus": crossfire_bonus,
		"threat_priority_bonus": threat_priority_bonus,
		"flank_target_bonus": flank_target_bonus,
		"flee_distance": flee_distance,
		"flee_per_tile": flee_per_tile,
		"flee_leash_distance": flee_leash_distance,
		"ally_spacing_radius": ally_spacing_radius,
		"ally_spacing_penalty": ally_spacing_penalty,
		"flank_bonus": flank_bonus,
		"melee_bias_bonus": melee_bias_bonus,
		"skill_candidate_bonus": skill_candidate_bonus,
		"skill_heal_bonus": skill_heal_bonus,
		"skill_summon_bonus": skill_summon_bonus,
		"skill_buff_bonus": skill_buff_bonus,
		"skill_control_bonus": skill_control_bonus,
		"skill_attack_bonus": skill_attack_bonus,
		"skill_shield_bonus": skill_shield_bonus,
		"skill_other_bonus": skill_other_bonus,
		"reload_candidate_bonus": reload_candidate_bonus,
		"overwatch_candidate_bonus": overwatch_candidate_bonus,
		"flee_candidate_bonus": flee_candidate_bonus,
		"approach_candidate_bonus": approach_candidate_bonus,
		"open_door_candidate_bonus": open_door_candidate_bonus,
		"crouch_candidate_bonus": crouch_candidate_bonus,
		"target_commit_bonus": target_commit_bonus,
		"target_switch_threshold": target_switch_threshold,
		"position_commit_bonus": position_commit_bonus,
		"position_switch_threshold": position_switch_threshold,
		"plan_commit_bonus": plan_commit_bonus,
		"commitment_ttl_rounds": commitment_ttl_rounds,
		"revisit_cell_penalty": revisit_cell_penalty,
		"revisit_window_rounds": revisit_window_rounds,
		"revisit_memory_limit": revisit_memory_limit,
		"heal": {
			"self_hp_ratio_below": heal_self_below,
			"ally_hp_ratio_below": heal_ally_below,
			"ally_radius": heal_ally_radius,
		},
	}
