class_name IntentOverlay
extends Node2D
## 表现层：敌人意图的绘制层（从 BoardView 抽出的独立画布）。
##
## 为什么要独立：BoardView 已经是 300+ 行的"棋盘画布"（范围/瞄准/悬停/探身/目的地），
## 再往里塞意图的存储 + 绘制就变成多职责。这里只做一件事：
##   把「每个单位最多两步的计划」画成 蓝/黄 虚线 + 双线 + 双环。
##
## 数据全部由场景推过来（push 模型），本层不读逻辑状态、不持有游戏状态。

const IntentStyle = preload("res://scripts/ui/battle/intent_style.gd")

## unit_id -> Array[step]（最多两步，见 AiIntentBoard.preview_steps）
var _intents: Dictionary = {}


func _ready() -> void:
	# 画在范围/瞄准层之上
	z_index = 6


## 一组「最多两步」的计划；空数组 = 清掉该单位。
func set_intent(unit_id: int, steps: Array) -> void:
	if steps.is_empty():
		clear_intent(unit_id)
		return
	_intents[unit_id] = steps.duplicate(true)
	queue_redraw()


func clear_intent(unit_id: int) -> void:
	if not _intents.has(unit_id):
		return
	_intents.erase(unit_id)
	queue_redraw()


func clear_intents() -> void:
	if _intents.is_empty():
		return
	_intents.clear()
	queue_redraw()


func count() -> int:
	return _intents.size()


func steps_of(unit_id: int) -> int:
	return ((_intents.get(unit_id, []) as Array) as Array).size()


func unit_ids() -> Array:
	return _intents.keys()


func intent_of(unit_id: int) -> Array:
	return ((_intents.get(unit_id, []) as Array) as Array).duplicate(true)


func _draw() -> void:
	if _intents.is_empty():
		return
	for raw_unit: Variant in _intents.keys():
		var steps: Array = _intents[raw_unit] as Array
		for raw: Variant in steps:
			var step: Dictionary = raw as Dictionary
			var ap_index: int = int(step.get("ap_index", 1))
			var color: Color = IntentStyle.color_of(ap_index)
			_draw_path(step.get("path", []) as Array, color, bool(step.get("fire", false)))
			var target_cell: Vector2i = step.get("target_cell", BoardInteraction.OUT_OF_BOUNDS)
			if target_cell == BoardInteraction.OUT_OF_BOUNDS:
				continue
			var to: Vector2 = BoardInteraction.cell_center(target_cell)
			draw_arc(to, IntentStyle.OUTER_RADIUS, 0.0, TAU, 30, color, IntentStyle.WIDTH)
			draw_arc(to, IntentStyle.INNER_RADIUS, 0.0, TAU, 22,
				IntentStyle.soft_color_of(ap_index), 1.5)
			_draw_step_label(to, str(step.get("label", "")), color)


## 意图环下面的一行小字：监视/待机/换弹/攻击…（用户口径：只有一个圈等于没说清楚）
func _draw_step_label(center: Vector2, label: String, color: Color) -> void:
	if label.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var size: int = 9
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size)
	var pos: Vector2 = center + Vector2(-text_size.x * 0.5, IntentStyle.OUTER_RADIUS + 11.0)
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, 3,
		Color(0.04, 0.05, 0.08, 0.9))
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


## 移动沿**实际经过的格子**逐段画虚线；开火画两条平行虚线。
func _draw_path(path: Array, color: Color, fire: bool) -> void:
	if path.size() < 2:
		return
	if fire:
		var from: Vector2 = BoardInteraction.cell_center(path[0])
		var to: Vector2 = BoardInteraction.cell_center(path[path.size() - 1])
		var delta: Vector2 = to - from
		if delta.length() < 0.001:
			return
		var normal: Vector2 = Vector2(-delta.y, delta.x).normalized() * IntentStyle.FIRE_GAP
		draw_dashed_line(from + normal, to + normal, color, IntentStyle.WIDTH, IntentStyle.DASH)
		draw_dashed_line(from - normal, to - normal, color, IntentStyle.WIDTH, IntentStyle.DASH)
		return
	for index: int in range(path.size() - 1):
		draw_dashed_line(BoardInteraction.cell_center(path[index]),
			BoardInteraction.cell_center(path[index + 1]), color, IntentStyle.WIDTH,
			IntentStyle.DASH)
