class_name BossBarFrameView
extends Node2D
## 表现层：单个 BOSS 的专属血条（整图外框 + 内芯填充 + 蒙版遮罩）。
## 数据来自 data/ui/boss_bar_styles.json；外框是 game_material 一次生成的整张美术图，
## 按贴图宽高比等比绘制到目标宽度（绝不拉伸变形）。
## 填充由子节点 BossFill（boss_bar_fill.gdshader）绘制：用外框贴图自身 alpha 做蒙版，
## 只在外框的透明内芯窗口里显示 HP 金 / 护盾银灰 / 已损失暗底，边框与缠绕曲线永远露出来；
## 子节点 show_behind_parent=true → 先画填充，父节点 _draw 再把整图外框盖上去。
## 只做显示，不持有战斗状态（进度由 BossHealthBars 喂入）。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const FILL_SHADER_PATH: String = "res://shaders/boss_bar_fill.gdshader"

var style: Dictionary = {}
var frame_width: float = 0.0
var _frame_tex: Texture2D = null
var _mask_tex: Texture2D = null
var _mask_path: String = ""
var _fill_rect: ColorRect = null
var _fill_mat: ShaderMaterial = null
var _hp_frac: float = 1.0
var _shield_frac: float = 0.0
var _hp_top: Color = Color("#F9E08C")
var _hp_bottom: Color = Color("#C1922E")
var _shield_top: Color = Color("#F0F2F5")
var _shield_bottom: Color = Color("#9FA6B1")
var _lost_top: Color = Color("#0B0A08")
var _lost_bottom: Color = Color("#050505")


func configure(p_style: Dictionary, p_width: float) -> void:
	style = p_style.duplicate(true)
	frame_width = maxf(p_width, 1.0)
	_frame_tex = null
	_mask_tex = null
	_mask_path = ""
	if not style.is_empty():
		var key: String = str(style.get("frame_texture_key", ""))
		_frame_tex = BattleStyleClass.boss_bar_texture(key)
		if _frame_tex == null:
			push_error("BossBarFrameView: 外框贴图缺失（key=%s）；血条不显示" % key)
		_mask_path = str(style.get("window_mask_path", ""))
		if _mask_path.is_empty() or not FileAccess.file_exists(_mask_path):
			push_error("BossBarFrameView: 内芯窗口遮罩缺失（%s）；填充不显示" % _mask_path)
		else:
			_mask_tex = load(_mask_path) as Texture2D
			if _mask_tex == null:
				push_error("BossBarFrameView: 内芯窗口遮罩无法加载：%s" % _mask_path)
		_hp_top = _fill_color(style.get("hp_fill", []), 0, _hp_top)
		_hp_bottom = _fill_color(style.get("hp_fill", []), 1, _hp_bottom)
		_shield_top = _fill_color(style.get("shield_fill", []), 0, _shield_top)
		_shield_bottom = _fill_color(style.get("shield_fill", []), 1, _shield_bottom)
		_lost_top = _fill_color(style.get("lost_fill", []), 0, _lost_top)
		_lost_bottom = _fill_color(style.get("lost_fill", []), 1, _lost_bottom)
	_ensure_fill_layer()
	_sync_fill_material()
	queue_redraw()


func _ensure_fill_layer() -> void:
	if _fill_rect != null and is_instance_valid(_fill_rect):
		return
	var shader: Shader = load(FILL_SHADER_PATH) as Shader
	if shader == null:
		push_error("BossBarFrameView: 填充蒙版着色器缺失：%s" % FILL_SHADER_PATH)
		return
	_fill_mat = ShaderMaterial.new()
	_fill_mat.shader = shader
	_fill_rect = ColorRect.new()
	_fill_rect.name = "BossFillMasked"
	_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_fill_rect.material = _fill_mat
	_fill_rect.show_behind_parent = true
	_fill_rect.position = Vector2.ZERO
	add_child(_fill_rect)


func _sync_fill_material() -> void:
	if _fill_mat == null or _fill_rect == null:
		return
	var plan: Dictionary = render_plan()
	var frame_rect: Rect2 = plan.get("frame_rect", Rect2()) as Rect2
	var bar_rect: Rect2 = plan.get("bar_rect", Rect2()) as Rect2
	_fill_rect.position = Vector2.ZERO
	_fill_rect.size = frame_rect.size
	_fill_mat.set_shader_parameter("window_mask_tex", _mask_tex)
	if frame_rect.size.x > 0.0 and frame_rect.size.y > 0.0 and bar_rect.size.x > 0.0 and bar_rect.size.y > 0.0:
		_fill_mat.set_shader_parameter("bar_uv", Vector4(
			bar_rect.position.x / frame_rect.size.x,
			bar_rect.position.y / frame_rect.size.y,
			bar_rect.size.x / frame_rect.size.x,
			bar_rect.size.y / frame_rect.size.y))
		_fill_mat.set_shader_parameter("bar_px", bar_rect.size)
	_fill_mat.set_shader_parameter("hp_frac", _hp_frac)
	_fill_mat.set_shader_parameter("shield_frac", _shield_frac)
	_fill_mat.set_shader_parameter("hp_top", _hp_top)
	_fill_mat.set_shader_parameter("hp_bottom", _hp_bottom)
	_fill_mat.set_shader_parameter("shield_top", _shield_top)
	_fill_mat.set_shader_parameter("shield_bottom", _shield_bottom)
	_fill_mat.set_shader_parameter("lost_top", _lost_top)
	_fill_mat.set_shader_parameter("lost_bottom", _lost_bottom)


static func _fill_color(raw: Variant, index: int, fallback: Color) -> Color:
	if raw is Array and (raw as Array).size() > index:
		var text: String = str((raw as Array)[index])
		if Color.html_is_valid(text):
			return Color.html(text)
	return fallback


func set_progress(hp_frac: float, shield_frac: float) -> void:
	var new_hp: float = clampf(hp_frac, 0.0, 1.0)
	var new_shield: float = clampf(shield_frac, 0.0, 1.0)
	if is_equal_approx(new_hp, _hp_frac) and is_equal_approx(new_shield, _shield_frac):
		return
	_hp_frac = new_hp
	_shield_frac = new_shield
	if _fill_mat != null:
		_fill_mat.set_shader_parameter("hp_frac", _hp_frac)
		_fill_mat.set_shader_parameter("shield_frac", _shield_frac)
	queue_redraw()


func progress() -> Vector2:
	return Vector2(_hp_frac, _shield_frac)


## 外框显示高度 = 宽 / 贴图宽高比（等比，不拉伸）。
func frame_height() -> float:
	if _frame_tex != null and _frame_tex.get_width() > 0:
		return frame_width * float(_frame_tex.get_height()) / float(_frame_tex.get_width())
	return float(style.get("fallback_frame_height", 99.05))


## 绘制方案（_draw / 蒙版材质 / 测试共用）：外框矩形 / 内芯矩形 / 填充分段 / 颜色。
func render_plan() -> Dictionary:
	var fh: float = frame_height()
	var base_w: float = maxf(float(style.get("reference_width", style.get("frame_width", 520.0))), 1.0)
	var scale_factor: float = frame_width / base_w
	var raw_rect: Dictionary = style.get("bar_rect", {}) as Dictionary
	var bar: Rect2 = Rect2(
		float(raw_rect.get("x", 0.0)) * scale_factor,
		float(raw_rect.get("y", 0.0)) * scale_factor,
		float(raw_rect.get("w", 0.0)) * scale_factor,
		float(raw_rect.get("h", 0.0)) * scale_factor)
	var hp_end: float = clampf(_hp_frac, 0.0, 1.0)
	var shield_end: float = clampf(_hp_frac + _shield_frac, 0.0, 1.0)
	var hp_rect: Rect2 = Rect2(bar.position.x, bar.position.y, bar.size.x * hp_end, bar.size.y)
	var shield_rect: Rect2 = Rect2(bar.position.x + bar.size.x * hp_end, bar.position.y,
		bar.size.x * maxf(shield_end - hp_end, 0.0), bar.size.y)
	var lost_rect: Rect2 = Rect2(bar.position.x + bar.size.x * shield_end, bar.position.y,
		bar.size.x * maxf(1.0 - shield_end, 0.0), bar.size.y)
	var tex_size: Vector2 = _frame_tex.get_size() if _frame_tex != null else Vector2.ZERO
	var tex_aspect: float = 0.0
	if tex_size.y > 0.0:
		tex_aspect = tex_size.x / tex_size.y
	return {
		"frame_rect": Rect2(0.0, 0.0, frame_width, fh),
		"texture_size": tex_size,
		"texture_aspect": tex_aspect,
		"bar_rect": bar,
		"hp_rect": hp_rect,
		"shield_rect": shield_rect,
		"lost_rect": lost_rect,
		"hp_frac": _hp_frac,
		"shield_frac": _shield_frac,
		"hp_colors": [_hp_top, _hp_bottom],
		"shield_colors": [_shield_top, _shield_bottom],
		"lost_colors": [_lost_top, _lost_bottom],
	}


## 蒙版信息（测试/展示读取）：着色器路径、蒙版来源贴图、bar_uv、填充子节点是否在父层之下。
func mask_info() -> Dictionary:
	return {
		"shader_path": FILL_SHADER_PATH,
		"shader": _fill_mat.shader if _fill_mat != null else null,
		"mask_tex": _fill_mat.get_shader_parameter("window_mask_tex") if _fill_mat != null else null,
		"mask_path": _mask_path,
		"bar_uv": _fill_mat.get_shader_parameter("bar_uv") if _fill_mat != null else null,
		"bar_px": _fill_mat.get_shader_parameter("bar_px") if _fill_mat != null else null,
		"hp_frac": _fill_mat.get_shader_parameter("hp_frac") if _fill_mat != null else null,
		"shield_frac": _fill_mat.get_shader_parameter("shield_frac") if _fill_mat != null else null,
		"fill_node": _fill_rect,
		"show_behind_parent": _fill_rect.show_behind_parent if _fill_rect != null else false,
		"fill_rect_size": _fill_rect.size if _fill_rect != null else Vector2.ZERO,
	}


func _draw() -> void:
	if style.is_empty() or _frame_tex == null or frame_width <= 0.0:
		return
	# 填充已在子节点 BossFillMasked（show_behind_parent）用蒙版画好；这里只把整图外框盖在最上层，
	# 保证边框/黑蝶/缠绕曲线永远露出来。外框按宽高比等比，不拉伸。
	var plan: Dictionary = render_plan()
	var frame_rect: Rect2 = plan.get("frame_rect", Rect2()) as Rect2
	draw_texture_rect(_frame_tex, frame_rect, false, Color(1.0, 1.0, 1.0, 1.0))