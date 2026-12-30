class_name StormAction
extends BattleAction
## vol5 BOSS【暴风】：除施放者外**所有**活跃单位向地图正下方强制失衡位移 min_steps~max_steps 格，不造成伤害。结束自身回合。
## 施放者免疫自己的暴风（用户 2026-12-31 bug）。
## 依据 doc/关卡说明/复仇者们/新增敌人单位（大型）.md 第 78 行 + 模块清单 §3.4。
## 复用 Displacement + ImbalanceField（不另写击退；阿廖莎的失衡光环照常生效）。

const DisplacementClass = preload("res://scripts/core/displacement.gd")
const ImbalanceFieldClass = preload("res://scripts/core/imbalance_field.gd")

var caster: UnitState
var grid: GridState
var units: Array = []
var rng: DeterministicRng
## 方向：Vector2i(0, 1) = 地图正下方（南）。数据面：技能 JSON 的 direction（"down" → 这里）
var direction: Vector2i = Vector2i(0, 1)
var min_steps: int = 9
var max_steps: int = 12
var cost: ApEconomy.Cost
var events: Array = []
var cooldown: int = 0
## 被推过的单位数与被推总格数（日志/测试用）
var pushed_units: int = 0
var moved_total: int = 0
var rejected_reason: String = ""


func _init(
	p_caster: UnitState,
	p_grid: GridState,
	p_units: Array,
	p_rng: DeterministicRng,
	p_cost: ApEconomy.Cost = null,
	p_events: Array = [],
	p_skill_id: StringName = &"",
	p_cooldown: int = 0,
	p_min_steps: int = 9,
	p_max_steps: int = 12,
	p_direction: Vector2i = Vector2i(0, 1)
) -> void:
	caster = p_caster
	grid = p_grid
	units = p_units
	rng = p_rng
	cost = p_cost if p_cost != null else ApEconomy.fixed_cost(2, true)
	events = p_events
	skill_id = p_skill_id
	cooldown = p_cooldown
	min_steps = maxi(1, p_min_steps)
	max_steps = maxi(min_steps, p_max_steps)
	direction = p_direction


## 技能 JSON 的 direction 名 → 向量（唯一解析处；未知名字记日志并按「下」处理）。
static func direction_from_name(name: String) -> Vector2i:
	match name:
		"down":
			return Vector2i(0, 1)
		"up":
			return Vector2i(0, -1)
		"left":
			return Vector2i(-1, 0)
		"right":
			return Vector2i(1, 0)
	push_warning("[暴风] 未知方向名 '%s'，按「下」处理" % name)
	return Vector2i(0, 1)


func step() -> InterruptContext:
	if caster == null or grid == null or rng == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	caster.spend_ap(cost)
	var field = ImbalanceFieldClass.new(units, events)
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.is_active():
			continue
		# 施放者免疫自己的【暴风】（用户 2026-12-31：薇斯纳 Alter 施放暴风时自己不会位移）
		if unit.unit_id == caster.unit_id:
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0:
			continue
		var steps: int = rng.roll_int(min_steps, max_steps)
		var result: Dictionary = DisplacementClass.displace(
			grid, unit.unit_id, cell, direction, steps, field)
		var moved: int = int(result.get("moved", 0))
		moved_total += moved
		pushed_units += 1
		if moved < steps:
			print("[暴风] u%d 只被推了 %d/%d 格（撞墙或撞到单位）" % [unit.unit_id, moved, steps])
	if not skill_id.is_empty():
		caster.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(moved_total),
		"storm", [], str(skill_id)))
	print("[暴风] u%d 施放暴风：%d 个单位被向下推，共 %d 格" % [caster.unit_id, pushed_units, moved_total])
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("StormAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "storm(%s)" % str(caster)
