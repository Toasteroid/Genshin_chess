class_name AreaWarningLayer
extends Node2D
## 表现层：延迟区域轰炸的预警层（燃烧羽翼等）。
## 唯一数据来源 = 各单位的 UnitState.area_strike()（只读）；本层不写任何战斗状态。
## 每帧对比 pending 签名：施放 / 落弹 / 炮手死亡取消 都会自动重绘，无需新增事件。
## 画法：淡蓝色发光虚线（双层描边：外发光 + 内亮线），每格描边。

const CELL_SIZE: int = BoardInteraction.CELL_SIZE
const WARNING_COLOR: Color = Color(0.45, 0.92, 1.0, 0.95)
const GLOW_COLOR: Color = Color(0.25, 0.75, 1.0, 0.28)
const LINE_WIDTH: float = 2.0
const GLOW_WIDTH: float = 5.0
const DASH_LENGTH: float = 6.0

var _units: Array = []
var _cells: Array[Vector2i] = []
var _signature: String = ""


## 绑定要观察的单位数组（BattleScene 的 scenario.units；只读）。
func setup(units: Array) -> void:
	_units = units
	_signature = ""
	_cells.clear()
	refresh()


## 重新对比所有单位的 pending 状态；有变化才重绘。
func refresh() -> void:
	var next: Array[Vector2i] = []
	var parts: Array[String] = []
	for raw: Variant in _units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.has_area_strike():
			continue
		var strike: Dictionary = unit.area_strike()
		var cells: Array = strike.get("cells", []) as Array
		parts.append("%d:%d:%d" % [unit.unit_id, cells.size(), strike.get("label", "").hash()])
		for raw_cell: Variant in cells:
			if raw_cell is Vector2i:
				next.append(raw_cell)
	parts.sort()
	var signature: String = "|".join(parts)
	if signature == _signature and next.size() == _cells.size():
		return
	_signature = signature
	_cells = next
	queue_redraw()


func _process(_delta: float) -> void:
	refresh()


## 当前正在显示的预警格（测试/诊断用）。
func warning_cells() -> Array[Vector2i]:
	return _cells.duplicate()


func is_showing() -> bool:
	return not _cells.is_empty()


func _draw() -> void:
	for cell: Vector2i in _cells:
		var origin: Vector2 = Vector2(cell) * float(CELL_SIZE)
		var top_left: Vector2 = origin
		var top_right: Vector2 = origin + Vector2(CELL_SIZE, 0.0)
		var bottom_right: Vector2 = origin + Vector2(CELL_SIZE, CELL_SIZE)
		var bottom_left: Vector2 = origin + Vector2(0.0, CELL_SIZE)
		# 外发光（粗半透明）+ 内亮线（细实色）
		draw_dashed_line(top_left, top_right, GLOW_COLOR, GLOW_WIDTH, DASH_LENGTH)
		draw_dashed_line(top_right, bottom_right, GLOW_COLOR, GLOW_WIDTH, DASH_LENGTH)
		draw_dashed_line(bottom_right, bottom_left, GLOW_COLOR, GLOW_WIDTH, DASH_LENGTH)
		draw_dashed_line(bottom_left, top_left, GLOW_COLOR, GLOW_WIDTH, DASH_LENGTH)
		draw_dashed_line(top_left, top_right, WARNING_COLOR, LINE_WIDTH, DASH_LENGTH)
		draw_dashed_line(top_right, bottom_right, WARNING_COLOR, LINE_WIDTH, DASH_LENGTH)
		draw_dashed_line(bottom_right, bottom_left, WARNING_COLOR, LINE_WIDTH, DASH_LENGTH)
		draw_dashed_line(bottom_left, top_left, WARNING_COLOR, LINE_WIDTH, DASH_LENGTH)
