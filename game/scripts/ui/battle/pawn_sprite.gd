class_name PawnSprite
extends RefCounted
## 表现层（UI-17）：棋盘上的**分层小人**。
##
## 只认「图层路径 + 朝向」，不读单位属性、不参与任何规则 —— 它只回答两件事：
##   1. 这一帧该画哪几张图（body / hair / headgear，底→顶）；
##   2. 画在本地坐标的哪个矩形里。
##
## 为什么按**内容包围盒**而不是画布缩放：素材是 256×256 的整幅画布，四周大量透明；
## 按画布缩放会让不同角色忽大忽小、脚也踩不到同一高度。这里先量出「真正有像素的范围」，
## 再把这段内容缩到目标高度、脚底对齐格中心下方。

## 图层从下到上的绘制顺序（服装/头饰在上）
const LAYER_ORDER: Array[String] = ["body", "hair", "headgear"]
## 一格多少像素（棋盘口径）
const CELL: float = 32.0
## RimWorld 口径：小人高约 1.6 格。宽度**不硬压**（本套素材宽高比约 0.75，
## 硬压成 0.8 格会明显变形），宽度随素材走，约 1.2 格。
const HEIGHT_CELLS: float = 1.6
## 脚底相对格中心的位置（+ 向下）：小人站在本格偏下，头顶自然溢出到上一格
const FEET_OFFSET_Y: float = 6.0
## 素材只有 south / north / east 三向；西向用东向**水平翻转**
const DIRECTIONS: Array[String] = ["south", "north", "east"]
const DEFAULT_FACING: String = "south"

## 纹理与包围盒缓存（同图只量一次；6 个单位不会反复读 256×256）
static var _texture_cache: Dictionary = {}
static var _bbox_cache: Dictionary = {}

var _layers: Dictionary = {}
var _facing: String = DEFAULT_FACING
var _mirrored: bool = false


## `p_layers` 形如 {body: "res://.../layla_Female", hair: "...", headgear: "..."}（三段路径，不带方向与后缀）。
func setup(p_layers: Dictionary) -> void:
	_layers = p_layers.duplicate()


## 有没有可画的小人（没有 body 就退回自绘圆点）。
func has_sprite() -> bool:
	var body: String = layer_path("body")
	return not body.is_empty() and load_texture(body) != null


## 当前朝向：south / north / east / west。
func facing() -> String:
	return _facing


## 西向是靠东向翻转画的（素材没有 west）。
func is_mirrored() -> bool:
	return _mirrored


func set_facing(direction: String) -> void:
	var normalized: String = direction if DIRECTIONS.has(direction) or direction == "west" else DEFAULT_FACING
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


## 某图层当前朝向的素材路径（不含方向时返回空串）。
func layer_path(layer: String) -> String:
	var base: String = str(_layers.get(layer, ""))
	if base.is_empty():
		return ""
	var dir: String = _facing if DIRECTIONS.has(_facing) else DEFAULT_FACING
	return "%s_%s.png" % [base, dir]


## 当前朝向**真正有像素**的范围（画布坐标，256×256 全图上的一块）。
func content_bbox() -> Rect2:
	var key: String = layer_path("body")
	if _bbox_cache.has(key):
		return _bbox_cache[key] as Rect2
	var union: Rect2 = Rect2()
	var first: bool = true
	for layer: String in LAYER_ORDER:
		var texture: Texture2D = load_texture(layer_path(layer))
		if texture == null:
			continue
		var used: Rect2 = used_rect_of(texture)
		if used.size.x <= 0.0:
			continue
		union = used if first else union.merge(used)
		first = false
	_bbox_cache[key] = union
	return union


## 内容矩形映射到本地坐标后的结果（**不含**画布留白）。测试与血条定位都用它。
func content_rect() -> Rect2:
	var bbox: Rect2 = content_bbox()
	if bbox.size.y <= 0.0:
		return Rect2()
	var scale: float = (HEIGHT_CELLS * CELL) / bbox.size.y
	var width: float = bbox.size.x * scale
	var height: float = bbox.size.y * scale
	return Rect2(Vector2(-width * 0.5, FEET_OFFSET_Y - height), Vector2(width, height))


## 画布矩形（本地坐标）：三层都用这同一个矩形，图层才会严丝合缝对齐。
func canvas_rect() -> Rect2:
	var bbox: Rect2 = content_bbox()
	if bbox.size.y <= 0.0:
		return Rect2()
	var scale: float = (HEIGHT_CELLS * CELL) / bbox.size.y
	var center_x: float = bbox.position.x + bbox.size.x * 0.5
	var origin: Vector2 = Vector2(
		-center_x * scale,
		FEET_OFFSET_Y + (0.0 - bbox.position.y - bbox.size.y) * scale)
	return Rect2(origin, Vector2(256.0, 256.0) * scale)


## 在某个 CanvasItem 的 `_draw()` 里把三层画出来（底 → 顶）。
## `tint` 通过每个 draw 调用的 modulate 生效 —— **不能**用 `canvas.modulate`：
## 那个属性在 _draw 结束后才参与渲染，画完再改回去等于完全没染色（实测三种状态长得一模一样）。
func draw_into(canvas: CanvasItem, tint: Color = Color.WHITE) -> void:
	var rect: Rect2 = canvas_rect()
	if rect.size.x <= 0.0:
		return
	if _mirrored:
		# 西向：把绘制坐标系水平翻一下，然后按翻转后的 x 画同一个矩形
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
		rect = Rect2(Vector2(-rect.position.x - rect.size.x, rect.position.y), rect.size)
	for layer: String in LAYER_ORDER:
		var texture: Texture2D = load_texture(layer_path(layer))
		if texture != null:
			canvas.draw_texture_rect(texture, rect, false, tint)
	if _mirrored:
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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


## 素材里真正有像素的范围（忽略整幅留白）。取不到图时返回空矩形。
static func used_rect_of(texture: Texture2D) -> Rect2:
	var image: Image = texture.get_image()
	if image == null:
		return Rect2()
	return image.get_used_rect()
