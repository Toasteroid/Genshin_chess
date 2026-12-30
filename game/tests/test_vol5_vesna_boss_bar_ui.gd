extends SceneTree
## 2026-12-30 用户口径：每个 BOSS 有专属血条/数字 UI；薇斯纳 Alter = 黑金双尖细长条外框（两端黑蝶金纹 +
## 黑金缠绕曲线、中段透明内芯）+ HP 金色 / 护盾银灰色填充 + 金色黑边 HP / 银色黑边护盾大号数字（Cambria Math）。
## 走真实 BattleScene（battle_anisya_slam_ui.tscn）注入真实 Vesna_alter 配置单位，断言真实 BossHealthBars /
## BossBarFrameView / 渲染方案 / 字体颜色与默认 BOSS 回退。

const UnitStateClass = preload("res://scripts/core/unit_state.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const BossBarStylesClass = preload("res://scripts/ui/battle/boss_bar_styles.gd")
const BossHealthBarsClass = preload("res://scripts/ui/battle/boss_health_bars.gd")
const FrameTexturePath: String = "res://assets/ui/button/vesna_boss_bar_frame.png"
const VESNA_UID: int = 906
const FALLBACK_UID: int = 907

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 薇斯纳 Alter 专属 BOSS 血条/数字 UI（真实场景） ===")
	await _test_vesna_boss_bar_ui()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _open(scene_path: String):
	var scene = load(scene_path).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(5)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	return scene


func _spawn_unit(scene, unit: UnitStateClass) -> bool:
	var placed_cell: Vector2i = Vector2i(-1, -1)
	for x: int in range(40, 62):
		for y: int in range(40, 62):
			var cell: Vector2i = Vector2i(x, y)
			if scene.grid.place_unit(unit.unit_id, cell):
				placed_cell = cell
				break
		if placed_cell.x >= 0:
			break
	if placed_cell.x < 0:
		return false
	scene.scenario.units.append(unit)
	scene.unit_views.spawn_unit(unit)
	return true


func _make_vesna() -> UnitStateClass:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/Vesna_alter.json")
	var unit: UnitStateClass = UnitStateClass.new()
	unit.setup(VESNA_UID, UnitStateClass.Side.ENEMY, cfg)
	return unit


func _make_plain_boss() -> UnitStateClass:
	var unit: UnitStateClass = UnitStateClass.new()
	unit.setup(FALLBACK_UID, UnitStateClass.Side.ENEMY, {
		"id": "probe_plain_boss", "name": "无专属样式BOSS", "rank": "BOSS",
		"level1": {"HP": 30, "SPEED": 4}, "level2": {"ARMOR": 0, "DEF": 0},
	})
	unit.add_shield_skill_cap(8.0)
	unit.set_shield(8.0)
	return unit


func _test_vesna_boss_bar_ui() -> void:
	# ---- 数据面：每个 BOSS 用 boss_bar_style 声明专属 UI ----
	var vesna_cfg: Dictionary = ConfigLoader.read_json("res://data/units/Vesna_alter.json")
	_check("薇斯纳 Alter 配置声明专属血条样式 boss_bar_style=%s" % str(vesna_cfg.get("boss_bar_style", "")),
		str(vesna_cfg.get("boss_bar_style", "")) == "vesna_alter")
	BossBarStylesClass.reload()
	var style_errors: Array[String] = BossBarStylesClass.validate()
	_check("BOSS 血条样式表 validate() 无错误（%s）" % ("; ".join(style_errors) if not style_errors.is_empty() else "0"),
		style_errors.is_empty() and BossBarStylesClass.has_style("vesna_alter"))
	var style: Dictionary = BossBarStylesClass.style_by_id("vesna_alter")
	var hp_text_col: Color = Color.html(str(style.get("hp_text_color", "#000000")))
	var shield_text_col: Color = Color.html(str(style.get("shield_text_color", "#000000")))
	var outline_col: Color = Color.html(str(style.get("text_outline_color", "#ffffff")))
	var hp_top: Color = Color.html(str(((style.get("hp_fill", []) as Array)[0])))
	var hp_bottom: Color = Color.html(str(((style.get("hp_fill", []) as Array)[1])))
	var shield_top: Color = Color.html(str(((style.get("shield_fill", []) as Array)[0])))
	var shield_bottom: Color = Color.html(str(((style.get("shield_fill", []) as Array)[1])))
	_check("薇斯纳样式字段：外框=%s / 字体=%s / 字号 %d（> 默认 %d）/ 描边 %d / 基线 %.1f" % [
		str(style.get("frame_texture_key", "")), str(style.get("font_path", "")),
		int(style.get("font_size", 0)), BossHealthBarsClass.TEXT_FONT_SIZE,
		int(style.get("text_outline_size", 0)), float(style.get("text_baseline", 0.0))],
		str(style.get("frame_texture_key", "")) == "button.vesna_boss_bar_frame"
		and str(style.get("font_path", "")) == "res://assets/fonts/cambria.ttc"
		and int(style.get("font_size", 0)) == 52 and int(style.get("font_size", 0)) > BossHealthBarsClass.TEXT_FONT_SIZE
		and absf(float(style.get("frame_width", 0.0)) - 900.0) < 0.01
		and int(style.get("text_outline_size", 0)) == 10
		and absf(float(style.get("text_baseline", 0.0)) - 135.0) < 0.01)
	_check("数字颜色：HP 金色(r>g>b) / 护盾银灰(近中性) / 黑边(亮度<0.10)（HP=#%s 盾=#%s 边=#%s）" % [
		hp_text_col.to_html(false), shield_text_col.to_html(false), outline_col.to_html(false)],
		hp_text_col.r > hp_text_col.g and hp_text_col.g > hp_text_col.b and hp_text_col.r - hp_text_col.b > 0.30
		and absf(shield_text_col.r - shield_text_col.g) < 0.12 and shield_text_col.b >= shield_text_col.r - 0.06
		and shield_text_col.get_luminance() > 0.70
		and outline_col.get_luminance() < 0.10)
	_check("填充颜色：HP 金色(top>bottom 亮度) / 护盾银灰（近中性）",
		hp_top.r > hp_top.g and hp_top.g > hp_top.b and hp_top.get_luminance() > hp_bottom.get_luminance()
		and shield_top.r > 0.85 and shield_top.g > 0.85 and shield_top.b > 0.85
		and absf(shield_top.r - shield_bottom.r) < 0.45 and shield_bottom.b >= shield_bottom.r)

	# ---- 真实场景：注入真实 Vesna_alter 单位 ----
	var scene = await _open("res://scenes/tests/battle_anisya_slam_ui.tscn")
	var vesna: UnitStateClass = _make_vesna()
	_check("真实 Vesna_alter 单位装配（HP=%d/%d 盾=%.0f）" % [vesna.get_hp(), vesna.get_max_hp(), vesna.get_shield()],
		vesna.get_hp() == 42 and vesna.get_max_hp() == 42 and absf(vesna.get_shield() - 7.0) < 0.01
		and vesna.boss_bar_style() == "vesna_alter")
	_check("真实 Vesna_alter 单位成功落格并生成视图", _spawn_unit(scene, vesna))
	await _frames(3)
	var boss_bars = scene.hud.boss_bars
	boss_bars.refresh()
	await _frames(2)
	_check("真实场景 BOSS 顶栏：可见 / 只 1 条 / id=[%d] / 占位 rect 高度 %.1f" % [
		VESNA_UID, boss_bars.get_global_rect().size.y],
		boss_bars.visible and boss_bars.row_count() == 1 and boss_bars.boss_unit_ids() == [VESNA_UID]
		and boss_bars.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var style_for_boss: Dictionary = boss_bars.boss_style_for(VESNA_UID)
	var frame_view = boss_bars.frame_view_for(VESNA_UID)
	_check("薇斯纳专属条接管：boss_style_for 非空 / frame_view_for=%s / 默认 HpBarView 不复用（%s）" % [
		str(frame_view != null), str(boss_bars.bar_view_for(VESNA_UID) != null)],
		not style_for_boss.is_empty() and frame_view != null and boss_bars.bar_view_for(VESNA_UID) == null
		and frame_view.get_parent() == boss_bars)

	# ---- 整图外框 5.25:1 等比绘制（不拉伸）+ 透明内芯 ----
	var plan: Dictionary = frame_view.render_plan()
	var frame_rect: Rect2 = plan.get("frame_rect", Rect2()) as Rect2
	var tex_size: Vector2 = plan.get("texture_size", Vector2.ZERO) as Vector2
	var aspect_ok: bool = absf((frame_rect.size.x / frame_rect.size.y) - (tex_size.x / tex_size.y)) < 0.0005
	var frame_tex: Texture2D = load(FrameTexturePath) as Texture2D
	var frame_img: Image = frame_tex.get_image() if frame_tex != null else null
	var window_alpha: float = frame_img.get_pixel(1050, 176).a if frame_img != null else 1.0
	var wing_alpha: float = frame_img.get_pixel(117, 141).a if frame_img != null else 0.0
	_check("外框整图 %dx%d 以 900×%.2f 等比绘制（宽高比误差 <0.0005，不拉伸；2100×400 预乘 Lanczos 放大后仍锐利）" % [
		int(tex_size.x), int(tex_size.y), frame_rect.size.y],
		frame_tex != null and tex_size == Vector2(2100, 400) and absf(frame_rect.size.x - 900.0) < 0.01
		and absf(frame_rect.size.y - (900.0 * 400.0 / 2100.0)) < 0.01 and aspect_ok)
	_check("外框中段透明窗：中心/左内芯 alpha=%.2f/%.2f 透明，黑蝶翅膀 alpha=%.2f 实体" % [
		window_alpha, frame_img.get_pixel(625, 176).a if frame_img != null else 1.0, wing_alpha],
		frame_img != null and window_alpha <= 0.01 and frame_img.get_pixel(625, 176).a <= 0.01 and wing_alpha >= 0.99)
	var bar_rect: Rect2 = plan.get("bar_rect", Rect2()) as Rect2
	_check("填充内芯范围对准外框透明窗：bar_rect=(%.1f,%.1f,%.1f,%.1f)（520 基准缩放 900/520：约 x112.5..790.8 y67.0..84.6）" % [
		bar_rect.position.x, bar_rect.position.y, bar_rect.size.x, bar_rect.size.y],
		absf(bar_rect.position.x - 112.5) < 0.6 and absf(bar_rect.position.y - 66.98) < 0.6
		and absf(bar_rect.size.x - 678.29) < 0.8 and absf(bar_rect.size.y - 17.65) < 0.6)

	# ---- 蒙版遮罩：用双尖内芯窗口形状遮罩把填充裁在窗口内，放大后也不溢出（边框/曲线/蝴蝶永远露出来） ----
	var mask: Dictionary = frame_view.mask_info()
	var fill_node: ColorRect = mask.get("fill_node", null) as ColorRect
	var mask_shader: Shader = mask.get("shader", null) as Shader
	var mask_src: String = FileAccess.get_file_as_string("res://shaders/boss_bar_fill.gdshader")
	var bar_uv: Vector4 = mask.get("bar_uv", Vector4.ZERO) as Vector4
	var want_uv: Rect2 = Rect2(bar_rect.position, bar_rect.size)
	var frame_size_v: Vector2 = frame_rect.size
	var mask_path: String = "res://data/ui/boss_bar_masks/vesna_alter_window.png"
	var mask_tex: Texture2D = load(mask_path) as Texture2D
	var mask_img: Image = mask_tex.get_image() if mask_tex != null else null
	_check("蒙版遮罩：BossFillMasked 子节点(show_behind_parent=%s)先画填充，父层 _draw 再把整图外框盖最上；shader=%s 用 window_mask_tex 做 window_mask 并 discard（边框露出来）" % [
		str(mask.get("show_behind_parent", false)), str(mask.get("shader_path", ""))],
		str(mask.get("shader_path", "")) == "res://shaders/boss_bar_fill.gdshader" and mask_shader != null
		and fill_node != null and fill_node.get_parent() == frame_view
		and bool(mask.get("show_behind_parent", false))
		and str(mask.get("mask_path", "")) == mask_path and mask.get("mask_tex", null) == mask_tex
		and mask_tex != null and mask_tex.get_size() == Vector2(2100, 400)
		and (mask.get("fill_rect_size", Vector2.ZERO) as Vector2).is_equal_approx(frame_size_v)
		and absf(bar_uv.x - want_uv.position.x / frame_size_v.x) < 0.001
		and absf(bar_uv.y - want_uv.position.y / frame_size_v.y) < 0.001
		and absf(bar_uv.z - want_uv.size.x / frame_size_v.x) < 0.001
		and absf(bar_uv.w - want_uv.size.y / frame_size_v.y) < 0.001
		and mask_src.contains("window_mask_tex") and mask_src.contains("window_mask")
		and mask_src.contains("discard") and not mask_src.contains("frame_tex"))
	# 用户标出的溢出点（bar_rect 笔直矩形的上下角 / 两端尖角外）遮罩必须为 0；中心内芯为 1
	var m_center: float = mask_img.get_pixel(1050, 176).a if mask_img != null else 0.0
	var m_tl: float = mask_img.get_pixel(263, 157).a if mask_img != null else 1.0
	var m_tr: float = mask_img.get_pixel(1845, 157).a if mask_img != null else 1.0
	var m_bl: float = mask_img.get_pixel(263, 197).a if mask_img != null else 1.0
	var m_rtip: float = mask_img.get_pixel(1840, 176).a if mask_img != null else 1.0
	_check("蒙版不溢出验证：内芯中心 alpha=%.2f 显示填充；bar_rect 上角/左角/右尖外 alpha=%.2f/%.2f/%.2f/%.2f 整块遮掉（旧实现按 frame_alpha 蒙版会在这些笔直矩形角落溢出）" % [
		m_center, m_tl, m_tr, m_bl, m_rtip],
		mask_img != null and m_center >= 0.99 and m_tl <= 0.01 and m_tr <= 0.01 and m_bl <= 0.01 and m_rtip <= 0.01)
	# ---- 填充进度与分色：HP 金色在左，护盾银灰紧随其右 ----
	var want_hp: float = 42.0 / 49.0
	var want_shield: float = 7.0 / 49.0
	var prog0: Vector2 = boss_bars.progress_for(VESNA_UID)
	var hp_rect0: Rect2 = plan.get("hp_rect", Rect2()) as Rect2
	var shield_rect0: Rect2 = plan.get("shield_rect", Rect2()) as Rect2
	var plan_colors_hp: Array = plan.get("hp_colors", []) as Array
	var plan_colors_shield: Array = plan.get("shield_colors", []) as Array
	_check("初始填充进度 HP=%.4f 护盾=%.4f（42+7 超血上限按 49 压缩）与 frac 同源" % [prog0.x, prog0.y],
		absf(prog0.x - want_hp) < 0.001 and absf(prog0.y - want_shield) < 0.001)
	_check("填充分段：HP 金在左(%.1f 宽) → 护盾银灰在右(%.1f 宽，x=%.1f) / 金/银颜色与样式一致" % [
		hp_rect0.size.x, shield_rect0.size.x, shield_rect0.position.x],
		absf(hp_rect0.size.x - bar_rect.size.x * want_hp) < 0.05
		and absf(shield_rect0.position.x - hp_rect0.end.x) < 0.01
		and absf(shield_rect0.size.x - bar_rect.size.x * want_shield) < 0.05
		and plan_colors_hp.size() == 2 and (plan_colors_hp[0] as Color).is_equal_approx(hp_top)
		and (plan_colors_hp[1] as Color).is_equal_approx(hp_bottom)
		and plan_colors_shield.size() == 2 and (plan_colors_shield[0] as Color).is_equal_approx(shield_top)
		and (plan_colors_shield[1] as Color).is_equal_approx(shield_bottom))

	# ---- 数字 UI：金/银黑边、Cambria Math、大字号、居中排版 ----
	var parts: Array[Dictionary] = boss_bars.parts_for(VESNA_UID)
	var ts: Dictionary = boss_bars.text_style_for(VESNA_UID)
	var font: Font = ts.get("font", null) as Font
	var font_ok: bool = font != null and font.resource_path.contains("cambria.ttc")
	var layout0: Dictionary = HpTextLayoutClass.layout_for(
		parts, font, int(ts.get("font_size", 0)), float(ts.get("gap", 0.0)))
	_check("BOSS 数字：%s（金 HP + 银护盾）/ 字号 %d / 黑边 %d / 字体 Cambria Math（%s；整条放大到 900 宽后字号 30→52）" % [
		boss_bars.hp_text_for(VESNA_UID), int(ts.get("font_size", 0)), int(ts.get("outline_size", 0)),
		font.resource_path if font != null else "null"],
		boss_bars.hp_text_for(VESNA_UID) == "42/42 7/7" and parts.size() == 2
		and (parts[0].get("color", Color.BLACK) as Color).is_equal_approx(hp_text_col)
		and (parts[1].get("color", Color.BLACK) as Color).is_equal_approx(shield_text_col)
		and int(ts.get("font_size", 0)) == 52 and int(ts.get("outline_size", 0)) == 10
		and (ts.get("outline_color", Color.WHITE) as Color).is_equal_approx(outline_col)
		and font_ok and absf(float(ts.get("baseline_y", 0.0)) - 135.0) < 0.01
		and absf(float(layout0.get("start_x", 0.0)) + float(layout0.get("total_width", 0.0)) * 0.5) < 0.01)
	_check("顶栏整体高度 %s：专属条等比例放大到 900 宽、> 默认 ROW_HEIGHT(%s)（row_h=%.2f / frame_h=%.2f / frame_x=%.1f）" % [
		str(boss_bars.get_global_rect().size.y), str(BossHealthBarsClass.ROW_HEIGHT),
		float(ts.get("row_height", 0.0)), float(ts.get("frame_height", 0.0)), frame_view.position.x],
		boss_bars.get_global_rect().size.y >= float(ts.get("row_height", 0.0)) - 0.01
		and float(ts.get("row_height", 0.0)) > BossHealthBarsClass.ROW_HEIGHT
		and float(ts.get("frame_height", 0.0)) > 160.0
		and absf(frame_view.position.x - (-190.0)) < 0.01)

	# ---- 实时更新：受伤 + 护盾变化 ----
	vesna.apply_direct_hp_loss(5)
	vesna.set_shield(3.0)
	boss_bars.refresh()
	await _frames(2)
	var prog1: Vector2 = boss_bars.progress_for(VESNA_UID)
	var plan1: Dictionary = frame_view.render_plan()
	var hp_rect1: Rect2 = plan1.get("hp_rect", Rect2()) as Rect2
	var shield_rect1: Rect2 = plan1.get("shield_rect", Rect2()) as Rect2
	var lost_rect1: Rect2 = plan1.get("lost_rect", Rect2()) as Rect2
	_check("实时更新：%s（HP 金 %.4f + 护盾银 %.4f + 已损失 %.4f）/ 数字同步" % [
		boss_bars.hp_text_for(VESNA_UID), prog1.x, prog1.y, 1.0 - prog1.x - prog1.y],
		boss_bars.hp_text_for(VESNA_UID) == "37/42 3/3"
		and absf(prog1.x - 37.0 / 42.0) < 0.001 and absf(prog1.y - 3.0 / 42.0) < 0.001
		and absf(hp_rect1.size.x - bar_rect.size.x * 37.0 / 42.0) < 0.05
		and absf(shield_rect1.position.x - hp_rect1.end.x) < 0.01
		and absf(shield_rect1.size.x - bar_rect.size.x * 3.0 / 42.0) < 0.05
		and absf(lost_rect1.position.x - shield_rect1.end.x) < 0.01
		and absf(lost_rect1.size.x - bar_rect.size.x * 2.0 / 42.0) < 0.05)
	var parts1: Array[Dictionary] = boss_bars.parts_for(VESNA_UID)
	_check("实时更新后数字仍为 金HP/银盾 两段", parts1.size() == 2
		and (parts1[0].get("color", Color.BLACK) as Color).is_equal_approx(hp_text_col)
		and (parts1[1].get("color", Color.BLACK) as Color).is_equal_approx(shield_text_col))
	var mask1: Dictionary = frame_view.mask_info()
	_check("蒙版进度同步：hp_frac=%.4f / shield_frac=%.4f（与 progress_for 一致）" % [float(mask1.get("hp_frac", -1.0)), float(mask1.get("shield_frac", -1.0))],
		absf(float(mask1.get("hp_frac", -1.0)) - prog1.x) < 0.001
		and absf(float(mask1.get("shield_frac", -1.0)) - prog1.y) < 0.001)

	# ---- 破盾：只留金色 HP，单段自动居中 ----
	vesna.set_shield(0.0)
	boss_bars.refresh()
	await _frames(2)
	var parts2: Array[Dictionary] = boss_bars.parts_for(VESNA_UID)
	var ts2: Dictionary = boss_bars.text_style_for(VESNA_UID)
	var layout2: Dictionary = HpTextLayoutClass.layout_for(
		parts2, ts2.get("font", null) as Font, int(ts2.get("font_size", 0)), float(ts2.get("gap", 0.0)))
	var plan2: Dictionary = frame_view.render_plan()
	_check("破盾后：%s / 单段金色 / 居中(x0=%.2f) / 填充只剩金 HP 与暗底" % [
		boss_bars.hp_text_for(VESNA_UID), float(layout2.get("start_x", 0.0))],
		boss_bars.hp_text_for(VESNA_UID) == "37/42" and parts2.size() == 1
		and (parts2[0].get("color", Color.BLACK) as Color).is_equal_approx(hp_text_col)
		and absf(float(layout2.get("start_x", 0.0)) + float(layout2.get("total_width", 0.0)) * 0.5) < 0.01
		and absf((plan2.get("shield_rect", Rect2()) as Rect2).size.x) < 0.001
		and absf((plan2.get("hp_rect", Rect2()) as Rect2).size.x - bar_rect.size.x * 37.0 / 42.0) < 0.05)

	# ---- 击杀：专属血条整块消失且视图清理 ----
	vesna.apply_direct_hp_loss(100)
	boss_bars.refresh()
	await _frames(2)
	_check("薇斯纳被击杀后：顶栏隐藏 / row_count=0 / frame_view_for 为空 / 进度清零（%s）" % str(boss_bars.progress_for(VESNA_UID)),
		not boss_bars.visible and boss_bars.row_count() == 0 and boss_bars.boss_unit_ids().is_empty()
		and boss_bars.frame_view_for(VESNA_UID) == null
		and boss_bars.progress_for(VESNA_UID) == Vector2.ZERO)

	# ---- 未配置专属样式的 BOSS 仍走默认条（数据驱动，不是全局替换） ----
	var plain: UnitStateClass = _make_plain_boss()
	_check("无 boss_bar_style 的普通 BOSS 探针成功落格", _spawn_unit(scene, plain))
	boss_bars.refresh()
	await _frames(2)
	_check("默认 BOSS 回退：真实 HpBarView 存在 / 无专属 frame view / 样式为空 / 数字仍红+银灰 / 字号 16" % [],
		boss_bars.visible and boss_bars.boss_unit_ids() == [FALLBACK_UID]
		and boss_bars.bar_view_for(FALLBACK_UID) != null and boss_bars.frame_view_for(FALLBACK_UID) == null
		and boss_bars.boss_style_for(FALLBACK_UID).is_empty()
		and boss_bars.hp_text_for(FALLBACK_UID) == "30/30 8/8"
		and int(boss_bars.text_style_for(FALLBACK_UID).get("font_size", 0)) == BossHealthBarsClass.TEXT_FONT_SIZE
		and (boss_bars.parts_for(FALLBACK_UID)[0].get("color", Color.BLACK) as Color).is_equal_approx(
			HpTextLayoutClass.HP_TEXT_COLOR))
	scene.queue_free()
	await _frames(1)
