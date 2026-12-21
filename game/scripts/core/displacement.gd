class_name Displacement
extends RefCounted
## 公用「失衡移动」：**所有击退 / 牵引 / 推挤的唯一移动实现**（AGENTS §15 上位模型优先）。
## 由阿廖莎【地形战术】的击退逻辑提取而来（2026-12-19 用户口径：所有击退与牵引都是失衡移动；
## 通用击退必须复用这份逻辑，禁止另造第二套）。
##
## 2026-12-20 用户口径：失衡移动还要自动触发「阿廖莎在场时敌人按距离 200% 损失生命」的被动。
## 因此 displace 必须接收 ImbalanceField（单位表 + 事件出口）；任何调用方都不能绕过它。
## 本模块仍只负责移动 + 触发该被动；技能各自的动作事件由调用方追加。
##
## 返回值：{ "moved": int, "cell": Vector2i, "blocked": bool,
##            "imbalance_results": Array[Dictionary], "imbalance_damage": int }

const ImbalanceFieldClass = preload("res://scripts/core/imbalance_field.gd")


## 从 from_cell 起沿 direction 失衡移动 unit_id，最多 max_steps 格。
## direction 会被按轴归一化到 -1/0/1（支持正交与斜向）；零向量不移动。
## field 必填（没有单位/事件时传 ImbalanceFieldClass.new()）；移动成功会自动记 MOVED 并结算失衡被动。
static func displace(grid: GridState, unit_id: int, from_cell: Vector2i, direction: Vector2i, max_steps: int, field) -> Dictionary:
	var result: Dictionary = {"moved": 0, "cell": from_cell, "blocked": false,
		"imbalance_results": [], "imbalance_damage": 0}
	if grid == null or unit_id < 0 or max_steps <= 0:
		return result
	var step: Vector2i = Vector2i(signi(direction.x), signi(direction.y))
	if step == Vector2i.ZERO:
		return result
	var cell: Vector2i = from_cell
	var moved: int = 0
	var blocked: bool = false
	for i: int in max_steps:
		var next: Vector2i = cell + step
		if not grid.is_inside(next) or not grid.is_terrain_walkable(next):
			blocked = true
			break
		if grid.get_occupant(next) >= 0:
			blocked = true
			break
		grid.remove_unit(unit_id)
		cell = next
		grid.place_unit(unit_id, cell)
		moved += 1
	result["moved"] = moved
	result["cell"] = cell
	result["blocked"] = blocked
	if moved > 0 and field != null:
		var detail = field.on_displaced(grid, unit_id, from_cell, moved)
		if detail is Array and not (detail as Array).is_empty():
			result["imbalance_results"] = detail
			var total: int = 0
			for info: Dictionary in detail:
				total += int(info.get("damage", 0))
			result["imbalance_damage"] = total
	return result


## 两点之间的位移方向（从 from 指向 to，按轴归一化；同格/非法返回零向量）。
## 供「从施法者指向目标」的击退（塔卫盾击 / 撬棍）与「拉向自己」的牵引共用。
static func direction_between(from_cell: Vector2i, to_cell: Vector2i) -> Vector2i:
	return Vector2i(signi(to_cell.x - from_cell.x), signi(to_cell.y - from_cell.y))
