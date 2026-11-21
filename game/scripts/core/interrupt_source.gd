class_name InterruptSource
extends RefCounted
## 逻辑层：一个「中断源」——在插入点判断自己是否要插队。
##
## 监视、借机攻击、反应格挡、队友掩护、台词触发的技能……全部实现为 InterruptSource，
## 战斗流程本身不需要为它们各写一条特例分支。
##
## 「同一触发源在同一插入点只触发一次」由来源自己维护状态
## （例如监视一旦触发就清除自己的监视标记）。


## 越高越先插队。同一优先级再按 MOTIVE 降序、ID 升序。
var priority: int = 0


## 返回本次插入点要执行的行动列表（Array[BattleAction]）。空数组表示不插队。
func poll(_context: InterruptContext) -> Array:
	return []


func label() -> String:
	return "interrupt_source"
