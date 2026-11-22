class_name CombatPeek
extends RefCounted
## 逻辑层：探身射击的「判定位置」（挂机 R-46 / R-47，用户 2026-11-21 确认）。
##
## 规则来源（用户口述，与 Rimworld 一致）：
##   小人站在掩体后、与敌人之间没有 LoS 时，可以向掩体【靠近敌人】的一侧探身射击。
##   此时**人不动**，但「判定位置」变成掩体的另一侧那一格；LoS / 距离 / 掩体加成全部按判定位置算。
##   主动探身射击在射完后**立刻回缩**，不会因此暴露给本来看不到自己的敌人。
##   处于**监视**状态时，判定位置**恒为**探身格 —— 所以监视者会暴露在敌方 LoS 里。
##
## 纯函数：只要 `cell_kind_of`（格型），不依赖 GridState / UnitState，保持 shared <- combat <- core 的单向依赖。

const NO_CELL: Vector2i = Vector2i(-1, -1)

## 探身只能探**紧挨自身的上下左右四格**（用户 2026-11-21 确认：这是生活常识，斜向探不出去）。
const _PEEK_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1),
]


## 找 `basis_cell` 上的人朝 `toward_cell` 探身时该用的判定格。找不到返回 `NO_CELL`。
##
## 前置条件（用户 2026-11-22，两条）：
##   R-51：**本人不能站在掩体上** —— 规则是「处在掩体后」探身。
##   R-52：**本人必须与那堵挡视线的掩体正交相邻**（紧贴着墙）—— 斜对角站着不算「在掩体后」。
##
## 合格条件（用户 2026-11-21 确认，三条硬条件）：
##   ① 是**紧挨原位置的四正交邻格**（上 / 下 / 左 / 右）且可通行 —— 物理上斜向探不出去；
##   ② 从它到 toward 的 LoS 畅通；
##   ③ 它紧邻那个「位于原位置→toward 射线上、挡住视线的掩体格」。
##
## **「更靠近敌人」只是优先级，不是过滤条件**（这是用户纠正过一次的地方）：
## 人正对着掩体时，往任何一侧横探都会让距离**略微变大**
## （如 (2,2)→(10,1) 是 √65≈8.06，(2,1)→(10,1) 是 8.00 —— 但同排目标时反过来）。
## 所以判定格只能挑「合格里离目标最近的那个」，不能因为有格更远就否掉。
##
## ⚠️ 比较距离**不要用 `BoardMetrics.euclidean_tiles()`**：它是 floor 取整，
## 会把 √17≈4.12 和 4.00 抹成同一个 4，把「有没有更近」这件事彻底抹平。
## 这里用整数平方距离。平方距离相同则按 (y, x) 升序，保证确定性。
static func find_cell(
	basis_cell: Vector2i,
	toward_cell: Vector2i,
	cell_kind_of: Callable
) -> Vector2i:
	if cell_kind_of == null or basis_cell == toward_cell:
		return NO_CELL
	# 前置（R-51，用户 2026-11-22 裁决）：**本人不能站在掩体上**。
	# 规则是「处在掩体**后**」才探身；站在半身掩体上的人自己那格并不挡视线，
	# 再让他「探身」等于凭空绕到隔壁一格 —— 实机看到的就是「敌人站在掩体上还探身射我」。
	# 全身掩体 / 纯障碍本来就站不上去，这里一并挡住（防御性，避免数据出错时静默放行）。
	var own_kind: int = int(cell_kind_of.call(basis_cell))
	if CellKind.is_cover(own_kind) or CellKind.blocks_movement(own_kind):
		return NO_CELL
	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(cell_kind_of.call(cell)))

	# ④ 的锚点：射线上挡视线的**掩体**格（不含两端；纯障碍不算掩体，不能绕着它探身）
	var blockers: Array[Vector2i] = []
	# R-52 前置：本人必须**与掩体正交相邻**（紧贴着墙）。斜对角站着不算「在掩体后」。
	var hugging_cover: bool = false
	for cell: Vector2i in CombatLineOfSight.cells_between(basis_cell, toward_cell):
		var kind: int = int(cell_kind_of.call(cell))
		if CellKind.blocks_los(kind) and CellKind.is_cover(kind):
			blockers.append(cell)
			if _is_orthogonally_adjacent(basis_cell, cell):
				hugging_cover = true
	if blockers.is_empty():
		return NO_CELL
	if not hugging_cover:
		return NO_CELL   # R-52：必须正交贴着掩体，斜对角/离着都算「不在掩体后」

	var best: Vector2i = NO_CELL
	var best_distance: int = _distance_squared(basis_cell, toward_cell)
	for offset: Vector2i in _PEEK_OFFSETS:
		var candidate: Vector2i = basis_cell + offset
		var kind: int = int(cell_kind_of.call(candidate))
		if not CellKind.is_valid(kind) or CellKind.blocks_movement(kind):
			continue   # ① 紧挨的四正交格且可通行
		if not _adjacent_to_any(candidate, blockers):
			continue   # ④ 紧邻挡视线的掩体（含斜向相邻，人探出去时肩头会越过墙角）
		if not CombatLineOfSight.has_clear_los(candidate, toward_cell, blocking):
			continue   # ② 从判定格有 LoS
		var distance: int = _distance_squared(candidate, toward_cell)
		# 「更近」只当优先级：远一点也可以，只要没有更近的候选（正对掩体时横探必然更远）
		if best == NO_CELL or distance < best_distance \
				or (distance == best_distance and _comes_first(candidate, best)):
			best = candidate
			best_distance = distance
	return best


## 一次开火里**两个**判定位置一起定：
##   · 防守方处于监视 → 判定位置恒为探身格（R-47），**只影响「能不能被看到」**；
##     掩体闪避仍按它真实站的格子算（否则 R-12 的探身 +40% 会凭空消失）；
##   · 攻击方原位置没有 LoS → 自动探身（R-46），射完即回缩，不影响后续暴露。
##
## 返回 { attacker_cell, defender_cell, defender_los_cell, attacker_peeked, defender_peeked }：
##   attacker_cell     —— 攻击方判定位置（决定 LoS / 距离 / 掩体加成）
##   defender_cell     —— 防守方**实际**格子（决定距离与掩体加成）
##   defender_los_cell —— 防守方判定位置（只用于「攻击方能不能看到它」）
static func resolve_positions(
	attacker_cell: Vector2i,
	defender_cell: Vector2i,
	defender_is_exposed: bool,
	cell_kind_of: Callable
) -> Dictionary:
	var out: Dictionary = {
		"attacker_cell": attacker_cell,
		"defender_cell": defender_cell,
		"defender_los_cell": defender_cell,
		"attacker_peeked": false,
		"defender_peeked": false,
	}
	if cell_kind_of == null:
		return out

	# 防守方（监视者）：判定位置恒为探身格 —— 它会暴露在敌方眼里（R-47）
	if defender_is_exposed:
		var defender_peek: Vector2i = find_cell(defender_cell, attacker_cell, cell_kind_of)
		if defender_peek != NO_CELL:
			out["defender_los_cell"] = defender_peek
			out["defender_peeked"] = true

	var blocking: Callable = func(cell: Vector2i) -> bool:
		return CellKind.blocks_los(int(cell_kind_of.call(cell)))
	var from_cell: Vector2i = out["attacker_cell"]
	var los_cell: Vector2i = out["defender_los_cell"]
	if not CombatLineOfSight.has_clear_los(from_cell, los_cell, blocking):
		var attacker_peek: Vector2i = find_cell(from_cell, los_cell, cell_kind_of)
		if attacker_peek != NO_CELL:
			out["attacker_cell"] = attacker_peek
			out["attacker_peeked"] = true
	return out


## 平方距离（整数，无浮点误差，也不会像 `euclidean_tiles()` 那样被 floor 抹平）。
static func _distance_squared(a: Vector2i, b: Vector2i) -> int:
	var dx: int = a.x - b.x
	var dy: int = a.y - b.y
	return dx * dx + dy * dy


## 四正交相邻（曼哈顿距离 == 1）。探身的「紧贴掩体」用它，**不用 8 邻域**。
static func _is_orthogonally_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


static func _adjacent_to_any(cell: Vector2i, targets: Array[Vector2i]) -> bool:
	for target: Vector2i in targets:
		if absi(cell.x - target.x) <= 1 and absi(cell.y - target.y) <= 1 and cell != target:
			return true
	return false


## 同距离时按 (y, x) 升序取第一个，保证结果与遍历顺序无关。
static func _comes_first(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x
