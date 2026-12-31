class_name AiEvalContext
extends RefCounted
## 逻辑层：一次站位评估所需的**只读上下文**（P3：角色/小队/原语上下文）。
## 全部只读：本对象不持有可变游戏状态，也不修改任何节点。

var actor: UnitState = null
var actor_cell: Vector2i = Vector2i(-1, -1)
var weapon: WeaponState = null
var targets: Array = []
var allies: Array = []
var grid: GridState = null
var cell_kind_of: Callable = Callable()
var balance: CombatBalance = null
var weights: AiWeights = null
var danger: AiDangerMap = null
## 指令权重乘数（来自小队协调器 directive.weight_mul）
var intent_mult: Dictionary = {}
var field: AiPathField = null
## P3：解析后的 tactical 数据 / 协调器计划 / 当前角色 / 指令 / 原语权重 / 场景引用（只读）
var tactical: Dictionary = {}
var squad_plan: Dictionary = {}
var role_id: String = ""
var directive: String = ""
var primitives: Dictionary = {}
var scenario: Object = null
## P2.3：目标承诺（只读；由 AiActionPlanner 从承诺上下文写入，评目标时加给已承诺目标）
var target_commit_id: int = -1
var target_commit_bonus: float = 0.0
## 2026-12-31 反抖动：最近落点与高惩罚（只读；由 AiActionPlanner 从 ctx.recent_cells 写入）
var recent_cells: Array[Vector2i] = []
var revisit_cell_penalty: float = 0.0


static func make(
	p_actor: UnitState,
	p_actor_cell: Vector2i,
	p_weapon: WeaponState,
	p_targets: Array,
	p_grid: GridState,
	p_cell_kind_of: Callable,
	p_balance: CombatBalance,
	p_weights: AiWeights,
	p_danger: AiDangerMap = null,
	p_intent_mult: Dictionary = {},
	p_field: AiPathField = null,
	p_allies: Array = [],
	p_tactical: Dictionary = {},
	p_squad_plan: Dictionary = {},
	p_role_id: String = "",
	p_directive: String = "",
	p_primitives: Dictionary = {},
	p_scenario: Object = null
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
	context.danger = p_danger
	context.intent_mult = p_intent_mult
	context.field = p_field
	context.tactical = p_tactical
	context.squad_plan = p_squad_plan
	context.role_id = p_role_id
	context.directive = p_directive
	context.primitives = p_primitives
	context.scenario = p_scenario
	return context


func route_distance(cell: Vector2i) -> int:
	if field == null:
		return 0
	var value: int = field.value_at(cell)
	return -1 if value >= AiPathField.UNREACHABLE else value


func protect_units() -> Array:
	var out: Array = []
	if actor == null or grid == null or not (squad_plan is Dictionary):
		return out
	var ids: Variant = (squad_plan as Dictionary).get("protect_target_ids", [])
	if not (ids is Array):
		return out
	for ally_raw: Variant in allies:
		var ally: UnitState = ally_raw as UnitState
		if ally == null or ally.unit_id == actor.unit_id or not ally.is_active():
			continue
		if (ids as Array).has(ally.unit_id) or (ids as Array).has(str(ally.unit_id)):
			out.append(ally)
	return out
