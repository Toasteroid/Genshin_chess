class_name TurnOrder
extends RefCounted
## 逻辑层：回合行动顺序。纯函数，不持有状态，不引用表现层。
##
## 依据 doc/战棋战斗机制.md line 35（C4 已确认）：
##   1. 敌我所有单位按 MOTIVE 从大到小排序，高者先行动
##   2. MOTIVE 相同且分属不同阵营 -> 我方永远先行动
##   3. MOTIVE 相同且同阵营       -> 按局内 ID 从小到大（确定性，禁止随机平局）
##
## 条目 payload 固定为以下字段（TurnOrder 与 TurnManager 属同一模块，允许直接传 Dictionary）：
##   "unit_id"    int     局内全局自增 ID，入场顺序，读档后可复现
##   "motive"     float   主动性
##   "is_player"  bool    是否我方
##   "ref"        Variant 调用方自用的句柄（TurnManager 放单位引用）

const FIELD_UNIT_ID: String = "unit_id"
const FIELD_MOTIVE: String = "motive"
const FIELD_IS_PLAYER: String = "is_player"
const FIELD_REF: String = "ref"


## 构造一个排序条目。集中在一处，避免各调用点拼错字段名。
static func make_entry(unit_id: int, motive: float, is_player: bool, ref: Variant = null) -> Dictionary:
	return {
		FIELD_UNIT_ID: unit_id,
		FIELD_MOTIVE: motive,
		FIELD_IS_PLAYER: is_player,
		FIELD_REF: ref,
	}


## 原地排序（MOTIVE 降序 -> 我方优先 -> ID 升序）。
static func sort_entries(entries: Array) -> void:
	entries.sort_custom(_compare)


static func _compare(a: Dictionary, b: Dictionary) -> bool:
	var motive_a: float = float(a[FIELD_MOTIVE])
	var motive_b: float = float(b[FIELD_MOTIVE])
	if motive_a > motive_b:
		return true
	if motive_a < motive_b:
		return false

	var player_a: bool = bool(a[FIELD_IS_PLAYER])
	var player_b: bool = bool(b[FIELD_IS_PLAYER])
	if player_a != player_b:
		return player_a

	return int(a[FIELD_UNIT_ID]) < int(b[FIELD_UNIT_ID])


## 判定「a 是否应排在 b 前面」，供单点校验与测试使用。
static func is_before(a: Dictionary, b: Dictionary) -> bool:
	return _compare(a, b)
