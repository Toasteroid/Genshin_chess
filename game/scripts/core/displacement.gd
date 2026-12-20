class_name Displacement
extends RefCounted
## 公用「失衡移动」：**所有击退 / 牵引 / 推挤的唯一移动实现**（AGENTS §15 上位模型优先）。
## 由阿廖莎【地形战术】的击退逻辑提取而来（2026-12-19 用户口径：所有击退与牵引都是失衡移动；
## 通用击退必须复用这份逻辑，禁止另造第二套）。
##
## 规则（与提取前的地形战术逐行为一致）：
##   - 沿 direction 的每轴方向（signi）逐格前进，最多 max_steps 格；
##   - 越界 / 不可通过地形 / 目标格已有单位（不分敌我）→ 立刻停止；
##   - 移动过程通过 GridState.place_unit / remove_unit 改占用（单位逻辑格的唯一所有者）。
##
## 本模块**只负责移动**：每格伤害、事件文本（terrain_push / 盾击 / 撬棍等）、附加 Hediff 等
## 由调用方动作按各自数据决定。返回值：
##   { "moved": int, "cell": Vector2i, "blocked": bool }


## 从 from_cell 起沿 direction 失衡移动 unit_id，最多 max_steps 格。
## direction 会被按轴归一化到 -1/0/1（支持正交与斜向）；零向量不移动。
static func displace(grid: GridState, unit_id: int, from_cell: Vector2i, direction: Vector2i, max_steps: int) -> Dictionary:
	var result: Dictionary = {"moved": 0, "cell": from_cell, "blocked": false}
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
	return result


## 两点之间的位移方向（从 from 指向 to，按轴归一化；同格/非法返回零向量）。
## 供「从施法者指向目标」的击退（塔卫盾击 / 撬棍）与「拉向自己」的牵引共用。
static func direction_between(from_cell: Vector2i, to_cell: Vector2i) -> Vector2i:
	return Vector2i(signi(to_cell.x - from_cell.x), signi(to_cell.y - from_cell.y))
