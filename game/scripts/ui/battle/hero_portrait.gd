class_name HeroPortrait
extends Control
## 表现层：当前操控角色的头像（UI-09）。
##
## 素材规范（用户 2026-11-21 确认）：头像框与大头照统一 256×256，且都已覆盖回原位
## （框在 `assets/ui/button/`、大头照在 `assets/ui/avatar/avatar_pic/`，原图在 `_vendor/originals/`）。
##
## **三种框形状不同**（这是踩过的坑）：
##   · shield  = 菱形深色底板 + 四角装饰
##   · support = 方框 + 四角装饰
##   · strike  = 圆环
## 所以不能用同一个「白色圆角矩形」去套 —— 会变成一块白板。
## 正确画法：**先画框，再把大头照裁剪成内窗形状画在框之上**。
## 框的装饰在裁剪区域之外，因此不会被照片盖住。

const LOGICAL_SIZE: float = 256.0
const FRAME_DIR: String = "res://assets/ui/button/"
const PORTRAIT_DIR: String = "res://assets/ui/avatar/avatar_pic/"

## 每种定位的内窗形状与内缩比例（相对 256 逻辑边长）。
## 数值按美术帧的实际留白调，改这里即可，不用动结构。
const WINDOW_BY_ROLE: Dictionary = {
	"shield": {"shape": "diamond", "inset": 0.10},
	"support": {"shape": "square", "inset": 0.10},
	"strike": {"shape": "circle", "inset": 0.09},
	"": {"shape": "square", "inset": 0.10},
}

var frame_path: String = ""
var portrait_path: String = ""
var window_shape: String = "square"
var window_inset: float = 0.10

var _frame_layer: Control = null
var _clip: Control = null
var _portrait: TextureRect = null
var _frame_texture: Texture2D = null


func _ready() -> void:
	_ensure_nodes()


## 按「定位 + 头像名」配置。素材缺失时安静降级，不崩。
func configure(role: String, avatar_name: String) -> void:
	frame_path = "%savatar_frame_%s.png" % [FRAME_DIR, role] if not role.is_empty() else ""
	portrait_path = "%s%s.png" % [PORTRAIT_DIR, avatar_name] if not avatar_name.is_empty() else ""
	var window: Dictionary = WINDOW_BY_ROLE.get(role, WINDOW_BY_ROLE[""])
	window_shape = str(window["shape"])
	window_inset = float(window["inset"])
	_ensure_nodes()
	_frame_texture = _load_texture(frame_path)
	_portrait.texture = _load_texture(portrait_path)
	_frame_layer.queue_redraw()
	_clip.queue_redraw()
	queue_redraw()


func has_portrait() -> bool:
	return _portrait != null and _portrait.texture != null


func has_frame() -> bool:
	return _frame_texture != null


## 遮罩是否真的生效：大头照必须是「只做裁剪」节点的子节点。
func is_portrait_masked() -> bool:
	return _clip != null and _portrait != null \
		and _portrait.get_parent() == _clip \
		and _clip.clip_children == CanvasItem.CLIP_CHILDREN_ONLY


func texture_size_of(texture: Texture2D) -> Vector2i:
	if texture == null:
		return Vector2i.ZERO
	return Vector2i(texture.get_width(), texture.get_height())


func portrait_size() -> Vector2i:
	return texture_size_of(_portrait.texture if _portrait != null else null)


func frame_size() -> Vector2i:
	return texture_size_of(_frame_texture)


## 节点顺序 = 绘制顺序：先框（下层），再「裁剪节点 + 大头照」（上层）。
func _ensure_nodes() -> void:
	if _clip != null:
		_sync_layout()
		return
	_frame_layer = FrameLayer.new()
	_frame_layer.name = "FrameLayer"
	_frame_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_layer.owner_portrait = self
	add_child(_frame_layer)

	_clip = PortraitClip.new()
	_clip.name = "PortraitClip"
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.owner_portrait = self
	add_child(_clip)

	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_portrait)
	_sync_layout()


func _sync_layout() -> void:
	if _clip == null or _portrait == null or _frame_layer == null:
		return
	var side: float = minf(size.x, size.y)
	var origin: Vector2 = Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	var inset: float = side * window_inset
	_frame_layer.position = origin
	_frame_layer.size = Vector2(side, side)
	_clip.position = origin
	_clip.size = Vector2(side, side)
	_portrait.position = Vector2(inset, inset)
	_portrait.size = Vector2(side - inset * 2.0, side - inset * 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_layout()


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 只画头像框本身（下层）。
class FrameLayer extends Control:
	var owner_portrait: HeroPortrait = null

	func _draw() -> void:
		if owner_portrait == null or owner_portrait._frame_texture == null:
			return
		var side: float = minf(size.x, size.y)
		if side <= 0.0:
			return
		draw_texture_rect(owner_portrait._frame_texture,
			Rect2(Vector2.ZERO, Vector2(side, side)), false)


## 只定义裁剪形状（自己不显示，CLIP_CHILDREN_ONLY），形状按角色而定。
class PortraitClip extends Control:
	var owner_portrait: HeroPortrait = null

	func _draw() -> void:
		if owner_portrait == null:
			return
		var side: float = minf(size.x, size.y)
		if side <= 0.0:
			return
		var inset: float = side * owner_portrait.window_inset
		var inner: float = side - inset * 2.0
		if inner <= 0.0:
			return
		var center: Vector2 = Vector2(side, side) * 0.5
		var white: Color = Color(1, 1, 1, 1)
		match owner_portrait.window_shape:
			"diamond":
				# 菱形：四个顶点朝上/下/左/右
				var half: float = inner * 0.5
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(0, -half),
					center + Vector2(half, 0),
					center + Vector2(0, half),
					center + Vector2(-half, 0),
				]), white)
			"circle":
				draw_circle(center, inner * 0.5, white)
			_:
				# 方框：圆角矩形
				var box: StyleBoxFlat = StyleBoxFlat.new()
				var radius: int = int(inner * 0.16)
				box.corner_radius_top_left = radius
				box.corner_radius_top_right = radius
				box.corner_radius_bottom_left = radius
				box.corner_radius_bottom_right = radius
				box.bg_color = white
				draw_style_box(box, Rect2(Vector2(inset, inset), Vector2(inner, inner)))