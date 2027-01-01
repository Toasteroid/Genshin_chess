class_name RiotValuablePopup
extends RefCounted
## 第六章「作乱」：打碎高价值物品时的「你砸了什么」弹窗（图文来自 data/valuables/riot_pool.json）。
## 表现层组件：逻辑层只发 BattleEvent.VALUABLE_DESTROYED（text=品级 A~E / amount=得分），
## 这里按品级从文案池+图片池随机挑一条展示；不 await 逻辑、不写战斗状态（非阻塞队列 + 点击继续）。
## 弹窗本体沿用共享结算玻璃面板（panel.battle_result），不新建手拼装饰框。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")
const POOL_ID: String = "riot_pool"
const PANEL_SIZE: Vector2 = Vector2(820.0, 440.0)

var layer: CanvasLayer = null
var root: Control = null
var panel: PanelContainer = null
var image_rect: TextureRect = null
var title_label: Label = null
var name_label: Label = null
var text_label: Label = null
var hint_label: Label = null
var queue: Array = []
var current: Dictionary = {}
var shown_count: int = 0
var errors: Array[String] = []
var _pool_items_by_tier: Dictionary = {}
var _rng: RandomNumberGenerator = null
var _parent: Node = null


func setup(parent: Node, seed_value: int = 20270101) -> void:
	_parent = parent
	errors.clear()
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	_load_pool()
	_build_ui()


func _load_pool() -> void:
	_pool_items_by_tier = {}
	var pool: Dictionary = ContentRegistryClass.load_valuable_pool(POOL_ID)
	if pool.is_empty():
		errors.append("高价值物品池缺失：" + POOL_ID)
		return
	for raw: Variant in (pool.get("items", []) as Array):
		if not (raw is Dictionary):
			continue
		var item: Dictionary = raw as Dictionary
		var tier: String = str(item.get("tier", ""))
		if tier.is_empty():
			continue
		var list: Array = _pool_items_by_tier.get(tier, []) as Array
		list.append(item)
		_pool_items_by_tier[tier] = list


func _build_ui() -> void:
	if _parent == null:
		return
	layer = CanvasLayer.new()
	layer.name = "RiotValuablePopupLayer"
	layer.layer = 39
	_parent.add_child(layer)
	root = Control.new()
	root.name = "RiotValuablePopupRoot"
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.gui_input.connect(_on_root_gui_input)
	layer.add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.02, 0.04, 0.55)
	dim.anchor_left = 0.0
	dim.anchor_top = 0.0
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var glass_host: Control = Control.new()
	glass_host.name = "RiotValuablePopupGlassHost"
	glass_host.anchor_left = 0.5
	glass_host.anchor_top = 0.5
	glass_host.anchor_right = 0.5
	glass_host.anchor_bottom = 0.5
	glass_host.offset_left = -PANEL_SIZE.x * 0.5
	glass_host.offset_top = -PANEL_SIZE.y * 0.5
	glass_host.offset_right = PANEL_SIZE.x * 0.5
	glass_host.offset_bottom = PANEL_SIZE.y * 0.5
	glass_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gt: Array = BattleStyleClass.dynamic_glass_textures("panel.battle_result")
	BattleGlassClass.attach(glass_host, gt[0] as Texture2D, gt[1] as Texture2D, "card",
		BattleStyleClass.dynamic_glass_overrides("panel.battle_result", "card"))
	root.add_child(glass_host)
	panel = PanelContainer.new()
	panel.name = "RiotValuablePopupPanel"
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	panel.add_theme_stylebox_override("panel", BattleStyleClass.result_panel_style())
	root.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	title_label = Label.new()
	title_label.name = "Title"
	title_label.text = "你砸了什么"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BattleStyleClass.apply_result_title(title_label)
	column.add_child(title_label)
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	image_rect = TextureRect.new()
	image_rect.name = "ItemImage"
	image_rect.custom_minimum_size = Vector2(230.0, 230.0)
	image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(image_rect)
	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.name = "TextBox"
	text_box.add_theme_constant_override("separation", 8)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(text_box)
	name_label = Label.new()
	name_label.name = "ItemName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	BattleStyleClass.apply_result_score(name_label)
	text_box.add_child(name_label)
	text_label = Label.new()
	text_label.name = "ItemText"
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_label.add_theme_font_size_override("font_size", 17)
	text_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.98, 1.0))
	text_box.add_child(text_label)
	hint_label = Label.new()
	hint_label.name = "Hint"
	hint_label.text = "点击任意处继续"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BattleStyleClass.apply_result_tier(hint_label)
	column.add_child(hint_label)
	# 顶层点击捕捉层：弹窗任意位置（含面板/文本/图片）左键都能关闭并显示下一条
	var catcher: Control = Control.new()
	catcher.name = "ClickCatcher"
	catcher.anchor_left = 0.0
	catcher.anchor_top = 0.0
	catcher.anchor_right = 1.0
	catcher.anchor_bottom = 1.0
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(_on_root_gui_input)
	root.add_child(catcher)
	layer.visible = false


## 按品级入队并显示（同一帧可入队多条：范围扫击同时打碎多个 → 依次弹窗）。
func queue_for_tier(tier: String) -> bool:
	if tier.is_empty():
		return false
	var list: Array = _pool_items_by_tier.get(tier, []) as Array
	if list.is_empty():
		errors.append("物品池没有品级 %s 的条目" % tier)
		push_error("RiotValuablePopup: 物品池没有品级 %s 的条目" % tier)
		return false
	var picked: Dictionary = list[_rng.randi_range(0, list.size() - 1)] as Dictionary
	var entry: Dictionary = picked.duplicate(true)
	entry["tier"] = tier
	queue.append(entry)
	if current.is_empty():
		_show_next()
	return true


func _show_next() -> void:
	if layer == null:
		return
	if queue.is_empty():
		current = {}
		layer.visible = false
		return
	current = queue.pop_front() as Dictionary
	shown_count += 1
	if image_rect != null:
		var path: String = str(current.get("image", ""))
		var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if tex == null:
			errors.append("物品图缺失：%s" % path)
			push_error("RiotValuablePopup: 物品图缺失 %s" % path)
		image_rect.texture = tex
	if name_label != null:
		name_label.text = "%s 级 · %s" % [str(current.get("tier", "")), str(current.get("name", ""))]
	if text_label != null:
		text_label.text = str(current.get("text", ""))
	layer.visible = true


func _on_root_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		dismiss()


## 关闭当前弹窗并显示队列里的下一条（没有则隐藏）。
func dismiss() -> void:
	if current.is_empty():
		_show_next()
		return
	current = {}
	_show_next()


func is_visible() -> bool:
	return layer != null and layer.visible


## 当前展示的物品条目（测试/展示读取；无则空字典）。
func current_item() -> Dictionary:
	return current.duplicate(true)


func pending_count() -> int:
	return queue.size()
