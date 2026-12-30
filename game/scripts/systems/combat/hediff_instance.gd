class_name HediffInstance
extends RefCounted
## 逻辑层：一个挂在单位身上的 Hediff 实例（定义 + 层数 + 剩余回合）。
##
## 生命周期的口径见 HediffDefinition 的头注释（P0-3 已确认）。
## 每个实例持有一个独立的 AttributeSet 修饰源 ID，因此同一个 Hediff
## 在不同单位身上互不干扰。


var definition: HediffDefinition
var stacks: int = 1
var remaining_turns: int = 0
## AttributeSet 中的修饰源 ID（形如 "hediff:burning:12"）
var source_id: String = ""


func _init(p_definition: HediffDefinition = null, p_stacks: int = 1, p_remaining: int = -1) -> void:
	definition = p_definition
	stacks = maxi(1, p_stacks)
	if p_remaining < 0:
		remaining_turns = definition.duration_turns if definition != null else 1
	else:
		remaining_turns = p_remaining


# ---------------------------------------------------------------- 叠层

## 重新施加一次。已满层时只刷新持续时间（B5），不增加层数。
func reapply() -> void:
	if definition == null:
		return
	if stacks < definition.max_stacks:
		stacks += 1
	remaining_turns = definition.duration_turns


func is_full() -> bool:
	return definition != null and stacks >= definition.max_stacks


# ---------------------------------------------------------------- 修饰

func flat() -> Dictionary:
	if definition == null:
		return {}
	return _scaled(definition.flat_per_stack, float(stacks))


func percent() -> Dictionary:
	if definition == null:
		return {}
	return _scaled(definition.percent_per_stack, float(stacks))


## 连乘因子按层数做幂次：配置里写 ×2、2 层就是 ×4。
func multiply() -> Dictionary:
	if definition == null:
		return {}
	var out: Dictionary = {}
	for attr: String in definition.multiply_per_stack.keys():
		out[attr] = pow(float(definition.multiply_per_stack[attr]), float(stacks))
	return out


## 自己回合开始时对 AP 上限的修正（每层累积；负值 = 降低上限）。
func ap_max_delta() -> int:
	if definition == null:
		return 0
	return definition.ap_max_delta * stacks


## 本回合开始时应造成的扣血（每层累积，基础值；不读条件）。
func tick_damage() -> int:
	if definition == null:
		return 0
	return definition.tick_damage * stacks


## 按当前护盾/护甲条件取本回合扣血（真实伤害仍由 settle_hediff_at 走 apply_direct_hp_loss）。
func tick_damage_for(shield: float, armor: float) -> int:
	if definition == null:
		return 0
	return definition.tick_damage_for(stacks, shield, armor)


func tick_ignores_defense() -> bool:
	return definition != null and definition.tick_ignores_defense


func cleared_by_crouch() -> bool:
	return definition != null and definition.cleared_by_crouch


# ---------------------------------------------------------------- 回合推进

## 回合开始：先由调用方结算效果，再调用本函数递减。
## 返回 true 表示应当被移除。
func advance_turn() -> bool:
	remaining_turns -= 1
	return remaining_turns <= 0


# ---------------------------------------------------------------- 序列化

func to_dict() -> Dictionary:
	return {
		"id": definition.id if definition != null else "",
		"stacks": stacks,
		"remaining_turns": remaining_turns,
		"source_id": source_id,
	}


static func _scaled(table: Dictionary, factor: float) -> Dictionary:
	var out: Dictionary = {}
	for attr: String in table.keys():
		out[attr] = float(table[attr]) * factor
	return out
