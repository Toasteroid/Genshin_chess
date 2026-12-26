class_name BattleUndoButton
extends Button
## 表现层：悔棋按钮（UI，用户 2026-11-21 要求）。
##
## 图标：`assets/ui/button/undo.png`；2026-12-27 用户指正：按钮宽高与其它技能按钮一致（50×50）。
##
## 纪律与 `SkillSlot` 一致（A-27）：**不用 `disabled`**，
## 因为禁用按钮不发光、也发不出 `pressed`；这里用「视觉置灰 + 内部可用标志」，
## 点了不可用就返回原因给场景打日志 —— 玩家至少知道为什么不能悔棋。

signal undo_pressed()

const SIZE: int = 50
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
## 说明文字（悬停提示）
const TOOLTIP_READY: String = "悔棋：撤销上一步移动（保留当时的 AP）"

var _available: bool = false
var _unavailable_reason: String = ""
var _icon_texture: Texture2D = null


func _ready() -> void:
	BattleStyleClass.apply_hud_slot_button(self)
	custom_minimum_size = Vector2(SIZE, SIZE)
	if _icon_texture == null:
		_icon_texture = BattleStyleClass.undo_icon()
	if _icon_texture != null:
		expand_icon = true
		# 图标裁到按钮大小（源图可能更大）
		icon = _icon_texture
		icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		size = Vector2(SIZE, SIZE)
	flat = false
	pressed.connect(_on_pressed)
	set_availability(false, "还没有走过")


## 由场景刷新：能不能悔棋 + 为什么不能。
func set_availability(available: bool, reason: String = "") -> void:
	_available = available
	_unavailable_reason = reason
	modulate = BattleStyleClass.UNDO_AVAILABLE_MODULATE if available else BattleStyleClass.UNDO_UNAVAILABLE_MODULATE
	tooltip_text = TOOLTIP_READY if available else ("悔棋不可用：%s" % reason)


func is_available() -> bool:
	return _available


func unavailable_reason() -> String:
	return _unavailable_reason


func _on_pressed() -> void:
	if not _available:
		push_warning("悔棋不可用：%s" % _unavailable_reason)
		return
	undo_pressed.emit()
