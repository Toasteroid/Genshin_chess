extends SceneTree
## 2026-12-27 第 11 阶段「苍星霜轨」：地图战术高亮层皮肤/解耦/缺图回退守卫。
## 运行：godot --headless --path game -s res://tests/test_tactical_overlay_style.gd
## 覆盖：① 色板与几何金标对拍；② 5 个新素材登记/尺寸/provenance/sha256；
##       ③ 命中率切角玻璃牌；④ 素材置空（模拟被替换/删除）时 overlay 仍可绘制且战斗推进不受影响；
##       ⑤ 源码边界：overlay 脚本不引用素材路径、不写裸 Color、不引用逻辑类；几何函数保留。

const StyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
const PainterClass = preload("res://scripts/ui/battle/tactical_overlay_painter.gd")
const CatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ChamferPath: String = "res://scripts/ui/chamfer_style_box.gd"
const GOLDEN_PATH: String = "res://tests/fixtures/tactical_overlay_skin_golden.json"
const BOARD_VIEW_PATH: String = "res://scripts/ui/battle/board_view.gd"
const COVER_PATH: String = "res://scripts/ui/battle/cover_overlay.gd"
const MARKER_PATH: String = "res://scripts/ui/battle/selection_marker.gd"
const RETREAT_PATH: String = "res://scripts/ui/battle/retreat_marker.gd"
const AIM_PATH: String = "res://scripts/ui/battle/aim_line.gd"
const OUTLINE_PATH: String = "res://scripts/ui/battle/range_outline.gd"
const STYLE_PATH: String = "res://scripts/ui/battle/tactical_overlay_style.gd"
const PAINTER_PATH: String = "res://scripts/ui/battle/tactical_overlay_painter.gd"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 地图战术 UI 皮肤（苍星霜轨）守卫 ===")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN_PATH))
	_check("战术高亮皮肤金标可读（%s）" % GOLDEN_PATH, raw is Dictionary)
	if raw is Dictionary:
		var golden: Dictionary = raw as Dictionary
		_test_palette(golden)
		_test_geometry(golden)
		_test_hit_label(golden)
		_test_assets(golden)
	else:
		_check("战术高亮皮肤金标缺失，跳过后继对拍", false)
	_test_missing_asset_null_safe()
	_test_source_boundaries()
	await _test_real_scene_with_missing_assets()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _test_palette(golden: Dictionary) -> void:
	var gp: Dictionary = golden.get("palette", {}) as Dictionary
	var pairs: Array = [
		["ONE_AP_ACCENT", StyleClass.ONE_AP_ACCENT, "one_ap"],
		["ALL_AP_ACCENT", StyleClass.ALL_AP_ACCENT, "all_ap"],
		["WEAPON_RANGE_ACCENT", StyleClass.WEAPON_RANGE_ACCENT, "weapon_range"],
		["SKILL_CANDIDATE_ACCENT", StyleClass.SKILL_CANDIDATE_ACCENT, "skill_candidate"],
		["SKILL_DIRECTION_ACCENT", StyleClass.SKILL_DIRECTION_ACCENT, "skill_direction"],
		["DANGER_ACCENT", StyleClass.DANGER_ACCENT, "danger"],
		["AIM_OK_ACCENT", StyleClass.AIM_OK_ACCENT, "aim_ok"],
		["AIM_BLOCKED_ACCENT", StyleClass.AIM_BLOCKED_ACCENT, "aim_blocked"],
		["PEEK_ACCENT", StyleClass.PEEK_ACCENT, "peek"],
		["HOVER_ACCENT", StyleClass.HOVER_ACCENT, "hover"],
		["TARGET_ACCENT", StyleClass.TARGET_ACCENT, "target"],
		["SELECTED_ACCENT", StyleClass.SELECTED_ACCENT, "selected"],
		["COVER_ACCENT", StyleClass.COVER_ACCENT, "cover"],
		["COVER_HATCH_COLOR", StyleClass.COVER_HATCH_COLOR, "cover_hatch"],
		["HIT_CHANCE_TEXT", StyleClass.HIT_CHANCE_TEXT, "hit_text"],
		["HIT_OUTLINE_COLOR", StyleClass.HIT_OUTLINE_COLOR, "hit_outline"],
		["RETREAT_ACCENT", StyleClass.RETREAT_ACCENT, "retreat"],
		["RETREAT_OUTLINE_COLOR", StyleClass.RETREAT_OUTLINE_COLOR, "retreat_outline"],
		["FROST_CORE", StyleClass.FROST_CORE, "frost_core"],
	]
	var bad: Array[String] = []
	for row: Array in pairs:
		if not _color_close(row[1] as Color, gp.get(row[2], [])):
			bad.append(str(row[0]))
	_check("战术色板 19 个 token 与金标一致（语义：蓝/黄=移动两档、绿=可选目标、红=危险/阻挡、青=探身、橙=掩体；坏 %s）" % str(bad), bad.is_empty())


func _test_geometry(golden: Dictionary) -> void:
	var gg: Dictionary = golden.get("geometry", {}) as Dictionary
	var pairs: Array = [
		["OUTLINE_INSET", StyleClass.OUTLINE_INSET, "outline_inset"],
		["OUTLINE_RADIUS", StyleClass.OUTLINE_RADIUS, "outline_radius"],
		["OUTLINE_WIDTH", StyleClass.OUTLINE_WIDTH, "outline_width"],
		["EXIT_WIDTH_MULT", StyleClass.EXIT_WIDTH_MULT, "exit_width_mult"],
		["CANDIDATE_WIDTH_MULT", StyleClass.CANDIDATE_WIDTH_MULT, "candidate_width_mult"],
		["CORE_WIDTH_SCALE", StyleClass.CORE_WIDTH_SCALE, "core_width_scale"],
		["LINE_WIDTH", StyleClass.LINE_WIDTH, "line_width"],
		["GLOW_WIDTH_WIDE", StyleClass.GLOW_WIDTH_WIDE, "glow_width_wide"],
		["GLOW_ALPHA_WIDE", StyleClass.GLOW_ALPHA_WIDE, "glow_alpha_wide"],
		["GLOW_WIDTH_NEAR", StyleClass.GLOW_WIDTH_NEAR, "glow_width_near"],
		["GLOW_ALPHA_NEAR", StyleClass.GLOW_ALPHA_NEAR, "glow_alpha_near"],
		["WEAPON_DASH", StyleClass.WEAPON_DASH, "weapon_dash"],
		["CANDIDATE_DASH", StyleClass.CANDIDATE_DASH, "candidate_dash"],
		["AIM_DASH", StyleClass.AIM_DASH, "aim_dash"],
		["AIM_GAP", StyleClass.AIM_GAP, "aim_gap"],
		["AIM_WIDTH", StyleClass.AIM_WIDTH, "aim_width"],
		["AIM_CORE_WIDTH", StyleClass.AIM_CORE_WIDTH, "aim_core_width"],
		["AIM_GLOW_WIDTH", StyleClass.AIM_GLOW_WIDTH, "aim_glow_width"],
		["AIM_GLOW_ALPHA", StyleClass.AIM_GLOW_ALPHA, "aim_glow_alpha"],
		["PEEK_WIDTH", StyleClass.PEEK_WIDTH, "peek_width"],
		["PEEK_CORE_WIDTH", StyleClass.PEEK_CORE_WIDTH, "peek_core_width"],
		["PEEK_HEAD", StyleClass.PEEK_HEAD, "peek_head"],
		["PEEK_HEAD_SIZE", StyleClass.PEEK_HEAD_SIZE, "peek_head_size"],
		["SELECTION_ARM_RATIO", StyleClass.SELECTION_ARM_RATIO, "selection_arm_ratio"],
		["SELECTION_BRACKET_SIZE", StyleClass.SELECTION_BRACKET_SIZE, "selection_bracket_size"],
		["COVER_HATCH_WIDTH", StyleClass.COVER_HATCH_WIDTH, "cover_hatch_width"],
		["COVER_BORDER_WIDTH", StyleClass.COVER_BORDER_WIDTH, "cover_border_width"],
		["COVER_DASH", StyleClass.COVER_DASH, "cover_dash"],
		["COVER_GAP", StyleClass.COVER_GAP, "cover_gap"],
		["RETREAT_FONT_SIZE", float(StyleClass.RETREAT_FONT_SIZE), "retreat_font_size"],
		["CORNER_STAR_SIZE", StyleClass.CORNER_STAR_SIZE, "corner_star_size"],
		["ORNAMENT_ALPHA", StyleClass.ORNAMENT_ALPHA, "ornament_alpha"],
		["ORNAMENT_MAX_PER_REGION", float(StyleClass.ORNAMENT_MAX_PER_REGION), "ornament_max_per_region"],
		["SPARKLE_SIZE", StyleClass.SPARKLE_SIZE, "sparkle_size"],
		["SPARKLE_STEP", StyleClass.SPARKLE_STEP, "sparkle_step"],
		["SPARKLE_OFFSET", StyleClass.SPARKLE_OFFSET, "sparkle_offset"],
		["SPARKLE_ALPHA", StyleClass.SPARKLE_ALPHA, "sparkle_alpha"],
		["SPARKLE_MAX_PER_REGION", float(StyleClass.SPARKLE_MAX_PER_REGION), "sparkle_max_per_region"],
		["AIM_ORIGIN_SIZE", StyleClass.AIM_ORIGIN_SIZE, "aim_origin_size"],
		["AIM_RETICLE_SIZE", StyleClass.AIM_RETICLE_SIZE, "aim_reticle_size"],
	]
	var bad: Array[String] = []
	for row: Array in pairs:
		if not is_equal_approx(float(row[1]), float(gg.get(row[2], -999.0))):
			bad.append(str(row[0]))
	_check("战术几何/线宽/虚线/装饰尺寸 %d 项与金标一致（范围内缩 3 / 圆角 8 / 主宽 2.5；坏 %s）" % [pairs.size(), str(bad)], bad.is_empty())


func _test_hit_label(golden: Dictionary) -> void:
	var hl: Dictionary = golden.get("hit_label", {}) as Dictionary
	var style: StyleBox = StyleClass.hit_chip_style()
	var is_chamfer: bool = style != null and style.get_script() != null and str(style.get_script().resource_path) == ChamferPath
	var style_ok: bool = is_chamfer \
		and _color_close(style.get("bg_color") as Color, hl.get("chip_bg", [])) \
		and _color_close(style.get("border_color") as Color, hl.get("chip_border", [])) \
		and is_equal_approx(float(style.get("border_width")), float(hl.get("chip_border_width", -1.0))) \
		and is_equal_approx(float(style.get("cut_size")), float(hl.get("chip_cut", -1.0))) \
		and is_equal_approx(style.content_margin_left, float(hl.get("pad_x", -1.0))) \
		and is_equal_approx(style.content_margin_top, float(hl.get("pad_y", -1.0)))
	var label: Label = Label.new()
	PainterClass.apply_hit_label_style(label)
	var label_ok: bool = label.get_theme_font_size("font_size") == int(hl.get("font_size", -1)) \
		and label.get_theme_constant("outline_size") == int(hl.get("outline_size", -1)) \
		and _color_close(label.get_theme_color("font_color"), hl.get("hit_text", golden.get("palette", {}).get("hit_text", []))) \
		and label.get_theme_stylebox("normal") != null \
		and label.get_theme_stylebox("normal").get_script() != null \
		and str(label.get_theme_stylebox("normal").get_script().resource_path) == ChamferPath
	label.free()
	_check("命中率标签：晨雪切角玻璃牌（bg/边/切角/内边距）+ 字号/描边/字色与金标一致", style_ok and label_ok)


func _test_assets(golden: Dictionary) -> void:
	CatalogClass.reload()
	var specs: Dictionary = golden.get("assets", {}) as Dictionary
	var keys: Array[String] = StyleClass.catalog_keys()
	_check("战术高亮皮肤登记 %d 个新素材 key（金标 %d 个）" % [keys.size(), specs.size()],
		keys.size() == 5 and specs.size() == 5)
	CatalogClass.reload()
	var load_bad: Array[String] = []
	var prov_bad: Array[String] = []
	for key: String in keys:
		var spec: Dictionary = specs.get(key, {}) as Dictionary
		var path: String = UiStyleClass.ui_asset_path(key)
		var tex: Texture2D = StyleClass.overlay_texture(key)
		var golden_path: String = str(spec.get("path", ""))
		var final_size: Array = spec.get("final_size", []) as Array
		var size_ok: bool = tex != null and final_size.size() == 2 \
			and tex.get_width() == int(final_size[0]) and tex.get_height() == int(final_size[1])
		if not CatalogClass.has_asset(key) or path != golden_path or tex == null or not size_ok:
			load_bad.append("%s(path=%s tex=%s)" % [key, path, str(tex)])
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var sources: Array = prov.get("sources", []) as Array
		var source: Dictionary = sources[0] as Dictionary if sources.size() == 1 else {}
		var disk_sha: String = FileAccess.get_sha256(golden_path) if FileAccess.file_exists(golden_path) else ""
		var ok: bool = not source.is_empty() \
			and str(prov.get("pipeline", "")) == "game_material.image" \
			and str(prov.get("model", "")) == "doubao-seedream-5-5-261028" \
			and str(prov.get("selection", "")) == "auto_under_user_free_hand" \
			and bool(source.get("approved", false)) \
			and str(source.get("job_id", "")) == str(spec.get("job_id", "")) \
			and int(source.get("index", -1)) == int(spec.get("index", -2)) \
			and str(source.get("path", "")) == golden_path \
			and str(source.get("processing", "")) == "alpha_premultiplied_lanczos_resize" \
			and str(source.get("sha256", "")) == disk_sha and disk_sha.length() == 64 \
			and str(source.get("source_sha256", "")).length() == 64 \
			and not (source.get("refs", []) as Array).is_empty()
		if not ok:
			prov_bad.append(key)
	_check("5 个 board.* 素材已登记、贴图可加载、尺寸与金标一致（坏 %s）" % str(load_bad), load_bad.is_empty())
	_check("5 个 board.* 素材 provenance：game_material.image / auto_under_user_free_hand / job·候选 / sha256 与磁盘一致（坏 %s）" % str(prov_bad), prov_bad.is_empty())


func _test_missing_asset_null_safe() -> void:
	StyleClass.clear_texture_overrides_for_tests()
	var keys: Array[String] = StyleClass.catalog_keys()
	# 全部置空（模拟素材被删除/替换失败）
	for key: String in keys:
		StyleClass.set_texture_override_for_tests(key, null)
	var null_bad: Array[String] = []
	for key: String in keys:
		if StyleClass.overlay_texture(key) != null:
			null_bad.append(key)
	var unknown_ok: bool = StyleClass.overlay_texture("board.__not_exist__") == null
	_check("素材 override 为 null 时 overlay_texture 安全返回 null，未知 key 也不崩溃（坏 %s）" % str(null_bad),
		null_bad.is_empty() and unknown_ok)
	# 真实叠加层节点：铺满各种状态，await 帧让 _draw 走缺图回退路径
	var board = load(BOARD_VIEW_PATH).new()
	root.add_child(board)
	board.set_weapon_range([Vector2i(2, 1), Vector2i(2, 2)] as Array[Vector2i])
	var blocked_a: Array[Vector2] = [Vector2(0.3, 0.5)]
	board.set_aim_line(Vector2i(1, 1), Vector2i(4, 1), blocked_a)
	board.set_peek_arrow(Vector2i(1, 1), Vector2i(2, 1))
	board.set_destination(Vector2i(3, 3))
	board.set_exit_region([Vector2i(0, 0), Vector2i(1, 0)] as Array[Vector2i])
	board.set_hover(Vector2i(2, 1))
	board.set_target(Vector2i(4, 1))
	board.set_skill_direction_cells([Vector2i(1, 2)] as Array[Vector2i])
	board.set_skill_candidate_cells([Vector2i(1, 3)] as Array[Vector2i])
	var cover = load(COVER_PATH).new()
	root.add_child(cover)
	cover.set_cells([Vector2i(5, 5), Vector2i(6, 5)] as Array[Vector2i], [Vector2i(7, 5)] as Array[Vector2i])
	cover.set_enabled(true)
	var marker = load(MARKER_PATH).new()
	root.add_child(marker)
	marker.set_cell(Vector2i(1, 1))
	var retreat = load(RETREAT_PATH).new()
	root.add_child(retreat)
	retreat.position = Vector2(100, 100)
	await _frames(4)
	var state_ok: bool = board.has_aim_line() and board.aim_blocked_count() == 1 \
		and board.aim_line_start() == Vector2i(1, 1) and board.aim_line_end() == Vector2i(4, 1) \
		and board.has_peek_arrow() and board.has_weapon_range() and board.has_destination() \
		and board.destination_cell() == Vector2i(3, 3) and board.exit_region_cells().size() == 2 \
		and cover.is_enabled() and cover.half_cells().size() == 2 and cover.full_cells().size() == 1 \
		and marker.get("_cell") == Vector2i(1, 1)
	_check("缺图回退：范围/射程/瞄准线/探身/选中/掩体/撤退标记铺开后状态与几何不变（走矢量回退）", state_ok)
	board.queue_free()
	cover.queue_free()
	marker.queue_free()
	retreat.queue_free()
	await _frames(2)
	StyleClass.clear_texture_overrides_for_tests()
	var restored_bad: Array[String] = []
	for key: String in keys:
		if StyleClass.overlay_texture(key) == null:
			restored_bad.append(key)
	_check("清除 override 后 5 个素材全部恢复加载（坏 %s）" % str(restored_bad), restored_bad.is_empty())


func _test_source_boundaries() -> void:
	var paths: Array[String] = [BOARD_VIEW_PATH, COVER_PATH, MARKER_PATH, RETREAT_PATH, STYLE_PATH, PAINTER_PATH, AIM_PATH, OUTLINE_PATH]
	var asset_offenders: Array[String] = []
	for path: String in paths:
		if FileAccess.get_file_as_string(path).contains("res://assets/ui/"):
			asset_offenders.append(path.get_file())
	_check("战术 overlay 脚本不直接引用 res://assets/ui/（扫描 %d 个；违规 %s）" % [paths.size(), str(asset_offenders)], asset_offenders.is_empty())
	var paint_paths: Array[String] = [BOARD_VIEW_PATH, COVER_PATH, MARKER_PATH, RETREAT_PATH]
	var color_offenders: Array[String] = []
	for path: String in paint_paths:
		if FileAccess.get_file_as_string(path).contains("Color("):
			color_offenders.append(path.get_file())
	_check("overlay 绘制脚本不写裸 Color(...)（颜色/透明度全部走 TacticalOverlayStyle；违规 %s）" % str(color_offenders), color_offenders.is_empty())
	var logic_tokens: Array[String] = ["CombatLineOfSight", "AttackResolver", "CombatFireService", "BattleSession", "TurnManager", "GridState", "BattleAction"]
	var logic_offenders: Array[String] = []
	for path: String in [BOARD_VIEW_PATH, COVER_PATH, MARKER_PATH, RETREAT_PATH, STYLE_PATH, PAINTER_PATH]:
		var src: String = FileAccess.get_file_as_string(path)
		for token: String in logic_tokens:
			if src.contains(token):
				logic_offenders.append("%s:%s" % [path.get_file(), token])
	_check("战术 overlay 皮肤/绘制脚本不引用战斗逻辑类（%s；违规 %s）" % [str(logic_tokens), str(logic_offenders)], logic_offenders.is_empty())
	var bv: String = FileAccess.get_file_as_string(BOARD_VIEW_PATH)
	var cov: String = FileAccess.get_file_as_string(COVER_PATH)
	var mrk: String = FileAccess.get_file_as_string(MARKER_PATH)
	var rtr: String = FileAccess.get_file_as_string(RETREAT_PATH)
	var refs_ok: bool = bv.contains("TacticalOverlayStyleClass.") and bv.contains("TacticalOverlayPainterClass.") 		and cov.contains("StyleClass.") and mrk.contains("PainterClass.") and mrk.contains("StyleClass.") 		and rtr.contains("StyleClass.")
	_check("overlay 脚本统一经 TacticalOverlayStyle / TacticalOverlayPainter 取样式与贴图", refs_ok)
	var aim_src: String = FileAccess.get_file_as_string(AIM_PATH)
	var outline_src: String = FileAccess.get_file_as_string(OUTLINE_PATH)
	var geom_ok: bool = aim_src.contains("static func blocked_ranges(") and aim_src.contains("static func is_blocked(") \
		and outline_src.contains("static func boundary_loops(") and outline_src.contains("static func inset_loop(") 		and outline_src.contains("static func stroke_loop(")
	_check("几何/判定等价函数保留（AimLine.blocked_ranges/is_blocked、RangeOutline.boundary_loops/inset_loop/stroke_loop）", geom_ok)


## 真实入口：3v3 真实战斗场景，玩家回合铺开 overlay 时把所有 overlay 素材置空 → 仍能推进/响应，不掉状态。
func _test_real_scene_with_missing_assets() -> void:
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	root.add_child(scene)
	await _frames(8)
	var ok_scene: bool = scene != null and scene.session != null and scene.board_view != null
	if not ok_scene:
		_check("真实战斗场景装配失败（缺 board_view/session）", false)
		if scene != null:
			scene.queue_free()
		return
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		await scene._advance_until_player_turn()
	await _frames(4)
	for key: String in StyleClass.catalog_keys():
		StyleClass.set_texture_override_for_tests(key, null)
	var view = scene.board_view
	var actor: UnitState = scene.session.current_unit()
	view.set_weapon_range([Vector2i(2, 2), Vector2i(3, 2)] as Array[Vector2i])
	var blocked_b: Array[Vector2] = [Vector2(0.4, 0.6)]
	view.set_aim_line(Vector2i(1, 1), Vector2i(5, 1), blocked_b)
	view.set_peek_arrow(Vector2i(1, 1), Vector2i(2, 1))
	view.set_exit_region([Vector2i(0, 0)] as Array[Vector2i])
	await _frames(4)
	var alive: bool = is_instance_valid(scene) and scene.session != null and scene.session.current_unit() == actor \
		and view.has_aim_line() and view.aim_blocked_count() == 1 and view.has_peek_arrow() \
		and view.has_weapon_range() and view.exit_region_cells().size() == 1
	_check("真实 3v3 战斗：5 个 overlay 素材全部缺失时 overlay 仍正常回退绘制，会话/当前单位/几何状态不变", alive)
	StyleClass.clear_texture_overrides_for_tests()
	scene.queue_free()
	await _frames(2)


func _color_close(color: Color, raw: Variant) -> bool:
	if not (raw is Array):
		return false
	var arr: Array = raw as Array
	if arr.size() != 3 and arr.size() != 4:
		return false
	var alpha: float = float(arr[3]) if arr.size() == 4 else 1.0
	return absf(color.r - float(arr[0])) <= 0.011 and absf(color.g - float(arr[1])) <= 0.011 \
		and absf(color.b - float(arr[2])) <= 0.011 and absf(color.a - alpha) <= 0.011
