class_name UiStyle
extends RefCounted
## 共享 UI 样式工具：
##   - 旧页面沿用 StyleBoxFlat 辅助函数；
##   - UI 素材统一从集中清单（data/ui/ui_asset_catalog.json）按 key 取图，页面不拼文件路径；
##   - 对外的取图入口 = UiStyle.ui_texture(key, state)；样式辅助内部也走同一清单；
##   - B 晨雪玻璃套件（kit.*）与几何・星序索引套件（geo.*）的九宫格边距也来自清单，
##     不在代码里重复一份 margin 常量。

const UiAssetCatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")

const TEXT_MAIN: Color = Color("e8eef6")
const TEXT_DIM: Color = Color("8fa3b8")
const ACCENT: Color = Color("2f7bff")
const ELEMENT_COLORS: Dictionary = {
	"cryo": Color("7fd4ff"),
	"hydro": Color("4aa8ff"),
	"anemo": Color("6fe0b0"),
	"fire": Color("ff8b5e"),
	"thunder": Color("bd8cff"),
	"grass": Color("8fd36b"),
	"rock": Color("e3b45f"),
}
const ELEMENT_NAMES: Dictionary = {
	"cryo": "冰",
	"hydro": "水",
	"anemo": "风",
	"fire": "火",
	"thunder": "雷",
	"grass": "草",
	"rock": "岩",
}
## 元素图标登记 7 种元素（冰/水/风/火/雷/草/岩）；火/雷/草/岩为 2026-12-27 game_material 补齐（草/岩后备）。
const ELEMENT_ICON_KEYS: Dictionary = {
	"cryo": "kit.icon.element_cryo",
	"hydro": "kit.icon.element_hydro",
	"anemo": "kit.icon.element_anemo",
	"fire": "kit.icon.element_fire",
	"thunder": "kit.icon.element_thunder",
	"grass": "kit.icon.element_grass",
	"rock": "kit.icon.element_rock",
}
## 2026-12-24 B 晨雪玻璃套件：文件在 assets/ui/kit 登记，代码只认 kit.* key。
const KIT_INK: Color = Color("102b45")
const KIT_INK_DIM: Color = Color("38536b")
const KIT_INK_FAINT: Color = Color("526a7d")
const KIT_INK_DANGER: Color = Color("6e1b24")
const KIT_BUTTON_PAD_X: float = 36.0
const KIT_BUTTON_PAD_Y: float = 6.0
## 2026-12-25 几何・星序索引套件：文件在 assets/ui/geo 登记，代码只认 geo.* key。
const GEO_ACCENT: Color = Color("1f6f9b")
const GEO_INK_DISABLED: Color = Color("6f808d")
const GEO_BUTTON_PAD_X: float = 18.0
const GEO_BUTTON_PAD_Y: float = 6.0
## 斜向章节面板的内容边距（九宫格边距由清单的 geo.slant_panel 提供）。
const SLANT_PANEL_PAD_X: float = 76.0
## 2026-12-25 路线按钮：AI 整图生成的圆角平行四边形玻璃（含大六角雪花与四周曲线），
## 4:1 透明整图、按固定尺寸显示（不九宫格、不拆件拼装）；路线差异只体现在字体颜色。
const ROUTE_BUTTON_SIZE: Vector2 = Vector2(304.0, 76.0)
const ROUTE_BUTTON_PAD_X: float = 16.0
const ROUTE_BUTTON_PAD_Y: float = 4.0


static func label(text: String, size: int, color: Color, bold: bool = false) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	if bold:
		node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		node.add_theme_constant_override("shadow_offset_x", 0)
		node.add_theme_constant_override("shadow_offset_y", 2)
	return node


static func pill(text: String, background: Color, border: Color = Color.TRANSPARENT) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(background, border, 999, 8))
	panel.add_child(label(text, 11, TEXT_MAIN))
	return panel


static func panel_style(background: Color, border: Color, radius: int = 16, padding: int = 14) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	if border.a > 0.0:
		style.border_color = border
		style.border_width_left = 1
		style.border_width_right = 1
		style.border_width_top = 1
		style.border_width_bottom = 1
	return style


static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)


# ---------------------------------------------------------------- 集中素材入口

## 页面取图的唯一入口：key 必须登记在 data/ui/ui_asset_catalog.json；状态族传 state。
## 失败（未知 key/state、文件缺失）由 UiAssetCatalog push_error 并返回 null，不静默。
static func ui_texture(key: String, state: String = "") -> Texture2D:
	return UiAssetCatalogClass.texture(key, state)


## 清单里的九宫格边距；没有九宫格的条目为全 0。
static func ui_slice(key: String) -> Dictionary:
	return UiAssetCatalogClass.nine_slice(key)


## 按 key 取素材路径（需要把路径交给缓存/ResourceLoader 的组件用）；
## 与 ui_texture 同一清单、同一报错口径（未知 key/state 由清单 push_error 并返回空串）。
static func ui_asset_path(key: String, state: String = "") -> String:
	return UiAssetCatalogClass.path(key, state)


## 用清单贴图 + 清单九宫格边距创建 StyleBoxTexture；内容边距由调用方按组件设置。
static func _stylebox(key: String, state: String = "") -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = ui_texture(key, state)
	var slice: Dictionary = ui_slice(key)
	style.texture_margin_left = float(slice.get("left", 0.0))
	style.texture_margin_top = float(slice.get("top", 0.0))
	style.texture_margin_right = float(slice.get("right", 0.0))
	style.texture_margin_bottom = float(slice.get("bottom", 0.0))
	return style


static func _clear_content_margins(style: StyleBoxTexture) -> void:
	style.content_margin_left = 0.0
	style.content_margin_top = 0.0
	style.content_margin_right = 0.0
	style.content_margin_bottom = 0.0


# ---------------------------------------------------------------- 2026-12-24 B 晨雪玻璃套件

## 整图拉伸的 StyleBoxTexture（用于固定比例的头图/卡片；不是九宫格）。
## content_* 是内容安全边距（逻辑像素），输入控件内不需要再额外加 margin。
static func kit_full_style(
	asset_key: String,
	content_left: float,
	content_top: float,
	content_right: float,
	content_bottom: float
) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox(asset_key)
	_clear_content_margins(style)
	style.content_margin_left = content_left
	style.content_margin_top = content_top
	style.content_margin_right = content_right
	style.content_margin_bottom = content_bottom
	return style


static func kit_button_style(kind: String, state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.button.%s" % kind, state)
	style.content_margin_left = KIT_BUTTON_PAD_X
	style.content_margin_right = KIT_BUTTON_PAD_X
	style.content_margin_top = KIT_BUTTON_PAD_Y
	style.content_margin_bottom = KIT_BUTTON_PAD_Y
	return style


static func kit_focus_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.focus_ring")
	_clear_content_margins(style)
	return style


## 给 Button 统一套上 primary / secondary / danger 四态 + 共享焦点环 + B 晨雪墨色字。
static func apply_kit_button(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", kit_button_style(kind, "normal"))
	button.add_theme_stylebox_override("hover", kit_button_style(kind, "hover"))
	button.add_theme_stylebox_override("pressed", kit_button_style(kind, "pressed"))
	button.add_theme_stylebox_override("disabled", kit_button_style(kind, "disabled"))
	button.add_theme_stylebox_override("focus", kit_focus_style())
	var ink: Color = KIT_INK_DANGER if kind == "danger" else KIT_INK
	var pressed_ink: Color = Color("52141b") if kind == "danger" else Color("0a2135")
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", pressed_ink)
	button.add_theme_color_override("font_hover_pressed_color", pressed_ink)
	button.add_theme_color_override("font_focus_color", ink)
	button.add_theme_color_override("font_disabled_color", Color("6d7f8d"))
	button.add_theme_color_override("icon_normal_color", ink)
	button.add_theme_color_override("icon_hover_color", ink)
	button.add_theme_color_override("icon_pressed_color", pressed_ink)
	button.add_theme_color_override("icon_hover_pressed_color", pressed_ink)
	button.add_theme_color_override("icon_focus_color", ink)
	button.add_theme_color_override("icon_disabled_color", Color("6d7f8d"))
	button.add_theme_constant_override("h_separation", 6)


## 给 Button 加可选线性图标；图标必须登记为 kit.icon.* 等 key。
static func apply_kit_button_icon(button: Button, asset_key: String, max_width: int = 18) -> void:
	if asset_key.is_empty():
		return
	var texture: Texture2D = ui_texture(asset_key)
	if texture == null:
		return
	button.icon = texture
	button.add_theme_constant_override("icon_max_width", max_width)


## B 晨雪玻璃胶囊：tint 给底色（通常取线色/状态色与白混合后的浅色）；icon_key 可选。
static func kit_pill(
	text: String,
	tint: Color = Color.WHITE,
	icon_key: String = "",
	icon_tint: Color = KIT_INK
) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxTexture = _stylebox("kit.pill")
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	style.modulate_color = tint
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	if not icon_key.is_empty():
		var icon: TextureRect = TextureRect.new()
		icon.texture = ui_texture(icon_key)
		icon.custom_minimum_size = Vector2(14.0, 14.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = icon_tint
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var label: Label = label_new_small(text)
	row.add_child(label)
	return panel


static func label_new_small(text: String) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", 11)
	node.add_theme_color_override("font_color", KIT_INK)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node


# ---------------------------------------------------------------- 2026-12-25 几何・星序索引套件

## 整页半透明晨雪玻璃底板（九宫格：只拉伸干净中心；右上角切角只在角块内）。
static func geo_sheet_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("geo.sheet")
	_clear_content_margins(style)
	return style


static func geo_button_style(kind: String, state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("geo.button.%s" % kind, state)
	style.content_margin_left = GEO_BUTTON_PAD_X
	style.content_margin_right = GEO_BUTTON_PAD_X
	style.content_margin_top = GEO_BUTTON_PAD_Y
	style.content_margin_bottom = GEO_BUTTON_PAD_Y
	return style


static func geo_focus_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("geo.focus_ring")
	style.expand_margin_left = 3.0
	style.expand_margin_right = 3.0
	style.expand_margin_top = 3.0
	style.expand_margin_bottom = 3.0
	_clear_content_margins(style)
	return style


## 几何按钮：四态 + 共享焦点环 + 深墨字；三套 kind 与旧 kit 同名，便于页面统一替换。
static func apply_geo_button(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", geo_button_style(kind, "normal"))
	button.add_theme_stylebox_override("hover", geo_button_style(kind, "hover"))
	button.add_theme_stylebox_override("pressed", geo_button_style(kind, "pressed"))
	button.add_theme_stylebox_override("disabled", geo_button_style(kind, "disabled"))
	button.add_theme_stylebox_override("focus", geo_focus_style())
	button.add_theme_font_size_override("font_size", 16)
	var ink: Color = KIT_INK_DANGER if kind == "danger" else KIT_INK
	var pressed_ink: Color = Color("52141b") if kind == "danger" else Color("0a2135")
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", pressed_ink)
	button.add_theme_color_override("font_hover_pressed_color", pressed_ink)
	button.add_theme_color_override("font_focus_color", ink)
	button.add_theme_color_override("font_disabled_color", GEO_INK_DISABLED)
	button.add_theme_color_override("icon_normal_color", ink)
	button.add_theme_color_override("icon_hover_color", ink)
	button.add_theme_color_override("icon_pressed_color", pressed_ink)
	button.add_theme_color_override("icon_hover_pressed_color", pressed_ink)
	button.add_theme_color_override("icon_focus_color", ink)
	button.add_theme_color_override("icon_disabled_color", GEO_INK_DISABLED)
	button.add_theme_constant_override("h_separation", 6)


## 几何按钮图标：必须传清单 key（例如 kit.icon.back）。
static func apply_geo_button_icon(button: Button, asset_key: String, max_width: int = 16) -> void:
	if asset_key.is_empty():
		return
	var texture: Texture2D = ui_texture(asset_key)
	if texture == null:
		return
	button.icon = texture
	button.add_theme_constant_override("icon_max_width", max_width)


## 关卡行背景：常态为空（只靠版面细线与字重）；hover 时是一层轻亮玻璃 + 左侧几何色条。
static func geo_row_style(hovered: bool) -> StyleBox:
	if not hovered:
		return StyleBoxEmpty.new()
	var style: StyleBoxTexture = _stylebox("geo.row_hover")
	_clear_content_margins(style)
	return style


## 斜向章节面板：与书页不同的独立玻璃片；center 干净可直接透背景，hover 变亮并换蓝色细边。
static func slant_panel_style(hovered: bool) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("geo.slant_panel", "hover" if hovered else "normal")
	style.content_margin_left = SLANT_PANEL_PAD_X
	style.content_margin_right = SLANT_PANEL_PAD_X
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


## 路线切换按钮：整张 AI 生成按钮图（normal / hover），不九宫格、不染色；由页面按选中态选用。
static func geo_route_button_style(state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("geo.route_button", state)
	style.content_margin_left = ROUTE_BUTTON_PAD_X
	style.content_margin_right = ROUTE_BUTTON_PAD_X
	style.content_margin_top = ROUTE_BUTTON_PAD_Y
	style.content_margin_bottom = ROUTE_BUTTON_PAD_Y
	return style


# ---------------------------------------------------------------- 继续游戏页（2026-12-25）

## 存档槽固定比例整图（kit.save_slot 四态）；不九宫格，六字以内文案由槽位卡自行叠加。
static func kit_save_slot_style(state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.save_slot", state)
	_clear_content_margins(style)
	return style


## 存档槽 Button：已用槽走 normal/hover/pressed，空槽走 empty_disabled；焦点用共享几何焦点环。
static func apply_save_slot_button(button: Button, filled: bool) -> void:
	if not filled:
		var empty: StyleBoxTexture = kit_save_slot_style("empty_disabled")
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, empty)
		return
	button.add_theme_stylebox_override("normal", kit_save_slot_style("normal"))
	button.add_theme_stylebox_override("hover", kit_save_slot_style("hover"))
	button.add_theme_stylebox_override("pressed", kit_save_slot_style("pressed"))
	button.add_theme_stylebox_override("disabled", kit_save_slot_style("empty_disabled"))
	button.add_theme_stylebox_override("focus", geo_focus_style())


## 输入框样式（kit.input 两态）：九宫格边距来自清单，内容边距给搜索图标留位。
static func kit_input_style(state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.input", state)
	style.content_margin_left = 48.0
	style.content_margin_right = 20.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


static func apply_kit_input(edit: LineEdit) -> void:
	edit.add_theme_stylebox_override("normal", kit_input_style("normal"))
	edit.add_theme_stylebox_override("focus", kit_input_style("focus"))
	edit.add_theme_color_override("font_color", KIT_INK)
	edit.add_theme_color_override("font_placeholder_color", KIT_INK_FAINT)
	edit.add_theme_color_override("caret_color", KIT_INK)
	edit.add_theme_color_override("selection_color", Color(0.12, 0.43, 0.61, 0.26))
	edit.add_theme_font_size_override("font_size", 13)


## 细滚动条（kit.scroll_track / kit.scroll_grabber）；轨道与滑块均为细长整图，纵向九宫格。
static func kit_scroll_track_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.scroll_track")
	_clear_content_margins(style)
	return style


static func kit_scroll_grabber_style(state: String) -> StyleBoxTexture:
	var style: StyleBoxTexture = _stylebox("kit.scroll_grabber", state)
	_clear_content_margins(style)
	return style


static func element_color(element: String) -> Color:
	return ELEMENT_COLORS.get(element, ACCENT)


static func element_name(element: String) -> String:
	return str(ELEMENT_NAMES.get(element, element))


static func element_icon_key(element: String) -> String:
	return str(ELEMENT_ICON_KEYS.get(element, ""))
