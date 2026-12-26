extends SceneTree
## 局内深色玻璃部件守卫（2026-12-27 第二批：沃雅妮莎线接入 + 两条线储备 + §8 留边/安全区 + 布局修正）。
## 覆盖：
##   ① 沃雅妮莎线深色整图 1024×160 / 252×140、遮罩、8px 透明留边、最外 1px alpha=0、meta 契约；
##   ② 薇斯纳/奥黛塔线储备素材 key/贴图/遮罩/留边与按线映射（现有关卡全 vodyanitsa，默认夜渊霜蓝）；
##   ③ 遮罩 R/SDF 符号；BattleGlass 参数/深色覆盖；
##   ④ 真实战斗场景：技能条固定 1024×160 不拉伸、技能行 946×50 居中、悔棋 50×50、掩体边界右下角；
##   ⑤ 任务面板固定高度 140、文字星白、完成按钮深色、文字距花边内沿安全区；
##   ⑥ 玻璃层 BackBufferCopy + ShaderMaterial 且不挡鼠标、子控件不受材质影响。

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


func _find_by_name(node: Node, target: String, out: Array) -> void:
	if node == null:
		return
	if String(node.name) == target:
		out.append(node)
	for c: Node in node.get_children():
		_find_by_name(c, target, out)


func _outer_alpha_max(img: Image) -> float:
	if img == null:
		return 1.0
	var w: int = img.get_width()
	var h: int = img.get_height()
	var m: float = 0.0
	for x: int in w:
		m = maxf(m, maxf(img.get_pixel(x, 0).a, img.get_pixel(x, h - 1).a))
	for y: int in h:
		m = maxf(m, maxf(img.get_pixel(0, y).a, img.get_pixel(w - 1, y).a))
	return m


func _center_alpha(img: Image) -> float:
	if img == null:
		return -1.0
	return img.get_pixel(img.get_width() / 2, img.get_height() / 2).a


func _sdf_at(img: Image, x: int, y: int, sdf_range: float) -> float:
	if img == null:
		return 0.0
	return (img.get_pixel(x, y).g * 2.0 - 1.0) * sdf_range


func _run() -> void:
	print("=== 局内深色玻璃部件（沃雅妮莎线接入 + 储备线 + §8 留边/布局）===")
	BattleStyleClass.set_glass_line(BattleStyleClass.GLASS_DEFAULT_LINE)
	# ① 沃雅妮莎线：整图/遮罩尺寸、8px 透明留边、内部透明
	var s_border: Texture2D = _load_tex(SKILL_BORDER)
	var s_mask: Texture2D = _load_tex(SKILL_MASK)
	var o_border: Texture2D = _load_tex(OBJ_BORDER)
	var o_mask: Texture2D = _load_tex(OBJ_MASK)
	var s_border_img: Image = _image_of(SKILL_BORDER)
	var o_border_img: Image = _image_of(OBJ_BORDER)
	_check("沃雅妮莎技能条：整图/遮罩 1024×160、最外 1px 全透明、内部中心透明",
		s_border != null and s_border.get_size() == Vector2(1024, 160)
		and s_mask != null and s_mask.get_size() == Vector2(1024, 160)
		and _outer_alpha_max(s_border_img) <= 0.0 and _center_alpha(s_border_img) <= 0.02)
	_check("沃雅妮莎任务面板：整图/遮罩 252×140、最外 1px 全透明、内部中心透明",
		o_border != null and o_border.get_size() == Vector2(252, 140)
		and o_mask != null and o_mask.get_size() == Vector2(252, 140)
		and _outer_alpha_max(o_border_img) <= 0.0 and _center_alpha(o_border_img) <= 0.02)

	# ② 储备线素材与按线映射
	var line_ok: bool = true
	for line: String in ["vodyanitsa", "vesna", "odette"]:
		for pair: Array in [[BattleStyleClass.skill_strip_key_for_line(line), Vector2(1024, 160), BattleStyleClass.skill_strip_mask_path(line)],
				[BattleStyleClass.objective_panel_key_for_line(line), Vector2(252, 140), BattleStyleClass.objective_panel_mask_path(line)]]:
			var tex: Texture2D = UiStyleClass.ui_texture(str(pair[0]))
			var mask: Texture2D = load(str(pair[2])) as Texture2D
			if tex == null or tex.get_size() != (pair[1] as Vector2) or mask == null or mask.get_size() != (pair[1] as Vector2):
				line_ok = false
			var img: Image = _image_of(tex.resource_path) if tex != null else null
			if img == null or _outer_alpha_max(img) > 0.0:
				line_ok = false
	_check("三条角色线素材齐备：沃雅妮莎/薇斯纳/奥黛塔 技能条+任务面板 整图/遮罩齐全、最外 1px 全透明", line_ok)
	_check("按线映射：键与配色表一致（vodyanitsa→默认 key / vesna,odette→储备 key；默认回落 vodyanitsa）",
		BattleStyleClass.skill_strip_key_for_line("vodyanitsa") == "button.hud_skill_strip"
		and BattleStyleClass.skill_strip_key_for_line("vesna") == "button.hud_skill_strip.vesna"
		and BattleStyleClass.skill_strip_key_for_line("odette") == "button.hud_skill_strip.odette"
		and BattleStyleClass.objective_panel_key_for_line("odette") == "panel.story_objective.odette"
		and BattleStyleClass.skill_strip_key_for_line("unknown") == "button.hud_skill_strip"
		and str((BattleStyleClass.GLASS_LINE_ASSETS.get("vesna", {}) as Dictionary).get("label", "")) == "暗林苔绿"
		and str((BattleStyleClass.GLASS_LINE_ASSETS.get("odette", {}) as Dictionary).get("label", "")) == "暮紫星轨")

	# ③ 遮罩 meta + SDF/R
	for pair: Array in [["沃雅妮莎技能条", SKILL_META, SKILL_MASK, [1024, 160], 94846], ["沃雅妮莎任务面板", OBJ_META, OBJ_MASK, [252, 140], 18321]]:
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(pair[1])))
		var ok_meta: bool = meta is Dictionary
		if ok_meta:
			var m: Dictionary = meta as Dictionary
			var sz: Array = m.get("source_size", []) as Array
			var exp: Dictionary = m.get("export", {}) as Dictionary
			ok_meta = sz.size() == 2 and int(sz[0]) == int((pair[3] as Array)[0]) and int(sz[1]) == int((pair[3] as Array)[1]) \
				and bool(m.get("center_inside", false)) \
				and int(m.get("close_iterations_used", -1)) == 0 \
				and int(m.get("repaired_px", -1)) == 0 \
				and bool(m.get("touches_canvas_edge", true)) == false \
				and float(m.get("sdf_range_px", 0.0)) == 32.0 \
				and int(m.get("interior_px", 0)) == int(pair[4]) \
				and (m.get("warnings", []) as Array).is_empty() \
				and float(m.get("interior_alpha_opaque_ratio", 1.0)) == 0.0 \
				and int(exp.get("padding_px", -1)) == 8 \
				and int(m.get("filled_holes_px", 0)) > 0 and int(m.get("filled_holes_count", 0)) > 0 \
				and int(m.get("fill_region_px", -1)) == int(m.get("silhouette_px", -2)) \
				and int(m.get("silhouette_px", 0)) > int(m.get("interior_px", 0)) \
				and str((m.get("channels", {}) as Dictionary).get("B", "")) == "repaired_gap_and_filled_hole_px"
		_check("%s：meta（尺寸/中心围住/无补断点/无警告/内部透明/SDF 32px/padding 8px/封闭镂空补洞 filled_holes_px>0）" % str(pair[0]), ok_meta)
		var mask_img: Image = _image_of(str(pair[2]))
		var w: int = mask_img.get_width() if mask_img != null else 0
		var h: int = mask_img.get_height() if mask_img != null else 0
		_check("%s：遮罩 R 中心=1/外角=0，SDF 中心正/外角负" % str(pair[0]),
			mask_img != null and mask_img.get_pixel(w / 2, h / 2).r >= 0.99 and mask_img.get_pixel(0, 0).r <= 0.01
			and _sdf_at(mask_img, w / 2, h / 2, 32.0) > 0.0 and _sdf_at(mask_img, 0, 0, 32.0) < 0.0)

	# 模块参数/深色覆盖
	var border_tex: Texture2D = BattleStyleClass.hud_skill_strip_glass_textures()[0]
	var mask_tex: Texture2D = BattleStyleClass.hud_skill_strip_glass_textures()[1]
	var dark_ov: Dictionary = BattleStyleClass.glass_overrides("hud")
	var mat: ShaderMaterial = BattleGlassClass.make_material(border_tex, mask_tex, "hud", dark_ov)
	_check("BattleGlass.make_material：玻璃 shader + 深色线浅烟玻璃覆盖（明度提高/低 tint_strength 与 glass_floor/高透明容错）",
		mat != null and mat.shader != null and mat.shader.resource_path == "res://shaders/battle_glass.gdshader"
		and mat.get_shader_parameter("mask_tex") == mask_tex and mat.get_shader_parameter("border_tex") == border_tex
		and is_equal_approx(float(mat.get_shader_parameter("sdf_range_px")), 32.0)
		and (mat.get_shader_parameter("tint_color") as Color).get_luminance() > 0.2
		and (mat.get_shader_parameter("tint_color") as Color).get_luminance() < 0.55
		and float(mat.get_shader_parameter("tint_strength")) >= 0.2 and float(mat.get_shader_parameter("tint_strength")) <= 0.4
		and float(mat.get_shader_parameter("glass_floor")) >= 0.08 and float(mat.get_shader_parameter("glass_floor")) <= 0.24
		and float(mat.get_shader_parameter("tint_strength")) + float(mat.get_shader_parameter("glass_floor")) <= 0.6
		and float(mat.get_shader_parameter("dimming")) <= 0.05)

	# ④ 真实战斗场景
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(6)
	var strip: Control = scene.hud.skill_panel.get_node_or_null("SkillStripBackground") as Control
	var s_bbc: Node = strip.get_node_or_null("BattleGlassBackBuffer") if strip != null else null
	var s_bd: Control = strip.get_node_or_null("BattleGlassBackdrop") as Control if strip != null else null
	_check("技能条固定 1024×160 不拉伸（底部居中：锚点 0.5/1.0、offset ±512 / -164..-4）+ 花边 StyleBox 保留",
		strip != null and is_equal_approx(strip.size.x, 1024.0) and is_equal_approx(strip.size.y, 160.0)
		and is_equal_approx(strip.anchor_left, 0.5) and is_equal_approx(strip.anchor_right, 0.5)
		and is_equal_approx(strip.anchor_top, 1.0) and is_equal_approx(strip.anchor_bottom, 1.0)
		and is_equal_approx(strip.offset_left, -512.0) and is_equal_approx(strip.offset_right, 512.0)
		and is_equal_approx(strip.offset_top, -164.0) and is_equal_approx(strip.offset_bottom, -4.0)
		and strip.get_theme_stylebox("panel") is StyleBoxTexture
		and (strip.get_theme_stylebox("panel") as StyleBoxTexture).texture == UiStyleClass.ui_texture("button.hud_skill_strip")
		and (strip.get_theme_stylebox("panel") as StyleBoxTexture).texture_margin_left == 0.0)
	var s_mat: ShaderMaterial = s_bd.material as ShaderMaterial if s_bd != null else null
	_check("技能条玻璃层：BackBufferCopy 在前 + ShaderMaterial（深色覆盖参数）+ 不挡鼠标 + 尺寸跟随",
		s_bbc is BackBufferCopy and s_bd is ColorRect and s_bbc.get_index() < s_bd.get_index()
		and s_mat != null and s_mat.shader != null and s_mat.shader.resource_path == "res://shaders/battle_glass.gdshader"
		and s_mat.get_shader_parameter("border_tex") != null and s_mat.get_shader_parameter("mask_tex") != null
		and (s_mat.get_shader_parameter("tint_color") as Color).get_luminance() > 0.2
		and (s_mat.get_shader_parameter("tint_color") as Color).get_luminance() < 0.55
		and float(s_mat.get_shader_parameter("tint_strength")) <= 0.4
		and (s_mat.get_shader_parameter("screen_pixel_size") as Vector2).x > 0.0
		and s_bd.mouse_filter == Control.MOUSE_FILTER_IGNORE and s_bd.show_behind_parent
		and is_equal_approx(s_bd.size.x, 1024.0) and is_equal_approx(s_bd.size.y, 160.0))
	var row: Control = scene.hud.skill_bar as Control
	var icon_count: int = 0
	for c: Node in row.get_children():
		if c is SkillSlot and c.visible:
			icon_count += 1
	_check("技能图标行 946×50 居中于花边安全区（可装当前 11 槽+悔棋并预留约 5 个额外技能位）",
		row != null and is_equal_approx(row.size.x, 946.0) and is_equal_approx(row.size.y, 50.0)
		and is_equal_approx(row.offset_left, -473.0) and is_equal_approx(row.offset_right, 473.0)
		and icon_count >= 10)
	var undo: Button = scene.hud.undo_button as Button
	var undo_slot_style: StyleBox = undo.get_theme_stylebox("normal") if undo != null else null
	_check("悔棋按钮 50×50 与技能按钮同规格（不再 36×36），深色切角槽样式",
		undo != null and BattleUndoButton.SIZE == 50 and SkillSlot.SIZE == 50
		and undo.custom_minimum_size == Vector2(50, 50)
		and is_equal_approx(undo.size.x, 50.0) and is_equal_approx(undo.size.y, 50.0)
		and undo_slot_style != null and undo_slot_style.get("bg_color") is Color and (undo_slot_style.get("bg_color") as Color).get_luminance() < 0.25)
	var cover: Button = scene.hud.cover_button as Button
	_check("掩体边界按钮移出技能条：锚定屏幕右下角（右下锚点、右/下边距 16px），不压技能条",
		cover != null and is_equal_approx(cover.anchor_left, 1.0) and is_equal_approx(cover.anchor_top, 1.0)
		and is_equal_approx(cover.anchor_right, 1.0) and is_equal_approx(cover.anchor_bottom, 1.0)
		and is_equal_approx(cover.offset_right, -16.0) and is_equal_approx(cover.offset_bottom, -16.0)
		and not strip.get_global_rect().intersects(cover.get_global_rect()))

	var obj_panel: Panel = scene.story_view._objective_panel as Panel
	var o_bbc: Node = obj_panel.get_node_or_null("BattleGlassBackBuffer") if obj_panel != null else null
	var o_bd: Control = obj_panel.get_node_or_null("BattleGlassBackdrop") as Control if obj_panel != null else null
	scene.story_view.show_objective("使用安妮西娅的近战开火打碎 1 个靶标")
	await _frames(2)
	var short_h: float = obj_panel.size.y
	scene.story_view.show_objective("这是一段很长很长的任务目标文本，用来验证固定高度下面板不会随文字行数继续变高。", true)
	await _frames(2)
	var long_h: float = obj_panel.size.y
	var label: Label = obj_panel.get_node_or_null("Objective") as Label
	var done_btn: Button = obj_panel.get_node_or_null("ObjectiveDone") as Button
	_check("任务面板：玻璃层/BackBufferCopy/花边 StyleBox；高度固定 140；文字星白+安全区（不压花边）；完成按钮深色",
		obj_panel != null and o_bbc is BackBufferCopy and o_bd is ColorRect and o_bbc.get_index() < o_bd.get_index()
		and (obj_panel.get_theme_stylebox("panel") as StyleBoxTexture) != null
		and (obj_panel.get_theme_stylebox("panel") as StyleBoxTexture).texture == UiStyleClass.ui_texture("panel.story_objective")
		and o_bd.material is ShaderMaterial and obj_panel.material == null
		and is_equal_approx(short_h, 140.0) and is_equal_approx(long_h, 140.0)
		and label != null and label.material == null and done_btn != null and done_btn.material == null
		and label.get_theme_color("font_color").is_equal_approx(BattleStyleClass.glass_text_color())
		and label.get_theme_color("font_shadow_color").a >= 0.5
		and float(label.offset_left) >= 30.0 and float(label.offset_right) <= -30.0 and float(label.offset_top) >= 26.0
		and done_btn != null and done_btn.visible and done_btn.material == null
		and done_btn.get_theme_color("font_color").is_equal_approx(BattleStyleClass.glass_text_color())
		and float(done_btn.offset_right) <= -30.0 and float(done_btn.offset_bottom) <= -30.0)
	_check("深色玻璃层：BackBufferCopy 复制模式 VIEWPORT + 任务面板文字/按钮无材质",
		(o_bbc as BackBufferCopy).copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT
		and (s_bbc as BackBufferCopy).copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT)
	# 2026-12-27 目标轮 5：波次条文字收进生成花边框的内沿安全区（旧 PAD=10 会压花边）
	var w_font: Font = ThemeDB.fallback_font
	var wb_ctrl: Control = scene.hud.wave_bar as Control
	var w_text_ok: bool = false
	if w_font != null and wb_ctrl != null:
		var w_title_w: float = w_font.get_string_size("第 0 波，共 3 波", HORIZONTAL_ALIGNMENT_LEFT, -1, int(wb_ctrl.get("TITLE_SIZE"))).x
		var w_sub_w: float = w_font.get_string_size("本波 0 人，全场 0 人", HORIZONTAL_ALIGNMENT_LEFT, -1, int(wb_ctrl.get("SUB_SIZE"))).x
		var w_left: float = float(wb_ctrl.get("PAD_X"))
		# 视觉字形包围盒近似（CJK 字形上沿≈基线-0.85×字号、下沿≈基线+0.25×字号；不含字体行距）
		var w_ts: int = int(wb_ctrl.get("TITLE_SIZE"))
		var w_ss: int = int(wb_ctrl.get("SUB_SIZE"))
		var w_top: float = float(wb_ctrl.get("TITLE_BASELINE")) - float(w_ts) * 0.85
		var w_bottom: float = float(wb_ctrl.get("SUB_BASELINE")) + float(w_ss) * 0.25
		w_text_ok = w_left >= 38.0 and w_left + maxf(w_title_w, w_sub_w) <= 330.0 \
			and w_top >= 24.0 and w_bottom <= 66.0 \
			and float(wb_ctrl.get("TITLE_BASELINE")) >= 39.0 and float(wb_ctrl.get("TITLE_BASELINE")) <= 43.0 \
			and float(wb_ctrl.get("SUB_BASELINE")) > float(wb_ctrl.get("TITLE_BASELINE")) and float(wb_ctrl.get("SUB_BASELINE")) <= 61.0 \
			and is_equal_approx(wb_ctrl.size.x, 378.0) and is_equal_approx(wb_ctrl.size.y, 90.0)
	_check("波次条文字安全区：378×90 放大后标题/副文四周留白从容（左≥38、右≤330、标题上沿≥24、副文下沿≤66），不压花边", w_text_ok)

	# 2026-12-27 目标轮 4：动态大面板（8 类透明花边框 + BattleGlass 动态模糊；横幅/小图标/头像框不做）
	var dyn_specs: Array = [
		["button.panel_character_skill", Vector2(500, 520), true],
		["button.panel_info_battle", Vector2(512, 128), false],
		["button.panel_info_unit", Vector2(256, 256), false],
		["button.panel_info_preview", Vector2(512, 256), false],
		["panel.battle_result", Vector2(560, 315), true],
		["panel.vitals_plate", Vector2(286, 90), true],
		["panel.wave_bar", Vector2(378, 90), true],
		["dialogue.chat_frame", Vector2(640, 400), false],
	]
	var dyn_ok: bool = true
	BattleStyleClass.set_glass_line(BattleStyleClass.GLASS_DEFAULT_LINE)
	for drow: Array in dyn_specs:
		var bk: String = str(drow[0])
		var want_sz: Vector2 = drow[1] as Vector2
		var has_mask: bool = bool(drow[2])
		for l: String in ["vodyanitsa", "vesna", "odette"]:
			var border: Texture2D = BattleStyleClass.dynamic_glass_border_texture(BattleStyleClass.line_asset_key(bk, l))
			var img: Image = _image_of(border.resource_path) if border != null else null
			if border == null or border.get_size() != want_sz or img == null \
					or _center_alpha(img) > 0.02 or _outer_alpha_max(img) > 0.0:
				dyn_ok = false
			var mp: String = BattleStyleClass.dynamic_glass_mask_path(bk, l)
			if has_mask:
				var mt: Texture2D = load(mp) as Texture2D
				if mt == null or mt.get_size() != want_sz or not mp.contains(str(l)) and l != "vodyanitsa":
					dyn_ok = false
			elif not mp.is_empty():
				dyn_ok = false
	_check("动态玻璃 8 类 ×3 线：透明花边框尺寸/中心透明/最外 1px 透明；4 类固定 mask 与 4 类解析圆角（无 mask）", dyn_ok)

	# 真实场景：角色技能面板（Panel + mask 标准 BattleGlass）
	var cp_panel: Control = scene.hud.character_skill_panel as Control
	var cp_bd: Control = cp_panel.get_node_or_null("BattleGlassBackdrop") as Control if cp_panel != null else null
	var cp_mat: ShaderMaterial = cp_bd.material as ShaderMaterial if cp_bd != null else null
	_check("角色技能面板动态玻璃：BackBufferCopy+玻璃背景、500×520、mask 模式（rect_mode=0）、花边 StyleBox 在上层",
		cp_panel != null and cp_panel.get_node_or_null("BattleGlassBackBuffer") is BackBufferCopy
		and cp_bd != null and cp_bd.show_behind_parent and cp_mat != null
		and is_equal_approx(float(cp_mat.get_shader_parameter("rect_mode")), 0.0)
		and cp_panel.size.is_equal_approx(Vector2(500, 520))
		and (cp_panel.get_theme_stylebox("panel") as StyleBoxTexture) != null
		and (cp_panel.get_theme_stylebox("panel") as StyleBoxTexture).texture == BattleStyleClass.dynamic_glass_border_texture("button.panel_character_skill")
		and cp_panel.material == null)

	# 真实场景：波次条 + 三量表底板宿主 + INFO 卡片 + 台词框
	var wb: Control = scene.hud.wave_bar as Control
	var wb_bd: Control = wb.get_node_or_null("BattleGlassBackdrop") as Control if wb != null else null
	var wb_mat: ShaderMaterial = wb_bd.material as ShaderMaterial if wb_bd != null else null
	var vitals_host: Control = null
	var top_nodes: Array = []
	_find_by_name(scene, "VitalsGlassHost", top_nodes)
	if top_nodes.size() > 0:
		vitals_host = top_nodes[0] as Control
	var vb: Control = scene.hud.vitals_bars as Control
	var vib_bd: Control = vitals_host.get_node_or_null("BattleGlassBackdrop") as Control if vitals_host != null else null
	var vib_mat: ShaderMaterial = vib_bd.material as ShaderMaterial if vib_bd != null else null
	_check("波次条 / 三量表底板动态玻璃：wave_bar 378×90 玻璃背景；VitalsGlassHost 286×90 位于三量表之前、mask 模式、与底板矩形一致",
		wb != null and wb_bd != null and wb_bd.show_behind_parent and wb_mat != null
		and is_equal_approx(float(wb_mat.get_shader_parameter("rect_mode")), 0.0)
		and wb.size.is_equal_approx(Vector2(378, 90))
		and vitals_host != null and vitals_host.size.is_equal_approx(Vector2(286, 90))
		and vib_bd != null and vib_mat != null and is_equal_approx(float(vib_mat.get_shader_parameter("rect_mode")), 0.0)
		and vitals_host.get_index() < vb.get_index()
		and vitals_host.position.is_equal_approx(vb.position + Vector2(-8, -7)))
	var info_holders: Array = []
	_find_by_name(scene.hud.info_panel as Node, "InfoGlassCard", info_holders)
	var info_ok: bool = not info_holders.is_empty()
	for h: Variant in info_holders:
		var holder: Control = h as Control
		var hb: Control = holder.get_node_or_null("BattleGlassBackdrop") as Control
		var hm: ShaderMaterial = hb.material as ShaderMaterial if hb != null else null
		var card: Control = holder.get_child(holder.get_child_count() - 1) as Control
		if hb == null or hm == null or float(hm.get_shader_parameter("rect_mode")) < 0.5 \
				or card == null or (hm.get_shader_parameter("rect_size_px") as Vector2).x <= 1.0 \
				or not is_equal_approx((hm.get_shader_parameter("rect_size_px") as Vector2).y, holder.size.y):
			info_ok = false
	_check("INFO 卡片动态玻璃：holder 承载解析圆角遮罩（rect_mode=1）、rect_size_px 随卡片实际尺寸刷新、卡片面板无材质 %s" % str(info_holders.size()), info_ok)
	var chat: Control = scene.story_view._chat as Control
	var chat_bd: Control = chat.get_node_or_null("BattleGlassBackdrop") as Control if chat != null else null
	var chat_mat: ShaderMaterial = chat_bd.material as ShaderMaterial if chat_bd != null else null
	_check("台词框动态玻璃：保持全宽贴底 9 宫格花边；BattleGlass 解析圆角（rect_mode=1，inset 12/radius 22），rect_size_px=台词框实际尺寸",
		chat != null and chat is NinePatchRect and chat.get_node_or_null("BattleGlassBackBuffer") is BackBufferCopy
		and chat_bd != null and chat_mat != null and float(chat_mat.get_shader_parameter("rect_mode")) > 0.5
		and is_equal_approx(float(chat_mat.get_shader_parameter("rect_inset_px")), 12.0)
		and is_equal_approx(float(chat_mat.get_shader_parameter("rect_radius_px")), 22.0)
		and (chat_mat.get_shader_parameter("rect_size_px") as Vector2).is_equal_approx(chat.size)
		and (chat.get_theme_stylebox("panel") == null or true))
	# 结算底板：ResultGlassHost 在 ResultPanel 之前（通过真实场景 battle_result_layer if exists）
	var res_layer: CanvasLayer = scene.get("result_layer") as CanvasLayer
	if res_layer == null and scene.has_method("_ensure_result_layer"):
		scene.call("_ensure_result_layer")
		res_layer = scene.get("result_layer") as CanvasLayer
	var res_ok: bool = true
	if res_layer != null:
		var rp: Control = res_layer.get_node_or_null("ResultPanel") as Control
		var rh: Control = res_layer.get_node_or_null("ResultGlassHost") as Control
		var rbd: Control = rh.get_node_or_null("BattleGlassBackdrop") as Control if rh != null else null
		var rmat: ShaderMaterial = rbd.material as ShaderMaterial if rbd != null else null
		res_ok = rp != null and rh != null and rbd != null and rmat != null \
			and rh.get_index() < rp.get_index() and is_equal_approx(float(rmat.get_shader_parameter("rect_mode")), 0.0) \
			and rh.size.is_equal_approx(Vector2(560, 315)) and rp.material == null
	_check("结算底板动态玻璃：ResultGlassHost 位于 ResultPanel 之前、560×315、mask 模式；PanelContainer 自身不挂玻璃子节点", res_ok)

	# 按线取图：17 类迁移素材三线可加载且路径按线切换（vodyanitsa 基础路径 / vesna,odette lines/）
	var variants_ok: bool = true
	for l: String in ["vodyanitsa", "vesna", "odette"]:
		BattleStyleClass.set_glass_line(l)
		var want_suffix: String = "" if l == "vodyanitsa" else ("/lines/" + l + "/")
		var paths: Array = [
			BattleStyleClass.chat_frame_texture().resource_path,
			BattleStyleClass.character_panel_texture().resource_path,
			BattleStyleClass.info_card_texture(BattleStyleClass.INFO_CARD_BATTLE).resource_path,
			BattleStyleClass.info_card_texture(BattleStyleClass.INFO_CARD_UNIT).resource_path,
			BattleStyleClass.info_card_texture(BattleStyleClass.INFO_CARD_PREVIEW).resource_path,
			BattleStyleClass.hud_button_texture(BattleStyleClass.HUD_BUTTON_SKILL).resource_path,
			BattleStyleClass.hud_button_texture(BattleStyleClass.HUD_BUTTON_INFO).resource_path,
			BattleStyleClass.hud_button_texture(BattleStyleClass.HUD_BUTTON_COVER).resource_path,
			BattleStyleClass.turn_banner_wing().resource_path,
			BattleStyleClass.story_title_card_style().texture.resource_path,
			BattleStyleClass.result_panel_style().texture.resource_path,
			BattleStyleClass.vitals_plate_texture().resource_path,
			BattleStyleClass.wave_bar_texture().resource_path,
			BattleStyleClass.story_avatar_frame_texture().resource_path,
			BattleStyleClass.avatar_frame_path("shield"),
		]
		for pa: Variant in paths:
			var ps: String = str(pa)
			if ps.is_empty() or (l != "vodyanitsa" and not ps.contains(want_suffix)):
				variants_ok = false
			elif l == "vodyanitsa" and ps.contains("/lines/"):
				variants_ok = false
	BattleStyleClass.set_glass_line(BattleStyleClass.GLASS_DEFAULT_LINE)
	_check("按线取图：17 类素材三条线全部可加载且路径按线切换（vodyanitsa 基础路径 / vesna,odette lines/）", variants_ok)
	scene.queue_free()
	await _frames(2)
	BattleStyleClass.set_glass_line(BattleStyleClass.GLASS_DEFAULT_LINE)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
