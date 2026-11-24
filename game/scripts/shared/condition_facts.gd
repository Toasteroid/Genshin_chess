class_name ConditionFacts
extends RefCounted
## 数据层（零出边）：条件求值用的一份「事实快照」。
##
## 依据：A-04（技能不写死）/ A-12（shared ← systems/* ← core）/ AGENTS §8.2（跨系统只传具名字段）。
## 作用：把「某个单位此刻的状态 + 本事件的上下文」摊平成一组**固定名字**的标量，
##       供 systems/conditions 的纯函数求值。shared 层不认识 UnitState / GridState / BattleEvent。
##
## 不做什么：
##   - 不读文件、不认 Node、不含判定逻辑（只做取值）。
##   - 不持有游戏状态：它是**快照**，谁组谁负责刷新，过期快照是调用方的问题。
##
## 词表只有这一个文件说了算（VOCABULARY）。加一种 fact = 加一行词表 + value_of 一行，
## 测试会断言「词表里每一项都取得到值」，两边漂移会立刻红。

# ---------------------------------------------------------------- 生命 / 资源
var hp: int = 0
var hp_max: int = 0
var will: int = 0
var will_max: int = 0
var ap: int = 0
var ap_max: int = 2
var shield: float = 0.0
var armor: float = 0.0
var def: float = 0.0

# ---------------------------------------------------------------- 状态
var is_active: bool = true
var is_downed: bool = false
var is_dead: bool = false
var is_crouched: bool = false
var on_overwatch: bool = false
var is_retreating: bool = false
## 相对关系：以「这次判定的主体」为基准。事件上下文缺失时保持默认值。
var is_self: bool = false
var is_ally: bool = false

## 身上带的 Hediff id（存在性判定用，走 hediff 原语）
var hediffs: PackedStringArray = PackedStringArray()

# ---------------------------------------------------------------- 事件上下文
## false = 这次判定不在事件里（例如「技能按钮能不能点」），事件类 fact 一律视为缺失。
var has_event_context: bool = false
## 取值见 BattleEvent.kind_name() 的输出（DAMAGE / DOWNED / DIED / ACTION …）
var event_kind: StringName = &""
var damage: float = 0.0
var is_kill: bool = false
var skill_id: StringName = &""
var hediff_id: StringName = &""

# ---------------------------------------------------------------- 词表
## 只在「事件上下文」里存在的 fact：没有上下文时 has_fact() 返回 false，
## 于是引用它们的规则**不会**在按钮可用性判定里误触发。
const EVENT_FACTS: Array[StringName] = [
	&"event_kind", &"damage", &"is_kill", &"skill_id", &"hediff_id",
]

## 全部可用的 fact 名字（唯一真相，校验器读这里）。
const VOCABULARY: Array[StringName] = [
	&"hp", &"hp_max", &"hp_ratio", &"hp_missing",
	&"will", &"will_max", &"will_ratio",
	&"ap", &"ap_max", &"ap_ratio",
	&"shield", &"armor", &"def",
	&"is_active", &"is_downed", &"is_dead", &"is_crouched",
	&"on_overwatch", &"is_retreating", &"is_self", &"is_ally",
	&"event_kind", &"damage", &"is_kill", &"skill_id", &"hediff_id",
]


static func is_known(fact: StringName) -> bool:
	return VOCABULARY.has(fact)


func has_fact(fact: StringName) -> bool:
	if not is_known(fact):
		return false
	if EVENT_FACTS.has(fact):
		return has_event_context
	return true


## 取值。未知 fact 或缺失的上下文 fact 返回 null（求值器据此判 false）。
## 比例类 fact 是**派生值**，不另存字段 —— 避免「两份真相」。
func value_of(fact: StringName) -> Variant:
	match fact:
		&"hp":
			return hp
		&"hp_max":
			return hp_max
		&"hp_ratio":
			return _ratio(hp, hp_max)
		&"hp_missing":
			return maxi(0, hp_max - hp)
		&"will":
			return will
		&"will_max":
			return will_max
		&"will_ratio":
			return _ratio(will, will_max)
		&"ap":
			return ap
		&"ap_max":
			return ap_max
		&"ap_ratio":
			return _ratio(ap, ap_max)
		&"shield":
			return shield
		&"armor":
			return armor
		&"def":
			return def
		&"is_active":
			return is_active
		&"is_downed":
			return is_downed
		&"is_dead":
			return is_dead
		&"is_crouched":
			return is_crouched
		&"on_overwatch":
			return on_overwatch
		&"is_retreating":
			return is_retreating
		&"is_self":
			return is_self
		&"is_ally":
			return is_ally
		&"event_kind":
			return event_kind if has_event_context else null
		&"damage":
			return damage if has_event_context else null
		&"is_kill":
			return is_kill if has_event_context else null
		&"skill_id":
			return skill_id if has_event_context else null
		&"hediff_id":
			return hediff_id if has_event_context else null
	return null


func has_hediff(id: StringName) -> bool:
	return hediffs.has(String(id))


## 比例一律 clamp 到 [0,1]，分母为 0 时返回 0（不产生 INF/NaN 传播到规则里）。
static func _ratio(value: int, maximum: int) -> float:
	if maximum <= 0:
		return 0.0
	return clampf(float(value) / float(maximum), 0.0, 1.0)


## 调试用：把快照摊成一行，日志里能看出「当时是什么状态」。
func describe() -> String:
	return "u(hp=%d/%d, will=%d/%d, ap=%d, shield=%.1f, armor=%.1f, def=%.1f, downed=%s, crouch=%s, ow=%s, event=%s)" % [
		hp, hp_max, will, will_max, ap, shield, armor, def,
		str(is_downed), str(is_crouched), str(on_overwatch),
		str(event_kind) if has_event_context else "<none>",
	]
