class_name SkillSlot
extends Button
## 表现层：技能栏里的一个按钮（UI-07）。
##
## 关键约定（2026-11-24 修订，A-45）：
## ① **不用 `Button.disabled`** —— 禁用按钮不发出 `pressed`，玩家点了连解释都拿不到；
## ② **按钮不再自己判定「能不能用」**：`_available` 只用于视觉置灰。
##    以前这里缓存可用性并在点击时拦截，缓存一过期就把点击**静默吞掉**
##    （用户报「绷带点击后不加血」，实测 HP 9 -> 9，界面上一个字都没有）。
##    现在唯一判定者是 `BattleIntents.on_skill_pressed`：用**实时状态**算，并给 HUD 解释。

signal skill_pressed(id: StringName)

## 图标边长（用户 2026-11-21：36 偏小，放大 40% → 50）
const SIZE: int = 50
## 可用/置灰透明度与 armed 三角/锁定字色统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var entry_id: StringName = &""
var entry_label: String = ""
var missing_task: String = ""
## 建按钮时的完整条目（刷新可用性要按条目判，不能只按 id）。
var entry: SkillCatalog.Entry = null
var _available: bool = false
var _unavailable_reason: String = ""
## 是否处于「已瞄准」状态（开火类技能点过一次）：由 SkillBar.set_armed 唯一写入
var armed: bool = false
## 脉冲相位（只在 armed 时推进，给三角做「呼吸」）
var _pulse: float = 0.0
## 是否已锁定目标（armed 且第一个敌人已经点过）：三角上显示 [LOCK ON]
var locked: bool = false

## 三角的几何尺寸（相对按钮本地坐标）：尖端在按钮内顶部，向下指着图标
const TRIANGLE_HALF_W: float = 7.5
const TRIANGLE_HEIGHT: float = 13.0
## 尖端离按钮上边缘的距离（>0 = 落在图标顶部区域内，形成「指向图标」）
const TRIANGLE_TIP_INSET: float = 3.0


func configure(p_entry: SkillCatalog.Entry) -> void:
	entry = p_entry
	entry_id = p_entry.id
	entry_label = p_entry.label
	missing_task = p_entry.missing_task
	BattleStyleClass.apply_hud_slot_button(self)
	custom_minimum_size = Vector2(SIZE, SIZE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tooltip_text = p_entry.label
	if ResourceLoader.exists(p_entry.icon_path):
		icon = load(p_entry.icon_path)
		expand_icon = true
	if not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)


## 刷新可用性：不可用时视觉置灰（但保持可点，好让点击能打日志）。
func set_availability(visible_flag: bool, available: bool, reason: String) -> void:
	visible = visible_flag
	_available = available
	_unavailable_reason = reason
	modulate = BattleStyleClass.SLOT_AVAILABLE_MODULATE if available else BattleStyleClass.SLOT_UNAVAILABLE_MODULATE
	if not available and not reason.is_empty():
		# reason 已自带「<技能名>不可用：…」时直接用整句（用户口径：监视置灰时悬停信息 = 「监视不可用：该角色未装备远程武器」）
		tooltip_text = reason if reason.begins_with(entry_label) else "%s\n%s" % [entry_label, reason]
	else:
		tooltip_text = entry_label


func is_available() -> bool:
	return _available


func unavailable_reason() -> String:
	return _unavailable_reason


## 已瞄准标记（唯一写入者是 SkillBar.set_armed）：开/关三角 + 脉冲。
func set_armed(value: bool) -> void:
	if armed == value:
		return
	armed = value
	if not value:
		locked = false
	_pulse = 0.0
	queue_redraw()
	set_process(value)
	queue_redraw()


## 锁定标记（第一个敌人点过）= 三角上显示 [LOCK ON]；再点一次同一个敌人才开火。
func set_locked(value: bool) -> void:
	if locked == value:
		return
	locked = value
	queue_redraw()


## 三角上的文字（空串 = 不显示）。测试断言锁定后出现 [LOCK ON]。
func armed_label_text() -> String:
	return "[LOCK ON]" if (armed and locked) else ""


## 倒三角三顶点（本地坐标，顺序：尖端、左底、右底）。测试直接断言「倒着且对准图标中心」。
func armed_triangle_points() -> PackedVector2Array:
	var cx: float = size.x * 0.5
	var tip_y: float = TRIANGLE_TIP_INSET
	var base_y: float = tip_y - TRIANGLE_HEIGHT
	return PackedVector2Array([
		Vector2(cx, tip_y),
		Vector2(cx - TRIANGLE_HALF_W, base_y),
		Vector2(cx + TRIANGLE_HALF_W, base_y),
	])


## 每帧推进脉冲（只在 armed 时跑，别让整排按钮常驻重绘）。
func _process(delta: float) -> void:
	if not armed:
		return
	_pulse = fmod(_pulse + delta, 1.0)
	queue_redraw()


## 画在按钮**之上**：三层绿（外发光 / 中层 / 实心），alpha 随脉冲呼吸。
func _draw() -> void:
	if not armed:
		return
	var points: PackedVector2Array = armed_triangle_points()
	var cx: float = size.x * 0.5
	var breathe: float = 0.55 + 0.45 * absf(sin(_pulse * TAU))
	# 外发光：以尖端为锚点放大
	var glow: PackedVector2Array = PackedVector2Array([
		points[0],
		Vector2(cx - TRIANGLE_HALF_W * 1.9, points[1].y - 3.0),
		Vector2(cx + TRIANGLE_HALF_W * 1.9, points[1].y - 3.0),
	])
	draw_colored_polygon(glow, BattleStyleClass.slot_armed_glow(breathe))
	var mid: PackedVector2Array = PackedVector2Array([
		points[0],
		Vector2(cx - TRIANGLE_HALF_W * 1.35, points[1].y - 1.0),
		Vector2(cx + TRIANGLE_HALF_W * 1.35, points[1].y - 1.0),
	])
	draw_colored_polygon(mid, BattleStyleClass.slot_armed_mid(breathe))
	draw_colored_polygon(points, BattleStyleClass.slot_armed_triangle(breathe))
	var label: String = armed_label_text()
	if label.is_empty():
		return
	# [LOCK ON] 画在三角正上方（用户 2026-12-06 口径：锁定字样显示在倒置绿三角上）
	var font: Font = get_theme_default_font()
	if font == null:
		return
	var font_size: int = 9
	var text_y: float = points[1].y - 2.0
	var shadow: Color = BattleStyleClass.slot_lock_shadow(breathe)
	draw_string(font, Vector2(0.0, text_y + 1.0), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, shadow)
	draw_string(font, Vector2(0.0, text_y), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size,
		BattleStyleClass.slot_lock_text(breathe))


## 点击**一定**发出去：能不能用由 intents 用实时状态判定（单一判定者，A-45）。
## `_available` 只影响视觉（modulate）与提示文字。
func _on_pressed() -> void:
	skill_pressed.emit(entry_id)
