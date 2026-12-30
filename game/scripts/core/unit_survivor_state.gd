class_name UnitSurvivorState
extends RefCounted
## UnitState 的幸存者死亡倒计时（第二关救援；拆自 unit_state.gd，A1 第四刀）。
## 唯一所有者仍是 UnitState：写入口 = UnitState.set_survivor_turns_left / tick_survivor。
## 只是「剩余大回合数」这个数：-1 = 不是幸存者。倒地计时是它的镜像，仍留在 UnitState。

var _turns_left: int = -1


func set_turns(turns: int) -> void:
	_turns_left = turns


func turns_left() -> int:
	return _turns_left


func is_survivor() -> bool:
	return _turns_left >= 0


## 一个大回合过去：递减倒计时（0 以下夹到 0，返回剩余数）
func count_down() -> int:
	if _turns_left < 0:
		return _turns_left
	_turns_left = maxi(0, _turns_left - 1)
	return _turns_left
