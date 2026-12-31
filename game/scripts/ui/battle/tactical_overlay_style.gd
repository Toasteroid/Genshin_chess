extends RefCounted
## 棋盘战术高亮层（移动范围 / 射程 / 瞄准线 / 探身 / 选中 / 掩体 / 命中率）唯一皮肤入口。
## 2026-12-27 第 11 阶段「苍星霜轨」（用户二次授权、自主决策；见 doc/地图战术UI定制化_设计规范与交接.md）。
##
## 边界：
##   · 纯表现，不引用任何战斗规则/动作/状态；只提供颜色、线宽、虚线节奏、装饰贴图与命中牌样式。
##   · 素材缺失 / 被替换 / 被删除时一律安全返回 null（只警告一次），调用方回退矢量绘制 —— 替换 UI 不影响战斗逻辑。
##   · 换素材只改本文件 key 与 ui_asset_catalog；overlay 绘制脚本不出现素材路径。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const CatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")
const ChamferStyleClass = preload("res://scripts/ui/chamfer_style_box.gd")

# ---- 语义色板（色相语义不变：蓝/黄=移动两档；绿=可选目标；红=危险/阻挡；青=探身；橙=掩体）----
const ONE_AP_ACCENT: Color = Color(0.478, 0.851, 1.0, 0.98)
const ALL_AP_ACCENT: Color = Color(1.0, 0.827, 0.478, 0.98)
const WEAPON_RANGE_ACCENT: Color = Color(0.467, 0.941, 0.682, 0.98)
const SKILL_CANDIDATE_ACCENT: Color = Color(0.612, 1.0, 0.816, 0.98)
const SKILL_DIRECTION_ACCENT: Color = Color(0.545, 0.910, 1.0, 0.98)
const DANGER_ACCENT: Color = Color(1.0, 0.447, 0.502, 0.98)
const AIM_OK_ACCENT: Color = Color(0.620, 0.886, 1.0, 0.98)
const AIM_BLOCKED_ACCENT: Color = Color(1.0, 0.420, 0.471, 0.98)
const PEEK_ACCENT: Color = Color(0.659, 0.945, 1.0, 0.98)
const HOVER_ACCENT: Color = Color(0.957, 0.984, 1.0, 0.60)
const TARGET_ACCENT: Color = Color(1.0, 0.459, 0.512, 0.98)
const SELECTED_ACCENT: Color = Color(1.0, 0.420, 0.471, 0.96)
const COVER_ACCENT: Color = Color(1.0, 0.635, 0.290, 0.98)
const COVER_HATCH_COLOR: Color = Color(1.0, 0.635, 0.290, 0.22)
const HIT_CHANCE_TEXT: Color = Color(0.725, 1.0, 0.808, 1.0)
## 2026-12-31：吃掩体时括号内的「无掩体命中率」用黄色，实际命中率仍用绿色
const HIT_NO_COVER_TEXT: Color = Color(0.98, 0.83, 0.30, 1.0)
const HIT_OUTLINE_COLOR: Color = Color(0.031, 0.078, 0.110, 0.92)
const RETREAT_ACCENT: Color = Color(0.553, 0.961, 0.816, 0.95)
const RETREAT_OUTLINE_COLOR: Color = Color(0.039, 0.098, 0.078, 0.90)
## 霜白内芯（晨雪玻璃霜白描边的「内芯」；叠在主彩线中央形成三层线）
const FROST_CORE: Color = Color(0.957, 0.984, 1.0, 0.80)

# ---- 几何 / 线宽 / 虚线节奏（与旧值契约一致，只换画法与色板）----
const OUTLINE_INSET: float = 3.0
const OUTLINE_RADIUS: float = 8.0
const OUTLINE_WIDTH: float = 2.5
const EXIT_WIDTH_MULT: float = 1.6
const CANDIDATE_WIDTH_MULT: float = 1.2
const CORE_WIDTH_SCALE: float = 0.26
const LINE_WIDTH: float = 2.0
const GLOW_WIDTH_WIDE: float = 4.2
const GLOW_ALPHA_WIDE: float = 0.12
const GLOW_WIDTH_NEAR: float = 2.2
const GLOW_ALPHA_NEAR: float = 0.24
const WEAPON_DASH: float = 8.0
const CANDIDATE_DASH: float = 6.0
const AIM_DASH: float = 7.0
const AIM_GAP: float = 5.0
const AIM_WIDTH: float = 2.0
const AIM_CORE_WIDTH: float = 0.8
const AIM_GLOW_WIDTH: float = 5.0
const AIM_GLOW_ALPHA: float = 0.22
const PEEK_WIDTH: float = 3.0
const PEEK_CORE_WIDTH: float = 1.0
const PEEK_HEAD: float = 7.0
const PEEK_HEAD_SIZE: float = 28.0
const SELECTION_ARM_RATIO: float = 0.30
const SELECTION_BRACKET_SIZE: float = 18.0
const COVER_HATCH_WIDTH: float = 1.2
const COVER_BORDER_WIDTH: float = 2.2
const COVER_DASH: float = 7.0
const COVER_GAP: float = 5.0
const RETREAT_FONT_SIZE: int = 16

# ---- 装饰（贴图可缺省；缺省时自动退回纯矢量）----
const CORNER_STAR_SIZE: float = 11.0
const ORNAMENT_ALPHA: float = 0.68
const ORNAMENT_MAX_PER_REGION: int = 48
const SPARKLE_SIZE: float = 6.0
const SPARKLE_STEP: float = 56.0
const SPARKLE_OFFSET: float = 2.0
const SPARKLE_ALPHA: float = 0.50
const SPARKLE_MAX_PER_REGION: int = 24
const AIM_ORIGIN_SIZE: float = 28.0
const AIM_RETICLE_SIZE: float = 48.0

# ---- 命中率切角玻璃牌（复用 ChamferStyleBox，不新增美术）----
const HIT_FONT_SIZE: int = 18
const HIT_OUTLINE_SIZE: int = 2
const HIT_CHIP_BG: Color = Color(0.063, 0.169, 0.271, 0.82)
const HIT_CHIP_BORDER: Color = Color(0.957, 0.984, 1.0, 0.88)
const HIT_CHIP_BORDER_WIDTH: float = 1.3
const HIT_CHIP_CUT: float = 7.0
const HIT_CHIP_PAD_X: float = 8.0
const HIT_CHIP_PAD_Y: float = 1.0

# ---- 新素材 key（game/assets/ui/board/）----
const CORNER_STAR_KEY: String = "board.corner_star"
const CORNER_BRACKET_KEY: String = "board.corner_bracket"
const AIM_RETICLE_KEY: String = "board.aim_reticle"
const PEEK_ARROW_KEY: String = "board.peek_arrow"
const SPARKLE_KEY: String = "board.sparkle"

## 派生同色不同透明度（overlay 脚本不直接写 Color(...) 字面量）。
static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


static var _texture_overrides: Dictionary = {}
static var _texture_cache: Dictionary = {}
static var _missing_warned: Dictionary = {}


static func catalog_keys() -> Array[String]:
	return [CORNER_STAR_KEY, CORNER_BRACKET_KEY, AIM_RETICLE_KEY, PEEK_ARROW_KEY, SPARKLE_KEY]


## 取 overlay 装饰贴图；key 未登记 / 文件缺失 / 加载失败 → 返回 null 并只警告一次（调用方必须回退矢量）。
static func overlay_texture(key: String) -> Texture2D:
	if _texture_overrides.has(key):
		return _texture_overrides[key] as Texture2D
	if _texture_cache.has(key):
		return _texture_cache[key] as Texture2D
	if key.is_empty() or not CatalogClass.has_asset(key):
		_warn_missing_once(key)
		return null
	var path: String = UiStyleClass.ui_asset_path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		_warn_missing_once(key)
		return null
	var tex: Texture2D = UiStyleClass.ui_texture(key)
	if tex == null:
		_warn_missing_once(key)
		return null
	_texture_cache[key] = tex
	return tex


## 在节点 _ready（首帧绘制之前）预热贴图：贴图必须在 draw 之外完成加载，
## 否则首帧 draw 内的 load 会拿到未就绪纹理并画成白色方块（2026-12-27 实拍排查）。
static func prewarm() -> void:
	if not _texture_overrides.is_empty():
		return
	for key: String in catalog_keys():
		overlay_texture(key)


static func _warn_missing_once(key: String) -> void:
	if _missing_warned.has(key):
		return
	_missing_warned[key] = true
	push_warning("[战术高亮] 素材不可用，已回退矢量绘制：%s" % key)


## 测试钩子：强制替换/置空某 key 的贴图（传 null = 模拟素材被删除），验证缺图不崩。
static func set_texture_override_for_tests(key: String, texture: Texture2D) -> void:
	_texture_overrides[key] = texture


static func clear_texture_overrides_for_tests() -> void:
	_texture_overrides.clear()


## 命中率标签的晨雪玻璃切角小牌。
static func hit_chip_style() -> StyleBox:
	var style: StyleBox = ChamferStyleClass.new()
	style.set("bg_color", HIT_CHIP_BG)
	style.set("border_color", HIT_CHIP_BORDER)
	style.set("border_width", HIT_CHIP_BORDER_WIDTH)
	style.set("cut_size", HIT_CHIP_CUT)
	style.set("frost_color", FROST_CORE)
	style.set("frost_width", 1.0)
	style.content_margin_left = HIT_CHIP_PAD_X
	style.content_margin_right = HIT_CHIP_PAD_X
	style.content_margin_top = HIT_CHIP_PAD_Y
	style.content_margin_bottom = HIT_CHIP_PAD_Y
	return style
