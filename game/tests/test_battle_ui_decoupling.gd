extends SceneTree
## 战斗内 UI 素材解耦守卫（2026-12-27）：
##   ① 战斗 UI 组件不得直接拼 res://assets/ui/ 路径（唯一入口 battle_style.gd）；
##   ② 逻辑层 core/ 不得持有 UI 素材路径/贴图（敌人意图图标的取图搬到表现层）；
##   ③ 集中清单里的战斗 key 已接线（去 registered_only），敌人意图四个图标 key 已登记；
##   ④ battle_style 是唯一通过 UiStyle 取图的地方（不自己 load 贴图）；
##   ⑤ 改前改后对拍：语义 → 路径/贴图/九宫格必须与解耦前金标（fixtures/battle_ui_asset_golden.json）逐项一致。
## 红证（2026-12-27，改前）：旧代码 9 个战斗 UI 文件直接路径、EnemyIntent 自带 texture_of、
## 意图图标未登记，本套件 39 项红；改后全绿。

const CatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const EnemyIntentClass = preload("res://scripts/core/ai/enemy_intent.gd")
const BattleUiDir: String = "res://scripts/ui/battle"
const CoreDir: String = "res://scripts/core"
const BattleStylePath: String = "res://scripts/ui/battle/battle_style.gd"
const GOLDEN_PATH: String = "res://tests/fixtures/battle_ui_asset_golden.json"
const SKIN_GOLDEN_PATH: String = "res://tests/fixtures/battle_ui_skin_golden.json"

## 经 BattleStyle 接线的战斗 UI key（27 个既有 + 4 个意图图标 = 31）。
const WIRED_BATTLE_KEYS: Array[String] = [
	"button.HPBar", "button.HPBar_Boss", "button.HPBar_Elite", "button.HPBar_Inscribe",
	"button.armor", "button.undo", "button.enemy_aim", "button.overwatch",
	"button.chat_frame", "button.avatar_frame_inscene",
	"button.avatar_frame_shield", "button.avatar_frame_strike", "button.avatar_frame_support",
	"button.move", "button.open_door", "button.main_weapon_fire", "button.sub_weapon_fire",
	"button.melee_fire", "button.squatdown", "button.wait", "button.emergent_medical",
	"button.reload", "button.endturn",
	"button.pawnisdead", "button.pawnisdown", "button.pawnisfleeing", "button.stun",
	"button.enemy_intent_move", "button.enemy_intent_shoot",
	"button.enemy_intent_wait", "button.enemy_intent_other",
]
const INTENT_ICONS: Array[String] = ["move", "shoot", "wait", "other"]
const SKILL_ICON_FILES: Array[String] = [
	"move.png", "open_door.png", "overwatch.png", "main_weapon_fire.png", "sub_weapon_fire.png",
	"melee_fire.png", "squatdown.png", "wait.png", "emergent_medical.png", "reload.png", "endturn.png",
]
const STATUS_ICON_FILES: Array[String] = ["pawnisdead.png", "pawnisdown.png", "pawnisfleeing.png", "stun.png"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 战斗内 UI 素材解耦守卫 ===")
	_test_source_boundaries()
	_test_catalog_wiring()
	_test_style_contract()
	_test_golden_parity()
	_test_hud_skin_extraction()
	_test_skin_golden_parity()
	_test_component_skin_parity()
	_test_chamfer_controls_parity()
	_test_hud_component_skin_extraction()
	_test_draw_widget_skin_extraction()
	_test_draw_widget_skin_parity()
	_test_story_and_picker_skin_extraction()
	_test_story_and_picker_skin_parity()
	_test_delayed_screen_skin_extraction()
	_test_delayed_screen_skin_parity()
	_test_info_text_skin_extraction()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_source_boundaries() -> void:
	var ui_files: Array[String] = _gd_files(BattleUiDir)
	_check("扫描到足够多的战斗 UI 脚本（%d 个）" % ui_files.size(), ui_files.size() >= 70)
	var style_exists: bool = FileAccess.file_exists(BattleStylePath)
	_check("战斗 UI 素材唯一入口存在：battle_style.gd", style_exists)
	var ui_offenders: Array[String] = []
	var ui_scanned: int = 0
	for path: String in ui_files:
		if path == BattleStylePath:
			continue
		ui_scanned += 1
		if FileAccess.get_file_as_string(path).contains("res://assets/ui/"):
			ui_offenders.append(path.get_file())
	_check("战斗 UI 组件不再直接引用 res://assets/ui/（扫描 %d 个，唯一入口 battle_style.gd；违规 %s）"
		% [ui_scanned, str(ui_offenders)], ui_offenders.is_empty())
	var core_files: Array[String] = _gd_files(CoreDir)
	_check("扫描到足够多的 core 脚本（%d 个）" % core_files.size(), core_files.size() >= 80)
	var core_offenders: Array[String] = []
	for path: String in core_files:
		if FileAccess.get_file_as_string(path).contains("res://assets/ui/"):
			core_offenders.append(path.get_file())
	_check("逻辑层 core/ 不再持有 UI 素材路径（违规 %s）" % str(core_offenders), core_offenders.is_empty())
	var intent_src: String = FileAccess.get_file_as_string("res://scripts/core/ai/enemy_intent.gd")
	_check("敌人意图逻辑不再自带贴图职责（无 texture_of / texture_path_of / ICON_DIR / _textures）",
		not intent_src.contains("func texture_of") and not intent_src.contains("func texture_path_of")
		and not intent_src.contains("const ICON_DIR") and not intent_src.contains("_textures"))
	if style_exists:
		var style_src: String = FileAccess.get_file_as_string(BattleStylePath)
		_check("battle_style.gd 经 UiStyle 取图/取路径（不自己 load 贴图）",
			style_src.contains("UiStyleClass.ui_texture") and style_src.contains("UiStyleClass.ui_asset_path")
			and not style_src.contains("load(\"res://assets/"))


func _test_catalog_wiring() -> void:
	CatalogClass.reload()
	_check("清单可加载（%s）" % str(CatalogClass.load_errors()), CatalogClass.load_errors().is_empty())
	for key: String in WIRED_BATTLE_KEYS:
		_check("战斗素材 key %s 已登记且不再是 registered_only" % key,
			CatalogClass.has_asset(key) and not CatalogClass.tags(key).has("registered_only"))
	for icon: String in INTENT_ICONS:
		var key: String = "button.enemy_intent_" + icon
		_check("%s 已登记并指向 button/enemy_intent/%s.png" % [key, icon],
			CatalogClass.has_asset(key)
			and CatalogClass.path(key).ends_with("/assets/ui/button/enemy_intent/%s.png" % icon))
	_check("尚未接线的战斗小图标仍标 registered_only（button.hints）",
		CatalogClass.tags("button.hints").has("registered_only"))


func _test_style_contract() -> void:
	var keys: Array[String] = BattleStyleClass.catalog_keys()
	_check("BattleStyle 登记 45 个清单 key（实际 %d）" % keys.size(), keys.size() == 45)
	var bad: Array[String] = []
	for key: String in keys:
		if not CatalogClass.has_asset(key) or CatalogClass.tags(key).has("registered_only") \
				or CatalogClass.texture(key) == null:
			bad.append(key)
	_check("BattleStyle 的 key 全部已登记、已接线且可加载（坏 %s）" % str(bad), bad.is_empty())

	var hp_ok: bool = BattleStyleClass.hp_bar_frame_key("Normal") == "button.HPBar" \
		and BattleStyleClass.hp_bar_frame_key("Elite") == "button.HPBar_Elite" \
		and BattleStyleClass.hp_bar_frame_key("Inscribed") == "button.HPBar_Inscribe" \
		and BattleStyleClass.hp_bar_frame_key("BOSS") == "button.HPBar_Boss" \
		and BattleStyleClass.hp_bar_frame_key("Nope") == "" \
		and BattleStyleClass.hp_bar_frame("BOSS") != null \
		and BattleStyleClass.hp_bar_frame("Nope") == BattleStyleClass.hp_bar_frame("Normal") \
		and BattleStyleClass.hp_bar_plate() == BattleStyleClass.hp_bar_frame("Normal")
	_check("血条四档映射正确；未知位阶回退 Normal；plate 与 Normal 同源", hp_ok)

	var skill_bad: Array[String] = []
	for file: String in SKILL_ICON_FILES:
		var skill_path: String = BattleStyleClass.skill_icon_path(file)
		if skill_path.is_empty() or not ResourceLoader.exists(skill_path):
			skill_bad.append(file)
	_check("11 个通用技能图标经 BattleStyle 解析到存在文件（缺 %s）" % str(skill_bad), skill_bad.is_empty())
	_check("未登记技能图标返回空串（不拼路径）", BattleStyleClass.skill_icon_path("__nope__.png").is_empty())

	var status_bad: Array[String] = []
	for file: String in STATUS_ICON_FILES:
		var status_path: String = BattleStyleClass.status_icon_path(file)
		if status_path.is_empty() or not ResourceLoader.exists(status_path):
			status_bad.append(file)
	_check("4 个状态图标经 BattleStyle 解析到存在文件（缺 %s）" % str(status_bad), status_bad.is_empty())
	_check("词表外状态图标返回空串", BattleStyleClass.status_icon_path("__nope__.png").is_empty())

	var intent_bad: Array[String] = []
	for icon: StringName in EnemyIntentClass.ICONS:
		var icon_key: String = BattleStyleClass.intent_icon_key(icon)
		var icon_path: String = BattleStyleClass.intent_icon_path(icon)
		if icon_key.is_empty() or icon_path.is_empty() or BattleStyleClass.intent_icon(icon) == null:
			intent_bad.append(str(icon))
	_check("EnemyIntent 四个图标语义全部有 BattleStyle key/路径/贴图（坏 %s）" % str(intent_bad), intent_bad.is_empty())
	_check("非法意图图标：路径空串、贴图 null（不画错图）",
		BattleStyleClass.intent_icon_path(&"nope").is_empty() and BattleStyleClass.intent_icon(&"nope") == null)

	var avatar_ok: bool = BattleStyleClass.avatar_frame_path("shield").ends_with("/assets/ui/button/avatar_frame_shield.png") \
		and BattleStyleClass.avatar_frame_path("strike").ends_with("/assets/ui/button/avatar_frame_strike.png") \
		and BattleStyleClass.avatar_frame_path("support").ends_with("/assets/ui/button/avatar_frame_support.png") \
		and BattleStyleClass.avatar_frame_path("") == "" and BattleStyleClass.avatar_frame_path("nope") == "" \
		and BattleStyleClass.avatar_pic_path("Vodyanitsa-support").ends_with("/assets/ui/avatar/avatar_pic/Vodyanitsa-support.png") \
		and BattleStyleClass.circle_avatar_path("Vodyanitsa-support").ends_with("/assets/ui/avatar/avatar_circle/Vodyanitsa-support.png") \
		and BattleStyleClass.avatar_pic_path("") == "" and BattleStyleClass.circle_avatar_path("") == ""
	_check("头像框/大头照/圆形头像路径与旧目录约定一致；空值返回空串", avatar_ok)

	_check("准星：敌 enemy_aim / 我方 overwatch；贴图可加载",
		BattleStyleClass.aim_path(true).ends_with("/assets/ui/button/enemy_aim.png")
		and BattleStyleClass.aim_path(false).ends_with("/assets/ui/button/overwatch.png")
		and BattleStyleClass.aim_texture(true) != null and BattleStyleClass.aim_texture(false) != null)
	_check("对话底板/剧情头像框贴图可加载；聊天框九宫格 68px 来自清单",
		BattleStyleClass.chat_frame_texture() != null
		and BattleStyleClass.story_avatar_frame_texture() != null
		and float(BattleStyleClass.chat_frame_slice().get("left", 0.0)) == 68.0)
	_check("护甲/悔棋图标可加载",
		BattleStyleClass.armor_icon() != null and BattleStyleClass.undo_icon() != null)


## HUD 固定层样式金标对拍：BattleStyle 的 HUD 样式工厂输出必须与解耦前的逐项数值一致。
func _test_skin_golden_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("战斗 HUD 样式金标可读（%s）" % SKIN_GOLDEN_PATH, raw is Dictionary)
	if not (raw is Dictionary):
		return
	var golden: Dictionary = raw as Dictionary
	var toast: Dictionary = golden.get("toast", {}) as Dictionary
	var toast_style: StyleBox = BattleStyleClass.hud_toast_style()
	_check("HUD 皮肤：Toast 右上切角底板与金标一致（bg/边/切角/内边距/字号/字色）",
		_chamfer_matches(toast_style, toast)
		and is_equal_approx(toast_style.content_margin_left, float(toast.get("pad_x", -1.0)))
		and is_equal_approx(toast_style.content_margin_right, float(toast.get("pad_x", -1.0)))
		and is_equal_approx(toast_style.content_margin_top, float(toast.get("pad_y", -1.0)))
		and is_equal_approx(toast_style.content_margin_bottom, float(toast.get("pad_y", -1.0)))
		and BattleStyleClass.HUD_TOAST_FONT_SIZE == int(toast.get("font_size", -1))
		and _color_close(BattleStyleClass.HUD_TOAST_TEXT, toast.get("font_color", [])))
	var strip: Dictionary = golden.get("skill_strip", {}) as Dictionary
	var strip_style: StyleBoxTexture = BattleStyleClass.hud_skill_strip_style()
	_check("HUD 皮肤：技能条装饰底板与金标一致（纹理/四边三段拉伸边距）",
		strip_style != null and strip_style.texture != null
		and strip_style.texture.resource_path == str(strip.get("texture", ""))
		and strip_style.texture_margin_left == int(strip.get("left", -1))
		and strip_style.texture_margin_right == int(strip.get("right", -1))
		and strip_style.texture_margin_top == int(strip.get("top", -1))
		and strip_style.texture_margin_bottom == int(strip.get("bottom", -1)))
	var toggles: Dictionary = golden.get("toggle", {}) as Dictionary
	for pair: Array in [["character", BattleStyleClass.HUD_BUTTON_SKILL], ["info", BattleStyleClass.HUD_BUTTON_INFO]]:
		var spec: Dictionary = toggles.get(str(pair[0]), {}) as Dictionary
		var button: Button = Button.new()
		BattleStyleClass.apply_hud_toggle(button, pair[1] as StringName)
		var normal: StyleBoxTexture = button.get_theme_stylebox("normal") as StyleBoxTexture
		var hover: StyleBoxTexture = button.get_theme_stylebox("hover") as StyleBoxTexture
		_check("HUD 皮肤：%s 贴边开关与金标一致（装饰底板纹理/hover 调制/字号/字色）" % str(pair[0]),
			normal != null and hover != null and normal.texture != null and hover.texture == normal.texture
			and normal.texture.resource_path == str(spec.get("texture", ""))
			and _color_close(hover.modulate_color, spec.get("hover_modulate", []))
			and button.get_theme_font_size("font_size") == int(spec.get("font_size", -1))
			and _color_close(button.get_theme_color("font_color"), spec.get("font_color", [])))
		button.free()
	var round_spec: Dictionary = golden.get("round_label", {}) as Dictionary
	var label: Label = Label.new()
	BattleStyleClass.apply_hud_round_label(label)
	_check("HUD 皮肤：RoundLabel 字号/字色与金标一致",
		label.get_theme_font_size("font_size") == int(round_spec.get("font_size", -1))
		and _color_close(label.get_theme_color("font_color"), round_spec.get("font_color", [])))
	label.free()
	var cover_spec: Dictionary = golden.get("cover_button", {}) as Dictionary
	var cover: Button = Button.new()
	BattleStyleClass.apply_hud_cover_button(cover)
	var cover_normal: StyleBoxTexture = cover.get_theme_stylebox("normal") as StyleBoxTexture
	_check("HUD 皮肤：掩体边界按钮与金标一致（装饰底板纹理/字号/字色）",
		cover_normal != null and cover_normal.texture != null
		and cover_normal.texture.resource_path == str(cover_spec.get("texture", ""))
		and cover.get_theme_font_size("font_size") == int(cover_spec.get("font_size", -1))
		and _color_close(cover.get_theme_color("font_color"), cover_spec.get("font_color", [])))
	cover.free()


## 剧本表现层 / 存档槽位选择的样式金标对拍（2026-12-27 第 5 步）。
func _test_story_and_picker_skin_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("剧本/存档槽位组件皮肤金标可读", raw is Dictionary)
	if not (raw is Dictionary):
		return
	var g: Dictionary = raw as Dictionary
	var sg: Dictionary = g.get("story_view", {}) as Dictionary
	var speaker: Label = Label.new()
	BattleStyleClass.apply_story_speaker_label(speaker)
	var speaker_spec: Dictionary = sg.get("speaker", {}) as Dictionary
	var text_label: Label = Label.new()
	BattleStyleClass.apply_story_text_label(text_label)
	var text_spec: Dictionary = sg.get("text", {}) as Dictionary
	_check("皮肤金标：剧本文本说话人（字号/modulate）与正文（字号/深蓝墨色）",
		speaker.get_theme_font_size("font_size") == int(speaker_spec.get("font_size", -1))
		and _color_close(speaker.modulate, speaker_spec.get("modulate", []))
		and text_label.get_theme_font_size("font_size") == int(text_spec.get("font_size", -1))
		and _color_close(text_label.get_theme_color("font_color"), text_spec.get("color", [])))
	speaker.free()
	text_label.free()
	var panel_spec: Dictionary = sg.get("objective_panel", {}) as Dictionary
	var panel_style: StyleBoxTexture = BattleStyleClass.story_objective_panel_style() as StyleBoxTexture
	var panel_tex: Texture2D = panel_style.texture if panel_style != null else null
	_check("皮肤金标：目标提示面板（装饰底板纹理 + 整图拉伸无边距）",
		panel_style != null and panel_tex != null
		and panel_tex.resource_path == str(panel_spec.get("texture", ""))
		and panel_style.texture_margin_left == 0.0 and panel_style.texture_margin_top == 0.0
		and panel_style.texture_margin_right == 0.0 and panel_style.texture_margin_bottom == 0.0)
	var obj_spec: Dictionary = sg.get("objective", {}) as Dictionary
	var objective_label: Label = Label.new()
	BattleStyleClass.apply_story_objective_label(objective_label)
	var btn_spec: Dictionary = sg.get("objective_button", {}) as Dictionary
	var button: Button = Button.new()
	BattleStyleClass.apply_story_objective_button(button)
	var btn_ok: bool = button.get_theme_font_size("font_size") == int(btn_spec.get("font_size", -1)) 		and _color_close(button.get_theme_color("font_color"), btn_spec.get("color", [])) 		and button.get_theme_stylebox("focus") == button.get_theme_stylebox("normal")
	for kind: String in ["normal", "hover", "pressed"]:
		var spec: Dictionary = btn_spec.get(kind, {}) as Dictionary
		var st: StyleBox = button.get_theme_stylebox(kind)
		var full: Dictionary = {
			"bg": spec.get("bg", []), "border": spec.get("border", []),
			"border_width": btn_spec.get("border_width", -1), "cut": btn_spec.get("cut", -1),
		}
		btn_ok = btn_ok and _chamfer_matches(st, full) 			and is_equal_approx(st.content_margin_left, float(btn_spec.get("pad_x", -1.0))) 			and is_equal_approx(st.content_margin_top, float(btn_spec.get("pad_y", -1.0)))
	_check("皮肤金标：目标提示文字与完成按钮（字号/字色/切角三态样式/focus 共用 normal）",
		objective_label.get_theme_font_size("font_size") == int(obj_spec.get("font_size", -1))
		and _color_close(objective_label.get_theme_color("font_color"), obj_spec.get("color", []))
		and btn_ok)
	objective_label.free()
	button.free()
	var title_spec: Dictionary = sg.get("title", {}) as Dictionary
	var title_style: StyleBoxTexture = BattleStyleClass.story_title_card_style() as StyleBoxTexture
	var title_tex: Texture2D = title_style.texture if title_style != null else null
	var title_label: Label = Label.new()
	BattleStyleClass.apply_story_title_label(title_label)
	_check("皮肤金标：开场标题卡（月夜绯红装饰底板纹理/遮挡/红色语义/字号/字色）",
		title_style != null and title_tex != null
		and title_tex.resource_path == str(title_spec.get("texture", ""))
		and title_style.texture_margin_left == 0.0 and title_style.texture_margin_top == 0.0
		and _color_close(BattleStyleClass.STORY_TITLE_BORDER, title_spec.get("border", []))
		and _color_close(BattleStyleClass.STORY_TITLE_BACKDROP, title_spec.get("backdrop", []))
		and title_label.get_theme_font_size("font_size") == int(title_spec.get("font_size", -1))
		and _color_close(title_label.get_theme_color("font_color"), title_spec.get("color", [])))
	title_label.free()
	var skip_spec: Dictionary = sg.get("skip", {}) as Dictionary
	var skip_button: Button = Button.new()
	BattleStyleClass.apply_story_skip_button(skip_button)
	var skip_ok: bool = skip_button.get_theme_font_size("font_size") == int(skip_spec.get("font_size", -1)) 		and _color_close(skip_button.get_theme_color("font_color"), skip_spec.get("color", [])) 		and skip_button.get_theme_stylebox("focus") == skip_button.get_theme_stylebox("normal")
	for kind: String in ["normal", "hover", "pressed"]:
		var spec: Dictionary = skip_spec.get(kind, {}) as Dictionary
		var st: StyleBox = skip_button.get_theme_stylebox(kind)
		var full: Dictionary = {
			"bg": spec.get("bg", []), "border": spec.get("border", []),
			"border_width": skip_spec.get("border_width", -1), "cut": skip_spec.get("cut", -1),
		}
		skip_ok = skip_ok and _chamfer_matches(st, full) 			and is_equal_approx(st.content_margin_left, float(skip_spec.get("pad_x", -1.0))) 			and is_equal_approx(st.content_margin_top, float(skip_spec.get("pad_y", -1.0)))
	_check("皮肤金标：剧情 SKIP 按钮（字号/字色/切角淡玻璃三态/focus 共用 normal）", skip_ok)
	skip_button.free()
	var pg: Dictionary = g.get("save_slot_picker", {}) as Dictionary
	var picker_title: Label = Label.new()
	BattleStyleClass.apply_save_picker_title(picker_title)
	var picker_hint: Label = Label.new()
	BattleStyleClass.apply_save_picker_hint(picker_hint)
	var picker_ok: bool = _color_close(BattleStyleClass.SAVE_PICKER_DIM, pg.get("dim", [])) 		and picker_title.get_theme_font_size("font_size") == int(pg.get("title_font_size", -1)) 		and picker_hint.get_theme_font_size("font_size") == int(pg.get("hint_font_size", -1)) 		and _color_close(picker_hint.get_theme_color("font_color"), pg.get("hint_color", []))
	var pbtn_spec: Dictionary = pg.get("button", {}) as Dictionary
	var picker_button: Button = Button.new()
	BattleStyleClass.apply_save_picker_button(picker_button)
	picker_ok = picker_ok and picker_button.get_theme_font_size("font_size") == int(pbtn_spec.get("font_size", -1)) 		and _color_close(picker_button.get_theme_color("font_color"), pbtn_spec.get("color", [])) 		and picker_button.get_theme_stylebox("focus") == picker_button.get_theme_stylebox("normal")
	for kind: String in ["normal", "hover", "pressed"]:
		var spec: Dictionary = pbtn_spec.get(kind, {}) as Dictionary
		var st: StyleBox = picker_button.get_theme_stylebox(kind)
		var full: Dictionary = {
			"bg": spec.get("bg", []), "border": spec.get("border", []),
			"border_width": pbtn_spec.get("border_width", -1), "cut": pbtn_spec.get("cut", -1),
		}
		picker_ok = picker_ok and _chamfer_matches(st, full) 			and is_equal_approx(st.content_margin_left, float(pbtn_spec.get("pad_x", -1.0))) 			and is_equal_approx(st.content_margin_top, float(pbtn_spec.get("pad_y", -1.0)))
	var edit_spec: Dictionary = pg.get("edit", {}) as Dictionary
	var picker_edit: LineEdit = LineEdit.new()
	BattleStyleClass.apply_save_picker_name_edit(picker_edit)
	picker_ok = picker_ok and _color_close(picker_edit.get_theme_color("font_color"), edit_spec.get("font_color", [])) 		and _color_close(picker_edit.get_theme_color("font_placeholder_color"), edit_spec.get("placeholder_color", [])) 		and _color_close(picker_edit.get_theme_color("caret_color"), edit_spec.get("caret_color", []))
	for kind: String in ["normal", "focus"]:
		var spec: Dictionary = edit_spec.get(kind, {}) as Dictionary
		var st: StyleBox = picker_edit.get_theme_stylebox(kind)
		var full: Dictionary = {
			"bg": spec.get("bg", []), "border": spec.get("border", []),
			"border_width": edit_spec.get("border_width", -1), "cut": edit_spec.get("cut", -1),
		}
		picker_ok = picker_ok and _chamfer_matches(st, full) 			and is_equal_approx(st.content_margin_left, float(edit_spec.get("pad_x", -1.0))) 			and is_equal_approx(st.content_margin_top, float(edit_spec.get("pad_y", -1.0)))
	_check("皮肤金标：存档槽位选择遮罩/标题/提示 + 槽位与取消按钮/存档名输入框切角淡玻璃", picker_ok)
	picker_title.free()
	picker_hint.free()
	picker_button.free()
	picker_edit.free()

## 延后批次画面（暂停菜单 / 结算页 / 悔棋按钮）的样式金标对拍（2026-12-27 第 6 步）。
func _test_delayed_screen_skin_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("延后批次画面皮肤金标可读", raw is Dictionary)
	if not (raw is Dictionary):
		return
	var g: Dictionary = raw as Dictionary
	var pg: Dictionary = g.get("pause_menu", {}) as Dictionary
	var pause_title: Label = Label.new()
	BattleStyleClass.apply_pause_title(pause_title)
	var pause_ok: bool = _color_close(BattleStyleClass.PAUSE_DIM_COLOR, pg.get("dim", [])) 		and _color_close(BattleStyleClass.PAUSE_TOAST_MODULATE_HIDDEN, pg.get("toast_hidden", [])) 		and _color_close(BattleStyleClass.PAUSE_TOAST_MODULATE_VISIBLE, pg.get("toast_visible", [])) 		and pause_title.get_theme_font_size("font_size") == int(pg.get("title_font_size", -1))
	var pi_spec: Dictionary = pg.get("item", {}) as Dictionary
	var pause_item: Button = Button.new()
	BattleStyleClass.apply_pause_menu_item(pause_item)
	pause_ok = pause_ok and pause_item.get_theme_stylebox("focus") == pause_item.get_theme_stylebox("normal") 		and _color_close(BattleStyleClass.PAUSE_ITEM_TEXT_COLOR, pi_spec.get("color", [])) 		and BattleStyleClass.PAUSE_ITEM_FONT_SIZE == int(pi_spec.get("font_size", -1))
	for kind: String in ["normal", "hover", "pressed", "disabled"]:
		var spec: Dictionary = pi_spec.get(kind, {}) as Dictionary
		var st: StyleBox = pause_item.get_theme_stylebox(kind)
		var full: Dictionary = {
			"bg": spec.get("bg", []), "border": spec.get("border", []),
			"border_width": pi_spec.get("border_width", -1), "cut": pi_spec.get("cut", -1),
		}
		pause_ok = pause_ok and _chamfer_matches(st, full) 			and is_equal_approx(st.content_margin_left, float(pi_spec.get("pad_x", -1.0))) 			and is_equal_approx(st.content_margin_top, float(pi_spec.get("pad_y", -1.0)))
	_check("皮肤金标：暂停菜单遮罩/标题字号/提示透明度 + 菜单项切角淡玻璃四态", pause_ok)
	pause_title.free()
	pause_item.free()

	var rg: Dictionary = g.get("battle_result", {}) as Dictionary
	var result_title: Label = Label.new()
	BattleStyleClass.apply_result_title(result_title)
	var result_score: Label = Label.new()
	BattleStyleClass.apply_result_score(result_score)
	var result_tier: Label = Label.new()
	BattleStyleClass.apply_result_tier(result_tier)
	var rpanel: StyleBoxTexture = BattleStyleClass.result_panel_style() as StyleBoxTexture
	var rpanel_tex: Texture2D = rpanel.texture if rpanel != null else null
	var rmargins: Dictionary = rg.get("margins", {}) as Dictionary
	var result_ok: bool = result_title.get_theme_font_size("font_size") == int(rg.get("title_font_size", -1)) 		and result_score.get_theme_font_size("font_size") == int(rg.get("score_font_size", -1)) 		and result_tier.get_theme_font_size("font_size") == int(rg.get("tier_font_size", -1)) 		and _color_close(result_title.get_theme_color("font_color"), rg.get("title_color", [])) 		and _color_close(result_score.get_theme_color("font_color"), rg.get("score_color", [])) 		and _color_close(result_tier.get_theme_color("font_color"), rg.get("tier_color", [])) 		and rpanel != null and rpanel_tex != null 		and rpanel_tex.resource_path == str(rg.get("panel_texture", "")) 		and is_equal_approx(rpanel.content_margin_left, float(rmargins.get("left", -1.0))) 		and is_equal_approx(rpanel.content_margin_top, float(rmargins.get("top", -1.0))) 		and is_equal_approx(rpanel.content_margin_right, float(rmargins.get("right", -1.0))) 		and is_equal_approx(rpanel.content_margin_bottom, float(rmargins.get("bottom", -1.0))) 		and BattleStyleClass.result_card_size().is_equal_approx(Vector2(float((rg.get("card_size", [0, 0]) as Array)[0]), float((rg.get("card_size", [0, 0]) as Array)[1])))
	var rb_spec: Dictionary = rg.get("button", {}) as Dictionary
	for role: String in ["secondary", "primary"]:
		var spec: Dictionary = rb_spec.get(role, {}) as Dictionary
		var btn: Button = Button.new()
		BattleStyleClass.apply_result_button(btn, role == "primary")
		var btn_ok: bool = btn.get_theme_font_size("font_size") == int(rb_spec.get("font_size", -1)) 			and _color_close(btn.get_theme_color("font_color"), spec.get("text", [])) 			and btn.get_theme_stylebox("focus") == btn.get_theme_stylebox("normal")
		var pairs: Array = [["normal", spec.get("bg", [])], ["hover", spec.get("hover_bg", [])], ["pressed", spec.get("pressed_bg", [])]]
		for pair: Array in pairs:
			var st: StyleBox = btn.get_theme_stylebox(str(pair[0]))
			var full: Dictionary = {
				"bg": pair[1], "border": spec.get("border", []),
				"border_width": rb_spec.get("border_width", -1), "cut": rb_spec.get("cut", -1),
			}
			btn_ok = btn_ok and _chamfer_matches(st, full) 				and is_equal_approx(st.content_margin_left, float(rb_spec.get("pad_x", -1.0))) 				and is_equal_approx(st.content_margin_top, float(rb_spec.get("pad_y", -1.0)))
		result_ok = result_ok and btn_ok
		btn.free()
	_check("皮肤金标：结算页装饰底板/标题成绩评价字色字号/主次切角按钮三态", result_ok)
	result_title.free()
	result_score.free()
	result_tier.free()
	var ug: Dictionary = g.get("undo_button", {}) as Dictionary
	_check("皮肤金标：悔棋按钮可用/置灰 modulate",
		_color_close(BattleStyleClass.UNDO_AVAILABLE_MODULATE, ug.get("available_modulate", []))
		and _color_close(BattleStyleClass.UNDO_UNAVAILABLE_MODULATE, ug.get("unavailable_modulate", [])))


## 信息面板文字色来源守卫（2026-12-27 第 5 批·INFO 浅底化：不再套用局外 UiStyleClass.TEXT_*）。
func _test_info_text_skin_extraction() -> void:
	var info_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/info_panel.gd")
	_check("BattleInfoPanel 文字色经 BattleStyle 浅底深墨 token，不直接套用局外 UiStyleClass.TEXT_*",
		not info_src.contains("UiStyleClass.TEXT_MAIN") and not info_src.contains("UiStyleClass.TEXT_DIM")
		and info_src.contains("BattleStyleClass.INFO_TEXT_MAIN")
		and info_src.contains("BattleStyleClass.INFO_TEXT_DIM")
		and info_src.contains("BattleStyleClass.info_pill(")
		and not info_src.contains("UiStyleClass.pill("))
	var panel_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/character_skill_panel.gd")
	_check("BattleCharacterSkillPanel 文案不使用禁用分隔符「·」「|」与废话计数",
		not panel_src.contains("·") and not panel_src.contains("· ")
		and not panel_src.contains(" 个技能") and panel_src.contains("当前单位的角色技能") and panel_src.contains("AP %d，CD %d"))


## 延后批次画面（暂停菜单 / 结算页 / 悔棋按钮）的皮肤层解耦守卫。
func _test_delayed_screen_skin_extraction() -> void:
	var pause_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/pause_menu.gd")
	_check("BattlePauseMenu 不再直接写颜色 / 字号覆盖（皮肤层解耦）",
		not pause_src.contains("Color(") and not pause_src.contains("add_theme_font_size_override")
		and not pause_src.contains("add_theme_color_override"))
	_check("BattlePauseMenu 的遮罩/标题/提示透明度经 BattleStyle token 与工厂",
		pause_src.contains("BattleStyleClass.PAUSE_DIM_COLOR")
		and pause_src.contains("BattleStyleClass.apply_pause_title(")
		and pause_src.contains("BattleStyleClass.PAUSE_TOAST_MODULATE_HIDDEN")
		and pause_src.contains("BattleStyleClass.PAUSE_TOAST_MODULATE_VISIBLE")
		and pause_src.contains("BattleStyleClass.apply_pause_menu_item("))
	var result_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_result_layer.gd")
	_check("BattleResultLayer 不再直接写字号/字色覆盖（皮肤层解耦）",
		not result_src.contains("Color(") and not result_src.contains("add_theme_font_size_override")
		and not result_src.contains("add_theme_color_override"))
	_check("BattleResultLayer 的标题/成绩/评价字号经 BattleStyle 工厂",
		result_src.contains("BattleStyleClass.apply_result_title(")
		and result_src.contains("BattleStyleClass.apply_result_score(")
		and result_src.contains("BattleStyleClass.apply_result_tier(")
		and result_src.contains("BattleStyleClass.result_panel_style()")
		and result_src.contains("BattleStyleClass.apply_result_button("))
	var undo_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/undo_button.gd")
	_check("BattleUndoButton 不再直接写 modulate 颜色（皮肤层解耦）",
		not undo_src.contains("Color(") and not undo_src.contains("add_theme_color_override"))
	_check("BattleUndoButton 的可用/置灰 modulate 经 BattleStyle token",
		undo_src.contains("BattleStyleClass.UNDO_AVAILABLE_MODULATE")
		and undo_src.contains("BattleStyleClass.UNDO_UNAVAILABLE_MODULATE"))


## 剧本表现层（StoryView）与战斗内存档槽位选择（SaveSlotPicker）的皮肤层解耦守卫。
func _test_story_and_picker_skin_extraction() -> void:
	var story_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/story_view.gd")
	_check("StoryView 不再直接构造 StyleBoxFlat / 颜色 / 字号 / 字色覆盖（皮肤层解耦）",
		not story_src.contains("StyleBoxFlat.new()") and not story_src.contains("Color(")
		and not story_src.contains("add_theme_font_size_override")
		and not story_src.contains("add_theme_color_override"))
	_check("StoryView 的目标面板/完成按钮/标题卡/说话人/正文样式经 BattleStyle 工厂与 token",
		story_src.contains("BattleStyleClass.story_objective_panel_style()")
		and story_src.contains("BattleStyleClass.apply_story_objective_label(")
		and story_src.contains("BattleStyleClass.apply_story_objective_button(")
		and story_src.contains("BattleStyleClass.apply_story_speaker_label(")
		and story_src.contains("BattleStyleClass.apply_story_text_label(")
		and story_src.contains("BattleStyleClass.apply_story_title_label(")
		and story_src.contains("BattleStyleClass.story_title_card_style()")
		and story_src.contains("BattleStyleClass.STORY_TITLE_BACKDROP")
		and story_src.contains("BattleStyleClass.apply_story_skip_button("))
	var picker_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/save_slot_picker.gd")
	_check("SaveSlotPicker 不再直接写颜色 / 字号 / 字色覆盖（皮肤层解耦）",
		not picker_src.contains("Color(") and not picker_src.contains("add_theme_font_size_override")
		and not picker_src.contains("add_theme_color_override"))
	_check("SaveSlotPicker 的遮罩/标题/提示经 BattleStyle token 与工厂",
		picker_src.contains("BattleStyleClass.SAVE_PICKER_DIM")
		and picker_src.contains("BattleStyleClass.apply_save_picker_title(")
		and picker_src.contains("BattleStyleClass.apply_save_picker_hint(")
		and picker_src.contains("BattleStyleClass.apply_save_picker_button(")
		and picker_src.contains("BattleStyleClass.apply_save_picker_name_edit("))


## 自绘型 HUD 组件（行动轴 / 横幅 / 波次条 / 技能槽 / 顶栏量表）的样式金标对拍（2026-12-27 第 4 步）。
func _test_draw_widget_skin_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("绘制型组件皮肤金标可读", raw is Dictionary)
	if not (raw is Dictionary):
		return
	var g: Dictionary = raw as Dictionary
	var og: Dictionary = g.get("turn_order_bar", {}) as Dictionary
	var backdrop_1: StyleBox = BattleStyleClass.order_backdrop_style(1.0)
	var backdrop_half: StyleBox = BattleStyleClass.order_backdrop_style(0.5)
	var strip_1: StyleBox = BattleStyleClass.order_uid_strip_style(1.0)
	var strip_half: StyleBox = BattleStyleClass.order_uid_strip_style(0.5)
	var frame: StyleBox = BattleStyleClass.order_frame_style(BattleStyleClass.ORDER_CURRENT_BORDER, 3, false)
	var frame_filled: StyleBox = BattleStyleClass.order_frame_style(BattleStyleClass.ORDER_CURRENT_BORDER, 2, true)
	var backdrop_spec: Dictionary = {
		"bg": og.get("backdrop", []), "border": [0.0, 0.0, 0.0, 0.0], "border_width": 0.0,
		"cut": og.get("frame_cut", -1.0),
	}
	var strip_spec: Dictionary = {
		"bg": og.get("uid_strip_bg", []), "border": [0.0, 0.0, 0.0, 0.0], "border_width": 0.0,
		"cut": og.get("uid_strip_cut", -1.0),
	}
	var frame_spec: Dictionary = {
		"bg": [0.0, 0.0, 0.0, 0.0], "border": og.get("current_border", []), "border_width": 3.0,
		"cut": og.get("frame_cut", -1.0),
	}
	var filled_spec: Dictionary = {
		"bg": og.get("current_border", []), "border": og.get("current_border", []), "border_width": 2.0,
		"cut": og.get("frame_cut", -1.0),
	}
	var backdrop_a: float = float((og.get("backdrop", [0, 0, 0, -1]) as Array)[3])
	var strip_a: float = float((og.get("uid_strip_bg", [0, 0, 0, -1]) as Array)[3])
	var backdrop_half_spec: Dictionary = backdrop_spec.duplicate()
	var backdrop_half_bg: Array = (og.get("backdrop", []) as Array).duplicate()
	if backdrop_half_bg.size() == 4:
		backdrop_half_bg[3] = backdrop_a * 0.5
	backdrop_half_spec["bg"] = backdrop_half_bg
	var strip_half_spec: Dictionary = strip_spec.duplicate()
	var strip_half_bg: Array = (og.get("uid_strip_bg", []) as Array).duplicate()
	if strip_half_bg.size() == 4:
		strip_half_bg[3] = strip_a * 0.5
	strip_half_spec["bg"] = strip_half_bg
	_check("皮肤金标：行动轴切角玻璃底 / UID 条 / 画框（含 dim 乘算、切角、filled 语义）",
		_chamfer_matches(backdrop_1, backdrop_spec)
		and _chamfer_matches(backdrop_half, backdrop_half_spec)
		and absf(float(backdrop_half.get("bg_color").a) - backdrop_a * 0.5) < 0.0005
		and _chamfer_matches(strip_1, strip_spec)
		and _chamfer_matches(strip_half, strip_half_spec)
		and absf(float(strip_half.get("bg_color").a) - strip_a * 0.5) < 0.0005
		and _chamfer_matches(frame, frame_spec)
		and _chamfer_matches(frame_filled, filled_spec))
	_check("皮肤金标：行动轴阵营/当前/UID 色与头像 dim 透明",
		_color_close(BattleStyleClass.ORDER_ALLY_BORDER, og.get("ally_border", []))
		and _color_close(BattleStyleClass.ORDER_ENEMY_BORDER, og.get("enemy_border", []))
		and _color_close(BattleStyleClass.ORDER_CURRENT_BORDER, og.get("current_border", []))
		and _color_close(BattleStyleClass.ORDER_UID_COLOR, og.get("uid_color", []))
		and _color_close(BattleStyleClass.ORDER_UID_SHADOW, og.get("uid_shadow", []))
		and _color_close(BattleStyleClass.order_portrait_tint(0.42), [1.0, 1.0, 1.0, 0.42]))
	var bg: Dictionary = g.get("turn_banner", {}) as Dictionary
	_check("皮肤金标：回合/胜负横幅 6 色 + 霜枝翼饰与金标一致",
		_color_close(BattleStyleClass.BANNER_RESULT_VICTORY, bg.get("result_victory", []))
		and _color_close(BattleStyleClass.BANNER_RESULT_DEFEAT, bg.get("result_defeat", []))
		and _color_close(BattleStyleClass.BANNER_TEXT_COLOR, bg.get("text_color", []))
		and _color_close(BattleStyleClass.BANNER_BAND_COLOR, bg.get("band_color", []))
		and _color_close(BattleStyleClass.BANNER_EDGE_COLOR, bg.get("edge_color", []))
		and _color_close(BattleStyleClass.BANNER_EDGE_DIM_COLOR, bg.get("edge_dim", []))
		and str(BattleStyleClass.TURN_BANNER_WING_KEY) == str(bg.get("wing_key", ""))
		and BattleStyleClass.turn_banner_wing() != null
		and BattleStyleClass.turn_banner_wing().resource_path == str(bg.get("wing_texture", "")))
	var wg: Dictionary = g.get("wave_bar", {}) as Dictionary
	_check("皮肤金标：波次条右上切角 4 色 + 切角尺寸与金标一致",
		_color_close(BattleStyleClass.WAVE_BG_COLOR, wg.get("bg", []))
		and _color_close(BattleStyleClass.WAVE_BORDER_COLOR, wg.get("border", []))
		and _color_close(BattleStyleClass.WAVE_TITLE_COLOR, wg.get("title", []))
		and _color_close(BattleStyleClass.WAVE_SUB_COLOR, wg.get("sub", []))
		and is_equal_approx(BattleStyleClass.WAVE_CUT, float(wg.get("cut", -1.0))))
	var sg: Dictionary = g.get("skill_slot", {}) as Dictionary
	_check("皮肤金标：技能槽可用/置灰 modulate 与金标一致",
		_color_close(BattleStyleClass.SLOT_AVAILABLE_MODULATE, sg.get("available_modulate", []))
		and _color_close(BattleStyleClass.SLOT_UNAVAILABLE_MODULATE, sg.get("unavailable_modulate", [])))
	_check("皮肤金标：技能槽 armed 三角/锁定（breathe=0/1 端点）与金标一致",
		_color_close(BattleStyleClass.slot_armed_glow(0.0), sg.get("armed_glow_b0", []))
		and _color_close(BattleStyleClass.slot_armed_glow(1.0), sg.get("armed_glow_b1", []))
		and _color_close(BattleStyleClass.slot_armed_mid(0.0), sg.get("armed_mid_b0", []))
		and _color_close(BattleStyleClass.slot_armed_mid(1.0), sg.get("armed_mid_b1", []))
		and _color_close(BattleStyleClass.slot_armed_triangle(0.0), sg.get("armed_triangle_b0", []))
		and _color_close(BattleStyleClass.slot_armed_triangle(1.0), sg.get("armed_triangle_b1", []))
		and _color_close(BattleStyleClass.slot_lock_shadow(0.0), sg.get("lock_shadow_b0", []))
		and _color_close(BattleStyleClass.slot_lock_shadow(1.0), sg.get("lock_shadow_b1", []))
		and _color_close(BattleStyleClass.slot_lock_text(0.0), sg.get("lock_text_b0", []))
		and _color_close(BattleStyleClass.slot_lock_text(1.0), sg.get("lock_text_b1", [])))
	var vg: Dictionary = g.get("vitals_bars", {}) as Dictionary
	_check("皮肤金标：顶栏量表三条调色板/文字/描边与金标一致",
		_color_close(BattleStyleClass.VITALS_HP_PAL_A, vg.get("hp_pal_a", []))
		and _color_close(BattleStyleClass.VITALS_HP_PAL_B, vg.get("hp_pal_b", []))
		and _color_close(BattleStyleClass.VITALS_WILL_PAL_A, vg.get("will_pal_a", []))
		and _color_close(BattleStyleClass.VITALS_WILL_PAL_B, vg.get("will_pal_b", []))
		and _color_close(BattleStyleClass.VITALS_AMMO_PAL_A, vg.get("ammo_pal_a", []))
		and _color_close(BattleStyleClass.VITALS_AMMO_PAL_B, vg.get("ammo_pal_b", []))
		and _color_close(BattleStyleClass.VITALS_TEXT_COLOR, vg.get("text", []))
		and _color_close(BattleStyleClass.VITALS_TEXT_OUTLINE, vg.get("text_outline", []))
		and BattleStyleClass.vitals_plate_texture() != null
		and BattleStyleClass.vitals_plate_texture().resource_path == str(vg.get("plate_texture", "")))


## 自绘型 HUD 固定层组件（行动轴 / 回合横幅 / 波次条 / 技能槽 / 顶栏量表）的皮肤层解耦守卫。
func _test_draw_widget_skin_extraction() -> void:
	var order_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/turn_order_bar.gd")
	_check("TurnOrderBar 不再直接构造 StyleBoxFlat / 颜色（皮肤层解耦）",
		not order_src.contains("StyleBoxFlat.new()") and not order_src.contains("Color("))
	_check("TurnOrderBar 的底/UID 条/边框样式经 BattleStyle 工厂与 token",
		order_src.contains("BattleStyleClass.order_backdrop_style(")
		and order_src.contains("BattleStyleClass.order_uid_strip_style(")
		and order_src.contains("BattleStyleClass.order_frame_style(")
		and order_src.contains("BattleStyleClass.ORDER_ALLY_BORDER")
		and order_src.contains("BattleStyleClass.ORDER_ENEMY_BORDER")
		and order_src.contains("BattleStyleClass.ORDER_CURRENT_BORDER"))
	var banner_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/turn_banner.gd")
	_check("TurnBanner 不再直接写颜色（皮肤层解耦）", not banner_src.contains("Color("))
	_check("TurnBanner 的底/线/字色/胜负色经 BattleStyle token",
		banner_src.contains("BattleStyleClass.BANNER_BAND_COLOR")
		and banner_src.contains("BattleStyleClass.BANNER_EDGE_COLOR")
		and banner_src.contains("BattleStyleClass.BANNER_EDGE_DIM_COLOR")
		and banner_src.contains("BattleStyleClass.BANNER_TEXT_COLOR")
		and banner_src.contains("BattleStyleClass.BANNER_RESULT_VICTORY")
		and banner_src.contains("BattleStyleClass.BANNER_RESULT_DEFEAT"))
	var wave_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/wave_bar.gd")
	_check("WaveBar 不再直接写颜色（皮肤层解耦）", not wave_src.contains("Color("))
	_check("WaveBar 的底/边/标题/副文字色经 BattleStyle token",
		wave_src.contains("BattleStyleClass.WAVE_BG_COLOR")
		and wave_src.contains("BattleStyleClass.WAVE_BORDER_COLOR")
		and wave_src.contains("BattleStyleClass.WAVE_TITLE_COLOR")
		and wave_src.contains("BattleStyleClass.WAVE_SUB_COLOR"))
	var slot_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/skill_slot.gd")
	_check("SkillSlot 不再直接写颜色（皮肤层解耦）", not slot_src.contains("Color("))
	_check("SkillSlot 的可用/置灰与 armed 三角/锁定字色经 BattleStyle 工厂与 token",
		slot_src.contains("BattleStyleClass.SLOT_AVAILABLE_MODULATE")
		and slot_src.contains("BattleStyleClass.SLOT_UNAVAILABLE_MODULATE")
		and slot_src.contains("BattleStyleClass.slot_armed_glow(")
		and slot_src.contains("BattleStyleClass.slot_armed_mid(")
		and slot_src.contains("BattleStyleClass.slot_armed_triangle(")
		and slot_src.contains("BattleStyleClass.slot_lock_shadow(")
		and slot_src.contains("BattleStyleClass.slot_lock_text("))
	var vitals_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/vitals_bars.gd")
	_check("VitalsBars 不再直接写颜色（皮肤层解耦）", not vitals_src.contains("Color("))
	_check("VitalsBars 的三条调色板/文字/描边经 BattleStyle token（死的底/边常量已删）",
		vitals_src.contains("BattleStyleClass.VITALS_HP_PAL_A")
		and vitals_src.contains("BattleStyleClass.VITALS_HP_PAL_B")
		and vitals_src.contains("BattleStyleClass.VITALS_WILL_PAL_A")
		and vitals_src.contains("BattleStyleClass.VITALS_WILL_PAL_B")
		and vitals_src.contains("BattleStyleClass.VITALS_AMMO_PAL_A")
		and vitals_src.contains("BattleStyleClass.VITALS_AMMO_PAL_B")
		and vitals_src.contains("BattleStyleClass.VITALS_TEXT_COLOR")
		and vitals_src.contains("BattleStyleClass.VITALS_TEXT_OUTLINE")
		and vitals_src.contains("BattleStyleClass.vitals_plate_texture()"))


## 角色技能面板 / 信息面板的样式金标对拍（2026-12-27 第 3 步）。
func _test_component_skin_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	_check("组件皮肤金标可读（%s）" % SKIN_GOLDEN_PATH, raw is Dictionary)
	if not (raw is Dictionary):
		return
	var golden: Dictionary = raw as Dictionary
	var cg: Dictionary = golden.get("character_panel", {}) as Dictionary
	var cpanel_style: StyleBoxTexture = BattleStyleClass.character_panel_style() as StyleBoxTexture
	var cpanel_spec: Dictionary = cg.get("panel", {}) as Dictionary
	var cpanel_tex: Texture2D = cpanel_style.texture if cpanel_style != null else null
	_check("皮肤金标：角色技能面板底（九宫格装饰面板纹理/边距）",
		cpanel_style != null and cpanel_tex != null
		and cpanel_tex.resource_path == str(cpanel_spec.get("texture", ""))
		and cpanel_style.texture_margin_left == int(cpanel_spec.get("margin", -1))
		and cpanel_style.texture_margin_right == int(cpanel_spec.get("margin", -1))
		and cpanel_style.texture_margin_top == int(cpanel_spec.get("margin", -1))
		and cpanel_style.texture_margin_bottom == int(cpanel_spec.get("margin", -1)))
	var row_spec: Dictionary = cg.get("row", {}) as Dictionary
	var row_style: StyleBox = BattleStyleClass.character_row_style()
	_check("皮肤金标：角色技能行（右上切角 bg/边/切角/内边距）",
		_chamfer_matches(row_style, row_spec)
		and is_equal_approx(row_style.content_margin_left, float(row_spec.get("pad_x", -1.0)))
		and is_equal_approx(row_style.content_margin_top, float(row_spec.get("pad_y", -1.0))))
	var label_checks: Array = [
		["标题", "title", "apply_character_panel_title"],
		["提示", "hint", "apply_character_panel_hint"],
		["空状态", "empty", "apply_character_panel_empty"],
		["技能名", "name", "apply_skill_row_name"],
		["元信息", "meta", "apply_skill_row_meta"],
		["描述", "desc", "apply_skill_row_desc"],
	]
	for spec_pair: Array in label_checks:
		var label: Label = Label.new()
		match str(spec_pair[2]):
			"apply_character_panel_title":
				BattleStyleClass.apply_character_panel_title(label)
			"apply_character_panel_hint":
				BattleStyleClass.apply_character_panel_hint(label)
			"apply_character_panel_empty":
				BattleStyleClass.apply_character_panel_empty(label)
			"apply_skill_row_name":
				BattleStyleClass.apply_skill_row_name(label)
			"apply_skill_row_meta":
				BattleStyleClass.apply_skill_row_meta(label)
			"apply_skill_row_desc":
				BattleStyleClass.apply_skill_row_desc(label)
		_check("皮肤金标：角色面板%s字号/字色" % str(spec_pair[0]),
			_label_matches(label, cg.get(str(spec_pair[1]), {}) as Dictionary))
		label.free()
	_check("皮肤金标：技能行禁用透明度",
		_color_close(BattleStyleClass.SKILL_ROW_DISABLED_ICON_MODULATE, cg.get("disabled_icon_modulate", []))
		and _color_close(BattleStyleClass.SKILL_ROW_DISABLED_NAME_MODULATE, cg.get("disabled_name_modulate", [])))

	var ig: Dictionary = golden.get("info_panel", {}) as Dictionary
	var card_spec: Dictionary = ig.get("card", {}) as Dictionary
	var card_ok: bool = true
	for kind: StringName in [BattleStyleClass.INFO_CARD_BATTLE, BattleStyleClass.INFO_CARD_UNIT, BattleStyleClass.INFO_CARD_PREVIEW]:
		var want: Dictionary = card_spec.get(str(kind), {}) as Dictionary
		var st: StyleBoxTexture = BattleStyleClass.info_card_style(kind)
		var tex: Texture2D = st.texture if st != null else null
		if tex == null or tex.resource_path != str(want.get("texture", "")) \
				or st.texture_margin_left != int(want.get("margin", -1)) \
				or st.texture_margin_top != int(want.get("margin", -1)) \
				or not is_equal_approx(st.content_margin_left, float(want.get("left", -1.0))) \
				or not is_equal_approx(st.content_margin_top, float(want.get("top", -1.0))) \
				or not is_equal_approx(st.content_margin_right, float(want.get("right", -1.0))) \
				or not is_equal_approx(st.content_margin_bottom, float(want.get("bottom", -1.0))):
			card_ok = false
	_check("皮肤金标：信息面板三张装饰卡片（battle/unit/preview 纹理 + 边距 + 内边距）", card_ok)
	_check("皮肤金标：信息面板色板（chip/accent/highlight/error/芯片）",
		_color_close(BattleStyleClass.INFO_CHIP_BG, ig.get("chip_bg", []))
		and _hex_close(BattleStyleClass.INFO_ACCENT_CURRENT, ig.get("accent_current", ""))
		and _hex_close(BattleStyleClass.INFO_ACCENT_TARGET, ig.get("accent_target", ""))
		and _hex_close(BattleStyleClass.INFO_HIGHLIGHT, ig.get("highlight", ""))
		and _hex_close(BattleStyleClass.INFO_ERROR, ig.get("error", ""))
		and _hex_close(BattleStyleClass.INFO_CHIP_HP, ig.get("chip_hp", ""))
		and _hex_close(BattleStyleClass.INFO_CHIP_WILL, ig.get("chip_will", ""))
		and _hex_close(BattleStyleClass.INFO_CHIP_AP, ig.get("chip_ap", ""))
		and _hex_close(BattleStyleClass.INFO_CHIP_EVADE, ig.get("chip_evade", ""))
		and _hex_close(BattleStyleClass.INFO_CHIP_ARMOR, ig.get("chip_armor", "")))
	var bi_spec: Dictionary = ig.get("battle_info", {}) as Dictionary
	_check("皮肤金标：战斗信息标题字号/字色",
		BattleStyleClass.INFO_BATTLE_INFO_FONT_SIZE == int(bi_spec.get("font_size", -1))
		and _color_close(BattleStyleClass.INFO_BATTLE_INFO_COLOR, bi_spec.get("color", [])))
	var header_spec: Dictionary = ig.get("header", {}) as Dictionary
	var header: Button = Button.new()
	BattleStyleClass.apply_info_header_button(header)
	_check("皮肤金标：可折叠标题按钮（字号/字色/透明底）",
		header.get_theme_font_size("font_size") == int(header_spec.get("font_size", -1))
		and _color_close(header.get_theme_color("font_color"), header_spec.get("color", []))
		and header.get_theme_stylebox("normal") is StyleBoxEmpty
		and header.get_theme_stylebox("hover") is StyleBoxEmpty)
	header.free()
	var hrow_header: StyleBox = BattleStyleClass.info_hediff_row_style(true)
	var hrow_normal: StyleBox = BattleStyleClass.info_hediff_row_style(false)
	var hspec_base: Dictionary = {
		"border": ig.get("hediff_border", []),
		"border_width": 1.0,
		"cut": ig.get("hediff_cut", -1),
	}
	var hh: Dictionary = hspec_base.duplicate()
	hh["bg"] = ig.get("hediff_header_bg", [])
	var hn: Dictionary = hspec_base.duplicate()
	hn["bg"] = ig.get("hediff_row_bg", [])
	_check("皮肤金标：Hediff 行右上切角样式（表头/正文 bg、边、切角、内边距）",
		_chamfer_matches(hrow_header, hh) and _chamfer_matches(hrow_normal, hn)
		and is_equal_approx(hrow_header.content_margin_left, float(ig.get("hediff_pad_x", -1.0)))
		and is_equal_approx(hrow_header.content_margin_top, float(ig.get("hediff_pad_y", -1.0))))
	_check("皮肤金标：Hediff 字色 + 公式字号",
		_color_close(BattleStyleClass.INFO_HEDIFF_HEADER_NAME_COLOR, ig.get("hediff_header_name_color", []))
		and _color_close(BattleStyleClass.INFO_HEDIFF_DURATION_COLOR, ig.get("hediff_duration_color", []))
		and BattleStyleClass.INFO_FORMULA_FONT_SIZE == int(ig.get("formula_font_size", -1)))
	var formula: RichTextLabel = RichTextLabel.new()
	BattleStyleClass.apply_info_formula(formula)
	_check("皮肤金标：公式 RichTextLabel normal_font_size",
		formula.get_theme_font_size("normal_font_size") == int(ig.get("formula_font_size", -1)))
	formula.free()
	var bb: Dictionary = ig.get("bb", {}) as Dictionary
	_check("皮肤金标：公式 BBCode 颜色串逐字一致",
		BattleStyleClass.INFO_BB_HIT == str(bb.get("hit", "")) and BattleStyleClass.INFO_BB_RANGE == str(bb.get("range", ""))
		and BattleStyleClass.INFO_BB_EVADE == str(bb.get("evade", "")) and BattleStyleClass.INFO_BB_DAMAGE == str(bb.get("damage", ""))
		and BattleStyleClass.INFO_BB_EQ == str(bb.get("eq", "")))


func _label_matches(label: Label, spec: Dictionary) -> bool:
	return label.get_theme_font_size("font_size") == int(spec.get("font_size", -1)) \
		and _color_close(label.get_theme_color("font_color"), spec.get("color", []))


func _parse_color(raw: Variant) -> Color:
	if raw is Array and (raw as Array).size() >= 3:
		var arr: Array = raw as Array
		var a: float = float(arr[3]) if arr.size() == 4 else 1.0
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), a)
	if raw is String:
		return Color(str(raw))
	return Color.BLACK


func _hex_close(color: Color, raw: Variant) -> bool:
	if not (raw is String) or str(raw).is_empty():
		return false
	return color.is_equal_approx(Color(str(raw)))


## HUD 固定层其余组件（CharacterSkillPanel / InfoPanel）的皮肤层解耦守卫。
func _test_hud_component_skin_extraction() -> void:
	var panel_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/character_skill_panel.gd")
	_check("CharacterSkillPanel 不再直接构造 StyleBoxFlat / 颜色 / 字号 / 字色（皮肤层解耦）",
		not panel_src.contains("StyleBoxFlat.new()") and not panel_src.contains("Color(")
		and not panel_src.contains("add_theme_font_size_override") and not panel_src.contains("add_theme_color_override"))
	_check("CharacterSkillPanel 的样式全部经 BattleStyle 工厂",
		panel_src.contains("BattleStyleClass.character_panel_style()")
		and panel_src.contains("BattleStyleClass.character_row_style()")
		and panel_src.contains("BattleStyleClass.apply_character_panel_title(")
		and panel_src.contains("BattleStyleClass.apply_character_panel_hint(")
		and panel_src.contains("BattleStyleClass.apply_character_panel_empty(")
		and panel_src.contains("BattleStyleClass.apply_skill_row_name(")
		and panel_src.contains("BattleStyleClass.apply_skill_row_meta(")
		and panel_src.contains("BattleStyleClass.apply_skill_row_desc("))
	var info_src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/info_panel.gd")
	_check("InfoPanel 不再直接构造 StyleBoxFlat / 颜色 / 字号 / 字色（皮肤层解耦）",
		not info_src.contains("StyleBoxFlat.new()") and not info_src.contains("Color(")
		and not info_src.contains("add_theme_font_size_override") and not info_src.contains("add_theme_color_override"))
	_check("InfoPanel 的卡片/标题按钮/状态行/公式样式全部经 BattleStyle 工厂",
		info_src.contains("BattleStyleClass.info_card_style(")
		and info_src.contains("BattleStyleClass.apply_info_header_button(")
		and info_src.contains("BattleStyleClass.info_hediff_row_style(")
		and info_src.contains("BattleStyleClass.apply_info_formula("))


func _chamfer_matches(style: StyleBox, spec: Dictionary) -> bool:
	if style == null or style.get_script() == null:
		return false
	if str(style.get_script().resource_path) != "res://scripts/ui/chamfer_style_box.gd":
		return false
	return _color_close(style.get("bg_color"), spec.get("bg", [])) \
		and _color_close(style.get("border_color"), spec.get("border", [])) \
		and is_equal_approx(float(style.get("border_width")), float(spec.get("border_width", -1.0))) \
		and is_equal_approx(float(style.get("cut_size")), float(spec.get("cut", -1.0)))


## 2026-12-27 第 10 批：HUD 次级面板/按钮切角底板（INFO 药丸/状态行、技能槽、悔棋、角色行图标按钮）金标对拍。
func _test_chamfer_controls_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_GOLDEN_PATH))
	if not (raw is Dictionary):
		_check("切角底板金标可读", false)
		return
	var golden: Dictionary = raw as Dictionary
	var ig: Dictionary = golden.get("info_panel", {}) as Dictionary
	var cc: Dictionary = golden.get("chamfer", {}) as Dictionary
	var slot_spec: Dictionary = cc.get("slot", {}) as Dictionary
	var row_icon_spec: Dictionary = cc.get("row_icon", {}) as Dictionary
	var slot: Button = Button.new()
	BattleStyleClass.apply_hud_slot_button(slot)
	var slot_n: StyleBox = slot.get_theme_stylebox("normal")
	var slot_h: StyleBox = slot.get_theme_stylebox("hover")
	var slot_p: StyleBox = slot.get_theme_stylebox("pressed")
	var slot_h_spec: Dictionary = slot_spec.duplicate()
	slot_h_spec["bg"] = slot_spec.get("hover_bg", [])
	var slot_p_spec: Dictionary = slot_spec.duplicate()
	slot_p_spec["bg"] = slot_spec.get("pressed_bg", [])
	var undo: Button = Button.new()
	BattleStyleClass.apply_hud_slot_button(undo)
	var undo_n: StyleBox = undo.get_theme_stylebox("normal")
	var row_btn: Button = Button.new()
	BattleStyleClass.apply_skill_row_button(row_btn)
	var row_h_spec: Dictionary = row_icon_spec.duplicate()
	row_h_spec["bg"] = row_icon_spec.get("hover_bg", [])
	var pill: PanelContainer = BattleStyleClass.info_pill("HP 1/1", BattleStyleClass.INFO_CHIP_BG, BattleStyleClass.INFO_CHIP_HP)
	var pill_style: StyleBox = pill.get_theme_stylebox("panel")
	var hp_c: Color = BattleStyleClass.INFO_CHIP_HP
	var chip_spec: Dictionary = {
		"bg": ig.get("chip_bg", []),
		"border": [hp_c.r, hp_c.g, hp_c.b, hp_c.a],
		"border_width": ig.get("chip_border_width", -1.0),
		"cut": ig.get("chip_cut", -1.0),
	}
	var hediff_style: StyleBox = BattleStyleClass.info_hediff_row_style(false)
	var hediff_spec: Dictionary = {
		"bg": ig.get("hediff_row_bg", []),
		"border": ig.get("hediff_border", []),
		"border_width": 1.0,
		"cut": ig.get("hediff_cut", -1.0),
	}
	_check("HUD 次级面板切角底板：技能槽/悔棋三态 + 角色行图标按钮 + INFO 药丸/Hediff 行（右上切角，非圆角）",
		_chamfer_matches(slot_n, slot_spec) and _chamfer_matches(slot_h, slot_h_spec)
		and _chamfer_matches(slot_p, slot_p_spec)
		and _chamfer_matches(undo_n, slot_spec)
		and _chamfer_matches(row_btn.get_theme_stylebox("normal"), row_icon_spec)
		and _chamfer_matches(row_btn.get_theme_stylebox("hover"), row_h_spec)
		and _chamfer_matches(pill_style, chip_spec)
		and is_equal_approx(pill_style.content_margin_left, float(ig.get("chip_pad_x", -1.0)))
		and is_equal_approx(pill_style.content_margin_top, float(ig.get("chip_pad_y", -1.0)))
		and _chamfer_matches(hediff_style, hediff_spec))
	slot.free()
	undo.free()
	row_btn.free()
	pill.free()


func _style_matches(style: StyleBoxFlat, spec: Dictionary) -> bool:
	if style == null or not _color_close(style.bg_color, spec.get("bg", [])):
		return false
	if spec.has("border") and not _color_close(style.border_color, spec.get("border", [])):
		return false
	return int(style.border_width_left) == int(spec.get("border_width", -1)) \
		and int(style.border_width_top) == int(spec.get("border_width", -1)) \
		and int(style.corner_radius_top_left) == int(spec.get("radius", -1)) \
		and int(style.corner_radius_bottom_right) == int(spec.get("radius", -1))


func _color_close(color: Color, raw: Variant) -> bool:
	if not (raw is Array):
		return false
	var arr: Array = raw as Array
	if arr.size() != 3 and arr.size() != 4:
		return false
	var alpha: float = float(arr[3]) if arr.size() == 4 else 1.0
	return absf(color.r - float(arr[0])) < 0.0005 and absf(color.g - float(arr[1])) < 0.0005 \
		and absf(color.b - float(arr[2])) < 0.0005 and absf(color.a - alpha) < 0.0005

## HUD 固定层皮肤层解耦（2026-12-27 第 2 步）：BattleHud 不再自己写颜色/字号/StyleBoxFlat，
## 全走 BattleStyle 的 HUD 样式工厂（换皮时只改皮肤层，不动 BattleHud 结构/行为）。
func _test_hud_skin_extraction() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_hud.gd")
	_check("BattleHud 不再直接构造 StyleBoxFlat / 颜色 / 字号 / 字色（皮肤层解耦）",
		not src.contains("StyleBoxFlat.new()") and not src.contains("Color(")
		and not src.contains("add_theme_font_size_override") and not src.contains("add_theme_color_override"))
	_check("BattleHud 的 HUD 样式全部经 BattleStyle 工厂（toast / toggle / round label / cover / strip）",
		src.contains("BattleStyleClass.apply_hud_toast(") and src.contains("BattleStyleClass.apply_hud_toggle(")
		and src.contains("BattleStyleClass.apply_hud_round_label(")
		and src.contains("BattleStyleClass.apply_hud_cover_button(")
		and src.contains("BattleStyleClass.hud_skill_strip_style()"))


## 改前改后对拍：语义 → 路径/贴图/九宫格与解耦前采集的金标逐项一致。
func _test_golden_parity() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN_PATH))
	_check("战斗 UI 素材解析金标可读（%s）" % GOLDEN_PATH, raw is Dictionary)
	if not (raw is Dictionary):
		return
	var golden: Dictionary = raw as Dictionary
	var paths: Dictionary = golden.get("paths", {}) as Dictionary
	_check("金标覆盖 35 项语义→路径（实际 %d）" % paths.size(), paths.size() == 35)
	var resolved: Dictionary = _resolved_paths()
	var mismatches: Array[String] = []
	for semantic: String in paths.keys():
		var want: String = str(paths[semantic])
		var got: String = str(resolved.get(semantic, "<missing>"))
		if got != want:
			mismatches.append("%s: %s != %s" % [semantic, got, want])
	_check("改前改后对拍：语义→路径逐项一致（不一致 %s）" % str(mismatches), mismatches.is_empty())
	var tex_bad: Array[String] = []
	for semantic: String in paths.keys():
		var tex: Texture2D = _texture_for_semantic(semantic)
		if tex == null or tex.resource_path != str(paths[semantic]):
			tex_bad.append(semantic)
	_check("改前改后对拍：每个语义取到的贴图资源路径一致（不一致 %s）" % str(tex_bad), tex_bad.is_empty())
	var slice_want: Dictionary = (golden.get("slice", {}) as Dictionary).get("chat_frame", {}) as Dictionary
	var slice_got: Dictionary = BattleStyleClass.chat_frame_slice()
	var slice_ok: bool = true
	for side: String in ["left", "top", "right", "bottom"]:
		if float(slice_got.get(side, -1.0)) != float(slice_want.get(side, -2.0)):
			slice_ok = false
	_check("改前改后对拍：对话底板九宫格边距一致（68px）", slice_ok)


func _resolved_paths() -> Dictionary:
	var out: Dictionary = {}
	for rank: String in ["Normal", "Elite", "Inscribed", "BOSS"]:
		out["hp_bar." + rank] = _texture_path(BattleStyleClass.hp_bar_frame(rank))
	out["hp_bar.plate"] = _texture_path(BattleStyleClass.hp_bar_plate())
	out["armor"] = _texture_path(BattleStyleClass.armor_icon())
	out["undo"] = _texture_path(BattleStyleClass.undo_icon())
	out["aim.enemy"] = BattleStyleClass.aim_path(true)
	out["aim.player"] = BattleStyleClass.aim_path(false)
	out["chat_frame"] = _texture_path(BattleStyleClass.chat_frame_texture())
	out["story_avatar_frame"] = _texture_path(BattleStyleClass.story_avatar_frame_texture())
	for role: String in ["shield", "strike", "support"]:
		out["avatar_frame." + role] = BattleStyleClass.avatar_frame_path(role)
	for file: String in SKILL_ICON_FILES:
		var base: String = file.get_basename()
		out["skill." + base] = BattleStyleClass.skill_icon_path(file)
	for file: String in STATUS_ICON_FILES:
		var base: String = file.get_basename()
		out["status." + base] = BattleStyleClass.status_icon_path(file)
	for icon: String in INTENT_ICONS:
		out["intent." + icon] = BattleStyleClass.intent_icon_path(StringName(icon))
	out["avatar.pic.Vodyanitsa-support"] = BattleStyleClass.avatar_pic_path("Vodyanitsa-support")
	out["avatar.circle.Vodyanitsa-support"] = BattleStyleClass.circle_avatar_path("Vodyanitsa-support")
	return out


func _texture_for_semantic(semantic: String) -> Texture2D:
	if semantic.begins_with("hp_bar."):
		var rank: String = semantic.trim_prefix("hp_bar.")
		if rank == "plate":
			return BattleStyleClass.hp_bar_plate()
		return BattleStyleClass.hp_bar_frame(rank)
	if semantic == "armor":
		return BattleStyleClass.armor_icon()
	if semantic == "undo":
		return BattleStyleClass.undo_icon()
	if semantic == "aim.enemy":
		return BattleStyleClass.aim_texture(true)
	if semantic == "aim.player":
		return BattleStyleClass.aim_texture(false)
	if semantic == "chat_frame":
		return BattleStyleClass.chat_frame_texture()
	if semantic == "story_avatar_frame":
		return BattleStyleClass.story_avatar_frame_texture()
	if semantic.begins_with("avatar_frame."):
		return load(BattleStyleClass.avatar_frame_path(semantic.trim_prefix("avatar_frame."))) as Texture2D
	if semantic.begins_with("skill."):
		return load(BattleStyleClass.skill_icon_path(semantic.trim_prefix("skill.") + ".png")) as Texture2D
	if semantic.begins_with("status."):
		return load(BattleStyleClass.status_icon_path(semantic.trim_prefix("status.") + ".png")) as Texture2D
	if semantic.begins_with("intent."):
		return BattleStyleClass.intent_icon(StringName(semantic.trim_prefix("intent.")))
	if semantic == "avatar.pic.Vodyanitsa-support":
		return load(BattleStyleClass.avatar_pic_path("Vodyanitsa-support")) as Texture2D
	if semantic == "avatar.circle.Vodyanitsa-support":
		return load(BattleStyleClass.circle_avatar_path("Vodyanitsa-support")) as Texture2D
	return null


func _texture_path(tex: Texture2D) -> String:
	return "" if tex == null else tex.resource_path


## 递归列 .gd 文件（排序稳定）。
func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if dir.current_is_dir():
			if not entry.begins_with("."):
				out.append_array(_gd_files(dir_path + "/" + entry))
		elif entry.ends_with(".gd"):
			out.append(dir_path + "/" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
