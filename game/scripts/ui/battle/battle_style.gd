extends RefCounted
## 战斗内 UI 素材的唯一取图入口（2026-12-27 战斗 UI 素材解耦）。
##
## 为什么单独一个文件：
##   - 战斗 UI 组件不再直接拼 res://assets/ui/... 路径；「语义 → 素材」映射只在这里；
##   - 素材本体仍由集中清单 data/ui/ui_asset_catalog.json 登记（唯一数据面），
##     这里只按 key 调 UiStyle.ui_texture / ui_asset_path（与局外页面同一口径）；
##   - 以后换战斗 UI 美术时只动清单（与将来的战斗皮肤层），不动战斗组件/逻辑代码。
## 依赖方向：ui/battle（表现）→ UiStyle（共享 UI 入口）→ data/ui 清单；
## 逻辑层 core/ 不再持有任何 UI 素材路径/贴图。
## 约定：不在词表里的语义返回空串/null（调用方按「缺失即不画/降级」，与旧口径一致）；
##       key 在词表里但清单缺项/文件丢失由 UiAssetCatalog push_error，不静默。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const ChamferStyleClass = preload("res://scripts/ui/chamfer_style_box.gd")

## 角色头像框（按单位定位 role）。
const AVATAR_FRAME_KEYS: Dictionary = {
	"shield": "button.avatar_frame_shield",
	"strike": "button.avatar_frame_strike",
	"support": "button.avatar_frame_support",
}
## 四档血条框（键必须与 LevelContract.VALID_RANKS / UnitState.rank 实际值一致：Normal / Elite / Inscribed / BOSS）。
const HP_BAR_FRAME_KEYS: Dictionary = {
	"Normal": "button.HPBar",
	"Elite": "button.HPBar_Elite",
	"Inscribed": "button.HPBar_Inscribe",
	"BOSS": "button.HPBar_Boss",
}
const HP_BAR_PLATE_KEY: String = "button.HPBar"
const ARMOR_ICON_KEY: String = "button.armor"
const UNDO_ICON_KEY: String = "button.undo"
## 准星：敌方开火用 enemy_aim；我方开火/监视用 overwatch（同时是技能图标）。
const ENEMY_AIM_KEY: String = "button.enemy_aim"
const PLAYER_AIM_KEY: String = "button.overwatch"
## 2026-12-27 第 14 批台词框换新：晨雪玻璃新底板（旧 button.chat_frame 保留在清单中备用）
const CHAT_FRAME_KEY: String = "dialogue.chat_frame"
const STORY_AVATAR_FRAME_KEY: String = "button.avatar_frame_inscene"
## 11 个通用技能图标：技能栏条目的图标文件基名 → 清单 key（不自造第二套命名）。
const SKILL_ICON_KEYS: Dictionary = {
	"move": "button.move",
	"open_door": "button.open_door",
	"overwatch": "button.overwatch",
	"main_weapon_fire": "button.main_weapon_fire",
	"sub_weapon_fire": "button.sub_weapon_fire",
	"melee_fire": "button.melee_fire",
	"squatdown": "button.squatdown",
	"wait": "button.wait",
	"emergent_medical": "button.emergent_medical",
	"reload": "button.reload",
	"endturn": "button.endturn",
}
## 状态图标（单位右上角/身上的指示器）。
const STATUS_ICON_KEYS: Dictionary = {
	"pawnisdead.png": "button.pawnisdead",
	"pawnisdown.png": "button.pawnisdown",
	"pawnisfleeing.png": "button.pawnisfleeing",
	"stun.png": "button.stun",
}
## 敌人意图图标（语义名由 core EnemyIntent.ICONS 定义：move / shoot / wait / other）。
const INTENT_ICON_KEYS: Dictionary = {
	"move": "button.enemy_intent_move",
	"shoot": "button.enemy_intent_shoot",
	"wait": "button.enemy_intent_wait",
	"other": "button.enemy_intent_other",
}
## 角色头像内容素材的目录约定（内容美术，不逐个登记进 UI 清单；归属见 asset_ownership.json）。
const AVATAR_PIC_DIR: String = "res://assets/ui/avatar/avatar_pic/"
const AVATAR_CIRCLE_DIR: String = "res://assets/ui/avatar/avatar_circle/"
## B5 家具 HD 的 item→视图映射（唯一取路径入口；MapView 不再直接拼 res://assets/ui/）。
## 椅子/餐椅/书架/床地图自带 _back/_side/_front（N/E/S）；单视图家具默认 S；tableshort_back→N；
## 全量对象/母版/尺寸见 tools/map_assets/b5_manifest.json；旧 32 切片保留作回退。
const FURNITURE_HD_VIEWS: Dictionary = {
	"furniture:armchair_back": "armchair_N", "furniture:armchair_side": "armchair_E", "furniture:armchair_front": "armchair_S",
	"furniture:diningchair_back": "diningchair_N", "furniture:diningchair_side": "diningchair_E", "furniture:diningchair_front": "diningchair_S",
	"furniture:shelf_back": "shelf_N", "furniture:shelf_side": "shelf_E", "furniture:shelf_front": "shelf_S",
	"furniture:bed_back": "bed_N", "furniture:bed_side": "bed_E", "furniture:bed_front": "bed_S",
	"furniture:tableshort_back": "tableshort_N",
	"furniture:crate_a": "crate_a_S", "furniture:crate_b": "crate_b_S", "furniture:barrel_a": "barrel_a_S",
	"furniture:atwood_candles": "atwood_candles_S", "furniture:african_violet": "african_violet_S",
	"furniture:water_plant": "water_plant_S", "furniture:house_plant": "house_plant_S",
	"furniture:canister_a": "canister_a_S", "furniture:target": "target_S",
	# B6 单格家具（2026-12-31）：地图 item 无方向，默认 S。
	"furniture:aquarium": "aquarium_S", "furniture:aquarium_basic": "aquarium_basic_S",
	"furniture:chesstable": "chesstable_S", "furniture:stool_side": "stool_side_S",
	# B7 多格家具（2026-12-31；doublebed 2×2 小样经用户批准后接入；统一画风 block 见 b7 记录）。
	# 椅子/床/电视/柜台有 _back/_side/_front；单视图多格（桶/货捆/箱）默认 S。
	"furniture:doublebed_back": "doublebed_N", "furniture:doublebed_side": "doublebed_E", "furniture:doublebed_front": "doublebed_S",
	"furniture:flatscreentelevision_back": "flatscreentelevision_N", "furniture:flatscreentelevision_side": "flatscreentelevision_E", "furniture:flatscreentelevision_front": "flatscreentelevision_S",
	"furniture:tablelong_back": "tablelong_N", "furniture:tablelong_side": "tablelong_E",
	"furniture:tablestovefueled_back": "tablestovefueled_N", "furniture:tablestovefueled_side": "tablestovefueled_E",
	"furniture:tablesmithingfueled_back": "tablesmithingfueled_N", "furniture:tablesmithingfueled_side": "tablesmithingfueled_E",
	"furniture:tablesculpting_back": "tablesculpting_N", "furniture:tablesculpting_side": "tablesculpting_E",
	"furniture:barrel_b": "barrel_b_S", "furniture:bundle_a": "bundle_a_S", "furniture:bundle_b": "bundle_b_S", "furniture:bundle_c": "bundle_c_S",
	"furniture:crate_c": "crate_c_S", "furniture:crate_d": "crate_d_S", "furniture:crate_e": "crate_e_S",
	"furniture:billiardstable": "billiardstable_S",
}
## 同 item 有多个 footprint 取向的多格家具：按地图 w/h 选 N/E/S（台球桌旧 r0 2×3 / r1 3×2）。
const FURNITURE_HD_FOOTPRINT_VIEWS: Dictionary = {
	"furniture:billiardstable": {"2x3": "billiardstable_S", "3x2": "billiardstable_E"},
}


## 地图 item → 家具 HD 运行贴图路径；无 HD 映射返回空串（MapView 回退旧 32 pieces）。
## w/h 仅用于 footprint 取向选择（台球桌 2×3 / 3×2）；不传时落默认映射。
static func furniture_hd_path(item: String, w: int = 0, h: int = 0) -> String:
	var key: String = ""
	var by_fp: Dictionary = FURNITURE_HD_FOOTPRINT_VIEWS.get(item, {})
	if not by_fp.is_empty() and w > 0 and h > 0:
		key = str(by_fp.get("%dx%d" % [w, h], ""))
	if key.is_empty():
		key = str(FURNITURE_HD_VIEWS.get(item, ""))
	if key.is_empty():
		return ""
	return "res://assets/ui/furniture_hd/%s.png" % key


## 本入口用到的全部清单 key（去重排序；守卫与文档用）。
static func catalog_keys() -> Array[String]:
	var raw: Array[String] = []
	for key: Variant in HP_BAR_FRAME_KEYS.values():
		raw.append(str(key))
	for key: Variant in AVATAR_FRAME_KEYS.values():
		raw.append(str(key))
	for key: Variant in SKILL_ICON_KEYS.values():
		raw.append(str(key))
	for key: Variant in STATUS_ICON_KEYS.values():
		raw.append(str(key))
	for key: Variant in INTENT_ICON_KEYS.values():
		raw.append(str(key))
	for key: String in [HP_BAR_PLATE_KEY, ARMOR_ICON_KEY, UNDO_ICON_KEY,
			ENEMY_AIM_KEY, PLAYER_AIM_KEY, CHAT_FRAME_KEY, STORY_AVATAR_FRAME_KEY,
			CHARACTER_PANEL_TEXTURE_KEY, INFO_CARD_TEXTURE_BATTLE_KEY,
			INFO_CARD_TEXTURE_UNIT_KEY, INFO_CARD_TEXTURE_PREVIEW_KEY, HUD_BUTTON_SKILL_KEY, HUD_BUTTON_INFO_KEY,
			HUD_BUTTON_COVER_KEY, HUD_SKILL_STRIP_KEY, TURN_BANNER_WING_KEY,
			STORY_OBJECTIVE_PANEL_KEY, STORY_TITLE_CARD_KEY, RESULT_PANEL_KEY, VITALS_PLATE_KEY, WAVE_BAR_KEY]:
		raw.append(key)
	raw.sort()
	var out: Array[String] = []
	for key: String in raw:
		if out.is_empty() or out[out.size() - 1] != key:
			out.append(key)
	return out


## ---- 头像 / 头像框 ----

static func avatar_frame_key(role: String) -> String:
	return str(AVATAR_FRAME_KEYS.get(role, ""))


static func avatar_frame_path(role: String) -> String:
	var key: String = avatar_frame_key(role)
	return "" if key.is_empty() else UiStyleClass.ui_asset_path(line_asset_key(key))


static func avatar_pic_path(avatar_name: String) -> String:
	return "" if avatar_name.is_empty() else AVATAR_PIC_DIR + avatar_name + ".png"


static func circle_avatar_path(avatar_key: String) -> String:
	return "" if avatar_key.is_empty() else AVATAR_CIRCLE_DIR + avatar_key + ".png"


## ---- 血条 / 护甲 / 悔棋 ----

static func hp_bar_frame_key(rank: String) -> String:
	return str(HP_BAR_FRAME_KEYS.get(rank, ""))


## 档位 → 血条贴图；未知位阶回退 Normal（与旧代码 .get(key, Normal) 同口径）。
static func hp_bar_frame(rank: String) -> Texture2D:
	var key: String = hp_bar_frame_key(rank)
	if key.is_empty():
		key = HP_BAR_PLATE_KEY
	return UiStyleClass.ui_texture(key)


static func hp_bar_plate() -> Texture2D:
	return UiStyleClass.ui_texture(HP_BAR_PLATE_KEY)


## BOSS 专属血条外框：key 由 data/ui/boss_bar_styles.json 逐 BOSS 指定（不进通用位阶词表）。
## 缺失/空 key 返回 null（调用方记录并降级，不静默）。
static func boss_bar_texture(key: String) -> Texture2D:
	if key.is_empty():
		return null
	return UiStyleClass.ui_texture(key)


static func armor_icon() -> Texture2D:
	return UiStyleClass.ui_texture(ARMOR_ICON_KEY)


static func undo_icon() -> Texture2D:
	return UiStyleClass.ui_texture(UNDO_ICON_KEY)


## ---- 准星 ----

static func aim_path(enemy: bool) -> String:
	return UiStyleClass.ui_asset_path(ENEMY_AIM_KEY if enemy else PLAYER_AIM_KEY)


static func aim_texture(enemy: bool) -> Texture2D:
	return UiStyleClass.ui_texture(ENEMY_AIM_KEY if enemy else PLAYER_AIM_KEY)


## ---- 对话 / 剧情 ----

static func chat_frame_texture() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(CHAT_FRAME_KEY))


static func chat_frame_slice() -> Dictionary:
	return UiStyleClass.ui_slice(line_asset_key(CHAT_FRAME_KEY))


static func story_avatar_frame_texture() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(STORY_AVATAR_FRAME_KEY))


## ---- 技能图标 / 状态图标 / 敌人意图 ----

static func skill_icon_path(icon_file: String) -> String:
	var key: String = str(SKILL_ICON_KEYS.get(icon_file.get_file().get_basename(), ""))
	if key.is_empty():
		push_error("BattleStyle: 未登记的通用技能图标：%s" % icon_file)
		return ""
	return UiStyleClass.ui_asset_path(key)


## 状态图标路径；不在词表里的文件返回空串（调用方按缺失处理，不在这里拼路径）。
static func status_icon_path(icon_file: String) -> String:
	var key: String = str(STATUS_ICON_KEYS.get(icon_file, ""))
	return "" if key.is_empty() else UiStyleClass.ui_asset_path(key)


static func intent_icon_key(icon: StringName) -> String:
	return str(INTENT_ICON_KEYS.get(String(icon), ""))


static func intent_icon_path(icon: StringName) -> String:
	var key: String = intent_icon_key(icon)
	return "" if key.is_empty() else UiStyleClass.ui_asset_path(key)


static func intent_icon(icon: StringName) -> Texture2D:
	var key: String = intent_icon_key(icon)
	return null if key.is_empty() else UiStyleClass.ui_texture(key)


## 2026-12-31：全屏 AI 日志（Vesna's Operation Room）素材统一入口（UI 脚本不得直接写 res://assets/ui/ 路径）。
const AI_LOG_BG_KEY: String = "panel.ai_log_background"
const AI_LOG_TITLE_FILL_KEY: String = "panel.ai_log_title_fill"

static func ai_log_background_texture() -> Texture2D:
	return UiStyleClass.ui_texture(AI_LOG_BG_KEY)


static func ai_log_title_fill_texture() -> Texture2D:
	return UiStyleClass.ui_texture(AI_LOG_TITLE_FILL_KEY)


## ---- 战斗 HUD 固定层样式（2026-12-27 皮肤层解耦：从 battle_hud.gd 原值提取，数值逐项保持一致）----
## 这里只放「外观」：颜色/字号/面板样式。位置、尺寸、行为与数据读取仍归各组件。
## 换皮时改这里（或按规范把 *_style() 换成 StyleBoxTexture / 清单 key），不动 BattleHud 的结构与刷新契约。

## 2026-12-27 第 5 批（大件·HUD 浅玻璃）：Toast 与 INFO 面板浅底化（规范 §4 token）。
const HUD_TOAST_BG: Color = Color(0.08, 0.17, 0.26, 0.82)
const HUD_TOAST_BORDER: Color = Color(0.72, 0.84, 0.93, 0.85)
const HUD_TOAST_CUT: float = 8.0
const HUD_TOAST_BORDER_WIDTH: float = 1.5
const HUD_TOAST_PAD_X: float = 18.0
const HUD_TOAST_PAD_Y: float = 8.0
const HUD_TOAST_FONT_SIZE: int = 17
const HUD_TOAST_TEXT: Color = Color(0.957, 0.984, 1.0)

## 2026-12-27 第 4 批（大件·HUD 浅玻璃）：条底/开关/面板按规范 §4 冰白玻璃 token 浅底化（深蓝墨文字）。
const HUD_SKILL_STRIP_BG: Color = Color(0.82, 0.93, 1.0, 0.50)
const HUD_SKILL_STRIP_RADIUS: int = 12

## 角色技能面板开关（原 alpha 0.88）与 INFO 开关（原 alpha 0.85）同款描边/圆角/字号，底色深浅不同。
const HUD_TOGGLE_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const HUD_INFO_TOGGLE_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const HUD_COVER_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const HUD_TOGGLE_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.86)
const HUD_TOGGLE_BORDER: Color = Color(0.76, 0.87, 0.95, 0.88)
const HUD_TOGGLE_RADIUS: int = 10
const HUD_TOGGLE_FONT_COLOR: Color = Color(0.957, 0.984, 1.0)
const HUD_TOGGLE_FONT_SIZE: int = 11

const HUD_ROUND_LABEL_FONT_SIZE: int = 13
const HUD_ROUND_LABEL_COLOR: Color = Color(0.86, 0.93, 0.99)
const HUD_COVER_FONT_SIZE: int = 14


static func _hud_flat(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	if border.a > 0.0 and border_width > 0:
		style.border_color = border
		style.set_border_width_all(border_width)
	if radius > 0:
		style.set_corner_radius_all(radius)
	return style


## 2026-12-27 第 10 批（次级面板去圆角化）：右上切角矩形（精确几何件，对齐局外页面 geo.sheet 的右上 45° 切角）。
## 淡玻璃填充 + 深蓝灰细边 + 内侧霜白细线；只切右上角。用于 HUD 次级面板/标签/按钮底板。
static func chamfer_style(bg: Color, border: Color, cut: float, pad_x: float, pad_y: float, border_width: float = 1.2) -> StyleBox:
	var style: StyleBox = ChamferStyleClass.new()
	style.set("bg_color", bg)
	style.set("border_color", border)
	style.set("border_width", border_width)
	style.set("cut_size", cut)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


## 顶部 Toast 面板底 + 文案样式（BattleHud.show_toast 的 toast_panel / toast_label）。
static func hud_toast_style() -> StyleBox:
	return chamfer_style(HUD_TOAST_BG, HUD_TOAST_BORDER, HUD_TOAST_CUT, HUD_TOAST_PAD_X, HUD_TOAST_PAD_Y, HUD_TOAST_BORDER_WIDTH)


static func apply_hud_toast(panel: PanelContainer, label: Label) -> void:
	panel.add_theme_stylebox_override("panel", hud_toast_style())
	label.add_theme_font_size_override("font_size", HUD_TOAST_FONT_SIZE)
	label.add_theme_color_override("font_color", HUD_TOAST_TEXT)


## 底部技能栏的长条黑底（SkillStripBackground）。
## 2026-12-27 第 9 批（大件·装饰条）：底部技能横条底改插件生成三段拉伸装饰条（用户亲自验收）。
const HUD_SKILL_STRIP_KEY: String = "button.hud_skill_strip"
const HUD_SKILL_STRIP_MARGIN_X: int = 0
const HUD_SKILL_STRIP_MARGIN_Y: int = 0


## 2026-12-27 深色玻璃：按角色线换色（三套深色渐变；默认 vodyanitsa=夜渊霜蓝；vesna=暗林苔绿；odette=暮紫星轨）。
## 素材与遮罩分线存放；当前三关均属 vodyanitsa，薇斯纳/奥黛塔线素材为储备，后续按 campaign.json 节点 line 直接切换。
const GLASS_DEFAULT_LINE: String = "vodyanitsa"
const GLASS_LINE_ORDER: Array[String] = ["vodyanitsa", "vesna", "odette"]
const GLASS_LINE_ASSETS: Dictionary = {
	"vodyanitsa": {
		"skill_key": "button.hud_skill_strip", "objective_key": "panel.story_objective",
		"skill_mask": "res://data/ui/glass_masks/hud_skill_strip_glassmask.png",
		"objective_mask": "res://data/ui/glass_masks/story_objective_panel_glassmask.png",
		"label": "夜渊霜蓝",
	},
	"vesna": {
		"skill_key": "button.hud_skill_strip.vesna", "objective_key": "panel.story_objective.vesna",
		"skill_mask": "res://data/ui/glass_masks/lines/vesna/hud_skill_strip_glassmask.png",
		"objective_mask": "res://data/ui/glass_masks/lines/vesna/story_objective_panel_glassmask.png",
		"label": "暗林苔绿",
	},
	"odette": {
		"skill_key": "button.hud_skill_strip.odette", "objective_key": "panel.story_objective.odette",
		"skill_mask": "res://data/ui/glass_masks/lines/odette/hud_skill_strip_glassmask.png",
		"objective_mask": "res://data/ui/glass_masks/lines/odette/story_objective_panel_glassmask.png",
		"label": "暮紫星轨",
	},
}
## 2026-12-27 第二轮（用户反馈）：内部填充改为更轻、更浅、透明度更高的烟玻璃；
## 降低 tint_strength / glass_floor / dimming，提高 tint 明度（三条线同步），配合补洞算法提升容错。
const GLASS_PALETTES: Dictionary = {
	"vodyanitsa": {
		"text": Color(0.957, 0.984, 1.0, 1.0), "text_secondary": Color(0.78, 0.847, 0.91, 1.0), "accent": Color(0.498, 0.831, 1.0, 1.0),
		"tint": Color(0.25, 0.42, 0.56, 1.0), "tint_strength": 0.32, "glass_floor": 0.18, "dimming": 0.02,
		"spec_strength": 0.50, "inner_glow": 0.025, "blur_px": 11.0,
		"slot_bg": Color(0.14, 0.26, 0.36, 0.55), "slot_hover": Color(0.19, 0.33, 0.44, 0.68),
		"slot_pressed": Color(0.09, 0.19, 0.28, 0.78), "slot_border": Color(0.76, 0.86, 0.94, 0.86),
		"btn_bg": Color(0.10, 0.21, 0.31, 0.66), "btn_hover": Color(0.16, 0.30, 0.42, 0.80),
		"btn_pressed": Color(0.06, 0.15, 0.23, 0.88), "btn_border": Color(0.80, 0.89, 0.96, 0.90),
		"btn_hover_border": Color(0.498, 0.831, 1.0, 0.95), "btn_pressed_border": Color(0.80, 0.89, 0.96, 0.98),
	},
	"vesna": {
		"text": Color(0.918, 0.961, 0.933, 1.0), "text_secondary": Color(0.749, 0.847, 0.784, 1.0), "accent": Color(0.435, 0.878, 0.69, 1.0),
		"tint": Color(0.24, 0.42, 0.34, 1.0), "tint_strength": 0.32, "glass_floor": 0.18, "dimming": 0.02,
		"spec_strength": 0.50, "inner_glow": 0.025, "blur_px": 11.0,
		"slot_bg": Color(0.13, 0.26, 0.20, 0.55), "slot_hover": Color(0.18, 0.33, 0.26, 0.68),
		"slot_pressed": Color(0.08, 0.18, 0.13, 0.78), "slot_border": Color(0.76, 0.87, 0.80, 0.86),
		"btn_bg": Color(0.09, 0.20, 0.15, 0.66), "btn_hover": Color(0.14, 0.29, 0.22, 0.80),
		"btn_pressed": Color(0.05, 0.14, 0.10, 0.88), "btn_border": Color(0.80, 0.89, 0.83, 0.90),
		"btn_hover_border": Color(0.435, 0.878, 0.69, 0.95), "btn_pressed_border": Color(0.80, 0.89, 0.83, 0.98),
	},
	"odette": {
		"text": Color(0.953, 0.937, 1.0, 1.0), "text_secondary": Color(0.824, 0.784, 0.941, 1.0), "accent": Color(0.78, 0.545, 1.0, 1.0),
		"tint": Color(0.36, 0.29, 0.50, 1.0), "tint_strength": 0.32, "glass_floor": 0.18, "dimming": 0.02,
		"spec_strength": 0.50, "inner_glow": 0.025, "blur_px": 11.0,
		"slot_bg": Color(0.20, 0.15, 0.31, 0.55), "slot_hover": Color(0.27, 0.21, 0.40, 0.68),
		"slot_pressed": Color(0.13, 0.10, 0.22, 0.78), "slot_border": Color(0.79, 0.73, 0.91, 0.86),
		"btn_bg": Color(0.16, 0.12, 0.26, 0.66), "btn_hover": Color(0.23, 0.18, 0.35, 0.80),
		"btn_pressed": Color(0.10, 0.075, 0.18, 0.88), "btn_border": Color(0.82, 0.77, 0.93, 0.90),
		"btn_hover_border": Color(0.78, 0.545, 1.0, 0.95), "btn_pressed_border": Color(0.82, 0.77, 0.93, 0.98),
	},
}
static var _glass_line: String = GLASS_DEFAULT_LINE


static func glass_line() -> String:
	return _glass_line


static func set_glass_line(line: String) -> void:
	_glass_line = line if GLASS_LINE_ASSETS.has(line) else GLASS_DEFAULT_LINE


static func glass_palette(line: String = "") -> Dictionary:
	var key: String = line if GLASS_PALETTES.has(line) else _glass_line
	return GLASS_PALETTES.get(key, GLASS_PALETTES[GLASS_DEFAULT_LINE]) as Dictionary


static func glass_line_asset(line: String, field: String) -> String:
	var key: String = line if GLASS_LINE_ASSETS.has(line) else _glass_line
	return str((GLASS_LINE_ASSETS.get(key, GLASS_LINE_ASSETS[GLASS_DEFAULT_LINE]) as Dictionary).get(field, ""))


static func skill_strip_key_for_line(line: String = "") -> String:
	return glass_line_asset(line, "skill_key")


static func objective_panel_key_for_line(line: String = "") -> String:
	return glass_line_asset(line, "objective_key")


static func skill_strip_mask_path(line: String = "") -> String:
	return glass_line_asset(line, "skill_mask")


static func objective_panel_mask_path(line: String = "") -> String:
	return glass_line_asset(line, "objective_mask")


## 传给 BattleGlass 的深色覆盖参数（按当前线）。
static func glass_overrides(kind: String = "hud") -> Dictionary:
	var pal: Dictionary = glass_palette()
	var floor_value: float = float(pal.get("glass_floor", 0.18)) + (0.03 if kind == "card" else 0.0)
	return {
		"tint_color": pal.get("tint", Color(0.043, 0.11, 0.18, 1.0)),
		"tint_strength": float(pal.get("tint_strength", 0.60)),
		"glass_floor": floor_value,
		"dimming": float(pal.get("dimming", 0.14)),
		"spec_strength": float(pal.get("spec_strength", 0.55)),
		"inner_glow": float(pal.get("inner_glow", 0.045)),
		"blur_px": float(pal.get("blur_px", 10.0)),
	}


## 通用按线取素材 key（已迁移的 17 类素材均有 <base>.<line> 变体；默认线用基础 key）。
static func line_asset_key(base_key: String, line: String = "") -> String:
	var l: String = line if GLASS_LINE_ASSETS.has(line) else _glass_line
	if l == GLASS_DEFAULT_LINE:
		return base_key
	return base_key + "." + l


static func glass_text_color() -> Color:
	return glass_palette().get("text", Color(0.957, 0.984, 1.0, 1.0))


static func glass_text_secondary() -> Color:
	return glass_palette().get("text_secondary", Color(0.78, 0.847, 0.91, 1.0))


## 2026-12-27 动态大面板：透明花边框 + BattleGlass 动态模糊（固定尺寸用 mask；响应式/九宫格用 rect_mode 解析圆角）。
## 有独立遮罩的 4 类（与技能条/任务面板同法）；其余 4 类（INFO 三卡/台词框）由 shader 解析圆角遮罩，不绑固定 mask。
const DYNAMIC_GLASS_MASKS: Dictionary = {
	"button.panel_character_skill": "panel_character_skill_glassmask.png",
	"panel.battle_result": "battle_result_panel_glassmask.png",
	"panel.vitals_plate": "vitals_plate_glassmask.png",
	"panel.wave_bar": "wave_bar_glassmask.png",
}


static func dynamic_glass_border_texture(base_key: String) -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(base_key))


static func dynamic_glass_mask_path(base_key: String, line: String = "") -> String:
	var fname: String = str(DYNAMIC_GLASS_MASKS.get(base_key, ""))
	if fname.is_empty():
		return ""
	var l: String = line if GLASS_LINE_ASSETS.has(line) else _glass_line
	var prefix: String = "" if l == GLASS_DEFAULT_LINE else "lines/" + l + "/"
	return "res://data/ui/glass_masks/" + prefix + fname


static func dynamic_glass_mask_texture(base_key: String, line: String = "") -> Texture2D:
	var path: String = dynamic_glass_mask_path(base_key, line)
	if path.is_empty():
		return null
	return load(path) as Texture2D


static func dynamic_glass_textures(base_key: String, line: String = "") -> Array:
	return [dynamic_glass_border_texture(line_asset_key(base_key, line)), dynamic_glass_mask_texture(base_key, line)]


## 传给 BattleGlass 的动态面板覆盖参数：固定 mask 类直接用 glass_overrides；
## 响应式类（INFO 卡片/台词框）追加 rect_mode=1 解析圆角遮罩（inset/radius 可按组件覆盖）。
static func dynamic_glass_overrides(base_key: String, kind: String = "hud", extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = glass_overrides(kind)
	if not DYNAMIC_GLASS_MASKS.has(base_key):
		out["rect_mode"] = 1.0
		out["rect_inset_px"] = float(extra.get("rect_inset_px", 10.0))
		out["rect_radius_px"] = float(extra.get("rect_radius_px", 18.0))
	for k: Variant in extra.keys():
		out[str(k)] = extra[k]
	return out


static func hud_skill_strip_glass_textures(line: String = "") -> Array:
	return [UiStyleClass.ui_texture(skill_strip_key_for_line(line)), load(skill_strip_mask_path(line)) as Texture2D]


static func story_objective_panel_glass_textures(line: String = "") -> Array:
	return [UiStyleClass.ui_texture(objective_panel_key_for_line(line)), load(objective_panel_mask_path(line)) as Texture2D]


static func hud_skill_strip_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiStyleClass.ui_texture(skill_strip_key_for_line())
	style.texture_margin_left = HUD_SKILL_STRIP_MARGIN_X
	style.texture_margin_right = HUD_SKILL_STRIP_MARGIN_X
	style.texture_margin_top = HUD_SKILL_STRIP_MARGIN_Y
	style.texture_margin_bottom = HUD_SKILL_STRIP_MARGIN_Y
	return style


## ---- HUD 次级按钮（技能槽 / 悔棋 / 角色行图标按钮）：右上切角淡玻璃底板（2026-12-27 第 10 批）----
const HUD_SLOT_BG: Color = Color(0.86, 0.94, 1.0, 0.78)
const HUD_SLOT_HOVER_BG: Color = Color(0.93, 0.97, 1.0, 0.90)
const HUD_SLOT_PRESSED_BG: Color = Color(0.78, 0.90, 1.0, 0.92)
const HUD_SLOT_BORDER: Color = Color(0.17, 0.29, 0.39, 0.88)
const HUD_SLOT_CUT: float = 8.0
const SKILL_ROW_ICON_BG: Color = Color(0.86, 0.94, 1.0, 0.55)
const SKILL_ROW_ICON_HOVER_BG: Color = Color(0.93, 0.97, 1.0, 0.78)
const SKILL_ROW_ICON_PRESSED_BG: Color = Color(0.78, 0.90, 1.0, 0.85)
const SKILL_ROW_ICON_BORDER: Color = Color(0.17, 0.29, 0.39, 0.40)
const SKILL_ROW_ICON_CUT: float = 7.0


static func apply_hud_slot_button(button: Button) -> void:
	# 2026-12-27 深色玻璃：技能槽/悔棋等 slot 按钮跟随当前角色线深色 token（保持原切角几何与 4/4 内边距）。
	var pal: Dictionary = glass_palette()
	var bg: Color = pal.get("slot_bg", Color(0.075, 0.17, 0.26, 0.68))
	var hover: Color = pal.get("slot_hover", Color(0.12, 0.26, 0.38, 0.82))
	var pressed: Color = pal.get("slot_pressed", Color(0.04, 0.11, 0.18, 0.88))
	var border: Color = pal.get("slot_border", Color(0.62, 0.76, 0.88, 0.82))
	button.add_theme_stylebox_override("normal", chamfer_style(bg, border, HUD_SLOT_CUT, 4.0, 4.0, 1.2))
	button.add_theme_stylebox_override("hover", chamfer_style(hover, border, HUD_SLOT_CUT, 4.0, 4.0, 1.2))
	button.add_theme_stylebox_override("pressed", chamfer_style(pressed, border, HUD_SLOT_CUT, 4.0, 4.0, 1.2))
	button.add_theme_stylebox_override("disabled", chamfer_style(Color(bg.r, bg.g, bg.b, 0.42), Color(border.r, border.g, border.b, 0.55), HUD_SLOT_CUT, 4.0, 4.0, 1.0))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", glass_text_color())


static func apply_skill_row_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", chamfer_style(SKILL_ROW_ICON_BG, SKILL_ROW_ICON_BORDER, SKILL_ROW_ICON_CUT, 3.0, 3.0, 1.0))
	button.add_theme_stylebox_override("hover", chamfer_style(SKILL_ROW_ICON_HOVER_BG, SKILL_ROW_ICON_BORDER, SKILL_ROW_ICON_CUT, 3.0, 3.0, 1.0))
	button.add_theme_stylebox_override("pressed", chamfer_style(SKILL_ROW_ICON_PRESSED_BG, SKILL_ROW_ICON_BORDER, SKILL_ROW_ICON_CUT, 3.0, 3.0, 1.0))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 2026-12-27 第 8 批（大件·装饰按钮）：贴边开关 / 掩体按钮改插件生成装饰按钮底板（整图拉伸，用户亲自验收）。
const HUD_BUTTON_SKILL: StringName = &"skill"
const HUD_BUTTON_INFO: StringName = &"info"
const HUD_BUTTON_COVER: StringName = &"cover"
const HUD_BUTTON_SKILL_KEY: String = "button.hud_skill_toggle"
const HUD_BUTTON_INFO_KEY: String = "button.hud_info_toggle"
const HUD_BUTTON_COVER_KEY: String = "button.hud_cover_toggle"
const HUD_BUTTON_HOVER_MODULATE: Color = Color(1.10, 1.14, 1.20, 1.0)
const HUD_BUTTON_PRESSED_MODULATE: Color = Color(0.90, 0.93, 0.97, 1.0)


static func hud_button_texture_key(kind: StringName) -> String:
	match kind:
		HUD_BUTTON_SKILL:
			return HUD_BUTTON_SKILL_KEY
		HUD_BUTTON_COVER:
			return HUD_BUTTON_COVER_KEY
		_:
			return HUD_BUTTON_INFO_KEY


static func hud_button_texture(kind: StringName) -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(hud_button_texture_key(kind)))


static func hud_button_style(kind: StringName, modulate: Color) -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = hud_button_texture(kind)
	style.modulate_color = modulate
	return style


## 贴边开关按钮（角色技能 / INFO）：normal + hover + pressed + 字色/字号。
static func apply_hud_toggle(button: Button, kind: StringName) -> void:
	button.add_theme_stylebox_override("normal", hud_button_style(kind, Color.WHITE))
	button.add_theme_stylebox_override("hover", hud_button_style(kind, HUD_BUTTON_HOVER_MODULATE))
	button.add_theme_stylebox_override("pressed", hud_button_style(kind, HUD_BUTTON_PRESSED_MODULATE))
	button.add_theme_color_override("font_color", HUD_TOGGLE_FONT_COLOR)
	button.add_theme_font_size_override("font_size", HUD_TOGGLE_FONT_SIZE)


static func apply_hud_round_label(label: Label) -> void:
	label.add_theme_font_size_override("font_size", HUD_ROUND_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", HUD_ROUND_LABEL_COLOR)


static func apply_hud_cover_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", hud_button_style(HUD_BUTTON_COVER, Color.WHITE))
	button.add_theme_stylebox_override("hover", hud_button_style(HUD_BUTTON_COVER, HUD_BUTTON_HOVER_MODULATE))
	button.add_theme_stylebox_override("pressed", hud_button_style(HUD_BUTTON_COVER, HUD_BUTTON_PRESSED_MODULATE))
	button.add_theme_color_override("font_color", HUD_TOGGLE_FONT_COLOR)
	button.add_theme_font_size_override("font_size", HUD_COVER_FONT_SIZE)


## ---- 角色技能面板（CharacterSkillPanel）样式（2026-12-27 第 3 步解耦：原值取自该组件）----
## 2026-12-27 第 6 批（大件·装饰面板）：角色技能面板底板改九宫格纹理（用户亲自验收的插件产物）。
const CHARACTER_PANEL_TEXTURE_KEY: String = "button.panel_character_skill"
const CHARACTER_PANEL_TEXTURE_MARGIN: int = 70
const SKILL_PANEL_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const SKILL_PANEL_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
const SKILL_PANEL_RADIUS: int = 12
const SKILL_ROW_BG: Color = Color(0.14, 0.26, 0.36, 0.55)
const SKILL_ROW_BORDER: Color = Color(0.76, 0.86, 0.94, 0.45)
const SKILL_ROW_BORDER_WIDTH: float = 1.0
const SKILL_ROW_CUT: float = 6.0
const SKILL_ROW_RADIUS: int = 6
const SKILL_ROW_PAD_X: float = 6.0
const SKILL_ROW_PAD_Y: float = 5.0
const SKILL_PANEL_TITLE_FONT_SIZE: int = 16
const SKILL_PANEL_TITLE_COLOR: Color = Color(0.957, 0.984, 1.0)
const SKILL_PANEL_HINT_FONT_SIZE: int = 11
const SKILL_PANEL_HINT_COLOR: Color = Color(0.78, 0.847, 0.91)
const SKILL_PANEL_EMPTY_FONT_SIZE: int = 12
const SKILL_PANEL_EMPTY_COLOR: Color = Color(0.78, 0.847, 0.91)
const SKILL_ROW_NAME_FONT_SIZE: int = 14
const SKILL_ROW_NAME_COLOR: Color = Color(0.957, 0.984, 1.0)
const SKILL_ROW_META_FONT_SIZE: int = 11
const SKILL_ROW_META_COLOR: Color = Color(0.78, 0.847, 0.91)
const SKILL_ROW_DESC_FONT_SIZE: int = 11
const SKILL_ROW_DESC_COLOR: Color = Color(0.88, 0.93, 0.98)
const SKILL_ROW_DISABLED_ICON_MODULATE: Color = Color(1, 1, 1, 0.38)
const SKILL_ROW_DISABLED_NAME_MODULATE: Color = Color(1, 1, 1, 0.62)


static func character_panel_texture() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(CHARACTER_PANEL_TEXTURE_KEY))


static func character_panel_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = character_panel_texture()
	style.texture_margin_left = CHARACTER_PANEL_TEXTURE_MARGIN
	style.texture_margin_right = CHARACTER_PANEL_TEXTURE_MARGIN
	style.texture_margin_top = CHARACTER_PANEL_TEXTURE_MARGIN
	style.texture_margin_bottom = CHARACTER_PANEL_TEXTURE_MARGIN
	return style


static func character_row_style() -> StyleBox:
	var pal: Dictionary = glass_palette()
	return chamfer_style(pal.get("slot_bg", SKILL_ROW_BG), pal.get("slot_border", SKILL_ROW_BORDER), SKILL_ROW_CUT, SKILL_ROW_PAD_X, SKILL_ROW_PAD_Y, SKILL_ROW_BORDER_WIDTH)


static func _apply_label_style(label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)


static func apply_character_panel_title(label: Label) -> void:
	_apply_label_style(label, SKILL_PANEL_TITLE_FONT_SIZE, glass_text_color())


static func apply_character_panel_hint(label: Label) -> void:
	_apply_label_style(label, SKILL_PANEL_HINT_FONT_SIZE, glass_text_secondary())


static func apply_character_panel_empty(label: Label) -> void:
	_apply_label_style(label, SKILL_PANEL_EMPTY_FONT_SIZE, glass_text_secondary())


static func apply_skill_row_name(label: Label) -> void:
	_apply_label_style(label, SKILL_ROW_NAME_FONT_SIZE, glass_text_color())


static func apply_skill_row_meta(label: Label) -> void:
	_apply_label_style(label, SKILL_ROW_META_FONT_SIZE, glass_text_secondary())


static func apply_skill_row_desc(label: Label) -> void:
	_apply_label_style(label, SKILL_ROW_DESC_FONT_SIZE, Color(0.88, 0.93, 0.98, 1.0))


## ---- 信息面板（BattleInfoPanel）卡片式样式（2026-12-27 第 3 步解耦：原值取自该组件）----
const INFO_CARD_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const INFO_CARD_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
## 2026-12-27 第 5 批：InfoPanel 主体文字改用浅底深蓝墨 token（原 UiStyle.TEXT_MAIN/TEXT_DIM 为局外深底浅字）。
const INFO_TEXT_MAIN: Color = Color(0.957, 0.984, 1.0)
const INFO_TEXT_DIM: Color = Color(0.78, 0.847, 0.91)
const INFO_CARD_RADIUS: int = 14
const INFO_CARD_PAD: int = 12
const INFO_CHIP_BG: Color = Color(0.14, 0.26, 0.36, 0.62)
const INFO_CHIP_CUT: float = 7.0
const INFO_CHIP_PAD_X: float = 9.0
const INFO_CHIP_PAD_Y: float = 3.0
const INFO_CHIP_BORDER_WIDTH: float = 1.2
const INFO_BATTLE_INFO_FONT_SIZE: int = 13
const INFO_BATTLE_INFO_COLOR: Color = Color(0.90, 0.95, 0.99)
const INFO_ACCENT_CURRENT: Color = Color("7fc4ff")
const INFO_ACCENT_TARGET: Color = Color("ffb07a")
const INFO_HIGHLIGHT: Color = Color("f4e5b1")
const INFO_ERROR: Color = Color("ff8a94")
const INFO_CHIP_HP: Color = Color("8fe0b8")
const INFO_CHIP_WILL: Color = Color("f4e5b1")
const INFO_CHIP_AP: Color = Color("7fc4ff")
const INFO_CHIP_EVADE: Color = Color("ffb07a")
const INFO_CHIP_ARMOR: Color = Color("b3c7da")
const INFO_HEADER_FONT_SIZE: int = 12
const INFO_HEADER_COLOR: Color = Color(0.78, 0.847, 0.91)
const INFO_HEDIFF_HEADER_BG: Color = Color(0.16, 0.28, 0.38, 0.72)
const INFO_HEDIFF_ROW_BG: Color = Color(0.12, 0.22, 0.31, 0.55)
const INFO_HEDIFF_RADIUS: int = 4
const INFO_HEDIFF_CUT: float = 6.0
const INFO_HEDIFF_BORDER: Color = Color(0.76, 0.87, 0.95, 0.40)
const INFO_HEDIFF_PAD_X: float = 5.0
const INFO_HEDIFF_PAD_Y: float = 3.0
const INFO_HEDIFF_HEADER_NAME_COLOR: Color = Color(0.957, 0.984, 1.0)
const INFO_HEDIFF_DURATION_COLOR: Color = Color(0.62, 0.85, 1.0)
const INFO_FORMULA_FONT_SIZE: int = 12
## 公式 BBCode 里的颜色串（必须与改前字符串逐字一致）。
const INFO_BB_HIT: String = "#7fc4ff"
## 2026-12-31：吃掩体时实际命中率绿色、括号与无掩体命中率黄色
const INFO_BB_HIT_GREEN: String = "#8fe0b8"
const INFO_BB_NO_COVER: String = "#f4d27a"
const INFO_BB_RANGE: String = "#8fe0b8"
const INFO_BB_EVADE: String = "#ffb07a"
const INFO_BB_DAMAGE: String = "#f4e5b1"
const INFO_BB_EQ: String = "#b3c7da"


## 2026-12-27 第 7 批（大件·装饰面板）：INFO 三张卡片改插件生成九宫格/整图纹理（用户亲自验收）。
const INFO_CARD_BATTLE: StringName = &"battle"
const INFO_CARD_UNIT: StringName = &"unit"
const INFO_CARD_PREVIEW: StringName = &"preview"
const INFO_CARD_TEXTURE_BATTLE_KEY: String = "button.panel_info_battle"
const INFO_CARD_TEXTURE_UNIT_KEY: String = "button.panel_info_unit"
const INFO_CARD_TEXTURE_PREVIEW_KEY: String = "button.panel_info_preview"
const INFO_CARD_MARGIN_BATTLE: int = 0
const INFO_CARD_MARGIN_UNIT: int = 35
const INFO_CARD_MARGIN_PREVIEW: int = 0
const INFO_CARD_PAD_BATTLE: Vector4 = Vector4(56.0, 36.0, 28.0, 34.0)
const INFO_CARD_PAD_UNIT: Vector4 = Vector4(36.0, 38.0, 36.0, 36.0)
const INFO_CARD_PAD_PREVIEW: Vector4 = Vector4(44.0, 30.0, 26.0, 26.0)


static func info_card_texture_key(kind: StringName) -> String:
	match kind:
		INFO_CARD_BATTLE:
			return INFO_CARD_TEXTURE_BATTLE_KEY
		INFO_CARD_PREVIEW:
			return INFO_CARD_TEXTURE_PREVIEW_KEY
		_:
			return INFO_CARD_TEXTURE_UNIT_KEY


static func info_card_texture(kind: StringName) -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(info_card_texture_key(kind)))


static func info_card_style(kind: StringName) -> StyleBoxTexture:
	var margin: int = INFO_CARD_MARGIN_UNIT
	var pad: Vector4 = INFO_CARD_PAD_UNIT
	if kind == INFO_CARD_BATTLE:
		margin = INFO_CARD_MARGIN_BATTLE
		pad = INFO_CARD_PAD_BATTLE
	elif kind == INFO_CARD_PREVIEW:
		margin = INFO_CARD_MARGIN_PREVIEW
		pad = INFO_CARD_PAD_PREVIEW
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = info_card_texture(kind)
	style.texture_margin_left = margin
	style.texture_margin_right = margin
	style.texture_margin_top = margin
	style.texture_margin_bottom = margin
	style.content_margin_left = pad.x
	style.content_margin_top = pad.y
	style.content_margin_right = pad.z
	style.content_margin_bottom = pad.w
	return style


## 2026-12-27 第 5 批：INFO 药丸 chip（浅底 + 深蓝墨字；原 UiStyleClass.pill 文字固定用局外 TEXT_MAIN 浅色）。
static func info_pill(text: String, background: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", chamfer_style(background, border, INFO_CHIP_CUT, INFO_CHIP_PAD_X, INFO_CHIP_PAD_Y, INFO_CHIP_BORDER_WIDTH))
	panel.add_child(UiStyleClass.label(text, 11, INFO_TEXT_MAIN))
	return panel


static func apply_info_header_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", INFO_HEADER_FONT_SIZE)
	button.add_theme_color_override("font_color", INFO_HEADER_COLOR)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover_pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func info_hediff_row_style(is_header: bool) -> StyleBox:
	return chamfer_style(
		INFO_HEDIFF_HEADER_BG if is_header else INFO_HEDIFF_ROW_BG,
		INFO_HEDIFF_BORDER, INFO_HEDIFF_CUT, INFO_HEDIFF_PAD_X, INFO_HEDIFF_PAD_Y, 1.0)


static func apply_info_formula(formula: RichTextLabel) -> void:
	formula.add_theme_font_size_override("normal_font_size", INFO_FORMULA_FONT_SIZE)


## ---- 行动轴（TurnOrderBar）样式（2026-12-27 第 4 步解耦：原值取自该组件）----
## 2026-12-27 第 12 批（晨雪玻璃行动轴）：深色圆角卡片 → 浅玻璃右上切角卡 + 切角画框 / 深蓝墨 UID 角标。
const ORDER_BACKDROP: Color = Color(0.10, 0.21, 0.31, 0.62)
const ORDER_ALLY_BORDER: Color = Color(0.49, 0.78, 1.0, 0.95)
const ORDER_ENEMY_BORDER: Color = Color(1.0, 0.48, 0.52, 0.95)
const ORDER_CURRENT_BORDER: Color = Color(1.0, 0.84, 0.45, 1.0)
const ORDER_UID_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const ORDER_UID_SHADOW: Color = Color(0.03, 0.07, 0.11, 0.9)
const ORDER_UID_STRIP_BG: Color = Color(0.06, 0.14, 0.22, 0.82)
const ORDER_UID_STRIP_CUT: float = 4.0
const ORDER_FRAME_CUT: float = 8.0


static func order_backdrop_style(dim: float) -> StyleBox:
	var bg: Color = ORDER_BACKDROP
	bg.a *= dim
	var style: StyleBox = chamfer_style(bg, Color(0, 0, 0, 0), ORDER_FRAME_CUT, 0.0, 0.0, 0.0)
	style.set("show_frost", false)
	return style


static func order_uid_strip_style(dim: float) -> StyleBox:
	var bg: Color = ORDER_UID_STRIP_BG
	bg.a *= dim
	var style: StyleBox = chamfer_style(bg, Color(0, 0, 0, 0), ORDER_UID_STRIP_CUT, 0.0, 0.0, 0.0)
	style.set("show_frost", false)
	return style


static func order_portrait_tint(dim: float) -> Color:
	return Color(1.0, 1.0, 1.0, dim)


static func order_frame_style(color: Color, width: int, filled: bool) -> StyleBox:
	var bg: Color = color if filled else Color(0, 0, 0, 0)
	var style: StyleBox = chamfer_style(bg, color, ORDER_FRAME_CUT, 0.0, 0.0, float(width))
	style.set("show_frost", false)
	return style


## ---- 回合/胜负横幅（BattleTurnBanner）样式 ----
## 2026-12-27 第 12 批（晨雪玻璃横幅）：浅冰白半透明切角玻璃条 + 两端霜枝星轨饰（插件整图）。
## 深蓝墨字 / 深金（大回合·胜利）/ 霜蓝（普通回合）/ 绯红（失败）；缺图只画玻璃条（安全回退）。
const TURN_BANNER_WING_KEY: String = "banner.turn_wing"
const BANNER_RESULT_VICTORY: Color = Color(1.0, 0.87, 0.52, 1.0)
const BANNER_RESULT_DEFEAT: Color = Color(1.0, 0.55, 0.59, 1.0)
const BANNER_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const BANNER_BAND_COLOR: Color = Color(0.10, 0.21, 0.31, 0.78)
const BANNER_EDGE_COLOR: Color = Color(1.0, 0.84, 0.45, 0.95)
## 单位回合用的弱化线（霜蓝）。
const BANNER_EDGE_DIM_COLOR: Color = Color(0.58, 0.82, 1.0, 0.82)
const BANNER_CUT: float = 14.0
const BANNER_BORDER_WIDTH: float = 1.6
const BANNER_WING_TINT_ALPHA: float = 0.82


static func turn_banner_wing() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(TURN_BANNER_WING_KEY))


## ---- 波次条（BattleWaveBar）样式 ----
## 2026-12-27 第 10 批：波次条改晨雪玻璃右上切角矩形（与 INFO 卡片/局外页切角统一；深蓝墨字）。
const WAVE_BG_COLOR: Color = Color(0.10, 0.21, 0.31, 0.78)
const WAVE_BORDER_COLOR: Color = Color(0.76, 0.87, 0.95, 0.85)
const WAVE_TITLE_COLOR: Color = Color(0.957, 0.984, 1.0)
const WAVE_SUB_COLOR: Color = Color(0.80, 0.87, 0.93)
const WAVE_CUT: float = 10.0


## ---- 技能槽（SkillSlot）样式 ----
const SLOT_AVAILABLE_MODULATE: Color = Color(1, 1, 1, 1.0)
const SLOT_UNAVAILABLE_MODULATE: Color = Color(1, 1, 1, 0.35)


static func slot_armed_glow(breathe: float) -> Color:
	return Color(0.35, 1.0, 0.45, 0.16 * breathe)


static func slot_armed_mid(breathe: float) -> Color:
	return Color(0.45, 1.0, 0.55, 0.38 * breathe)


static func slot_armed_triangle(breathe: float) -> Color:
	return Color(0.62, 1.0, 0.70, 0.75 + 0.25 * breathe)


static func slot_lock_shadow(breathe: float) -> Color:
	return Color(0.0, 0.10, 0.02, 0.85 * breathe)


static func slot_lock_text(breathe: float) -> Color:
	return Color(0.65, 1.0, 0.72, 0.85 + 0.15 * breathe)


## ---- 剧本表现层（StoryView）样式（2026-12-27 第 5 步解耦：原值取自该组件）----
const STORY_SPEAKER_FONT_SIZE: int = 22
const STORY_SPEAKER_COLOR: Color = Color(0.93, 0.84, 0.64, 1.0)
const STORY_TEXT_FONT_SIZE: int = 20
const STORY_TEXT_COLOR: Color = Color(0.92, 0.96, 1.0, 1.0)
const STORY_OBJECTIVE_FONT_SIZE: int = 18
## 2026-12-27 第 13 批（任务面板 / 开场标题卡换皮）：
## 目标面板 → 宽幅晨雪玻璃切角装饰底板（插件整图拉伸 512×192）；完成按钮 → 切角玻璃；
## 开场红框 → 月夜绯红玻璃装饰标题卡（1024×256 整图，保留红色语义）。缺图由 UiStyle 报错，不回退旧样式。
const STORY_OBJECTIVE_PANEL_KEY: String = "panel.story_objective"
const STORY_TITLE_CARD_KEY: String = "panel.story_title_card"
## 深色玻璃（默认沃雅妮莎线夜渊霜蓝）：正文星白；按线取色见 apply_story_objective_label / glass_palette()。
const STORY_OBJECTIVE_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
## 浅色/半透明烟玻璃上的星白字加一层深墨描影，保证地形亮部也能读清。
const GLASS_TEXT_SHADOW_COLOR: Color = Color(0.015, 0.035, 0.06, 0.80)
const STORY_OBJECTIVE_DONE_FONT_SIZE: int = 16
const STORY_OBJECTIVE_BUTTON_NORMAL_BG: Color = Color(0.10, 0.21, 0.31, 0.66)
const STORY_OBJECTIVE_BUTTON_NORMAL_BORDER: Color = Color(0.80, 0.89, 0.96, 0.90)
const STORY_OBJECTIVE_BUTTON_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.80)
const STORY_OBJECTIVE_BUTTON_HOVER_BORDER: Color = Color(0.498, 0.831, 1.0, 0.95)
const STORY_OBJECTIVE_BUTTON_PRESSED_BG: Color = Color(0.06, 0.15, 0.23, 0.88)
const STORY_OBJECTIVE_BUTTON_PRESSED_BORDER: Color = Color(0.80, 0.89, 0.96, 0.98)
const STORY_OBJECTIVE_BUTTON_BORDER_WIDTH: float = 1.2
const STORY_OBJECTIVE_BUTTON_CUT: float = 8.0
const STORY_OBJECTIVE_BUTTON_PAD_X: float = 10.0
const STORY_OBJECTIVE_BUTTON_PAD_Y: float = 4.0
const STORY_TITLE_BACKDROP: Color = Color(0.02, 0.014, 0.018, 0.84)
const STORY_TITLE_BORDER: Color = Color(0.72, 0.14, 0.12, 1.0)
const STORY_TITLE_FONT_SIZE: int = 30
const STORY_TITLE_TEXT_COLOR: Color = Color(1.0, 0.96, 0.90, 1.0)


static func apply_story_speaker_label(label: Label) -> void:
	label.add_theme_font_size_override("font_size", STORY_SPEAKER_FONT_SIZE)
	label.modulate = STORY_SPEAKER_COLOR


static func apply_story_text_label(label: Label) -> void:
	label.add_theme_font_size_override("font_size", STORY_TEXT_FONT_SIZE)
	label.add_theme_color_override("font_color", STORY_TEXT_COLOR)
	label.add_theme_color_override("font_shadow_color", GLASS_TEXT_SHADOW_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 3)


static func story_objective_panel_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiStyleClass.ui_texture(objective_panel_key_for_line())
	style.texture_margin_left = 0.0
	style.texture_margin_top = 0.0
	style.texture_margin_right = 0.0
	style.texture_margin_bottom = 0.0
	return style


static func apply_story_objective_label(label: Label) -> void:
	label.add_theme_font_size_override("font_size", STORY_OBJECTIVE_FONT_SIZE)
	label.add_theme_color_override("font_color", glass_text_color())
	label.add_theme_color_override("font_shadow_color", GLASS_TEXT_SHADOW_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 3)


## 2026-12-27：固定 140 面板 + 文字安全区下，按可用高度自动收缩任务正文（18→11px），
## 避免长文本压到花边/「完成」按钮；普通短文本保持 18px。
static func fit_story_objective_label(label: Label, text: String, inner_width: float, max_height: float) -> void:
	var font: Font = label.get_theme_font("font") if label != null else null
	if font == null:
		font = ThemeDB.fallback_font
	if font == null or text.is_empty():
		return
	var chosen: int = 11
	for size: int in range(STORY_OBJECTIVE_FONT_SIZE, 10, -1):
		var need: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, maxf(1.0, inner_width), size).y
		if need <= max_height:
			chosen = size
			break
	label.add_theme_font_size_override("font_size", chosen)


static func story_objective_button_style(kind: String) -> StyleBox:
	var pal: Dictionary = glass_palette()
	var bg: Color = pal.get("btn_bg", STORY_OBJECTIVE_BUTTON_NORMAL_BG)
	var border: Color = pal.get("btn_border", STORY_OBJECTIVE_BUTTON_NORMAL_BORDER)
	if kind == "hover":
		bg = pal.get("btn_hover", STORY_OBJECTIVE_BUTTON_HOVER_BG)
		border = pal.get("btn_hover_border", STORY_OBJECTIVE_BUTTON_HOVER_BORDER)
	elif kind == "pressed":
		bg = pal.get("btn_pressed", STORY_OBJECTIVE_BUTTON_PRESSED_BG)
		border = pal.get("btn_pressed_border", STORY_OBJECTIVE_BUTTON_PRESSED_BORDER)
	return chamfer_style(bg, border, STORY_OBJECTIVE_BUTTON_CUT,
		STORY_OBJECTIVE_BUTTON_PAD_X, STORY_OBJECTIVE_BUTTON_PAD_Y, STORY_OBJECTIVE_BUTTON_BORDER_WIDTH)


static func apply_story_objective_button(button: Button) -> void:
	var txt: Color = glass_text_color()
	button.add_theme_font_size_override("font_size", STORY_OBJECTIVE_DONE_FONT_SIZE)
	button.add_theme_color_override("font_color", txt)
	button.add_theme_color_override("font_hover_color", txt)
	button.add_theme_color_override("font_pressed_color", txt)
	button.add_theme_color_override("font_focus_color", txt)
	button.add_theme_color_override("font_shadow_color", GLASS_TEXT_SHADOW_COLOR)
	button.add_theme_constant_override("shadow_offset_x", 1)
	button.add_theme_constant_override("shadow_offset_y", 1)
	button.add_theme_constant_override("shadow_outline_size", 2)
	var normal: StyleBox = story_objective_button_style("normal")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", story_objective_button_style("hover"))
	button.add_theme_stylebox_override("pressed", story_objective_button_style("pressed"))
	button.add_theme_stylebox_override("focus", normal)


static func story_title_card_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiStyleClass.ui_texture(line_asset_key(STORY_TITLE_CARD_KEY))
	style.texture_margin_left = 0.0
	style.texture_margin_top = 0.0
	style.texture_margin_right = 0.0
	style.texture_margin_bottom = 0.0
	return style


static func apply_story_title_label(label: Label) -> void:
	label.add_theme_font_size_override("font_size", STORY_TITLE_FONT_SIZE)
	label.add_theme_color_override("font_color", STORY_TITLE_TEXT_COLOR)


## ---- 剧情 SKIP 按钮（2026-12-27 第 14 批：深色默认按钮 → 晨雪玻璃切角小按钮）----
const STORY_SKIP_FONT_SIZE: int = 16
const STORY_SKIP_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const STORY_SKIP_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
const STORY_SKIP_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.86)
const STORY_SKIP_PRESSED_BG: Color = Color(0.06, 0.15, 0.23, 0.90)
const STORY_SKIP_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const STORY_SKIP_CUT: float = 8.0
const STORY_SKIP_BORDER_WIDTH: float = 1.2
const STORY_SKIP_PAD_X: float = 8.0
const STORY_SKIP_PAD_Y: float = 2.0


static func apply_story_skip_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", STORY_SKIP_FONT_SIZE)
	button.add_theme_color_override("font_color", STORY_SKIP_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", STORY_SKIP_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", STORY_SKIP_TEXT_COLOR)
	button.add_theme_color_override("font_focus_color", STORY_SKIP_TEXT_COLOR)
	var normal: StyleBox = chamfer_style(STORY_SKIP_BG, STORY_SKIP_BORDER, STORY_SKIP_CUT,
		STORY_SKIP_PAD_X, STORY_SKIP_PAD_Y, STORY_SKIP_BORDER_WIDTH)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", chamfer_style(STORY_SKIP_HOVER_BG, STORY_SKIP_BORDER,
		STORY_SKIP_CUT, STORY_SKIP_PAD_X, STORY_SKIP_PAD_Y, STORY_SKIP_BORDER_WIDTH))
	button.add_theme_stylebox_override("pressed", chamfer_style(STORY_SKIP_PRESSED_BG, STORY_SKIP_BORDER,
		STORY_SKIP_CUT, STORY_SKIP_PAD_X, STORY_SKIP_PAD_Y, STORY_SKIP_BORDER_WIDTH))
	button.add_theme_stylebox_override("focus", normal)


## ---- 战斗内存档槽位选择（SaveSlotPicker）样式 ----
const SAVE_PICKER_DIM: Color = Color(0.02, 0.03, 0.05, 0.86)
const SAVE_PICKER_TITLE_FONT_SIZE: int = 30
const SAVE_PICKER_HINT_FONT_SIZE: int = 14
const SAVE_PICKER_HINT_COLOR: Color = Color(0.80, 0.87, 0.93)
## 2026-12-27 第 16 批：存档槽位/取消按钮/存档名输入框由默认控件 → 晨雪玻璃切角（浅底深墨字）。
const SAVE_PICKER_BUTTON_FONT_SIZE: int = 16
const SAVE_PICKER_BUTTON_BG: Color = Color(0.10, 0.21, 0.31, 0.74)
const SAVE_PICKER_BUTTON_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
const SAVE_PICKER_BUTTON_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.86)
const SAVE_PICKER_BUTTON_PRESSED_BG: Color = Color(0.06, 0.15, 0.23, 0.90)
const SAVE_PICKER_BUTTON_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const SAVE_PICKER_BUTTON_CUT: float = 8.0
const SAVE_PICKER_BUTTON_BORDER_WIDTH: float = 1.2
const SAVE_PICKER_BUTTON_PAD_X: float = 10.0
const SAVE_PICKER_BUTTON_PAD_Y: float = 4.0
const SAVE_PICKER_EDIT_BG: Color = Color(0.10, 0.21, 0.31, 0.78)
const SAVE_PICKER_EDIT_BORDER: Color = Color(0.76, 0.87, 0.95, 0.78)
const SAVE_PICKER_EDIT_CUT: float = 6.0
const SAVE_PICKER_EDIT_BORDER_WIDTH: float = 1.0
const SAVE_PICKER_EDIT_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const SAVE_PICKER_EDIT_PLACEHOLDER_COLOR: Color = Color(0.78, 0.847, 0.91, 0.72)
const SAVE_PICKER_EDIT_PAD_X: float = 10.0
const SAVE_PICKER_EDIT_PAD_Y: float = 6.0


static func apply_save_picker_title(label: Label) -> void:
	label.add_theme_font_size_override("font_size", SAVE_PICKER_TITLE_FONT_SIZE)


static func apply_save_picker_hint(label: Label) -> void:
	label.add_theme_font_size_override("font_size", SAVE_PICKER_HINT_FONT_SIZE)
	label.add_theme_color_override("font_color", SAVE_PICKER_HINT_COLOR)


static func apply_save_picker_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", SAVE_PICKER_BUTTON_FONT_SIZE)
	button.add_theme_color_override("font_color", SAVE_PICKER_BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", SAVE_PICKER_BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", SAVE_PICKER_BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_focus_color", SAVE_PICKER_BUTTON_TEXT_COLOR)
	var normal: StyleBox = chamfer_style(SAVE_PICKER_BUTTON_BG, SAVE_PICKER_BUTTON_BORDER,
		SAVE_PICKER_BUTTON_CUT, SAVE_PICKER_BUTTON_PAD_X, SAVE_PICKER_BUTTON_PAD_Y,
		SAVE_PICKER_BUTTON_BORDER_WIDTH)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", chamfer_style(SAVE_PICKER_BUTTON_HOVER_BG,
		SAVE_PICKER_BUTTON_BORDER, SAVE_PICKER_BUTTON_CUT, SAVE_PICKER_BUTTON_PAD_X,
		SAVE_PICKER_BUTTON_PAD_Y, SAVE_PICKER_BUTTON_BORDER_WIDTH))
	button.add_theme_stylebox_override("pressed", chamfer_style(SAVE_PICKER_BUTTON_PRESSED_BG,
		SAVE_PICKER_BUTTON_BORDER, SAVE_PICKER_BUTTON_CUT, SAVE_PICKER_BUTTON_PAD_X,
		SAVE_PICKER_BUTTON_PAD_Y, SAVE_PICKER_BUTTON_BORDER_WIDTH))
	button.add_theme_stylebox_override("focus", normal)


static func apply_save_picker_name_edit(edit: LineEdit) -> void:
	edit.add_theme_color_override("font_color", SAVE_PICKER_EDIT_TEXT_COLOR)
	edit.add_theme_color_override("font_placeholder_color", SAVE_PICKER_EDIT_PLACEHOLDER_COLOR)
	edit.add_theme_color_override("caret_color", SAVE_PICKER_EDIT_TEXT_COLOR)
	edit.add_theme_stylebox_override("normal", chamfer_style(SAVE_PICKER_EDIT_BG, SAVE_PICKER_EDIT_BORDER,
		SAVE_PICKER_EDIT_CUT, SAVE_PICKER_EDIT_PAD_X, SAVE_PICKER_EDIT_PAD_Y, SAVE_PICKER_EDIT_BORDER_WIDTH))
	edit.add_theme_stylebox_override("focus", chamfer_style(SAVE_PICKER_BUTTON_HOVER_BG,
		SAVE_PICKER_BUTTON_BORDER, SAVE_PICKER_EDIT_CUT, SAVE_PICKER_EDIT_PAD_X, SAVE_PICKER_EDIT_PAD_Y,
		SAVE_PICKER_EDIT_BORDER_WIDTH))


## ---- 暂停菜单（BattlePauseMenu）样式（2026-12-27 第 6 步解耦：原值取自该组件）----
const PAUSE_DIM_COLOR: Color = Color(0.02, 0.03, 0.05, 0.82)
const PAUSE_TITLE_FONT_SIZE: int = 34
const PAUSE_TOAST_MODULATE_HIDDEN: Color = Color(1.0, 1.0, 1.0, 0.0)
const PAUSE_TOAST_MODULATE_VISIBLE: Color = Color(1.0, 1.0, 1.0, 1.0)


static func apply_pause_title(label: Label) -> void:
	label.add_theme_font_size_override("font_size", PAUSE_TITLE_FONT_SIZE)


## 2026-12-27 第 16 批：暂停菜单项（MenuBarItem）从裸文字/无底 → 晨雪玻璃切角按钮（浅底深蓝墨字）。
const PAUSE_ITEM_FONT_SIZE: int = 24
const PAUSE_ITEM_TEXT_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const PAUSE_ITEM_BG: Color = Color(0.10, 0.21, 0.31, 0.78)
const PAUSE_ITEM_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
const PAUSE_ITEM_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.88)
const PAUSE_ITEM_PRESSED_BG: Color = Color(0.06, 0.15, 0.23, 0.92)
const PAUSE_ITEM_DISABLED_BG: Color = Color(0.08, 0.14, 0.20, 0.55)
const PAUSE_ITEM_DISABLED_BORDER: Color = Color(0.45, 0.55, 0.65, 0.50)
const PAUSE_ITEM_CUT: float = 10.0
const PAUSE_ITEM_BORDER_WIDTH: float = 1.4
const PAUSE_ITEM_PAD_X: float = 12.0
const PAUSE_ITEM_PAD_Y: float = 4.0


static func apply_pause_menu_item(button: Button) -> void:
	var normal: StyleBox = chamfer_style(PAUSE_ITEM_BG, PAUSE_ITEM_BORDER, PAUSE_ITEM_CUT,
		PAUSE_ITEM_PAD_X, PAUSE_ITEM_PAD_Y, PAUSE_ITEM_BORDER_WIDTH)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", chamfer_style(PAUSE_ITEM_HOVER_BG, PAUSE_ITEM_BORDER,
		PAUSE_ITEM_CUT, PAUSE_ITEM_PAD_X, PAUSE_ITEM_PAD_Y, PAUSE_ITEM_BORDER_WIDTH))
	button.add_theme_stylebox_override("pressed", chamfer_style(PAUSE_ITEM_PRESSED_BG, PAUSE_ITEM_BORDER,
		PAUSE_ITEM_CUT, PAUSE_ITEM_PAD_X, PAUSE_ITEM_PAD_Y, PAUSE_ITEM_BORDER_WIDTH))
	button.add_theme_stylebox_override("disabled", chamfer_style(PAUSE_ITEM_DISABLED_BG,
		PAUSE_ITEM_DISABLED_BORDER, PAUSE_ITEM_CUT, PAUSE_ITEM_PAD_X, PAUSE_ITEM_PAD_Y,
		PAUSE_ITEM_BORDER_WIDTH))
	button.add_theme_stylebox_override("focus", normal)


## ---- 战斗结算页（BattleResultLayer）样式 ----
## 2026-12-27 第 16 批：默认 PanelContainer/Button → 晨雪玻璃 16:9 装饰底板 + 深蓝墨字 + 切角双按钮。
const RESULT_PANEL_KEY: String = "panel.battle_result"
const RESULT_TITLE_FONT_SIZE: int = 26
const RESULT_SCORE_FONT_SIZE: int = 20
const RESULT_TIER_FONT_SIZE: int = 18
const RESULT_TITLE_COLOR: Color = Color(0.98, 0.90, 0.70, 1.0)
const RESULT_SCORE_COLOR: Color = Color(0.957, 0.984, 1.0, 1.0)
const RESULT_TIER_COLOR: Color = Color(0.82, 0.88, 0.94, 1.0)
const RESULT_CARD_SIZE: Vector2 = Vector2(560.0, 315.0)
const RESULT_CARD_MARGIN_X: float = 44.0
const RESULT_CARD_MARGIN_TOP: float = 38.0
const RESULT_CARD_MARGIN_BOTTOM: float = 34.0
const RESULT_BUTTON_FONT_SIZE: int = 18
const RESULT_BUTTON_CUT: float = 10.0
const RESULT_BUTTON_BORDER_WIDTH: float = 1.4
const RESULT_BUTTON_PAD_X: float = 12.0
const RESULT_BUTTON_PAD_Y: float = 4.0
const RESULT_BUTTON_PRIMARY_BG: Color = Color(0.14, 0.28, 0.40, 0.92)
const RESULT_BUTTON_PRIMARY_BORDER: Color = Color(0.90, 0.94, 0.98, 0.92)
const RESULT_BUTTON_PRIMARY_HOVER_BG: Color = Color(0.20, 0.36, 0.50, 0.96)
const RESULT_BUTTON_PRIMARY_PRESSED_BG: Color = Color(0.08, 0.18, 0.28, 0.98)
const RESULT_BUTTON_PRIMARY_TEXT: Color = Color(0.957, 0.984, 1.0, 1.0)
const RESULT_BUTTON_SECONDARY_BG: Color = Color(0.10, 0.21, 0.31, 0.72)
const RESULT_BUTTON_SECONDARY_BORDER: Color = Color(0.76, 0.87, 0.95, 0.85)
const RESULT_BUTTON_SECONDARY_HOVER_BG: Color = Color(0.16, 0.30, 0.42, 0.86)
const RESULT_BUTTON_SECONDARY_PRESSED_BG: Color = Color(0.06, 0.15, 0.23, 0.90)
const RESULT_BUTTON_SECONDARY_TEXT: Color = Color(0.957, 0.984, 1.0, 1.0)


static func result_card_size() -> Vector2:
	return RESULT_CARD_SIZE


static func result_panel_style() -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiStyleClass.ui_texture(line_asset_key(RESULT_PANEL_KEY))
	style.texture_margin_left = 0.0
	style.texture_margin_top = 0.0
	style.texture_margin_right = 0.0
	style.texture_margin_bottom = 0.0
	style.content_margin_left = RESULT_CARD_MARGIN_X
	style.content_margin_right = RESULT_CARD_MARGIN_X
	style.content_margin_top = RESULT_CARD_MARGIN_TOP
	style.content_margin_bottom = RESULT_CARD_MARGIN_BOTTOM
	return style


static func apply_result_title(label: Label) -> void:
	label.add_theme_font_size_override("font_size", RESULT_TITLE_FONT_SIZE)
	label.add_theme_color_override("font_color", RESULT_TITLE_COLOR)


static func apply_result_score(label: Label) -> void:
	label.add_theme_font_size_override("font_size", RESULT_SCORE_FONT_SIZE)
	label.add_theme_color_override("font_color", RESULT_SCORE_COLOR)


static func apply_result_tier(label: Label) -> void:
	label.add_theme_font_size_override("font_size", RESULT_TIER_FONT_SIZE)
	label.add_theme_color_override("font_color", RESULT_TIER_COLOR)


static func apply_result_button(button: Button, primary: bool) -> void:
	var text_color: Color = RESULT_BUTTON_PRIMARY_TEXT if primary else RESULT_BUTTON_SECONDARY_TEXT
	var border: Color = RESULT_BUTTON_PRIMARY_BORDER if primary else RESULT_BUTTON_SECONDARY_BORDER
	var normal_bg: Color = RESULT_BUTTON_PRIMARY_BG if primary else RESULT_BUTTON_SECONDARY_BG
	var hover_bg: Color = RESULT_BUTTON_PRIMARY_HOVER_BG if primary else RESULT_BUTTON_SECONDARY_HOVER_BG
	var pressed_bg: Color = RESULT_BUTTON_PRIMARY_PRESSED_BG if primary else RESULT_BUTTON_SECONDARY_PRESSED_BG
	button.add_theme_font_size_override("font_size", RESULT_BUTTON_FONT_SIZE)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", text_color)
	button.add_theme_color_override("font_focus_color", text_color)
	var normal: StyleBox = chamfer_style(normal_bg, border, RESULT_BUTTON_CUT,
		RESULT_BUTTON_PAD_X, RESULT_BUTTON_PAD_Y, RESULT_BUTTON_BORDER_WIDTH)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", chamfer_style(hover_bg, border, RESULT_BUTTON_CUT,
		RESULT_BUTTON_PAD_X, RESULT_BUTTON_PAD_Y, RESULT_BUTTON_BORDER_WIDTH))
	button.add_theme_stylebox_override("pressed", chamfer_style(pressed_bg, border, RESULT_BUTTON_CUT,
		RESULT_BUTTON_PAD_X, RESULT_BUTTON_PAD_Y, RESULT_BUTTON_BORDER_WIDTH))
	button.add_theme_stylebox_override("focus", normal)


## ---- 悔棋按钮（BattleUndoButton）可用/置灰 ----
const UNDO_AVAILABLE_MODULATE: Color = Color(1, 1, 1, 1)
const UNDO_UNAVAILABLE_MODULATE: Color = Color(1, 1, 1, 0.35)


## ---- 顶栏量表（VitalsBars）样式 ----
const VITALS_HP_PAL_A: Color = Color(0.50, 0.66, 0.50)
const VITALS_HP_PAL_B: Color = Color(0.43, 0.58, 0.44)
const VITALS_WILL_PAL_A: Color = Color(0.72, 0.62, 0.31)
const VITALS_WILL_PAL_B: Color = Color(0.63, 0.54, 0.27)
const VITALS_AMMO_PAL_A: Color = Color(0.49, 0.59, 0.71)
const VITALS_AMMO_PAL_B: Color = Color(0.40, 0.50, 0.62)
const VITALS_TEXT_COLOR: Color = Color(0.90, 0.92, 0.96, 0.98)
const VITALS_TEXT_OUTLINE: Color = Color(0.05, 0.06, 0.08, 0.85)
## 2026-12-27 第 17 批：三条量表背后晨雪玻璃窄底板（缺图自动省略）。
const VITALS_PLATE_KEY: String = "panel.vitals_plate"


static func vitals_plate_texture() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(VITALS_PLATE_KEY))


## 波次条底板（新素材 panel.wave_bar，三线变体）。
const WAVE_BAR_KEY: String = "panel.wave_bar"
static func wave_bar_texture() -> Texture2D:
	return UiStyleClass.ui_texture(line_asset_key(WAVE_BAR_KEY))
