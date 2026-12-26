extends RefCounted
## 局内战斗部件「长方形花边包线 + Apple 式凸起模糊」背景模块（2026-12-27，v2）。
##
## 用法（新部件照常走 game_material 生成花边整图 → ui_glass_export.py 导出+遮罩 → 调本模块）：
##   const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
##   BattleGlassClass.attach(panel, border_tex, mask_tex, "hud", {"blur_px": 9.0})
##   # panel 仍用普通背景 StyleBoxTexture 画花边（内部透明），玻璃层自动垫在它下面；
##   # 自绘组件可传 {"border_overlay": 1.0} 让 shader 自己叠加花边。
## 只创建背景子节点（show_behind_parent=true）与 BackBufferCopy；不改组件逻辑、布局、输入、状态；
## 不依赖逻辑层/资源层；缺 shader / 贴图时 push_error 并返回 null（不静默），调用方保留原背景。
##
## 注意：
##   - 每个 attach 会在 owner 内插入一个 BackBufferCopy（copy_mode=VIEWPORT），确保 2D 屏幕纹理
##     在正确的绘制顺序上可用（花边背景层先复制、再画玻璃，再画花边 StyleBox 与文字）；
##   - 玻璃面板不要互相重叠依赖；Godot 文档说明使用屏幕纹理的材质不会出现在其它屏幕纹理材质里；
##   - canvas_item shader 无 SCREEN_PIXEL_SIZE；本模块用 uniform 传入 1/视口尺寸并随尺寸变化刷新。

const SHADER_PATH: String = "res://shaders/battle_glass.gdshader"

## 默认参数：hud=常驻长条；card=任务卡片。可在 attach 的 overrides 里覆盖。
const KINDS: Dictionary = {
	"hud": {
		"tint_color": Color(0.90, 0.885, 0.85, 1.0), "tint_strength": 0.24,
		"glass_floor": 0.24, "dimming": 0.06, "blur_px": 9.0, "lens_px": 12.0,
		"bevel_px": 24.0, "rim_width_px": 4.0, "spec_strength": 0.55,
		"inner_glow": 0.05, "opacity": 1.0, "border_overlay": 0.0,
	},
	"card": {
		"tint_color": Color(0.91, 0.895, 0.86, 1.0), "tint_strength": 0.22,
		"glass_floor": 0.30, "dimming": 0.05, "blur_px": 9.0, "lens_px": 10.0,
		"bevel_px": 22.0, "rim_width_px": 3.5, "spec_strength": 0.55,
		"inner_glow": 0.05, "opacity": 1.0, "border_overlay": 0.0,
	},
}

static var _shader: Shader = null
static var _shader_checked: bool = false


static func _ensure_shader() -> Shader:
	if _shader_checked:
		return _shader
	_shader_checked = true
	_shader = load(SHADER_PATH) as Shader
	if _shader == null:
		push_error("BattleGlass: 找不到玻璃 shader：%s" % SHADER_PATH)
	return _shader


static func params_for(kind: String, overrides: Dictionary = {}) -> Dictionary:
	var out: Dictionary = (KINDS.get(kind, KINDS["hud"]) as Dictionary).duplicate()
	for key: Variant in overrides.keys():
		out[str(key)] = overrides[key]
	return out


static func make_material(border_tex: Texture2D, mask_tex: Texture2D, kind: String = "hud", overrides: Dictionary = {}) -> ShaderMaterial:
	var sh: Shader = _ensure_shader()
	if sh == null:
		return null
	if mask_tex == null:
		push_error("BattleGlass: mask_tex 为空（缺 *_glassmask.png）")
		return null
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	var p: Dictionary = params_for(kind, overrides)
	mat.set_shader_parameter("border_tex", border_tex)
	mat.set_shader_parameter("mask_tex", mask_tex)
	mat.set_shader_parameter("sdf_range_px", float(p.get("sdf_range_px", 32.0)))
	var msz: Vector2 = mask_tex.get_size()
	mat.set_shader_parameter("mask_texel_size", Vector2(1.0 / maxf(1.0, msz.x), 1.0 / maxf(1.0, msz.y)))
	mat.set_shader_parameter("tint_color", p.get("tint_color", Color(0.90, 0.885, 0.85, 1.0)))
	for key: String in ["tint_strength", "glass_floor", "dimming", "blur_px", "lens_px", "bevel_px",
			"rim_width_px", "spec_strength", "inner_glow", "opacity", "border_overlay"]:
		mat.set_shader_parameter(key, float(p.get(key, 0.0)))
	return mat


## 在 owner（Panel/PanelContainer/自绘 Control）的绘制顺序里、其自身背景之下，插入：
##   BackBufferCopy（读屏快照）→ ColorRect 玻璃背景层（ShaderMaterial）。
## 返回玻璃背景节点；失败 push_error 并返回 null（不留半截节点）。
static func attach(owner: Control, border_tex: Texture2D, mask_tex: Texture2D, kind: String = "hud", overrides: Dictionary = {}) -> ColorRect:
	if owner == null or not is_instance_valid(owner):
		push_error("BattleGlass.attach: owner 为空")
		return null
	if border_tex == null:
		push_error("BattleGlass.attach: border_tex 为空（缺花边整图）")
		return null
	var mat: ShaderMaterial = make_material(border_tex, mask_tex, kind, overrides)
	if mat == null:
		return null
	# 先建资源，最后统一 add_child，避免失败留下节点
	var bbc: BackBufferCopy = BackBufferCopy.new()
	bbc.name = "BattleGlassBackBuffer"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	bbc.show_behind_parent = true
	var bd: ColorRect = ColorRect.new()
	bd.name = "BattleGlassBackdrop"
	bd.color = Color.WHITE
	bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bd.show_behind_parent = true
	bd.material = mat
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	owner.add_child(bbc)
	owner.move_child(bbc, 0)
	owner.add_child(bd)
	owner.move_child(bd, 1)
	_sync_backdrop(owner, bd)
	bd.resized.connect(_on_backdrop_resized.bind(owner, bd))
	if owner.is_inside_tree():
		_sync_backdrop(owner, bd)
	else:
		owner.tree_entered.connect(_on_owner_tree_entered.bind(owner, bd), CONNECT_ONE_SHOT)
	return bd


static func _on_owner_tree_entered(owner: Control, bd: ColorRect) -> void:
	_sync_backdrop(owner, bd)


static func _on_backdrop_resized(owner: Control, bd: ColorRect) -> void:
	_sync_backdrop(owner, bd)


static func _sync_backdrop(owner: Control, bd: ColorRect) -> void:
	if owner == null or not is_instance_valid(owner) or bd == null or not is_instance_valid(bd):
		return
	var mat: ShaderMaterial = bd.material as ShaderMaterial
	if mat == null:
		return
	var vp: Viewport = owner.get_viewport()
	var sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = Vector2(1920.0, 1080.0)
	mat.set_shader_parameter("screen_pixel_size", Vector2(1.0 / sz.x, 1.0 / sz.y))
