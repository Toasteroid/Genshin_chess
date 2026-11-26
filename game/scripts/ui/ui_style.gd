class_name UiStyle
extends RefCounted
## 选人界面用的极简样式工具：统一圆角、内边距、强调色，避免每处重复写 StyleBoxFlat。

const TEXT_MAIN: Color = Color("e8eef6")
const TEXT_DIM: Color = Color("8fa3b8")
const ACCENT: Color = Color("2f7bff")
const ELEMENT_COLORS: Dictionary = {"cryo": Color("7fd4ff"), "hydro": Color("4aa8ff"), "anemo": Color("6fe0b0")}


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


static func element_color(element: String) -> Color:
	return ELEMENT_COLORS.get(element, ACCENT)


static func element_name(element: String) -> String:
	match element:
		"cryo":
			return "冰"
		"hydro":
			return "水"
		"anemo":
			return "风"
		_:
			return element
