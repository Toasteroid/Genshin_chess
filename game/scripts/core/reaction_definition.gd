class_name ReactionDefinition
extends RefCounted
## 逻辑层：一条「反应（回合外行动）」的配置定义（res://data/reactions/*.json）。
##
## 依据：A-02（回合外行动一律模块化）/ A-03（AP 政策可配）/ A-04（技能不能写死在代码里）。
## 本类是**纯数据**：不造模块、不认单位、不查棋盘。

var id: StringName = &""
var module_kind: StringName = &""
var label: String = ""
var points: Array[int] = []
var ap_policy: int = ReactionModule.ApPolicy.NONE
var condition: Variant = null
## 常驻被动反应：战斗开始时就注册（无需玩家开启，如马克西姆【借机攻击】）；
## 非被动的反应（如监视）由对应行动开启后才注册。
var passive: bool = false
## 模块参数（数据驱动；不同 module 自解释，如 training_counter 的 shots/damage）。
var params: Dictionary = {}
## 「需要装备任意远程武器才能使用」：监视（用户 2026-12-30 第 2 轮 bug 1）——
## 授予条件 = 单位 reactions ∪ 武器 reactions ∪（本标记且当前武器是远程武器）。
## 数据面只此一处：不再要求每个角色 JSON 重复写 overwatch。
var requires_ranged_weapon: bool = false


static func from_dict(data: Dictionary) -> ReactionDefinition:
	var out: ReactionDefinition = ReactionDefinition.new()
	out.id = StringName(str(data.get("id", "")))
	out.module_kind = StringName(str(data.get("module", "")))
	out.label = str(data.get("label", out.id))
	out.points = points_from_names(data.get("points", []))
	out.ap_policy = ap_policy_from_name(str(data.get("ap_policy", "NONE")))
	out.condition = data.get("condition", null)
	out.passive = bool(data.get("passive", false))
	out.requires_ranged_weapon = bool(data.get("requires_ranged_weapon", false))
	out.params = (data.get("params", {}) as Dictionary).duplicate(true) if data.get("params", {}) is Dictionary else {}
	return out


## 插入点名 -> Point 枚举值。认不出的名字返回 -1（由注册表记录错误，不崩）。
static func point_from_name(name: String) -> int:
	match name:
		"TURN_START":
			return InterruptContext.Point.TURN_START
		"TURN_END":
			return InterruptContext.Point.TURN_END
		"MOVE_BEGIN":
			return InterruptContext.Point.MOVE_BEGIN
		"MOVE_TILE":
			return InterruptContext.Point.MOVE_TILE
		"MOVE_END":
			return InterruptContext.Point.MOVE_END
		"SHOT_RESOLVED":
			return InterruptContext.Point.SHOT_RESOLVED
		"HEDIFF_TICK":
			return InterruptContext.Point.HEDIFF_TICK
		"DAMAGE_DEALT":
			return InterruptContext.Point.DAMAGE_DEALT
		"ACTION_END":
			return InterruptContext.Point.ACTION_END
		"MOVE_TILE_PRE":
			return InterruptContext.Point.MOVE_TILE_PRE
	return -1


static func points_from_names(names: Variant) -> Array[int]:
	var out: Array[int] = []
	if typeof(names) != TYPE_ARRAY:
		return out
	for name: Variant in names as Array:
		var point: int = point_from_name(str(name))
		if point >= 0:
			out.append(point)
	return out


static func ap_policy_from_name(name: String) -> int:
	match name:
		"ALL_REMAINING":
			return ReactionModule.ApPolicy.ALL_REMAINING
		"REQUIRE_FULL":
			return ReactionModule.ApPolicy.REQUIRE_FULL
	return ReactionModule.ApPolicy.NONE
