class_name AreaWarningLayer
extends Node2D
## 表现层：延迟区域轰炸的预警层（燃烧羽翼 / 火力支援 / 翔风剑 / 视差 / 偏差打击）。
## 唯一数据来源 = 各单位的 UnitState.area_strikes()（只读）；本层不写任何战斗状态。
## 每帧对比 pending 签名：施放 / 落弹 / 炮手死亡取消 都会自动重绘，无需新增事件。
## 画法：默认淡蓝色发光虚线（双层描边：外发光 + 内亮线），每格描边；
## 样式由 data/skill_effects.json 里该技能条目的 warning_style 决定（tint: red / arrows: true）——
## BOSS 技能用半透明红色 layer 标识（Vesna_Alter/skill2/warning_red.png 同款红），翔风剑另画上下/左右箭头。

const CELL_SIZE: int = BoardInteraction.CELL_SIZE
const MAPPING_PATH: String = "res://data/skill_effects.json"
const WARNING_COLOR: Color = Color(0.45, 0.92, 1.0, 0.95)
const GLOW_COLOR: Color = Color(0.25, 0.75, 1.0, 0.28)
const WARNING_COLOR_RED: Color = Color(1.0, 0.26, 0.22, 0.95)
const GLOW_COLOR_RED: Color = Color(1.0, 0.18, 0.12, 0.30)
const FILL_COLOR_RED: Color = Color(1.0, 0.22, 0.18, 0.14)
const FILL_COLOR_CYAN: Color = Color(0.45, 0.92, 1.0, 0.0)
const LINE_WIDTH: float = 2.0
const GLOW_WIDTH: float = 5.0
const DASH_LENGTH: float = 6.0
## 一条「行带/列带」至少要这么多连续格才算带（翔风剑的整行/整列 = 地图宽度/高度）
const BAND_MIN_CELLS: int = 8
const ARROW_REACH: float = 18.0
const ARROW_HALF_W: float = 6.0

var _units: Array = []
var _cells: Array[Vector2i] = []
var _zones: Array = []
var _signature: String = ""
var _mapping: Dictionary = {}


## 绑定要观察的单位数组（BattleScene 的 scenario.units；只读）。
func setup(units: Array) -> void:
	_units = units
	_signature = ""
	_cells.clear()
	_zones.clear()
	_mapping = ConfigLoader.read_json(MAPPING_PATH)
	refresh()


## 重新对比所有单位的 pending 状态；有变化才重绘。
func refresh() -> void:
	var next_zones: Array = []
	var parts: Array[String] = []
	for raw: Variant in _units:
		var unit: UnitState = raw as UnitState
		if unit == null or not unit.has_area_strike():
			continue
		# 每个落弹区一份（火力支援 = 3 个 3×3）：逐个比对中心 / 格数 / label / 样式，任何一区变了就重绘
		for raw_zone: Variant in unit.area_strikes():
			var zone: Dictionary = raw_zone as Dictionary
			var cells: Array = zone.get("cells", []) as Array
			var label: String = str(zone.get("label", ""))
			var style: Dictionary = style_of(label)
			var zone_cells: Array[Vector2i] = []
			for raw_cell: Variant in cells:
				if raw_cell is Vector2i:
					zone_cells.append(raw_cell)
			next_zones.append({
				"cells": zone_cells, "label": label,
				"tint": str(style.get("tint", "cyan")), "arrows": bool(style.get("arrows", false)),
			})
			parts.append("%d:%s:%d:%d:%s:%s" % [unit.unit_id, str(zone.get("center", Vector2i.ZERO)),
				cells.size(), label.hash(), str(style.get("tint", "cyan")), str(style.get("arrows", false))])
	parts.sort()
	var signature: String = "|".join(parts)
	if signature == _signature:
		return
	_signature = signature
	_zones = next_zones
	var flat: Array[Vector2i] = []
	for raw_next_zone: Variant in _zones:
		flat.append_array((raw_next_zone as Dictionary).get("cells", []) as Array[Vector2i])
	_cells = flat
	queue_redraw()


## 某技能的预警样式（data/skill_effects.json → warning_style）；没有配置 = 默认青色。
func style_of(label: String) -> Dictionary:
	if _mapping.is_empty():
		_mapping = ConfigLoader.read_json(MAPPING_PATH)
	var entry: Dictionary = _mapping.get(label, {}) as Dictionary
	return entry.get("warning_style", {}) as Dictionary


func _process(_delta: float) -> void:
	refresh()


## 当前正在显示的预警格（测试/诊断用）。
func warning_cells() -> Array[Vector2i]:
	return _cells.duplicate()


func is_showing() -> bool:
	return not _cells.is_empty()


## 当前预警区的样式摘要（测试用）：[{label, tint, arrows, cells}]。
func zone_styles() -> Array:
	var out: Array = []
	for raw: Variant in _zones:
		var zone: Dictionary = raw as Dictionary
		out.append({
			"label": str(zone.get("label", "")), "tint": str(zone.get("tint", "cyan")),
			"arrows": bool(zone.get("arrows", false)), "cells": (zone.get("cells", []) as Array).size(),
		})
	return out


## 箭头规格（测试用）：每条「行带」在左端画向右箭头；每条「列带」在顶端画向下箭头。
## 返回 [{cell: Vector2i, dir: Vector2i}]。
func arrow_specs() -> Array:
	var out: Array = []
	for raw: Variant in _zones:
		var zone: Dictionary = raw as Dictionary
		if not bool(zone.get("arrows", false)):
			continue
		var cells: Array = zone.get("cells", []) as Array
		if cells.is_empty():
			continue
		var per_row: Dictionary = {}
		var per_col: Dictionary = {}
		var min_x: int = 1 << 30
		for raw_cell: Variant in cells:
			var cell: Vector2i = raw_cell as Vector2i
			per_row[cell.y] = int(per_row.get(cell.y, 0)) + 1
			per_col[cell.x] = int(per_col.get(cell.x, 0)) + 1
			min_x = mini(min_x, cell.x)
		for raw_y: Variant in per_row.keys():
			if int(per_row[raw_y]) >= BAND_MIN_CELLS:
				var y: int = int(raw_y)
				out.append({"cell": Vector2i(min_x, y), "dir": Vector2i.RIGHT})
		for raw_x: Variant in per_col.keys():
			if int(per_col[raw_x]) >= BAND_MIN_CELLS:
				var x: int = int(raw_x)
				var top_y: int = 1 << 30
				for raw_cell2: Variant in cells:
					var c2: Vector2i = raw_cell2 as Vector2i
					if c2.x == x:
						top_y = mini(top_y, c2.y)
				if top_y < (1 << 30):
					out.append({"cell": Vector2i(x, top_y), "dir": Vector2i.DOWN})
	return out


func _draw() -> void:
	for raw: Variant in _zones:
		var zone: Dictionary = raw as Dictionary
		var red: bool = str(zone.get("tint", "cyan")) == "red"
		var warning_color: Color = WARNING_COLOR_RED if red else WARNING_COLOR
		var glow_color: Color = GLOW_COLOR_RED if red else GLOW_COLOR
		var fill_color: Color = FILL_COLOR_RED if red else FILL_COLOR_CYAN
		for raw_cell: Variant in (zone.get("cells", []) as Array):
			var cell: Vector2i = raw_cell as Vector2i
			var origin: Vector2 = Vector2(cell) * float(CELL_SIZE)
			if fill_color.a > 0.0:
				draw_rect(Rect2(origin, Vector2(CELL_SIZE, CELL_SIZE)), fill_color, true)
			var top_left: Vector2 = origin
			var top_right: Vector2 = origin + Vector2(CELL_SIZE, 0.0)
			var bottom_right: Vector2 = origin + Vector2(CELL_SIZE, CELL_SIZE)
			var bottom_left: Vector2 = origin + Vector2(0.0, CELL_SIZE)
			# 外发光（粗半透明）+ 内亮线（细实色）
			draw_dashed_line(top_left, top_right, glow_color, GLOW_WIDTH, DASH_LENGTH)
			draw_dashed_line(top_right, bottom_right, glow_color, GLOW_WIDTH, DASH_LENGTH)
			draw_dashed_line(bottom_right, bottom_left, glow_color, GLOW_WIDTH, DASH_LENGTH)
			draw_dashed_line(bottom_left, top_left, glow_color, GLOW_WIDTH, DASH_LENGTH)
			draw_dashed_line(top_left, top_right, warning_color, LINE_WIDTH, DASH_LENGTH)
			draw_dashed_line(top_right, bottom_right, warning_color, LINE_WIDTH, DASH_LENGTH)
			draw_dashed_line(bottom_right, bottom_left, warning_color, LINE_WIDTH, DASH_LENGTH)
			draw_dashed_line(bottom_left, top_left, warning_color, LINE_WIDTH, DASH_LENGTH)
	# 箭头（翔风剑：从上到下 / 从左到右）——只做几何三角，不新增贴图
	for raw_spec: Variant in arrow_specs():
		var spec: Dictionary = raw_spec as Dictionary
		var cell2: Vector2i = spec.get("cell", Vector2i.ZERO) as Vector2i
		var dir: Vector2i = spec.get("dir", Vector2i.RIGHT) as Vector2i
		var base: Vector2 = Vector2(cell2) * float(CELL_SIZE) + Vector2(CELL_SIZE * 0.5, CELL_SIZE * 0.5)
		var tip: Vector2 = base + Vector2(dir) * (ARROW_REACH * 0.5)
		var tail: Vector2 = base - Vector2(dir) * (ARROW_REACH * 0.5)
		var side: Vector2 = Vector2(-dir.y, dir.x) * ARROW_HALF_W
		draw_colored_polygon(PackedVector2Array([tip, tail + side, tail - side]), WARNING_COLOR_RED)
