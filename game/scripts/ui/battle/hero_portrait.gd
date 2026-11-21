class_name HeroPortrait
extends Control
## 表现层：当前操控角色的头像（UI-09）。
##
## 素材规范（用户 2026-11-21 确认）：
##   · 三种头像框（shield / strike / support）与所有大头照统一为 **256×256**，
##     归一化副本在 `assets/ui/avatar/normalized/`（原始文件保留不动）；
##   · UI 内部一律按 256 逻辑坐标绘制，再整体缩放到控件实际大小。
##
## 谁决定用哪张：`BattleScenario.role_of()` / `avatar_of()`（数据在 JSON 里）。
## 本类不认识角色，只认识「给我一个路径我就画」。

const LOGICAL_SIZE: float = 256.0
## 大头照相对头像框的内缩比例：让框的内圈压住照片边缘（遮挡处理）
const PORTRAIT_INSET: float = 0.14
const NORMALIZED_DIR: String = "res://assets/ui/avatar/normalized/"

var frame_path: String = ""
var portrait_path: String = ""
var _frame: Texture2D = null
var _portrait: Texture2D = null


## 按「定位 + 头像名」配置。两个都会做存在性校验，缺了不会崩。
func configure(role: String, avatar_name: String) -> void:
	frame_path = "%savatar_frame_%s.png" % [NORMALIZED_DIR, role] if not role.is_empty() else ""
	portrait_path = "%s%s.png" % [NORMALIZED_DIR, avatar_name] if not avatar_name.is_empty() else ""
	_frame = _load_texture(frame_path)
	_portrait = _load_texture(portrait_path)
	queue_redraw()


func has_portrait() -> bool:
	return _portrait != null


func has_frame() -> bool:
	return _frame != null


## 素材原始尺寸（测试用：必须是统一的 256×256）。
func texture_size_of(texture: Texture2D) -> Vector2i:
	if texture == null:
		return Vector2i.ZERO
	return Vector2i(texture.get_width(), texture.get_height())


func portrait_size() -> Vector2i:
	return texture_size_of(_portrait)


func frame_size() -> Vector2i:
	return texture_size_of(_frame)


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	if side <= 0.0:
		return
	var scale: float = side / LOGICAL_SIZE
	var inner: float = LOGICAL_SIZE * PORTRAIT_INSET
	var inner_size: float = LOGICAL_SIZE - inner * 2.0
	var origin: Vector2 = Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	# 先画大头照（内缩，让框压住边缘），再画头像框
	if _portrait != null:
		draw_texture_rect(_portrait, Rect2(
			origin + Vector2(inner, inner) * scale,
			Vector2(inner_size, inner_size) * scale), false)
	if _frame != null:
		draw_texture_rect(_frame, Rect2(origin, Vector2(side, side)), false)


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
