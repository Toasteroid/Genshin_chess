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
## unit_id -> 透明度（淡出用；1 = 正常）
var _alpha: Dictionary = {}
## unit_id -> 实际走过的格子（和意图不符时画红虚线）
var _actual: Dictionary = {}
## unit_id -> 正在跑的淡出 Tween
var _fades: Dictionary = {}
## 实际轨迹（偏离意图）的颜色
const ACTUAL_COLOR: Color = Color(1.0, 0.32, 0.28, 0.95)
## 默认淡出时长：不出现「一瞬间消失」
const FADE_SECONDS: float = 0.35


func _ready() -> void:
	# 画在范围/瞄准层之上
	z_index = 6


## 一组「最多两步」的计划；空数组 = 清掉该单位。
func set_intent(unit_id: int, steps: Array) -> void:
	if steps.is_empty():
		clear_intent(unit_id)
		return
	_intents[unit_id] = steps.duplicate(true)
	_alpha[unit_id] = 1.0
	_kill_fade(unit_id)
	queue_redraw()


func clear_intent(unit_id: int) -> void:
	_kill_fade(unit_id)
	var had: bool = _intents.has(unit_id) or _actual.has(unit_id)
	_intents.erase(unit_id)
	_actual.erase(unit_id)
	_alpha.erase(unit_id)
	if had:
		queue_redraw()


## 淡出后自动清掉（用户口径：任何东西都不许一闪而过）
func fade_out(unit_id: int, seconds: float = FADE_SECONDS) -> void:
	if not _intents.has(unit_id):
		clear_intent(unit_id)
		return
	_kill_fade(unit_id)
	var from: float = float(_alpha.get(unit_id, 1.0))
	var tween: Tween = create_tween()
	_fades[unit_id] = tween
	tween.tween_method(func(value: float) -> void:
		_alpha[unit_id] = value
		queue_redraw(), from, 0.0, maxf(0.05, seconds))
	tween.tween_callback(func() -> void:
		_intents.erase(unit_id)
		_actual.erase(unit_id)
		_alpha.erase(unit_id)
		_fades.erase(unit_id)
		queue_redraw())


func _kill_fade(unit_id: int) -> void:
	var tween: Tween = _fades.get(unit_id, null) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_fades.erase(unit_id)


func alpha_of(unit_id: int) -> float:
	return float(_alpha.get(unit_id, 1.0))


## 这一段动作做完了：只吃掉它自己那一段（蓝段 -> 黄段依次消失），其余段原样保留。
## 用户 2026-12-06 追加口径：黄段必须和蓝段完全同等 —— 蓝段走完时黄段不能跟着消失；
## 红虚线属于「刚做完的那一段」，跟着这一段一起收掉，不残留到下一段。
## 返回 true = 还有下一段（调用方不要抑制补全）；false = 这一段是最后一段。
func consume_first_step(unit_id: int) -> bool:
	var steps: Array = _intents.get(unit_id, []) as Array
	if steps.is_empty():
		clear_intent(unit_id)
		return false
	_kill_fade(unit_id)
	steps.remove_at(0)
	_actual.erase(unit_id)
	if steps.is_empty():
		_intents.erase(unit_id)
		_alpha.erase(unit_id)
		queue_redraw()
		return false
	_intents[unit_id] = steps
	_alpha[unit_id] = 1.0
	queue_redraw()
	return true


## 敌人按意图走了一步：把「已经走过的那一段」从意图线上剪掉（身后消失、身前不动）
## 返回 false 表示这一格不在意图路径里（= 偏离意图，由场景画红虚线）。
func trim_at(unit_id: int, cell: Vector2i) -> bool:
	var steps: Array = _intents.get(unit_id, []) as Array
	if steps.is_empty():
		return false
	var hit: bool = false
	for raw: Variant in steps:
		var step: Dictionary = raw as Dictionary
		var path: Array = step.get("path", []) as Array
		if path.is_empty():
			continue
		var index: int = path.find(cell)
		if index < 0:
			continue
		hit = true
		step["path"] = path.slice(index)
		step["from_cell"] = cell
	queue_redraw()
	return hit


## 记录「实际走过」的格子（偏离意图时画红虚线，行动结束后跟着淡出）
func add_actual_cell(unit_id: int, cell: Vector2i) -> void:
	if not _actual.has(unit_id):
		_actual[unit_id] = [] as Array
	var cells: Array = _actual[unit_id] as Array
	if cells.is_empty() or cells[cells.size() - 1] != cell:
		cells.append(cell)
	if not _alpha.has(unit_id):
		_alpha[unit_id] = 1.0
	queue_redraw()


func actual_path_of(unit_id: int) -> Array:
	return ((_actual.get(unit_id, []) as Array) as Array).duplicate()


func clear_actual(unit_id: int) -> void:
	if _actual.erase(unit_id):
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
		var unit_id: int = int(raw_unit)
		var alpha: float = float(_alpha.get(unit_id, 1.0))
		for raw: Variant in steps:
			var step: Dictionary = raw as Dictionary
			var ap_index: int = int(step.get("ap_index", 1))
			var color: Color = IntentStyle.color_of(ap_index)
			color.a *= alpha
			_draw_path(step.get("path", []) as Array, color, bool(step.get("fire", false)))
			var target_cell: Vector2i = step.get("target_cell", BoardInteraction.OUT_OF_BOUNDS)
			if target_cell == BoardInteraction.OUT_OF_BOUNDS:
				continue
			var to: Vector2 = BoardInteraction.cell_center(target_cell)
			draw_arc(to, IntentStyle.OUTER_RADIUS, 0.0, TAU, 30, color, IntentStyle.WIDTH)
			draw_arc(to, IntentStyle.INNER_RADIUS, 0.0, TAU, 22,
				IntentStyle.soft_color_of(ap_index), 1.5)
			var label_color: Color = color
			label_color.a *= alpha
			_draw_step_label(to, str(step.get("label", "")), label_color)
		# 偏离意图的实际轨迹：红色虚线（行动结束后与意图一起淡出）
		var actual: Array = _actual.get(unit_id, []) as Array
		if actual.size() >= 2:
			var actual_color: Color = ACTUAL_COLOR
			actual_color.a *= alpha
			for index2: int in range(actual.size() - 1):
				draw_dashed_line(BoardInteraction.cell_center(actual[index2]),
					BoardInteraction.cell_center(actual[index2 + 1]), actual_color,
					IntentStyle.WIDTH, IntentStyle.DASH)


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
