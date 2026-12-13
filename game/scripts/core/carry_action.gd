class_name CarryAction
extends BattleAction
## 逻辑层：抱人关系（抱起 / 放下）的唯一实现 —— 规则不写在 UI，也不写在演出里。
##
## 为什么要有它（第二关开工，2026-12-07）：
##   第一章尾声的「帕拉萨提抱起阿廖莎」原本只是**演出**（CinematicRunner 直接调 UnitView.carry），
##   那是渲染不是规则。第二关要把抱起变成玩家可用的救援行为（0 AP、正交 4 格、把幸存者抱到撤离区）。
##   于是把关系下沉到这里：**关系写在 UnitState（唯一所有者）**，视图只是渲染。
##   演出改为调用同一个类（detach = false），第一章的观感保持不变，且不再有第二份实现。
##
## 两种模式：
##   detach = true （玩法）：被抱者**离开棋盘**（不挡路、不可选中、不占格），放下时落到抱人者相邻空格。
##   detach = false（演出）：被抱者保留自己的逻辑格，视图贴在武器锚点上（第一章原样）。
##
## 不判定胜负、不推进回合、不碰视图（AGENTS §8.1）；0 AP 由调用方给（技能数据 ap = 0）。

## 抱起必须站在正上/正下/正左/正右 —— 斜角不算（地图.md「幸存者周围 4 格」）。
const ORTHOGONAL: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
]
## 放下时的落点搜索半径（找不到就拒绝并留痕，绝不把人塞进墙里）。
const LANDING_SEARCH: int = 8
## 技能没写射程时的默认值（数据优先，这里只是兜底）。
const DEFAULT_RANGE: int = 4

var carrier: UnitState = null
var target: UnitState = null
var grid: GridState = null
var events: Array = []
## true = 被抱者离开棋盘（玩法）；false = 保留逻辑格（演出）
var detach: bool = true
## true = 抱起；false = 放下
var picking_up: bool = true
var radius: int = DEFAULT_RANGE
## 玩法默认：只认倒地者 + 必须正交在射程内。演出（第一章 w3_carry）把两者都关掉。
var require_downed: bool = true
var check_range: bool = true
var rejected_reason: String = ""


func _init(
	p_carrier: UnitState,
	p_target: UnitState,
	p_grid: GridState,
	p_events: Array = [],
	p_detach: bool = true
) -> void:
	carrier = p_carrier
	target = p_target
	grid = p_grid
	events = p_events
	detach = p_detach


# ---------------------------------------------------------------- 静态判定
# UI（绿框高亮 / 点击校验）与动作层用**同一份**规则，避免"看着能抱、点下去没反应"。

## 技能数据里的射程（`range`，字符串形式存在 CharacterSkill.range_tiles）。
static func range_from_skill(skill: CharacterSkill) -> int:
	if skill == null:
		return DEFAULT_RANGE
	var raw: String = skill.range_tiles.strip_edges()
	if raw.is_valid_int():
		return maxi(1, raw.to_int())
	return DEFAULT_RANGE


## 正交距离：同一行 / 同一列才算；斜角返回 -1（= 不在正交方向上）。
static func orth_distance(a: Vector2i, b: Vector2i) -> int:
	if a.x == b.x:
		return absi(a.y - b.y)
	if a.y == b.y:
		return absi(a.x - b.x)
	return -1


## 可以施放「抱起」的格子（绿框高亮用）：以抱人者为中心，沿 4 条正交方向走 radius 格。
static func range_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if center.x < 0:
		return out
	for direction: Vector2i in ORTHOGONAL:
		for step: int in range(1, maxi(1, radius) + 1):
			out.append(center + direction * step)
	return out


## 这一刻能不能抱起：返回 {ok, reason}。reason 是给玩家看的（AGENTS §11）。
## require_downed = true 时只认倒地者（第二关的幸存者）；演出的「抱活人」传 false。
static func can_pick_up(
	carrier: UnitState,
	target: UnitState,
	grid: GridState,
	radius: int,
	require_downed: bool = true,
	check_range: bool = true
) -> Dictionary:
	if carrier == null:
		return {"ok": false, "reason": "没有抱起者"}
	if target == null:
		return {"ok": false, "reason": "这里没有可以抱起的单位"}
	if carrier == target:
		return {"ok": false, "reason": "不能抱起自己"}
	if carrier.is_carrying():
		return {"ok": false, "reason": "手里已经抱着一个人了（先放下）"}
	if target.is_carrying():
		return {"ok": false, "reason": "目标怀里还抱着别人"}
	if not carrier.is_active():
		return {"ok": false, "reason": "抱起者现在不能行动"}
	if target.carried_by_id() >= 0:
		return {"ok": false, "reason": "已经有人抱着他了"}
	if require_downed and not target.is_downed():
		return {"ok": false, "reason": "只能抱起倒地的幸存者"}
	if grid == null:
		return {"ok": false, "reason": "没有棋盘"}
	var a: Vector2i = grid.get_cell_of(carrier.unit_id)
	var b: Vector2i = grid.get_cell_of(target.unit_id)
	if a.x < 0 or b.x < 0:
		return {"ok": false, "reason": "单位不在棋盘上"}
	# 演出（check_range = false）不受「正交 / 4 格」限制：走位已经把两人安排在一起，
	# 第一章的 w3_carry 就是这么抱的。玩法必须走这条规则（地图.md：幸存者周围 4 格）。
	if check_range:
		var distance: int = orth_distance(a, b)
		if distance < 0:
			return {"ok": false, "reason": "要站在正上/正下/正左/正右（斜角不行）"}
		if distance > maxi(1, radius):
			return {"ok": false, "reason": "太远了：相隔 %d 格，最多 %d 格" % [distance, radius]}
	return {"ok": true, "reason": ""}


## 这一刻能不能放下：需要有抱着的人 + 一个能站的相邻空格。
static func can_put_down(carrier: UnitState, grid: GridState) -> Dictionary:
	if carrier == null:
		return {"ok": false, "reason": "没有抱人者"}
	if not carrier.is_carrying():
		return {"ok": false, "reason": "没有抱着任何人"}
	if grid == null:
		return {"ok": false, "reason": "没有棋盘"}
	var center: Vector2i = grid.get_cell_of(carrier.unit_id)
	if center.x < 0:
		return {"ok": false, "reason": "抱人者不在棋盘上"}
	if landing_cell(center, grid).x < 0:
		return {"ok": false, "reason": "周围没有空位可以放下"}
	return {"ok": true, "reason": ""}


## 放下的落点：从抱人者向外一圈圈找「可走 + 没人 + 不是门」的格，同环按 y、x 排序（确定性）。
static func landing_cell(center: Vector2i, grid: GridState) -> Vector2i:
	if grid == null or center.x < 0:
		return Vector2i(-1, -1)
	for radius: int in range(1, LANDING_SEARCH + 1):
		var candidates: Array[Vector2i] = []
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = center + Vector2i(dx, dy)
				if not grid.is_inside(cell):
					continue
				if not grid.is_terrain_walkable(cell):
					continue
				if grid.get_occupant(cell) >= 0:
					continue
				if grid.is_door(cell):
					continue
				candidates.append(cell)
		if candidates.is_empty():
			continue
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.y != b.y:
				return a.y < b.y
			return a.x < b.x)
		return candidates[0]
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- 动作本体

func step() -> InterruptContext:
	if carrier == null or grid == null:
		_reject("没有抱人上下文")
		return null
	if picking_up:
		return _step_pick_up()
	return _step_put_down()


func _step_pick_up() -> InterruptContext:
	var check: Dictionary = can_pick_up(carrier, target, grid, radius, require_downed, check_range)
	if not bool(check["ok"]):
		_reject(str(check["reason"]))
		return null
	if detach:
		# 玩法模式：被抱者离开棋盘 —— 不挡路、不可选中、也不占格。
		target.set_carried_from_cell(grid.get_cell_of(target.unit_id))
		grid.remove_unit(target.unit_id)
	carrier.set_carrying(target.unit_id)
	target.set_carried_by(carrier.unit_id)
	_done("carry:on")
	return InterruptContext.make(InterruptContext.Point.ACTION_END, carrier.unit_id)


func _step_put_down() -> InterruptContext:
	if target == null:
		# 放下时也要知道放的是谁（关系所有者只有一个，不许靠视图猜）
		_reject("没有指定要放下的单位")
		return null
	if not carrier.is_carrying() or target.carried_by_id() != carrier.unit_id:
		_reject("他和这个人不是抱人关系")
		return null
	if detach:
		var cell: Vector2i = landing_cell(grid.get_cell_of(carrier.unit_id), grid)
		if cell.x < 0:
			_reject("周围没有空位可以放下")
			return null
		if not grid.place_unit(target.unit_id, cell):
			_reject("落点被占：%s" % str(cell))
			return null
	carrier.set_carrying(-1)
	target.set_carried_by(-1)
	target.set_carried_from_cell(Vector2i(-1, -1))
	_done("carry:off")
	return InterruptContext.make(InterruptContext.Point.ACTION_END, carrier.unit_id)


func _done(tag: String) -> void:
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		carrier.unit_id if carrier != null else -1,
		target.unit_id if target != null else -1,
		0.0,
		tag
	))
	complete()


## 拒绝一律留痕（AGENTS §11：禁止静默失败）。
func _reject(reason: String) -> void:
	rejected_reason = reason
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED,
		carrier.unit_id if carrier != null else -1,
		target.unit_id if target != null else -1,
		0.0,
		"rejected:" + reason
	))
	complete()


func interrupt_unit_id() -> int:
	return carrier.unit_id if carrier != null else -1


func label() -> String:
	return "carry(%s u%d -> u%d)" % [
		"on" if picking_up else "off",
		carrier.unit_id if carrier != null else -1,
		target.unit_id if target != null else -1,
	]
