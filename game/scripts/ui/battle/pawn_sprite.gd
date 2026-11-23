class_name PawnSprite
extends RefCounted
## 表现层（UI-17）：棋盘上的**分层小人**。
##
## 一个小人 = 5 层，从底到顶：
##   1. body     通用身体   `preset/bodies/naked_female_{front,side,back}`
##   2. head     通用头部   `preset/heads/female/female_average_normal_{front,side,back}`
##   3. apparel  角色衣物   `game_char_body/layla_Female_{south,east,north}`
##   4. hair     角色头发   `game_char_hair/layla_{south,east,north}`
##   5. headgear 角色头冠   `game_char_headgear/laylaheadgear_{south,east,north}`（可为空）
##
## 两套素材的命名与画布都不一样，这是本类存在的**主要理由**：
##   · 通用层是 **128×128**、后缀用 front/side/back；
##   · 角色层是 **256×256**、后缀用 south/east/north。
## 但它们的画布表示的是**同一块「小人美术空间」**，所以：把每层画布都铺进**同一个矩形**，
## 层与层自然对齐（256 画布等于 2 倍分辨率，不是 2 倍大）。
##
## 缩放与落点由**通用身体**决定（它是唯一确定「脚在哪、人有多高」的层）：
## 身体内容高 → 1.6 格（RimWorld 口径），身体底边 → 格中心下方 6px。

## 图层从下到上（服装/头发/头冠在上）
## 绘制顺序（用户参考图验证过的）：**头发在衣物之下** ——
## Layla 那顶大兜帽属于 `apparel`（角色衣物），它要盖住头发；
## 头冠（`headgear`）是最上面的小配件。
const LAYER_ORDER: Array[String] = ["body", "head", "hair", "apparel", "headgear"]
## 这一层是不是「通用层」（决定用哪套方向后缀）
const COMMON_LAYERS: Array[String] = ["body", "head"]
## 一格多少像素（棋盘口径）
const CELL: float = 32.0
## RimWorld 口径：小人**整体**高约 1.6 格、宽约 0.8 格。
## 注意是「整体」不是「身体」—— 按身体高定尺度会让整只小人放大 33%，宽度直接超过一格（用户 2026-11-23 指出）。
const HEIGHT_CELLS: float = 1.6
## **宽度上限 1 格**（用户：「宽度已经超过1格了」）。
## 本套素材的整体宽高比约 0.75，两条约束里**宽度先到顶**，所以实际高度会是 ~1.35 格。
const MAX_WIDTH_CELLS: float = 1.0
## 头部系不做额外放大：这套素材是**平面拼装**设计的（各层本来就按同一块画布对齐），
## 放大头部会把兜帽撑到 1.4 格宽 —— 那正是用户看到的「太宽」.
const HEAD_SCALE: float = 1.0
## 脚底相对格中心的位置（+ 向下）：小人站在本格偏下，头顶自然溢出到上一格
const FEET_OFFSET_Y: float = 6.0
## 通用层的方向后缀 / 角色层的方向后缀
const COMMON_SUFFIX: Dictionary = {"south": "front", "north": "back", "east": "side"}
const CHAR_SUFFIX: Dictionary = {"south": "south", "north": "north", "east": "east"}
const DEFAULT_FACING: String = "south"
## ===== 图层间相对偏移：**全 0**（2026-11-23 实测结论，用户要求记下来）=====
## 这套素材的 5 层**本来就在同一块画布空间里对齐**：
##   通用层 128×128、角色层 256×256，但两者表示**同一个美术方块**
##   （256 画布 = 2 倍分辨率，不是 2 倍大）。所以：
##     · 每层都把**整张画布**铺进同一个正方形 → 层间天然对齐，不需要任何手工偏移；
##     · 真正要调的只有两个全局量：整体宽度上限 1 格 / 整体高度上限 1.6 格（取更紧的一条），
##       以及脚底 = 格中心 +6px；
##     · 若将来某个角色素材确实需要错位，往本表加一项即可（单位＝占画布高度的比例，正数向下）。
const LAYER_DY_RATIO: Dictionary = {}

static var _texture_cache: Dictionary = {}
static var _bbox_cache: Dictionary = {}

var _layers: Dictionary = {}
var _facing: String = DEFAULT_FACING
var _mirrored: bool = false


## `p_layers` 形如 {body: "res://.../naked_female", head: ".../female_average_normal", apparel: ..., hair: ..., headgear: ...}。
## 每段都是**不带方向后缀**的路径（各层自己的后缀规则由本类决定）。
func setup(p_layers: Dictionary) -> void:
	_layers = p_layers.duplicate()


## 有没有可画的小人：**通用身体 + 通用头部**必需，角色层可以缺。
func has_sprite() -> bool:
	return load_texture(layer_path("body")) != null and load_texture(layer_path("head")) != null


func facing() -> String:
	return _facing


## 西向是用东向（side）水平翻转画的。
func is_mirrored() -> bool:
	return _mirrored


func set_facing(direction: String) -> void:
	var normalized: String = direction
	if not (direction in ["south", "north", "east", "west"]):
		normalized = DEFAULT_FACING
	_mirrored = normalized == "west"
	_facing = "east" if _mirrored else normalized


## 按位移方向更新朝向：横向为主看东西，纵向为主看南北。
func advance_facing(delta: Vector2) -> void:
	if delta.length_squared() < 0.0001:
		return
	if absf(delta.x) >= absf(delta.y):
		set_facing("east" if delta.x > 0.0 else "west")
	else:
		set_facing("south" if delta.y > 0.0 else "north")


## 某图层当前朝向的素材路径。
## 通用层用 front/side/back，角色层用 south/east/north —— 两套命名在此统一。
func layer_path(layer: String) -> String:
	var base: String = str(_layers.get(layer, ""))
	if base.is_empty():
		return ""
	var suffix_table: Dictionary = COMMON_SUFFIX if COMMON_LAYERS.has(layer) else CHAR_SUFFIX
	var suffix: String = str(suffix_table.get(_facing, ""))
	if suffix.is_empty():
		return ""
	return "%s_%s.png" % [base, suffix]


## 画布矩形（本地坐标）：所有层都铺进**这一个正方形**。
## 由通用身体决定缩放与落点 —— 身体内容高 = 1.6 格，身体底边 = 格中心下方 6px。
func canvas_rect() -> Rect2:
	var body: Texture2D = load_texture(layer_path("body"))
	if body == null:
		return Rect2()
	var bbox: Rect2 = used_rect_of(body)
	if bbox.size.y <= 0.0:
		return Rect2()
	var canvas_h: float = float(body.get_height())
	var body_bottom_frac: float = bbox.end.y / canvas_h
	# 尺度按**整体内容高**定（1.6 格），不是按身体高 —— 否则整只小人放大、宽度超过一格
	var content: Rect2 = _content_frac_bounds()
	if content.size.x <= 0.0 or content.size.y <= 0.0:
		return Rect2()
	# 两条约束取更紧的一条：宽度不超过 1 格、高度不超过 1.6 格
	var by_height: float = (HEIGHT_CELLS * CELL) / content.size.y
	var by_width: float = (MAX_WIDTH_CELLS * CELL) / content.size.x
	var world: float = minf(by_height, by_width)
	return Rect2(
		Vector2(-world * 0.5, FEET_OFFSET_Y - body_bottom_frac * world),
		Vector2(world, world))


## 所有层在画布里的「并集占比」（0~1，含各层自己的偏移与头部放大）。
## 缩放就是按这个并集定的，保证**整只小人**高 1.6 格。
func _content_frac_bounds() -> Rect2:
	var union: Rect2 = Rect2()
	var first: bool = true
	for layer: String in LAYER_ORDER:
		var frac: Rect2 = _layer_frac(layer)
		if frac.size.x <= 0.0:
			continue
		union = frac if first else union.merge(frac)
		first = false
	return union


## 单层在画布里的占比矩形（含该层的放大与偏移）。
func _layer_frac(layer: String) -> Rect2:
	var texture: Texture2D = load_texture(layer_path(layer))
	if texture == null:
		return Rect2()
	var used: Rect2 = used_rect_of(texture)
	if used.size.x <= 0.0:
		return Rect2()
	var canvas_w: float = float(texture.get_width())
	var canvas_h: float = float(texture.get_height())
	var scale: float = _layer_scale(layer)
	var center: Vector2 = Vector2(0.5, 0.5)
	# 以画布中心为轴心缩放，再叠加本层的相对偏移
	var pos: Vector2 = (used.position / Vector2(canvas_w, canvas_h) - center) * scale + center
	pos.y += float(LAYER_DY_RATIO.get(layer, 0.0))
	return Rect2(pos, used.size / Vector2(canvas_w, canvas_h) * scale)


## 本层的放大倍数（头部系 1.5×）。
func _layer_scale(layer: String) -> float:
	return HEAD_SCALE if layer in ["head", "hair", "headgear"] else 1.0


## **通用身体**的矩形（本地坐标）。
func body_rect() -> Rect2:
	return _layer_rect("body")


## 单层的外接矩形（本地坐标）。
func _layer_rect(layer: String) -> Rect2:
	var canvas: Rect2 = canvas_rect()
	if canvas.size.y <= 0.0:
		return Rect2()
	var frac: Rect2 = _layer_frac(layer)
	if frac.size.x <= 0.0:
		return Rect2()
	return Rect2(canvas.position + frac.position * canvas.size, frac.size * canvas.size)


## 可见内容的外接矩形（本地坐标，用于血条定位与测试）。


## 用**已存在的层**取并集：只有身体时就是身体，有头冠时头顶会更高。
func content_rect() -> Rect2:
	var union: Rect2 = Rect2()
	var first: bool = true
	for layer: String in LAYER_ORDER:
		var rect: Rect2 = _layer_rect(layer)
		if rect.size.x <= 0.0:
			continue
		union = rect if first else union.merge(rect)
		first = false
	return union


## 在某个 CanvasItem 的 `_draw()` 里把各层画出来（底 → 顶）。
## `tint` 通过每个 draw 调用的 modulate 生效 —— **不能**用 `canvas.modulate`：
## 那个属性在 _draw 结束后才参与渲染，画完再改回去等于完全没染色。
func draw_into(canvas_item: CanvasItem, tint: Color = Color.WHITE) -> void:
	var canvas: Rect2 = canvas_rect()
	if canvas.size.x <= 0.0:
		return
	# 关键：每一层都把**整张画布**铺进同一个正方形（不是铺进它自己的内容框）。
	# 早先错写成 "铺进内容框" —— 那等于把整张 256 图压进它自己的包围盒，
	# 结果每层都被拉伸/错位（兜帽只剩一半、头发盖到脸上）。
	if _mirrored:
		canvas_item.draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
		canvas = Rect2(Vector2(-canvas.position.x - canvas.size.x, canvas.position.y), canvas.size)
	for layer: String in LAYER_ORDER:
		var texture: Texture2D = load_texture(layer_path(layer))
		if texture == null:
			continue
		var dy: float = float(LAYER_DY_RATIO.get(layer, 0.0)) * canvas.size.y
		var rect: Rect2 = Rect2(canvas.position + Vector2(0.0, dy), canvas.size)
		canvas_item.draw_texture_rect(texture, rect, false, tint)
	if _mirrored:
		canvas_item.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 取纹理（带缓存）。
func load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	_texture_cache[path] = texture
	return texture


## 素材里真正有像素的范围（忽略整幅留白）。
static func used_rect_of(texture: Texture2D) -> Rect2:
	if texture == null:
		return Rect2()
	var image: Image = texture.get_image()
	if image == null:
		return Rect2()
	return image.get_used_rect()
