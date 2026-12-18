class_name FloatTextLayer
extends Node2D
## 表现层：**飘字层** —— 一切「一过性、会自己消失、挂在小人 / 世界坐标上」的文字的唯一所有者。
##
## 拥有：布局（出生偏移 + 同点错开）、寿命 / 上飘 / 淡出、上限、绘制、可断言的读回接口。
## 只接收调用方给的世界坐标与事件；**不读也不写任何战斗状态**（零反向依赖）。
## 组件（`FloatTextComponents`）只声明长什么样；**状态全在这里**。
##
## 不在本层的东西（别搬进来）：
##   - 常态显示：HP 数字 / 护甲数字 / 倒地倒计时 / 缺图兜底（UnitView._draw 从状态派生）；
##   - 撤离留痕 `>>`（RetreatMarker：挂在格子上，不自行消失）；
##   - HUD / 面板 / 台词气泡的 Label（屏幕空间，各有主人）。

const MAX_TEXTS: int = 24
## 同一出生点叠字时往上错开多少（同帧两发伤害不会糊成一团）
const STAGGER_Y: float = 18.0
const OUTLINE_OFFSETS: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
const SAME_POINT_EPS: float = 0.5

## 已消费的真实事件种类（环形；测试断言「事件没被丢弃」用）
var handled_kinds: Array[int] = []
## 最近真正显示过的文案（环形，最多 32 条）——测试断言「玩家看到过什么」时不受 0.9s 寿命影响
var _recent: Array[String] = []
var _texts: Array[Dictionary] = []


## 处理一个战斗事件：能出字的按目录造组件，不能出字的返回 false（0 伤害 / 不关心的事件）。
func on_event(kind: int, amount: float, world_pos: Vector2, text: String = "") -> bool:
	_record_kind(kind)
	var component: FloatTextComponent = FloatTextComponents.for_event(kind, amount, text)
	if component == null:
		return false
	return _spawn(component, world_pos)


## 明确打空（本次开火一发未中）：与逐发事件里的 miss 走同一条路。
func on_miss(world_pos: Vector2) -> bool:
	return on_event(BattleEvent.Kind.SHOT_RESOLVED, 0.0, world_pos, "miss")


## 监视开火提示（定时标签：不飘、固定锚点、到时间消失）。
func on_overwatch(world_pos: Vector2, seconds: float = FloatTextComponents.OVERWATCH_SECONDS) -> bool:
	return _spawn(FloatTextComponents.overwatch(seconds), world_pos)


func _spawn(component: FloatTextComponent, world_pos: Vector2) -> bool:
	# 同一个锚点上已经有一条同类的 OVERWATCH → 重置它的寿命，不再叠第二条
	for entry: Dictionary in _texts:
		if entry["id"] != component.id:
			continue
		if not _same_point(entry["start"], world_pos):
			continue
		if component.id == &"overwatch":
			entry["age"] = 0.0
			entry["lifetime"] = component.lifetime
			queue_redraw()
			return true
	if _texts.size() >= MAX_TEXTS:
		return false
	var stacked: int = 0
	for entry: Dictionary in _texts:
		if _same_point(entry["start"], world_pos):
			stacked += 1
	var offset: Vector2 = component.spawn_offset
	offset.y -= STAGGER_Y * float(stacked)
	_recent.append(component.text)
	if _recent.size() > 32:
		_recent.pop_front()
	_texts.append({
		"id": component.id,
		"text": component.text,
		"color": component.color,
		"outline": component.outline_color,
		"font_size": component.font_size,
		"lifetime": component.lifetime,
		"rise": component.rise_speed,
		"start": world_pos,
		"pos": world_pos + offset,
		"age": 0.0,
	})
	queue_redraw()
	return true


static func _same_point(a: Vector2, b: Vector2) -> bool:
	return absf(a.x - b.x) < SAME_POINT_EPS and absf(a.y - b.y) < SAME_POINT_EPS


## 推进一帧：上飘 + 过期清理。测试可以手动调（不必等真实帧）。
func tick(delta: float) -> void:
	if _texts.is_empty():
		return
	var alive: Array[Dictionary] = []
	for entry: Dictionary in _texts:
		entry["age"] = float(entry["age"]) + delta
		var pos: Vector2 = entry["pos"]
		pos.y -= float(entry["rise"]) * delta
		entry["pos"] = pos
		if float(entry["age"]) < float(entry["lifetime"]):
			alive.append(entry)
	_texts = alive
	queue_redraw()


func _process(delta: float) -> void:
	tick(delta)


func _draw() -> void:
	if _texts.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	for entry: Dictionary in _texts:
		var text: String = str(entry["text"])
		if text.is_empty():
			continue
		var font_size: int = int(entry["font_size"])
		var measure: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pos: Vector2 = entry["pos"]
		var origin: Vector2 = pos - Vector2(measure.x * 0.5, 0.0)
		var alpha: float = _alpha_of(entry)
		var main: Color = entry["color"]
		main.a *= alpha
		var outline: Color = entry["outline"]
		outline.a *= alpha
		for off: Vector2 in OUTLINE_OFFSETS:
			draw_string(font, origin + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline)
		draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, main)


## 当前透明度（整段寿命线性淡出，与旧 DamagePopup.modulate.a 完全一致 = 对拍 golden）。
func _alpha_of(entry: Dictionary) -> float:
	var lifetime: float = maxf(0.0001, float(entry["lifetime"]))
	return clampf((lifetime - float(entry["age"])) / lifetime, 0.0, 1.0)


func _record_kind(kind: int) -> void:
	handled_kinds.append(kind)
	if handled_kinds.size() > 64:
		handled_kinds.pop_front()


# ---------------------------------------------------------------- 读回接口（测试与调试）

func text_count() -> int:
	return _texts.size()


func texts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for entry: Dictionary in _texts:
		out.append(str(entry["text"]))
	return out


func last_text() -> String:
	if _texts.is_empty():
		return ""
	return str(_texts[_texts.size() - 1]["text"])


## 当前所有条目的只读快照（text / color / font_size / lifetime / pos / age / alpha …）。
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _texts:
		var copy: Dictionary = entry.duplicate(true)
		copy["alpha"] = _alpha_of(entry)
		out.append(copy)
	return out


func has_overwatch_callout() -> bool:
	return overwatch_remaining() > 0.0


func overwatch_remaining() -> float:
	for entry: Dictionary in _texts:
		if entry["id"] == &"overwatch":
			return maxf(0.0, float(entry["lifetime"]) - float(entry["age"]))
	return 0.0


## 最近显示过的文案（按时间先后；不受寿命影响）。
func recent_texts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for text: String in _recent:
		out.append(text)
	return out


## 清掉「最近显示过」的账本（测试用；不动在屏文字）。
func clear_recent() -> void:
	_recent.clear()


## 测试 / 切场用：清掉全部在屏文字（不是失败，不打日志）。
func clear_texts() -> void:
	_texts.clear()
	queue_redraw()
