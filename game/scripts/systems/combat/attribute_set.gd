class_name AttributeSet
extends RefCounted
## 逻辑层：单位属性的唯一持有者与聚合器。
##
## 三层属性（用户确认的分层）：
##   一级：HP / SPEED / SHOOT / STRIKE / WILL / MOTIVE —— 固定 6 个
##   二级：DEF / SHOOT_DIM / STRIKE_DIM / ARMOR / SHIELD / DMGMUL / DMGPLUS —— 可增长列表
##   三级：角色私有资源 —— 装备不可以改，但自己与其他角色的技能可以改
##
## 聚合规则（用户确认为全局硬规则）：
##   最终值 = 基础值 × Π连乘因子 × (1 + Σ百分比) + Σ固定值
##
##   「固定加算与固定减算永远在最后计算，不被任何乘法增益放大」——这是 damage.gd
##   的 ATTACK×(1+DMGMUL)+DMGPLUS、以及 ×(1-DIM)-ARMOR 的同一条规则。
##
## 三种修饰类型：
##   flat     : 加 / 减（最后加，永不被乘）
##   percent  : 百分比，来源之间加算（0.2 + 0.3 = +50%），不是连乘
##   multiply : 乘 / 除因子，来源之间连乘（×2 再 ×3 = ×6）
##
## 修正以「来源」为单位登记（一个 Hediff / 一件装备 = 一个来源），
## 过期时整份移除并重算，不需要做减法回滚。


const HP: String = "HP"
const SPEED: String = "SPEED"
const SHOOT: String = "SHOOT"
const STRIKE: String = "STRIKE"
const WILL: String = "WILL"
const MOTIVE: String = "MOTIVE"

const DEF: String = "DEF"
const SHOOT_DIM: String = "SHOOT_DIM"
const STRIKE_DIM: String = "STRIKE_DIM"
const ARMOR: String = "ARMOR"
const SHIELD: String = "SHIELD"
const DMGMUL: String = "DMGMUL"
const DMGPLUS: String = "DMGPLUS"
## 被命中率修正（vol5【标记】等）：加算百分比，+0.15 = 被命中率 +15%。只在 AttackResolver 的命中链消费，
## 不进 LEVEL2_NAMES（单位数据里不写它，只由 Hediff / 装备给）。
const HIT_TAKEN: String = "HIT_TAKEN"

const LEVEL1_NAMES: Array[String] = [HP, SPEED, SHOOT, STRIKE, WILL, MOTIVE]
const LEVEL2_NAMES: Array[String] = [DEF, SHOOT_DIM, STRIKE_DIM, ARMOR, SHIELD, DMGMUL, DMGPLUS]

## 取整前的数值保护步长：100×1.15 在 IEEE754 下是 114.99999999999999，需要先 snap。
const SNAP_STEP: float = 0.000001


## 一个修正来源（Hediff / 装备 / 掩体 / 蹲伏 …）。
class ModifierSource extends RefCounted:
	var flat: Dictionary = {}      ## 属性名 -> 固定加值（可为负）
	var percent: Dictionary = {}   ## 属性名 -> 百分比（0.2 表示 +20%），来源间加算
	var multiply: Dictionary = {}  ## 属性名 -> 连乘因子（2.0 表示 ×2），来源间连乘

	func _init(p_flat: Dictionary = {}, p_percent: Dictionary = {}, p_multiply: Dictionary = {}) -> void:
		flat = p_flat.duplicate()
		percent = p_percent.duplicate()
		multiply = p_multiply.duplicate()


var _level1: Dictionary = {}  ## String -> float（一级基础值）
var _level2: Dictionary = {}  ## String -> float（二级基础值）
var _level3: Dictionary = {}  ## String -> Variant（三级私有资源，可为 int/bool/数组）
var _sources: Dictionary = {} ## String(来源 ID) -> ModifierSource


# ---------------------------------------------------------------- 基础值

## 写入基础值。一级/二级进数值表，其余进三级命名空间（原样存 Variant）。
func set_base(attr: String, value: Variant) -> void:
	if LEVEL1_NAMES.has(attr):
		_level1[attr] = float(value)
	elif LEVEL2_NAMES.has(attr):
		_level2[attr] = float(value)
	else:
		_level3[attr] = value


## 基础值。数值型三级属性也会返回数值，因此同样可以被修饰聚合。
func get_base(attr: String) -> float:
	if _level1.has(attr):
		return float(_level1[attr])
	if _level2.has(attr):
		return float(_level2[attr])
	if _level3.has(attr):
		var raw: Variant = _level3[attr]
		var kind: int = typeof(raw)
		if kind == TYPE_INT or kind == TYPE_FLOAT:
			return float(raw)
	return 0.0


func has_attr(attr: String) -> bool:
	return _level1.has(attr) or _level2.has(attr) or _level3.has(attr)


# ---------------------------------------------------------------- 三级属性（私有资源）

## 直接写三级资源（技能给「层数 / 充能 / 标记」这类非数值状态时用）。
func set_resource(name: String, value: Variant) -> void:
	_level3[name] = value


## 读取三级资源原值。非数值型（bool / 数组 / 字典）必须走这里，get_final 对它们返回 0。
func get_resource(name: String, default_value: Variant = null) -> Variant:
	return _level3.get(name, default_value)


func has_resource(name: String) -> bool:
	return _level3.has(name)


# ---------------------------------------------------------------- 修正来源

## 登记或替换一个修正来源。同 ID 会整体替换（Hediff 刷新持续时间时用）。
func set_modifier(
	source_id: String,
	flat: Dictionary = {},
	percent: Dictionary = {},
	multiply: Dictionary = {}
) -> void:
	_sources[source_id] = ModifierSource.new(flat, percent, multiply)


func remove_modifier(source_id: String) -> void:
	_sources.erase(source_id)


func has_modifier(source_id: String) -> bool:
	return _sources.has(source_id)


func clear_modifiers() -> void:
	_sources.clear()


# ---------------------------------------------------------------- 聚合

## 最终值 = 基础 × Π连乘 × (1 + Σ百分比) + Σ固定值。
## 固定项最后加，因此永远不被任何乘法放大。
func get_final(attr: String) -> float:
	var base_value: float = get_base(attr)
	var total_percent: float = 0.0
	var total_flat: float = 0.0
	var factor: float = 1.0
	for source_id: String in _sources.keys():
		var source: ModifierSource = _sources[source_id] as ModifierSource
		total_percent += float(source.percent.get(attr, 0.0))
		total_flat += float(source.flat.get(attr, 0.0))
		factor *= float(source.multiply.get(attr, 1.0))
	return base_value * factor * (1.0 + total_percent) + total_flat


## 取整后的最终值（HP 等整数属性用）。向下取整，与全局 floor 口径一致。
func get_final_int(attr: String) -> int:
	return int(floor(snappedf(get_final(attr), SNAP_STEP)))


func get_percent_sum(attr: String) -> float:
	var total: float = 0.0
	for source_id: String in _sources.keys():
		total += float((_sources[source_id] as ModifierSource).percent.get(attr, 0.0))
	return total


func get_flat_sum(attr: String) -> float:
	var total: float = 0.0
	for source_id: String in _sources.keys():
		total += float((_sources[source_id] as ModifierSource).flat.get(attr, 0.0))
	return total


func get_multiply_factor(attr: String) -> float:
	var factor: float = 1.0
	for source_id: String in _sources.keys():
		factor *= float((_sources[source_id] as ModifierSource).multiply.get(attr, 1.0))
	return factor


# ---------------------------------------------------------------- 序列化

func to_dict() -> Dictionary:
	var sources: Dictionary = {}
	for source_id: String in _sources.keys():
		var source: ModifierSource = _sources[source_id] as ModifierSource
		sources[source_id] = {
			"flat": source.flat.duplicate(),
			"percent": source.percent.duplicate(),
			"multiply": source.multiply.duplicate(),
		}
	return {
		"level1": _level1.duplicate(),
		"level2": _level2.duplicate(),
		"level3": _level3.duplicate(),
		"sources": sources,
	}


func load_from_dict(data: Dictionary) -> bool:
	if not data.has("level1") or not data.has("level2"):
		push_error("AttributeSet: 存档缺少 level1/level2")
		return false

	_level1.clear()
	_level2.clear()
	_level3.clear()
	_sources.clear()

	var l1: Dictionary = data["level1"] as Dictionary
	for attr: String in l1.keys():
		_level1[attr] = float(l1[attr])
	var l2: Dictionary = data["level2"] as Dictionary
	for attr: String in l2.keys():
		_level2[attr] = float(l2[attr])
	var l3: Dictionary = data.get("level3", {}) as Dictionary
	for attr: String in l3.keys():
		_level3[attr] = l3[attr]

	var sources: Dictionary = data.get("sources", {}) as Dictionary
	for source_id: String in sources.keys():
		var entry: Dictionary = sources[source_id] as Dictionary
		_sources[source_id] = ModifierSource.new(
			entry.get("flat", {}) as Dictionary,
			entry.get("percent", {}) as Dictionary,
			entry.get("multiply", {}) as Dictionary
		)
	return true
