class_name DownedTimer
extends RefCounted
## 逻辑层：倒地倒计时的**唯一** roll 入口（R-15 / RULE §11.1）。
##
## 规则：我方 HP 归零 -> 倒地 -> 随机 4~8 个「自己的回合」后死亡；
##       倒地那一回合不递减（RULE §11.2）。
## 边界值来自 data/combat/balance.json 的 downed.turns_min / turns_max —— 调平衡只改配置。
##
## 为什么要单独一个类：
##   这次 roll 有两个触发点：
##     ① 开火结算（AttackResolver，倒地发生在受伤瞬间）
##     ② 回合开始的 Hediff 结算（TurnStartAction，例如被燃烧打倒）
##   各写一遍就会出现两个「4~8」，改一处忘一处。
##
## 随机流：与命中 / 碎甲 / WILL 撤退共用同一条确定性流（R-34）。
## 注意：只有**我方**会倒地，敌方 HP 归零直接死亡，因此不会消耗这次 roll。


static func min_turns(balance: CombatBalance) -> int:
	return 1 if balance == null else maxi(1, balance.downed_turns_min)


static func max_turns(balance: CombatBalance) -> int:
	return 1 if balance == null else maxi(1, balance.downed_turns_max)


## 只 roll 数，不改状态。
static func roll_turns(rng: DeterministicRng, balance: CombatBalance) -> int:
	var low: int = min_turns(balance)
	var high: int = max_turns(balance)
	if high < low:
		high = low
	if rng == null:
		# 没有随机流时退化为最长时限，宁可让角色多活几回合，也不要 1 回合就死
		push_warning("DownedTimer: 没有随机流，倒地倒计时取最大值 %d" % high)
		return high
	return rng.roll_int(low, high)


## roll 并写进单位状态。返回实际写入的回合数（未真正进入倒地时返回 0）。
static func enter_downed_with_roll(
	unit: UnitState,
	rng: DeterministicRng,
	balance: CombatBalance
) -> int:
	if unit == null:
		return 0
	if unit.is_dead() or unit.side == UnitState.Side.ENEMY:
		# 敌人不会倒地（R-15），这里不该被调用
		return 0
	var turns: int = roll_turns(rng, balance)
	unit.enter_downed(turns)
	return turns if unit.is_downed() else 0
