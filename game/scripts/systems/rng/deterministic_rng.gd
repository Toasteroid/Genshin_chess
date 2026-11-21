class_name DeterministicRng
extends RefCounted
## 逻辑层：可存档的确定性随机流。
##
## 依据 P0-3（已确认）：
##   单一全局流。任何一次投骰（命中 / 闪避 / 碎甲 / 燃烧 / 倒地倒计时）都推进同一个计数器。
##   种子与当前位置一起存档，因此：
##     读档后不做任何其他动作，重试同一枪 -> 结果完全相同（不能裸 SL）
##     先做别的战术动作 -> 序列被推进 -> 结果不同（允许这种 SL）
##
## 实现：封装 Godot 的 RandomNumberGenerator，它的 seed 与 state 都是可序列化的 int，
## 恢复时先写 seed 再写 state 即可精确回到同一点。


var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _seed: int = 0
## 最近一次**真正投出**的 [0,1) 随机值；-1 表示上次判定是「必中/必空」没投骰。
## 只用于把「为什么没命中」打进日志（诊断用，不参与规则）。
var last_roll: float = -1.0


func _init(seed_value: int = 0) -> void:
	set_seed(seed_value)


## 重置到某个种子的起点。Godot 的 seed setter 本身就会把内部状态重算，
## 因此这里绝不能额外写 state = 0 —— 那会把所有种子抹平成同一条序列。
func set_seed(seed_value: int) -> void:
	_seed = seed_value
	_rng.seed = seed_value


func get_seed() -> int:
	return _seed


## [0.0, 1.0) 的浮点随机数。每次调用推进一次序列。
func roll_float() -> float:
	last_roll = _rng.randf()
	return last_roll


## 按概率判定。chance <= 0 恒假，chance >= 1 恒真，但两种情况都不推进序列，
## 避免「必中」这类判定凭空消耗随机数、导致后续序列意外错位。
func roll_chance(chance: float) -> bool:
	if chance <= 0.0:
		last_roll = -1.0
		return false
	if chance >= 1.0:
		last_roll = -1.0
		return true
	last_roll = _rng.randf()
	return last_roll < chance


## [min_value, max_value] 闭区间整数。会推进序列。
func roll_int(min_value: int, max_value: int) -> int:
	if max_value <= min_value:
		return min_value
	return _rng.randi_range(min_value, max_value)


# ---------------------------------------------------------------- 序列化
#
# seed 与 state 都是 64 位整数，而 JSON 的数字是 double（53 位有效位），
# 直接存数字会静默丢精度，读档后序列就变了。必须存成字符串。

func to_dict() -> Dictionary:
	return {
		"seed": str(_seed),
		"state": str(_rng.state),
	}


func load_from_dict(data: Dictionary) -> bool:
	if not data.has("seed") or not data.has("state"):
		push_error("DeterministicRng: 存档缺少 seed/state")
		return false
	_seed = int(str(data["seed"]))
	_rng.seed = _seed
	_rng.state = int(str(data["state"]))
	return true
