extends PanelContainer
## 选人页立绘覆盖层（仅表现层）：盖住名单区、右侧档案卷宗不动；右上切角浅玻璃托板 + 大立绘。
## 只负责绘制与淡入淡出；是否展开、当前选中/有立绘判定仍归 party_select_page.gd。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const StyleClass = preload("res://scripts/ui/party_select_style.gd")

var _texture: TextureRect = null
var _title: Label = null
var _subtitle: Label = null
var _meta: Label = null
var _tween: Tween = null
var _serial: int = 0


func _init() -> void:
	name = "ArtOverlay"
	visible = false
	position = StyleClass.ART_OVERLAY_RECT.position
	size = StyleClass.ART_OVERLAY_RECT.size
	custom_minimum_size = StyleClass.ART_OVERLAY_RECT.size
	mouse_filter = Control.MOUSE_FILTER_STOP
	modulate.a = 1.0
	add_theme_stylebox_override("panel", StyleClass.art_overlay_style())
	_build()


func _build() -> void:
	var body: Control = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	_place(body, StyleClass.label("A R T   G A L L E R Y", 11, StyleClass.GEO_ACCENT),
		Vector2(28.0, 24.0), Vector2(300.0, 16.0))
	_title = StyleClass.label("", 30, StyleClass.KIT_INK, true)
	_place(body, _title, Vector2(28.0, 44.0), Vector2(566.0, 44.0))
	_subtitle = StyleClass.label("", 10, StyleClass.KIT_INK_DIM)
	_place(body, _subtitle, Vector2(30.0, 90.0), Vector2(560.0, 16.0))
	var plate: PanelContainer = PanelContainer.new()
	plate.name = "ArtPlate"
	plate.position = Vector2(24.0, 122.0)
	plate.size = Vector2(574.0, 518.0)
	plate.custom_minimum_size = Vector2(574.0, 518.0)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", StyleClass.art_plate_style())
	body.add_child(plate)
	_texture = TextureRect.new()
	_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(_texture)
	_meta = StyleClass.label("", 13, StyleClass.KIT_INK_DIM)
	_place(body, _meta, Vector2(30.0, 660.0), Vector2(560.0, 24.0))


func _place(parent: Control, node: Control, pos: Vector2, target_size: Vector2) -> void:
	parent.add_child(node)
	node.position = pos
	node.size = target_size


func texture_node() -> TextureRect:
	return _texture


func set_content(title: String, subtitle: String, meta: String, texture: Texture2D) -> void:
	_texture.texture = texture
	_title.text = title
	_subtitle.text = subtitle
	_meta.text = meta


func open() -> void:
	_kill_tween()
	_serial += 1
	visible = true
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.18)


func close() -> void:
	_kill_tween()
	_serial += 1
	if not visible:
		modulate.a = 1.0
		return
	var token: int = _serial
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.12)
	_tween.tween_callback(func() -> void:
		if token == _serial:
			visible = false
			modulate.a = 1.0)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
