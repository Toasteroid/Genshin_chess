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

var entry_id: StringName = &""
var entry_label: String = ""
var missing_task: String = ""
## 建按钮时的完整条目（刷新可用性要按条目判，不能只按 id）。
var entry: SkillCatalog.Entry = null
var _available: bool = false
var _unavailable_reason: String = ""


func configure(p_entry: SkillCatalog.Entry) -> void:
	entry = p_entry
	entry_id = p_entry.id
	entry_label = p_entry.label
	missing_task = p_entry.missing_task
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
	modulate = Color(1, 1, 1, 1.0) if available else Color(1, 1, 1, 0.35)
	if not available and not reason.is_empty():
		tooltip_text = "%s\n%s" % [entry_label, reason]
	else:
		tooltip_text = entry_label


func is_available() -> bool:
	return _available


func unavailable_reason() -> String:
	return _unavailable_reason


## 点击**一定**发出去：能不能用由 intents 用实时状态判定（单一判定者，A-45）。
## `_available` 只影响视觉（modulate）与提示文字。
func _on_pressed() -> void:
	skill_pressed.emit(entry_id)
