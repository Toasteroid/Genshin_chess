class_name AreaStrikeFormula
extends RefCounted
## 延迟区域轰炸（燃烧羽翼等）的公用纯函数：
##   · cells_for：5x5 去四角 = 21 格（可参数化为任意半径 / 是否去角）
##   · damage：必中，但伤害端与 AttackResolver 同口径
##     （攻方 DMGMUL / DMGPLUS → 防方 SHOOT_DIM（远程）→ ARMOR → damage_floor）。
## 必中 = 不看命中/闪避/掩体（本作掩体只作用于命中端）；防御端的减伤与护甲照常。
## 不引用 core/systems 其它类（只吃数值参数，保持 systems/combat 不依赖 core 的规则）。

static func cells_for(center: Vector2i, radius: int = 2, skip_corners: bool = true) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius < 0:
		return out
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if skip_corners and absi(dx) == radius and absi(dy) == radius:
				continue
			out.append(center + Vector2i(dx, dy))
	return out


## 翔风剑（模块清单 §3.3）：给定要覆盖的行号与列号，返回整张图上这些行 / 列的格子（并集，无重复）。
## 「怎么选行选列」（随机 50% 且不连续 3 行以上）是调用方（AI 的形状策略）；这里只做纯几何。
static func band_cells(width: int, height: int, rows: Array, cols: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	for raw_r: Variant in rows:
		var r: int = int(raw_r)
		if r < 0 or r >= height:
			continue
		for x: int in range(width):
			var c: Vector2i = Vector2i(x, r)
			if not seen.has(c):
				seen[c] = true
				out.append(c)
	for raw_c: Variant in cols:
		var col: int = int(raw_c)
		if col < 0 or col >= width:
			continue
		for y: int in range(height):
			var c2: Vector2i = Vector2i(col, y)
			if not seen.has(c2):
				seen[c2] = true
				out.append(c2)
	return out


## 翔风剑的行列选择策略（模块清单 §3.3）：随机 50% 行 + 50% 列，**不连续 3 行 / 3 列**。
## 纯函数 + 自带确定性（不自依赖 core 的 RNG —— systems/combat 不依赖 core）：同 seed 同结果。
## 返回 {"rows": Array[int], "cols": Array[int]}；行/列的选择互不影响。
static func sword_band_selection(width: int, height: int, seed_value: int) -> Dictionary:
	var state: int = absi(seed_value) % 2147483647
	if state == 0:
		state = 1
	var rows: Array = _pick_no_three(height, state)
	state = (state * 1103515245 + 12345) & 0x7fffffff
	var cols: Array = _pick_no_three(width, state)
	return {"rows": rows, "cols": cols}


static func _pick_no_three(count: int, p_state: int) -> Array:
	var out: Array = []
	var state: int = p_state
	if state == 0:
		state = 1
	for i: int in range(count):
		state = (state * 1103515245 + 12345) & 0x7fffffff
		var roll: float = float(state % 1000) / 1000.0
		if roll >= 0.5:
			continue
		if out.size() >= 2 and int(out[out.size() - 1]) == i - 1 and int(out[out.size() - 2]) == i - 2:
			continue   # 不连续 3 行/列
		out.append(i)
	if out.is_empty() and count > 0:
		out.append(0)
	return out


## 偏差打击 / 刀光（模块清单 §3.3）：以 origin→target 的连线方向为轴，顺/逆时针各转 45° 得两条射线。
## 方向量化到 8 方位（最近的 45° 倍数），±45° = 相邻的两个方位；每条射线取离 origin 1..length 的格子。
## 返回 [[ray_a_cells], [ray_b_cells]]（两个落弹区）；不做「在图内」过滤（调用方按 GridState 裁）。
static func slash_ray_cells(origin: Vector2i, target: Vector2i, length: int) -> Array:
	if length <= 0 or origin == target:
		return []
	var delta: Vector2i = target - origin
	var angle: float = atan2(float(delta.y), float(delta.x))
	var octant: int = int(round(angle / (PI / 4.0)))
	var rays: Array = []
	for shift: int in [-1, 1]:
		var dir_index: int = octant + shift
		var ray_angle: float = float(dir_index) * (PI / 4.0)
		var step: Vector2i = Vector2i(int(round(cos(ray_angle))), int(round(sin(ray_angle))))
		var cells: Array[Vector2i] = []
		for i: int in range(1, length + 1):
			cells.append(origin + step * i)
		rays.append(cells)
	return rays


## 视差轰炸（模块清单 §3.3）：两个中心各画一个 9×9 去四角（radius 4、skip_corners=true），返回两个落弹区。
## 只是 cells_for 的薄封装，保证「两个区」的口径只有一处。
static func parallax_zones(center_a: Vector2i, center_b: Vector2i, radius: int = 4) -> Array:
	return [cells_for(center_a, radius, true), cells_for(center_b, radius, true)]


static func damage(base: float, dmg_mul: float, dmg_plus: float, shoot_dim: float, armor: float, damage_floor: float) -> float:
	return CombatDamage.final_damage(base, dmg_mul, dmg_plus, shoot_dim, armor, damage_floor)
