class_name ConditionFacts
extends RefCounted
## 数据层（零出边）：**单个单位**的状态快照 —— 条件求值的事实来源之一。
##
## 依据：A-04（技能写配置）/ A-12（shared ← systems/* ← core）/ AGENTS §8.2（跨系统只传具名字段）。
##
## 为什么拆成两层（2026-11-23 用户补强）：
##   条件经常同时在说**两个**单位 ——「敌人的血量低于 30%」「拥有该技能的人正在开监视」。
##   所以：
##     ConditionFacts   —— 一个单位的事实（本文件）
##     ConditionContext —— 这次判定的角色槽位（self / source / target）+ 事件上下文
##   规则用可选字段 target 指名看哪个槽位（默认 self），这是**词表的一列**，不是新原语。
##
## 不做什么：不读文件、不认 Node、不认识 UnitState、不含判定逻辑（只做取值）。
##         不持有游戏状态 —— 它是快照，谁组谁负责刷新。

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
## 相对标记：由事实组装方按**本次判定的 self** 填好（跨单位条件不用自己算阵营）。
var is_self: bool = false
var is_ally: bool = false

## 身上的 Hediff id（存在性判定走 hediff 原语）
var hediffs: PackedStringArray = PackedStringArray()

## 单位事实的词表（唯一真相）。加一种 fact = 加一行词表 + value_of 一行；
## 测试会断言「词表里每一项都取得到值」，两边漂移会立刻红。
const VOCABULARY: Array[StringName] = [
	&"hp", &"hp_max", &"hp_ratio", &"hp_missing",
	&"will", &"will_max", &"will_ratio",
	&"ap", &"ap_max", &"ap_ratio",
	&"shield", &"armor", &"def",
	&"is_active", &"is_downed", &"is_dead", &"is_crouched",
	&"on_overwatch", &"is_retreating", &"is_self", &"is_ally",
]


static func is_known(fact: StringName) -> bool:
	return VOCABULARY.has(fact)


func has_fact(fact: StringName) -> bool:
	return is_known(fact)


## 取值。未知 fact 返回 null（求值器据此判 false）。
## 比例类是**派生值**，不另存字段 —— 避免「两份真相」。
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
	return null


func has_hediff(id: StringName) -> bool:
	return hediffs.has(String(id))


## 比例一律 clamp 到 [0,1]，分母为 0 时返回 0（不产生 INF/NaN 传播进规则）。
static func _ratio(value: int, maximum: int) -> float:
	if maximum <= 0:
		return 0.0
	return clampf(float(value) / float(maximum), 0.0, 1.0)


func describe() -> String:
	return "hp=%d/%d will=%d/%d ap=%d shield=%.1f armor=%.1f def=%.1f downed=%s crouch=%s ow=%s hediffs=[%s]" % [
		hp, hp_max, will, will_max, ap, shield, armor, def,
		str(is_downed), str(is_crouched), str(on_overwatch), ", ".join(hediffs),
	]
