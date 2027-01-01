class_name BattleResultLayer
extends RefCounted
## 表现层：战斗结算页（**唯一一份**，所有关卡共用；数据驱动）。
##
## 与 BattleRetryFlow 的分工：
##   · BattleRetryFlow = 失败重试（回退到本章开头的快照）；
##   · 本模块 = 成绩与去留（救出多少 / 达到哪一档 / 重玩还是继续）。
## 数值与档位全部来自 MissionObjectives（关卡 JSON 的 objectives），这里只渲染。

## 标题/成绩/评价字号统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")

signal retry_pressed
signal continue_pressed

var layer: CanvasLayer = null
var title_label: Label = null
var score_label: Label = null
var tier_label: Label = null
var retry_button: Button = null
var continue_button: Button = null
var shown: bool = false

var _parent: Node = null
var _passed: bool = false


func setup(parent: Node) -> void:
	_parent = parent


## 幂等：场景可以在 _ready 里直接调。
func build_ui() -> void:
	if layer != null and is_instance_valid(layer):
		return
	if _parent == null:
		return
	layer = CanvasLayer.new()
	layer.name = "ResultLayer"
	layer.layer = 40
	_parent.add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ResultPanel"
	# 2026-12-27 第 16 批：显式用 560×315 卡面居中（原 PRESET_CENTER 在 CanvasLayer 下按 0 尺寸定偏移，面板从屏幕中心向右下长出）
	var card_size: Vector2 = BattleStyleClass.result_card_size()
	panel.custom_minimum_size = card_size
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -card_size.x * 0.5
	panel.offset_top = -card_size.y * 0.5
	panel.offset_right = card_size.x * 0.5
	panel.offset_bottom = card_size.y * 0.5
	panel.add_theme_stylebox_override("panel", BattleStyleClass.result_panel_style())
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	title_label = Label.new()
	title_label.name = "Title"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BattleStyleClass.apply_result_title(title_label)
	column.add_child(title_label)
	score_label = Label.new()
	score_label.name = "Score"
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BattleStyleClass.apply_result_score(score_label)
	column.add_child(score_label)
	tier_label = Label.new()
	tier_label.name = "Tier"
	tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BattleStyleClass.apply_result_tier(tier_label)
	column.add_child(tier_label)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	retry_button = Button.new()
	retry_button.name = "Retry"
	retry_button.text = "重玩"
	retry_button.custom_minimum_size = Vector2(140, 44)
	BattleStyleClass.apply_result_button(retry_button, false)
	retry_button.pressed.connect(func() -> void: retry_pressed.emit())
	buttons.add_child(retry_button)
	continue_button = Button.new()
	continue_button.name = "Continue"
	continue_button.text = "继续"
	continue_button.custom_minimum_size = Vector2(140, 44)
	BattleStyleClass.apply_result_button(continue_button, true)
	continue_button.pressed.connect(func() -> void: continue_pressed.emit())
	buttons.add_child(continue_button)
	# 2026-12-27 动态大面板：结算底板玻璃宿主（加在 PanelContainer 之前 => 玻璃垫在透明花边下方；容器自身不挂子节点）
	var glass_host: Control = Control.new()
	glass_host.name = "ResultGlassHost"
	glass_host.anchor_left = 0.5
	glass_host.anchor_top = 0.5
	glass_host.anchor_right = 0.5
	glass_host.anchor_bottom = 0.5
	glass_host.offset_left = -card_size.x * 0.5
	glass_host.offset_top = -card_size.y * 0.5
	glass_host.offset_right = card_size.x * 0.5
	glass_host.offset_bottom = card_size.y * 0.5
	glass_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var result_gt: Array = BattleStyleClass.dynamic_glass_textures("panel.battle_result")
	BattleGlassClass.attach(glass_host, result_gt[0] as Texture2D, result_gt[1] as Texture2D, "card", BattleStyleClass.dynamic_glass_overrides("panel.battle_result", "card"))
	layer.add_child(glass_host)
	layer.add_child(panel)
	layer.visible = false


## 显示成绩：rescued 名 / 档位文字 / 「继续」是否给（未达 required 只给重玩）。
func show_result(rescued: int, objectives: Dictionary) -> void:
	var passed: bool = MissionObjectives.passed(objectives, rescued)
	var tier: Dictionary = MissionObjectives.tier_of(objectives, rescued)
	show_custom_result(
		"营救成功" if passed else "营救结束",
		"救出 %d 名幸存者（通关需 %d 名）" % [rescued, MissionObjectives.required_of(objectives)],
		("评价：%s" % str(tier.get("label", ""))) if not tier.is_empty() else "评价：—",
		passed, passed)


## 通用结算页文字（同一份结算 UI 供营救/作乱等类型复用；title/score/tier 由调用方按 clear 规则组好）
func show_custom_result(title: String, score_text: String, tier_text: String, passed: bool, continue_visible: bool) -> void:
	if layer == null:
		build_ui()
	if layer == null:
		return
	_passed = passed
	if title_label != null:
		title_label.text = title
	if score_label != null:
		score_label.text = score_text
	if tier_label != null:
		tier_label.text = tier_text
	if continue_button != null:
		continue_button.visible = continue_visible
	if layer != null:
		layer.visible = true
	shown = true


func hide() -> void:
	if layer != null:
		layer.visible = false
	shown = false


func is_passed() -> bool:
	return _passed


## 供测试断言（不读节点内部状态）：标题 / 成绩 / 评价 / 继续是否可见。
func texts() -> Dictionary:
	return {
		"title": title_label.text if title_label != null else "",
		"score": score_label.text if score_label != null else "",
		"tier": tier_label.text if tier_label != null else "",
		"continue_visible": continue_button != null and continue_button.visible,
		"visible": layer != null and layer.visible,
	}
