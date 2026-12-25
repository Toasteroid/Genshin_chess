class_name TextStyle
extends RefCounted
## 表现工具：把「字体 / 渐变 / 外发光」这类纯视觉设定应用到 Label。
## 数值全部来自 typography 配置字典，函数本身不做任何流程判断。

const GRADIENT_SHADER: Shader = preload("res://shaders/text_gradient.gdshader")
const OBLIQUE_SHADER: Shader = preload("res://shaders/text_oblique.gdshader")


static func build_english_font(typography: Dictionary) -> Font:
	var en: Dictionary = typography.get("en", {})
	return load_font(String(en.get("font", "")))


## 中文题字/字幕字体：优先使用 profile 指定的 OFL 字体，缺失时才回退系统楷体。
static func build_chinese_font(typography: Dictionary, profile: String = "zh") -> Font:
	var zh: Dictionary = typography.get("zh", {})
	var selected: Dictionary = typography.get(profile, zh)
	var font_path: String = String(selected.get("font", zh.get("font", "")))
	if not font_path.is_empty():
		var bundled: Font = load_font(font_path)
		if bundled != null:
			return bundled
		push_warning("TextStyle: 中文字体加载失败，回退系统字体：%s" % font_path)
	var families: Array = zh.get("families", [])
	return make_kaiti_italic(families, float(zh.get("skew", 0.18)))


static func chinese_font_size(typography: Dictionary, profile: String = "zh") -> int:
	var zh: Dictionary = typography.get("zh", {})
	var selected: Dictionary = typography.get(profile, zh)
	return int(selected.get("font_size", zh.get("font_size", 32)))


static func make_gradient_material(top_color: Color, bottom_color: Color) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = GRADIENT_SHADER
	material.set_shader_parameter("color_top", top_color)
	material.set_shader_parameter("color_bottom", bottom_color)
	return material


static func sync_line_height(label: Label) -> void:
	var material: ShaderMaterial = label.material as ShaderMaterial
	if material == null:
		return
	material.set_shader_parameter("line_height", maxf(label.size.y, 1.0))


static func bind_line_height(label: Label) -> void:
	sync_line_height(label)
	label.resized.connect(func() -> void: TextStyle.sync_line_height(label))


static func load_font(font_path: String) -> Font:
	if font_path.is_empty():
		return null
	return load(font_path) as Font


static func make_kaiti_italic(family_names: Array, skew: float) -> FontVariation:
	# 系统楷体一般没有斜体字面：先请求 italic，再用 2D 变换补一个倾斜。
	# 屏幕坐标 y 向下；y 轴的 x 分量为负时字头向右倾，即电影字幕那种右斜体。
	var base: SystemFont = SystemFont.new()
	var names: PackedStringArray = PackedStringArray()
	for raw_name: Variant in family_names:
		names.append(String(raw_name))
	base.font_names = names
	base.font_italic = true
	base.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	base.allow_system_fallback = true
	var variation: FontVariation = FontVariation.new()
	variation.base_font = base
	variation.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-skew, 1.0), Vector2(0.0, 0.0))
	return variation


static func apply_font(label: Label, font: Font, font_size: int) -> void:
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)


static func apply_glow(label: Label, outline_size: int, outline_color: Color) -> void:
	label.add_theme_constant_override("outline_size", outline_size)
	label.add_theme_color_override("font_outline_color", outline_color)


static func apply_slant(label: Label, slant: float) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = OBLIQUE_SHADER
	material.set_shader_parameter("slant", slant)
	label.material = material


## 非斜切的中文题字（如主页中文标题）：用指定字体，只设字号/颜色/描边，不加系统楷体、不斜切。
static func style_plain_chinese(label: Label, font: Font, typography: Dictionary, profile: String = "zh") -> void:
	var zh: Dictionary = typography.get("zh", {})
	var selected: Dictionary = typography.get(profile, zh)
	apply_font(label, font, chinese_font_size(typography, profile))
	var color: Color = Color.from_string(String(zh.get("color", "#dceaf7")), Color(0.86, 0.92, 0.97))
	label.add_theme_color_override("font_color", color)
	var outline_size: int = int(selected.get("outline_size", zh.get("outline_size", 0)))
	if outline_size > 0:
		apply_glow(label, outline_size, color)
	label.material = null


static func style_english(label: Label, font: Font, typography: Dictionary, profile: String = "en") -> void:
	var en: Dictionary = typography.get("en", {})
	var selected: Dictionary = typography.get(profile, en)
	var font_size: int = int(selected.get("font_size", en.get("font_size", 88)))
	var outline_size: int = int(selected.get("outline_size", en.get("outline_size", 8)))
	apply_font(label, font, font_size)
	apply_glow(label, outline_size, Color.from_string(String(en.get("outline_color", "#7fc4ff88")), Color(0.5, 0.77, 1.0, 0.53)))
	var top_color: Color = Color.from_string(String(en.get("gradient_top", "#8dc4ff")), Color(0.55, 0.77, 1.0))
	var bottom_color: Color = Color.from_string(String(en.get("gradient_bottom", "#e8f7ff")), Color(0.91, 0.97, 1.0))
	label.material = make_gradient_material(top_color, bottom_color)
	bind_line_height(label)


static func style_chinese(label: Label, font: Font, typography: Dictionary, profile: String = "zh") -> void:
	var zh: Dictionary = typography.get("zh", {})
	var selected: Dictionary = typography.get(profile, zh)
	apply_font(label, font, chinese_font_size(typography, profile))
	var color: Color = Color.from_string(String(zh.get("color", "#dceaf7")), Color(0.86, 0.92, 0.97))
	label.add_theme_color_override("font_color", color)
	var outline_size: int = int(selected.get("outline_size", zh.get("outline_size", 0)))
	if outline_size > 0:
		apply_glow(label, outline_size, color)
	var skew: float = float(zh.get("skew", 0.22))
	if skew > 0.0:
		apply_slant(label, skew)