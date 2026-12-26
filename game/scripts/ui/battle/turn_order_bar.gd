class_name TurnOrderBar
extends Control
## 表现层：左方行动轴（UI-13）。参考《崩坏：星穹铁道》的行动顺序栏。
##
## 与星铁的对应关系（用户 2026-11-21 校正后）：
##   · 竖排，**上 = 先行动**，当前行动者置顶并突出（更大、右移、金框发光）
##   · 条目是**横向长方形**，头像**只截头部那一块**（`avatar_pic` 上部）
##   · 阵营用**边框颜色**区分：我方蓝框、敌方暗红框（头像自带背景，不靠底色）
##   · 头像**右侧**显示一个数字 —— 星铁是行动值，我们显示**局内 UID**
##
## 数据源：`BattleSession.turn_manager.action_axis()`（只读，顺序所有权在 TurnManager，A-17）。
## 渲染顺序**必须**等于 `action_axis()` 的顺序：那是本大回合剩余的行动顺序，[0] 是当前行动者。

const ENTRY_WIDTH: float = 112.0
const ENTRY_HEIGHT: float = 58.0
const ENTRY_GAP: float = 9.0
const CURRENT_SCALE: float = 1.12
const CURRENT_SHIFT: float = 10.0
const PADDING: float = 10.0
const BORDER_WIDTH: int = 2
const UID_SIZE: int = 13
const UID_RIGHT_MARGIN: float = 8.0
## 颜色/底/画框样式（阵营边框、当前行动者金色、UID 条、圆角）统一在 BattleStyle（2026-12-27 皮肤层解耦）。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
## 头像裁成头部那一块：取上方 62%（横向满宽 -> 长方形）
const HEAD_CROP_HEIGHT_RATIO: float = 0.62

var _session: BattleSession = null
var _scenario: BattleScenario = null
var _textures: Dictionary = {}


func configure(session: BattleSession, scenario: BattleScenario = null) -> void:
	_session = session
	_scenario = scenario
	queue_redraw()


## 行动轴要显示的条目（与 `action_axis()` 同序）。测试直接断言它。
func entries() -> Array:
	var out: Array = []
	if _session == null or _session.turn_manager == null:
		return out
	# 显示**本大回合完整顺序**（不只是剩余）；已经行动过的标记 acted，画成暗的
	var axis: Array[int] = _session.turn_manager.action_axis_display()
	var remaining: Array[int] = _session.turn_manager.action_axis()
	var current: int = _session.turn_manager.current_id()
	for index: int in axis.size():
		var unit_id: int = axis[index]
		out.append({
			"unit_id": unit_id,
			"side": _side_of(unit_id),
			"is_current": unit_id == current,
			"acted": not remaining.has(unit_id),
			"index": index,
		})
	return out


## 条目数量（测试用）。
func entry_count() -> int:
	return entries().size()


## 头像绘制用的源矩形（测试用：必须是「头部裁剪」而不是整张图，否则脸会被压扁）
func portrait_src_rect(texture: Texture2D) -> Rect2:
	return head_crop(texture)


## 某个条目应该用的边框色（测试用：验证阵营区分）。
func border_color_for(unit_id: int) -> Color:
	return BattleStyleClass.ORDER_ALLY_BORDER if _side_of(unit_id) == UnitState.Side.PLAYER else BattleStyleClass.ORDER_ENEMY_BORDER


## 头像纹理（按 `BattleScenario.avatar_of()`；缺失返回 null 并安静降级）。
func avatar_texture(unit_id: int) -> Texture2D:
	var avatar: String = ""
	if _scenario != null:
		avatar = _scenario.avatar_of(unit_id)
	if avatar.is_empty():
		return null
	if _textures.has(avatar):
		return _textures[avatar] as Texture2D
	var path: String = BattleStyleClass.avatar_pic_path(avatar)
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	_textures[avatar] = texture
	return texture


## 头部裁剪区域（px，源图坐标）。横向满宽、纵向取上方 62% -> 长方形。
func head_crop(texture: Texture2D) -> Rect2:
	if texture == null:
		return Rect2()
	var size: Vector2 = texture.get_size()
	return Rect2(0.0, 0.0, size.x, size.y * HEAD_CROP_HEIGHT_RATIO)


## 单位在行动轴里的显示文本（局内 UID）。
func uid_text(unit_id: int) -> String:
	return "u%d" % unit_id


func _side_of(unit_id: int) -> int:
	if _scenario == null:
		return UnitState.Side.PLAYER
	var unit: UnitState = _scenario.unit_by_id(unit_id)
	return unit.side if unit != null else UnitState.Side.PLAYER


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var list: Array = entries()
	var y: float = PADDING
	for entry: Dictionary in list:
		var is_current: bool = bool(entry["is_current"])
		var scale: float = CURRENT_SCALE if is_current else 1.0
		var width: float = ENTRY_WIDTH * scale
		var height: float = ENTRY_HEIGHT * scale
		var x: float = PADDING + (CURRENT_SHIFT if is_current else 0.0)
		var rect: Rect2 = Rect2(x, y, width, height)
		_draw_entry(font, rect, entry, is_current)
		y += height + ENTRY_GAP


func _draw_entry(font: Font, rect: Rect2, entry: Dictionary, is_current: bool) -> void:
	var unit_id: int = int(entry["unit_id"])
	# 当前行动者先画一圈光晕（粗描边 + 低透明度）
	if is_current:
		draw_style_box(BattleStyleClass.order_frame_style(BattleStyleClass.ORDER_CURRENT_BORDER, 6, false),
			rect.grow(4.0))
		draw_style_box(BattleStyleClass.order_frame_style(BattleStyleClass.ORDER_CURRENT_BORDER, 3, false),
			rect.grow(1.5))
	# 本回合已经行动过的：整体压暗（行动轴显示的是本回合完整顺序）
	var acted: bool = bool(entry.get("acted", false))
	var dim: float = 0.42 if acted else 1.0
	# 底：半透明暗色，保证头像与文字都读得清
	draw_style_box(BattleStyleClass.order_backdrop_style(dim), rect)
	# 头像：只画头部那一块（长方形）
	var texture: Texture2D = avatar_texture(unit_id)
	if texture != null:
		# 必须用 region 版本按「头部那一块」裁剪；draw_texture_rect 会把整张立绘压进小框，
		# 脸就被横向压扁了（用户 2026-12-06 截图报障）
		draw_texture_rect_region(texture, rect.grow(-1.0), portrait_src_rect(texture),
			BattleStyleClass.order_portrait_tint(dim))
	# 边框：我方蓝 / 敌方暗红；当前行动者为金色
	var border: Color = BattleStyleClass.ORDER_CURRENT_BORDER if is_current else border_color_for(unit_id)
	border.a *= dim
	draw_style_box(BattleStyleClass.order_frame_style(border, BORDER_WIDTH, false), rect)
	# 右侧 UID（对应星铁的行动值位置）：先铺一条暗色底衬，浅色头像上也读得清
	var text: String = uid_text(unit_id)
	var text_width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UID_SIZE).x
	var strip_width: float = text_width + 12.0
	draw_style_box(BattleStyleClass.order_uid_strip_style(dim), Rect2(
		rect.position.x + rect.size.x - strip_width - 3.0,
		rect.position.y + rect.size.y * 0.5 - UID_SIZE * 0.75,
		strip_width, UID_SIZE * 1.5))
	var origin: Vector2 = Vector2(
		rect.position.x + rect.size.x - text_width - UID_RIGHT_MARGIN,
		rect.position.y + rect.size.y * 0.5 + UID_SIZE * 0.36)
	draw_string(font, origin + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UID_SIZE,
		BattleStyleClass.ORDER_UID_SHADOW)
	var text_color: Color = BattleStyleClass.ORDER_UID_COLOR
	text_color.a *= dim
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UID_SIZE, text_color)

