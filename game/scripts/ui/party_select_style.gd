extends RefCounted
## 选人/出击准备页样式库（仅表现层）：晨雪玻璃 + 星序索引版式 + 右上切角方角语言。
## 对齐图鉴/继续游戏/设置/选关页：整页雪景背景 + geo.sheet 1728×920 + 左标题栏 + ScreenFrostFrame。
## 只提供常量 / 样式工厂 / 字体标签助手；不持有状态、不读输入、不依赖逻辑层。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ChamferStyleClass = preload("res://scripts/ui/chamfer_style_box.gd")

const SERIF_FONT_PATH: String = "res://assets/fonts/SourceHanSerifCN-SemiBold.otf"
const SANS_FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"
const BG_KEY: String = "kit.background.level_select"

const SHEET_SIZE: Vector2 = Vector2(1728.0, 920.0)
const LEFT_X: float = 56.0
const CONTENT_X: float = 368.0
const CONTENT_RIGHT: float = 1692.0
const ROSTER_WIDTH: float = 612.0
const DETAIL_X: float = 1006.2857
const DETAIL_Y: float = 48.0
const DETAIL_SIZE: Vector2 = Vector2(685.7143, 750.0)
const DETAIL_CONTENT_POS: Vector2 = Vector2(62.857, 68.0)
const DETAIL_CONTENT_SIZE: Vector2 = Vector2(560.0, 620.0)
const DETAIL_BAR_POS: Vector2 = Vector2(618.0, 106.0)
const DETAIL_BAR_SIZE: Vector2 = Vector2(24.0, 562.0)
const TILE_SIZE: Vector2 = Vector2(196.0, 236.0)
const TILE_GAP: float = 12.0
const GRID_COLS: int = 3
const GRID_TOP: float = 98.0
const FOOTER_Y: float = 820.0
const FOOTER_BUTTON_H: float = 40.0
const ART_GAP: float = 16.0
const ART_OVERLAY_RECT: Rect2 = Rect2(CONTENT_X, DETAIL_Y,
	DETAIL_X - ART_GAP - CONTENT_X, DETAIL_SIZE.y)
const STAGE_HEIGHT: float = 112.0
const PREVIEW_HEIGHT: float = 100.0

const KIT_INK: Color = UiStyleClass.KIT_INK
const KIT_INK_DIM: Color = UiStyleClass.KIT_INK_DIM
const KIT_INK_FAINT: Color = UiStyleClass.KIT_INK_FAINT
const KIT_INK_DANGER: Color = UiStyleClass.KIT_INK_DANGER
const GEO_ACCENT: Color = UiStyleClass.GEO_ACCENT
const ERROR_INK: Color = Color(0.62, 0.17, 0.20, 1.0)

static var _serif: Font = null
static var _sans: Font = null


static func font(serif: bool) -> Font:
	if serif:
		if _serif == null:
			_serif = load(SERIF_FONT_PATH) as Font
		return _serif
	if _sans == null:
		_sans = load(SANS_FONT_PATH) as Font
	return _sans


static func label(text: String, size: int, color: Color, serif: bool = false) -> Label:
	var out: Label = Label.new()
	out.text = text
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var loaded: Font = font(serif)
	if loaded != null:
		out.add_theme_font_override("font", loaded)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	return out


static func rule(width: float, height: float, color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.color = color
	rect.custom_minimum_size = Vector2(width, height)
	rect.size = Vector2(width, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func ink_alpha(alpha: float) -> Color:
	return Color(KIT_INK.r, KIT_INK.g, KIT_INK.b, alpha)


static func spaced(text: String) -> String:
	var out: String = ""
	for index: int in text.length():
		if index > 0:
			out += " "
		out += text[index]
	return out


## 右上切角方角矩形（唯一几何底板）：替换旧圆角矩形，与 geo.sheet / 战斗次级面板一致。
static func chamfer(bg: Color, border: Color, border_width: float, cut: float, pad_x: float = 0.0,
		pad_y: float = 0.0, frost: float = 0.55, frost_width: float = 1.0) -> StyleBox:
	var style: StyleBox = ChamferStyleClass.new()
	style.set("bg_color", bg)
	style.set("border_color", border)
	style.set("border_width", border_width)
	style.set("cut_size", cut)
	style.set("frost_color", Color(1.0, 1.0, 1.0, frost))
	style.set("frost_width", frost_width)
	style.set("show_frost", frost > 0.001 and frost_width > 0.001)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


static func card_style(selected: bool, hovered: bool = false) -> StyleBox:
	if selected:
		return chamfer(Color(0.985, 0.995, 1.0, 0.92), GEO_ACCENT, 2.0, 16.0, 0.0, 0.0, 0.70, 1.0)
	return chamfer(Color(0.95, 0.975, 1.0, 0.74 if hovered else 0.56),
		Color(0.48, 0.66, 0.82, 0.98 if hovered else 0.66), 1.0, 16.0, 0.0, 0.0, 0.50 if hovered else 0.35, 1.0)


static func rotate_style(hovered: bool) -> StyleBox:
	return chamfer(Color(1.0, 1.0, 1.0, 0.86 if hovered else 0.62),
		GEO_ACCENT if hovered else Color(0.50, 0.66, 0.80, 0.85), 1.0, 6.0, 2.0, 1.0, 0.35, 1.0)


static func selector_style(hovered: bool, pressed: bool) -> StyleBox:
	var bg: Color = Color(0.97, 0.99, 1.0, 0.84 if hovered else 0.60)
	if pressed:
		bg = Color(0.90, 0.95, 0.99, 0.88)
	return chamfer(bg, GEO_ACCENT if hovered else Color(0.50, 0.66, 0.80, 0.78),
		1.0, 7.0, 12.0, 5.0, 0.40 if hovered else 0.22, 1.0)


static func popup_panel_style() -> StyleBox:
	return chamfer(Color(0.965, 0.985, 1.0, 0.985), Color(0.48, 0.66, 0.82, 0.88), 1.0, 10.0, 8.0, 6.0, 0.55, 1.0)


static func popup_hover_style() -> StyleBox:
	return chamfer(Color(0.86, 0.94, 0.99, 0.96), Color(0, 0, 0, 0), 0.0, 6.0, 8.0, 3.0, 0.0, 0.0)


static func popup_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.set_stylebox("panel", "PopupMenu", popup_panel_style())
	theme.set_stylebox("hover", "PopupMenu", popup_hover_style())
	theme.set_color("font_color", "PopupMenu", KIT_INK)
	theme.set_color("font_hover_color", "PopupMenu", KIT_INK)
	theme.set_color("font_disabled_color", "PopupMenu", KIT_INK_FAINT)
	theme.set_font_size("font_size", "PopupMenu", 13)
	theme.set_constant("v_separation", "PopupMenu", 4)
	return theme


static func info_style() -> StyleBox:
	return chamfer(Color(0.97, 0.99, 1.0, 0.46), Color(0.55, 0.70, 0.83, 0.62), 1.0, 10.0, 12.0, 8.0, 0.30, 1.0)


static func art_overlay_style() -> StyleBox:
	return chamfer(Color(0.955, 0.98, 1.0, 0.975), Color(0.80, 0.89, 0.96, 0.98), 1.0, 24.0, 0.0, 0.0, 0.55, 1.0)


static func art_plate_style() -> StyleBox:
	return chamfer(Color(0.985, 0.995, 1.0, 0.64), Color(0.66, 0.79, 0.90, 0.80), 1.0, 16.0, 14.0, 14.0, 0.45, 1.0)


static func free_mode_hint_style() -> StyleBox:
	return chamfer(Color(0.88, 0.95, 1.0, 0.84), GEO_ACCENT, 1.0, 7.0, 12.0, 4.0, 0.35, 1.0)


static func check_badge_style() -> StyleBox:
	return chamfer(Color(0.985, 0.995, 1.0, 0.95), GEO_ACCENT, 1.4, 6.0, 4.0, 4.0, 0.35, 1.0)
