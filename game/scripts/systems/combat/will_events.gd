class_name CombatWill
extends RefCounted
## 逻辑层公式：意志（士气）。纯函数，不持有状态，不引用表现层。
##
## 依据 doc/战棋战斗机制.md：
##   WILL 归零后，每回合以 100%-(0.3 + WILL上限×0.01) 的概率强制撤退，最低 10%。
##   WILL 上限越高，撤退概率越低（单调递减），因此必须用「减去」而不是「减去上限×系数后取反」。
##
## WILL 的三个损失来源（数值在 balance.json）：
##   受伤      loss_on_damaged（需 LoS + witness_range 内才计入）
##   HP 归零    loss_on_downed
##   死亡      倒地基础上再追加 loss_on_death_extra
##
## Hediff 造成的伤害不触发「受伤」那 1 点，但倒地/死亡惩罚照常（P0-9 = a）。


## 意志归零时的每回合强制撤退概率。
## will_max 是意志「上限」，不是当前值。
static func retreat_chance(
	will_max: float,
	retreat_base: float,
	retreat_per_point: float,
	retreat_min: float
) -> float:
	var raw: float = 1.0 - (retreat_base + will_max * retreat_per_point)
	return maxf(raw, retreat_min)


## 意志是否已崩溃（归零或更低）。
static func is_broken(will_current: float) -> bool:
	return will_current <= 0.0


## 一次「受伤」事件的意志损失。
static func loss_on_damage(loss_on_damaged: int) -> int:
	return loss_on_damaged


## HP 归零瞬间的意志损失。
static func loss_on_downed(loss_on_downed: int) -> int:
	return loss_on_downed


## 死亡瞬间的意志损失（追加在倒地之上）。
static func loss_on_death(loss_on_downed: int, loss_on_death_extra: int) -> int:
	return loss_on_downed + loss_on_death_extra
