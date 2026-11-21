class_name ApEconomy
extends RefCounted
## 逻辑层：行动经济（AP）。纯函数，不持有状态，不引用表现层。
##
## 依据 doc/战棋战斗机制.md【额外补充】与 C5/C7/P0-1（均已确认）：
##   每单位回合开始 AP = 2（常量，后续提升空间是「某行动不消耗 AP」）
##   主武器开火 / 蹲伏 / 监视 / 协助撤退：消耗全部剩余 AP 并结束回合，AP=1 时也可发起
##   换弹：消耗 1 AP，不结束回合
##   副武器射击 / 部分固有技能：消耗 1 AP，不结束回合
##   移动：0 格不消耗；<= SPEED 收 1 AP；SPEED < d <= 2×SPEED 收全部 AP 并结束回合；超过 2×SPEED 不可执行
##
## 契约：扣除前必须先 can_purchase() 校验，禁止先扣后验（AGENTS.md §3.4）。


## 一个单位回合的满 AP（R-27）。`requires_full_ap` 的代价按这个值判。
const FULL_AP: int = 2


## 一次行动的 AP 代价。impossible 表示当前规则下根本不允许执行。
class Cost extends RefCounted:
	var ap: int = 0
	var consumes_all: bool = false
	var ends_turn: bool = false
	var impossible: bool = false
	## 「冲刺」类代价要求**满 AP** 才能发起（用户 2026-11-21 确认，R-44）。
	## 开火/监视/蹲伏/协助撤退这类「收全部 AP」的行动**不**要求满 AP（R-27 明确 AP=1 也可发起）。
	var requires_full_ap: bool = false

	func _init(
		p_ap: int = 0,
		p_consumes_all: bool = false,
		p_ends_turn: bool = false,
		p_impossible: bool = false,
		p_requires_full_ap: bool = false
	) -> void:
		ap = p_ap
		consumes_all = p_consumes_all
		ends_turn = p_ends_turn
		impossible = p_impossible
		requires_full_ap = p_requires_full_ap


## 不消耗 AP 的行动（例如武器特效给的免费射击）。
static func free_action() -> Cost:
	return Cost.new(0, false, false, false)


## 固定消耗若干 AP，可选是否顺带结束回合。
static func fixed_cost(ap: int, ends_turn: bool = false) -> Cost:
	return Cost.new(ap, false, ends_turn, false)


## 消耗全部剩余 AP 并结束回合（射击 / 蹲伏 / 监视 / 协助撤退）。
static func all_remaining() -> Cost:
	return Cost.new(0, true, true, false)


## 换弹：1 AP，不结束回合。
static func reload_cost() -> Cost:
	return Cost.new(1, false, false, false)


## 副武器射击 / 1 AP 技能。
static func minor_action_cost() -> Cost:
	return Cost.new(1, false, false, false)


## 移动的 AP 代价。distance_tiles 用切比雪夫距离计算（BoardMetrics.chebyshev）。
static func move_cost(distance_tiles: int, speed: int) -> Cost:
	if distance_tiles <= 0:
		return Cost.new(0, false, false, false)
	if distance_tiles <= speed:
		return Cost.new(1, false, false, false)
	if distance_tiles <= speed * 2:
		# 冲刺：收全部 AP + 结束回合，且**必须满 AP 才能发起**（R-44）。
		# 否则「先走 1 AP 短移动、再冲刺 2×SPEED」等于 1 AP 换双倍距离。
		return Cost.new(0, true, true, false, true)
	return Cost.new(0, false, false, true)


## AP 是否足够支付该代价。consumes_all 的动作至少需要 1 点 AP。
static func can_purchase(ap_current: int, cost: Cost) -> bool:
	if cost.impossible:
		return false
	if cost.consumes_all:
		# 冲刺要求满 AP（R-44）；其余「收全部 AP」的行动 AP=1 也可发起（R-27）。
		var needed: int = FULL_AP if cost.requires_full_ap else 1
		return ap_current >= needed
	return ap_current >= cost.ap


## 支付后的剩余 AP。
static func ap_after(ap_current: int, cost: Cost) -> int:
	if cost.consumes_all:
		return 0
	return maxi(0, ap_current - cost.ap)
