extends SceneTree
## 局内玻璃部件守卫（2026-12-27，新方案：长方形花边包线整图 + 透明内部 + BattleGlass 背景模块）。
## 覆盖：
##   ① 技能条 1904×92 / 任务面板 252×140 整图与遮罩、内部透明、meta 契约；
##   ② 遮罩 SDF 中心为正 / 外角为负、中心 R=1；
##   ③ 真实战斗场景（battle_3v3.tscn）：技能条与任务面板背景层挂上 BackBufferCopy + 玻璃材质；
##   ④ 任务面板高度固定 140（短文本/长文本+完成按钮均不变）；
##   ⑤ 面板/文字子控件不被玻璃材质影响；模块参数/覆盖生效。

const BattleGlassClass = preload("res://scripts/ui/battle/battle_glass.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const SKILL_BORDER: String = "res://assets/ui/button/hud_skill_strip.png"
const SKILL_MASK: String = "res://data/ui/glass_masks/hud_skill_strip_glassmask.png"
const SKILL_META: String = "res://data/ui/glass_masks/button.hud_skill_strip.json"
const OBJ_BORDER: String = "res://assets/ui/button/story_objective_panel.png"
const OBJ_MASK: String = "res://data/ui/glass_masks/story_objective_panel_glassmask.png"
const OBJ_META: String = "res://data/ui/glass_masks/panel.story_objective.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _load_tex(path: String) -> Texture2D:
	return load(path) as Texture2D


func _image_of(path: String) -> Image:
	var tex: Texture2D = _load_tex(path)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img != null and img.is_compressed():
		img.decompress()
	return img


func _center_alpha(img: Image) -> float:
	if img == null:
		return -1.0
	return img.get_pixel(img.get_width() / 2, img.get_height() / 2).a


func _sdf_at(img: Image, x: int, y: int, sdf_range: float) -> float:
	if img == null:
		return 0.0
	return (img.get_pixel(x, y).g * 2.0 - 1.0) * sdf_range


func _run() -> void:
	print("=== 局内玻璃部件（花边包线 + 透明内部 + BattleGlass）===")
	# ① 资产/遮罩尺寸与内部透明
	var s_border: Texture2D = _load_tex(SKILL_BORDER)
	var s_mask: Texture2D = _load_tex(SKILL_MASK)
	var o_border: Texture2D = _load_tex(OBJ_BORDER)
	var o_mask: Texture2D = _load_tex(OBJ_MASK)
	_check("技能条：包线整图 1904×92、遮罩 1904×92、内部中心透明",
		s_border != null and s_border.get_size() == Vector2(1904, 92)
		and s_mask != null and s_mask.get_size() == Vector2(1904, 92)
		and _center_alpha(_image_of(SKILL_BORDER)) <= 0.02)
	_check("任务面板：包线整图 252×140、遮罩 252×140、内部中心透明",
		o_border != null and o_border.get_size() == Vector2(252, 140)
		and o_mask != null and o_mask.get_size() == Vector2(252, 140)
		and _center_alpha(_image_of(OBJ_BORDER)) <= 0.02)

	# ② 遮罩 meta + SDF/R 通道
	for pair: Array in [["技能条", SKILL_META, SKILL_MASK, [1904, 92], 100972], ["任务面板", OBJ_META, OBJ_MASK, [252, 140], 27410]]:
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(pair[1])))
		var ok_meta: bool = meta is Dictionary
		if ok_meta:
			var m: Dictionary = meta as Dictionary
			var sz: Array = m.get("source_size", []) as Array
			ok_meta = sz.size() == 2 and int(sz[0]) == int((pair[3] as Array)[0]) and int(sz[1]) == int((pair[3] as Array)[1]) \
				and bool(m.get("center_inside", false)) \
				and int(m.get("close_iterations_used", -1)) == 0 \
				and int(m.get("repaired_px", -1)) == 0 \
				and float(m.get("sdf_range_px", 0.0)) == 32.0 \
				and int(m.get("interior_px", 0)) == int(pair[4]) \
				and (m.get("warnings", []) as Array).is_empty() \
				and float(m.get("interior_alpha_opaque_ratio", 1.0)) == 0.0
		_check("%s：遮罩 meta（尺寸/中心围住/无补断点/无警告/内部透明/SDF 32px）" % str(pair[0]), ok_meta)
		var mask_img: Image = _image_of(str(pair[2]))
		var w: int = mask_img.get_width() if mask_img != null else 0
		var h: int = mask_img.get_height() if mask_img != null else 0
		_check("%s：遮罩 R 中心=1/外角=0，SDF 中心正/外角负" % str(pair[0]),
			mask_img != null and mask_img.get_pixel(w / 2, h / 2).r >= 0.99 and mask_img.get_pixel(0, 0).r <= 0.01
			and _sdf_at(mask_img, w / 2, h / 2, 32.0) > 0.0 and _sdf_at(mask_img, 0, 0, 32.0) < 0.0)

	# ③ 模块参数与材质
	var border_tex: Texture2D = BattleStyleClass.hud_skill_strip_glass_textures()[0]
	var mask_tex: Texture2D = BattleStyleClass.hud_skill_strip_glass_textures()[1]
	var mat: ShaderMaterial = BattleGlassClass.make_material(border_tex, mask_tex, "hud", {"blur_px": 3.5})
	_check("BattleGlass.make_material：玻璃 shader + 贴图参数 + overrides 生效",
		mat != null and mat.shader != null and mat.shader.resource_path == "res://shaders/battle_glass.gdshader"
		and mat.get_shader_parameter("mask_tex") == mask_tex and mat.get_shader_parameter("border_tex") == border_tex
		and is_equal_approx(float(mat.get_shader_parameter("blur_px")), 3.5)
		and is_equal_approx(float(mat.get_shader_parameter("sdf_range_px")), 32.0))
	_check("BattleGlass.params_for：hud/card 默认参数与覆盖不互改",
		is_equal_approx(float(BattleGlassClass.params_for("hud").get("blur_px", 0.0)), 9.0)
		and is_equal_approx(float(BattleGlassClass.params_for("card").get("glass_floor", 0.0)), 0.30)
		and is_equal_approx(float(BattleGlassClass.params_for("card", {"glass_floor": 0.42}).get("glass_floor", 0.0)), 0.42)
		and is_equal_approx(float(BattleGlassClass.params_for("card").get("glass_floor", 0.0)), 0.30))

	# ④ 真实战斗场景：技能条与任务面板的玻璃层
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	var strip: Control = scene.hud.skill_panel.get_node_or_null("SkillStripBackground") as Control
	var s_bbc: Node = strip.get_node_or_null("BattleGlassBackBuffer") if strip != null else null
	var s_bd: Control = strip.get_node_or_null("BattleGlassBackdrop") as Control if strip != null else null
	_check("真实场景技能条：原花边 StyleBox 仍保留 + BackBufferCopy 在玻璃层之前",
		strip != null and s_bbc is BackBufferCopy and s_bd is ColorRect
		and s_bbc.get_index() < s_bd.get_index()
		and strip.get_theme_stylebox("panel") is StyleBoxTexture
		and (strip.get_theme_stylebox("panel") as StyleBoxTexture).texture == UiStyleClass.ui_texture("button.hud_skill_strip"))
	var s_mat: ShaderMaterial = s_bd.material as ShaderMaterial if s_bd != null else null
	_check("真实场景技能条：玻璃层挂 ShaderMaterial（shader/border/mask/screen 像素参数）且不挡鼠标",
		s_mat != null and s_mat.shader != null and s_mat.shader.resource_path == "res://shaders/battle_glass.gdshader"
		and s_mat.get_shader_parameter("border_tex") != null and s_mat.get_shader_parameter("mask_tex") != null
		and (s_mat.get_shader_parameter("screen_pixel_size") as Vector2).x > 0.0
		and s_bd.mouse_filter == Control.MOUSE_FILTER_IGNORE and s_bd.show_behind_parent
		and is_equal_approx(s_bd.size.x, strip.size.x) and is_equal_approx(s_bd.size.y, strip.size.y))

	var obj_panel: Panel = scene.story_view._objective_panel as Panel
	var o_bbc: Node = obj_panel.get_node_or_null("BattleGlassBackBuffer") if obj_panel != null else null
	var o_bd: Control = obj_panel.get_node_or_null("BattleGlassBackdrop") as Control if obj_panel != null else null
	scene.story_view.show_objective("使用安妮西娅的近战开火打碎 1 个靶标")
	await _frames(2)
	var short_h: float = obj_panel.size.y
	scene.story_view.show_objective("这是一段很长很长的任务目标文本，用来验证固定高度 140 下面板不会随文字行数继续变高。", true)
	await _frames(2)
	var long_h: float = obj_panel.size.y
	_check("真实场景任务面板：玻璃层/BackBufferCopy/花边 StyleBox；高度固定 140（短文本与长文本+完成按钮均 140）",
		obj_panel != null and o_bbc is BackBufferCopy and o_bd is ColorRect
		and o_bbc.get_index() < o_bd.get_index()
		and (obj_panel.get_theme_stylebox("panel") as StyleBoxTexture) != null
		and (obj_panel.get_theme_stylebox("panel") as StyleBoxTexture).texture == UiStyleClass.ui_texture("panel.story_objective")
		and o_bd.material is ShaderMaterial and obj_panel.material == null
		and is_equal_approx(short_h, 140.0) and is_equal_approx(long_h, 140.0))
	_check("任务面板文字子控件不受玻璃材质影响（Label/完成按钮无材质、仍可见）",
		obj_panel.get_node_or_null("Objective") != null and (obj_panel.get_node_or_null("Objective") as Label).material == null
		and obj_panel.get_node_or_null("ObjectiveDone") != null and (obj_panel.get_node_or_null("ObjectiveDone") as Button).visible)
	scene.queue_free()
	await _frames(2)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
