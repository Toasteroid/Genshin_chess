class_name HeroPortrait
extends Control
## 表现层：当前操控角色的头像（UI-09）。
##
## 素材规范（用户 2026-11-21 确认）：
##   · 三种头像框（shield / strike / support）与所有大头照统一为 **256×256**；
##   · 两者都**已覆盖回原位**：框在 `assets/ui/button/`，大头照在 `assets/ui/avatar/avatar_pic/`；
##     烘焙前的原图备份在 `_vendor/originals/`（不入库）；
##   · UI 内部一律按 256 逻辑坐标绘制，再整体缩放到控件实际大小。
##
## **真遮罩**：大头照不是靠「内缩 + 恰好不溢出」来避免出框，而是用一个圆角窗口节点
## （`clip_children = CLIP_CHILDREN_ONLY`）真正裁剪 —— 无论照片构图怎么偏、比例多怪，
## 都只会在窗口内显示。头像框再画在这个窗口之上。

const LOGICAL_SIZE: float = 256.0
## 大头照窗口相对头像框的内缩比例（框的内圈压住照片边缘）
const PORTRAIT_INSET: float = 0.14
## 窗口圆角半径占窗口边长的比例（0.5 = 圆形窗口）
const CORNER_RATIO: float = 0.24
const FRAME_DIR: String = "res://assets/ui/button/"
const PORTRAIT_DIR: String = "res://assets/ui/avatar/avatar_pic/"

var frame_path: String = ""
var portrait_path: String = ""

var _clip: Control = null
var _portrait: TextureRect = null
var _frame_overlay: Control = null
var _frame_texture: Texture2D = null


func _ready() -> void:
	_ensure_nodes()


## 按「定位 + 头像名」配置。两个都会做存在性校验，缺了不会崩。
func configure(role: String, avatar_name: String) -> void:
	frame_path = "%savatar_frame_%s.png" % [FRAME_DIR, role] if not role.is_empty() else ""
	portrait_path = "%s%s.png" % [PORTRAIT_DIR, avatar_name] if not avatar_name.is_empty() else ""
	_ensure_nodes()
	_frame_texture = _load_texture(frame_path)
	var portrait_texture: Texture2D = _load_texture(portrait_path)
	_portrait.texture = portrait_texture
	_frame_overlay.queue_redraw()
	_clip.queue_redraw()
	queue_redraw()


func has_portrait() -> bool:
	return _portrait != null and _portrait.texture != null


func has_frame() -> bool:
	return _frame_texture != null


## 遮罩是否真的生效：大头照必须是「裁剪节点」的子节点，且裁剪节点只做裁剪不显示自己。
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


## 懒建节点：裁剪窗口（画圆角矩形定义形状）→ 大头照；再加一个可见的头像框盖在上面。
func _ensure_nodes() -> void:
	if _clip != null:
		_sync_layout()
		return
	_clip = PortraitClip.new()
	_clip.name = "PortraitClip"
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)

	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_portrait)

	_frame_overlay = PortraitClip.new()
	_frame_overlay.name = "FrameOverlay"
	_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame_overlay)
	_sync_layout()


	var clip_owner: PortraitClip = _clip as PortraitClip
	if clip_owner != null:
		clip_owner.inset_ratio = PORTRAIT_INSET
		clip_owner.corner_ratio = CORNER_RATIO
	var overlay_owner: PortraitClip = _frame_overlay as PortraitClip
	if overlay_owner != null:
		overlay_owner.inset_ratio = 0.0
		overlay_owner.corner_ratio = 0.0
		overlay_owner.texture_provider = func() -> Texture2D: return _frame_texture


func _sync_layout() -> void:
	if _clip == null or _portrait == null or _frame_overlay == null:
		return
	var side: float = minf(size.x, size.y)
	var origin: Vector2 = Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	var inset: float = side * PORTRAIT_INSET
	_clip.position = origin
	_clip.size = Vector2(side, side)
	_portrait.position = Vector2(inset, inset)
	_portrait.size = Vector2(side - inset * 2.0, side - inset * 2.0)
	_frame_overlay.position = origin
	_frame_overlay.size = Vector2(side, side)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_layout()


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 内部：既当「裁剪形状的定义者」（clip_children），也当「可见贴图」（overlay）用。
## 形状 = 一个圆角矩形；inset_ratio > 0 时收进内圈，用来当大头照窗口。
class PortraitClip extends Control:
	var inset_ratio: float = 0.0
	var corner_ratio: float = 0.24
	## 可见贴图（overlay 用）；为 null 表示只定义裁剪形状，自己不显示
	var texture_provider: Callable = Callable()

	func _draw() -> void:
		var side: float = minf(size.x, size.y)
		if side <= 0.0:
			return
		var inset: float = side * inset_ratio
		var inner: float = side - inset * 2.0
		if inner <= 0.0:
			return
		# 用 StyleBoxFlat 画圆角矩形：它既定义裁剪形状（clip_children），也能被看见
		var box: StyleBoxFlat = StyleBoxFlat.new()
		var radius: int = int(inner * corner_ratio)
		box.corner_radius_top_left = radius
		box.corner_radius_top_right = radius
		box.corner_radius_bottom_left = radius
		box.corner_radius_bottom_right = radius
		box.bg_color = Color(1, 1, 1, 1)
		draw_style_box(box, Rect2(Vector2(inset, inset), Vector2(inner, inner)))
		var texture: Texture2D = texture_provider.call() if texture_provider.is_valid() else null
		if texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, Vector2(side, side)), false)