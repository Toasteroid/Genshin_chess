class_name BattleAction
extends RefCounted
## 逻辑层：战斗中的一个「可被插队的行动」。
##
## 约定：
##   子类把行动拆成尽量小的原子步，每次 step() 只做一步。
##   step() 返回一个 InterruptContext 表示「本步结束后开放插队」；返回 null 表示不开放。
##   行动可以随时被 abort()（例如移动者被监视射杀，剩余移动取消）。
##
## 本类不感知战斗流程，只描述「自己还有没有下一步」。


enum Status { RUNNING, COMPLETED, ABORTED }

var status: int = Status.RUNNING
## 这个行动是**哪个角色技能**发起的（空 = 不是技能，或是内置动作 结束回合/待机/开门/蹲伏/监视）。
## 唯一消费者：BattleSession.submit 提交时发一条 SKILL_USED（表现层据此飘蓝字「技能：【…】」）。
var skill_id: StringName = &""


## 执行一个原子步，返回本步之后的插入点（null = 不开放插队）。
func step() -> InterruptContext:
	status = Status.COMPLETED
	return null


func is_running() -> bool:
	return status == Status.RUNNING


func is_finished() -> bool:
	return status != Status.RUNNING


func complete() -> void:
	status = Status.COMPLETED


func abort() -> void:
	status = Status.ABORTED


# ---------------------------------------------------------------- 插队排序键
#
# 同一插入点有多个行动要插队时，BattleDirector 按
#   (interrupt_priority 降序, interrupt_motive 降序, interrupt_unit_id 升序)
# 排序后依次压栈。这正是已确认的「监视按 MOTIVE 降序、同值按 ID 升序」的通用形式。


func interrupt_priority() -> int:
	return 0


func interrupt_motive() -> float:
	return 0.0


func interrupt_unit_id() -> int:
	return -1


func label() -> String:
	return "action"


## 是否正在等待外部输入（玩家点技能 / AI 决策）。
## true 时 BattleDirector 会暂停推进，把控制权交回编排层。
func needs_external_input() -> bool:
	return false
