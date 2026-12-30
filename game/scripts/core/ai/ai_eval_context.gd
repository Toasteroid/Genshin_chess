class_name AiEvalContext
extends RefCounted
## 逻辑层：一次站位评估所需的**只读上下文**。
##
## 为什么要有它：TacticalPosition.evaluate 之前有 12 个参数，调用方一改字段就全线飘红，
## 也看不出哪些是「局面」哪些是「策略」。收进一个值对象后：
##   - 函数签名稳定（evaluate(slots, ctx)）；
##   - 加字段只改这里与构造点；
##   - 单测可以按需构造最小上下文。
##
## 全部只读：本对象不持有可变游戏状态，也不修改任何节点。

var actor: UnitState = null
var actor_cell: Vector2i = Vector2i(-1, -1)
var weapon: WeaponState = null
var targets: Array = []
## 友军（含自己；用于特殊风格的「与友军保持不太远」等站位项；默认空 = 不参与）
var allies: Array = []
var grid: GridState = null
var cell_kind_of: Callable = Callable()
var balance: CombatBalance = null
var weights: AiWeights = null
## 风格模块（null = 按 weights.style / 武器自动解析）
var style: GDScript = null
## 威胁图（null = 逐格判定兜底）
var danger: AiDangerMap = null
## 战略层意图乘数（空 = 不改行为）
var intent_mult: Dictionary = {}
## 路线距离场（AiPathField）：有它就用「沿真实路线」的距离，否则退回直线距离
var field: AiPathField = null


static func make(
	p_actor: UnitState,
	p_actor_cell: Vector2i,
	p_weapon: WeaponState,
	p_targets: Array,
	p_grid: GridState,
	p_cell_kind_of: Callable,
	p_balance: CombatBalance,
	p_weights: AiWeights,
	p_style: GDScript = null,
	p_danger: AiDangerMap = null,
	p_intent_mult: Dictionary = {},
	p_field: AiPathField = null,
	p_allies: Array = []
) -> AiEvalContext:
	var context: AiEvalContext = AiEvalContext.new()
	context.actor = p_actor
	context.actor_cell = p_actor_cell
	context.weapon = p_weapon
	context.targets = p_targets
	context.allies = p_allies
	context.grid = p_grid
	context.cell_kind_of = p_cell_kind_of
	context.balance = p_balance
	context.weights = p_weights
	context.style = p_style
	context.danger = p_danger
	context.intent_mult = p_intent_mult
	context.field = p_field
	return context


## 某格到最近敌人的路线距离。
## · 没有距离场（field == null）→ 0：调用方沿用旧的直线口径；
## · 有距离场但该格不可达 → -1（明确区分「真的不可达」与「距离为 0 的目标格」），
##   调用方不得再退回直线距离，否则会与路线梯度打架（远处敌人折返的根因之一）。
func route_distance(cell: Vector2i) -> int:
	if field == null:
		return 0
	var value: int = field.value_at(cell)
	return -1 if value >= AiPathField.UNREACHABLE else value


## 解析出风格模块（没指定就按数据/武器自动匹配）。
func resolved_style() -> GDScript:
	if style != null:
		return style
	var style_id: StringName = weights.style if weights != null else &""
	return AiStyleRegistry.resolve(style_id, actor, weapon)
