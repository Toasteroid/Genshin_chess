class_name PawnSprite
extends RefCounted
## 表现层（UI-17）：棋盘上的**分层小人**。
##
## 一个小人 = 5 层，从底到顶：
##   1. body     通用身体   `preset/bodies/naked_female_{front,side,back}`
##   2. apparel  角色衣物   `game_char_body/layla_Female_{south,east,north}`
##   3. head     通用头部   `preset/heads/female/female_average_normal_{front,side,back}`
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

## 图层优先级（用户 2026-12-04 明确）：头冠 > 头发 > 头 > 衣服 > 身体。
## 绘制顺序从底到顶，因此 apparel 必须在 head 之下；否则衣服会把五官盖掉。
## 小人本体的 5 层（不含武器）。
const BODY_LAYERS: Array[String] = ["body", "apparel", "head", "hair", "headgear"]

## 绘制顺序（底 → 顶）：武器永远画在最上面
## （用户 2026-11-24：正对镜头时武器要在小人图层之上）。
const LAYER_ORDER: Array[String] = ["body", "apparel", "head", "hair", "headgear", "weapon"]

## 武器图层名：贴图是**单一图**（32×32 图标），不分朝向；锚定在「通用头部内容框的下巴中点」，
## 因此头发/衣物/头冠怎么调都不会带动武器（AI 小人的衣物偏移和 preset 不同也不影响）。
const WEAPON_LAYER: String = "weapon"

## 武器默认几何（与调参器 `WEAPON_DEFAULT` 一致）：
## dx/dy = 相对头部内容框下巴中点的画布比例；sx/sy = 相对画布方块的拉伸；rot = 角度（斜放）
const WEAPON_DEFAULT_FIT: Dictionary = {"dx": 0.10, "dy": 0.06, "sx": 0.45, "sy": 0.45, "rot": -18.0}
## 这一层是不是「通用层」（决定用哪套方向后缀）
const COMMON_LAYERS: Array[String] = ["body", "head"]
## 一格多少像素（棋盘口径）
const CELL: float = 32.0
## RimWorld 口径：小人**整体**高约 1.6 格、宽约 0.8 格。
## 注意是「整体」不是「身体」—— 按身体高定尺度会让整只小人放大 33%，宽度直接超过一格（用户 2026-11-23 指出）。
const HEIGHT_CELLS: float = 1.6
## **宽度上限 1 格**（用户：「宽度已经超过1格了」）。
## 本套素材的整体宽高比约 0.75，两条约束里**宽度先到顶**，所以实际高度会是 ~1.35 格。
## 正/背视图的宽度上限（格）。用户 2026-11-23 定：**正面与背面必须 ≤1.00 格**。
const MAX_WIDTH_CELLS: float = 1.0
## 侧视图的宽度上限：侧视的宽度主要由头发/披风决定，不参与约束（只受高度限制）。
const SIDE_MAX_WIDTH_CELLS: float = 3.0
## 头部系不做额外放大：这套素材是**平面拼装**设计的（各层本来就按同一块画布对齐），
## 放大头部会把兜帽撑到 1.4 格宽 —— 那正是用户看到的「太宽」.
const HEAD_SCALE: float = 1.0
## 脚底相对格中心的位置（+ 向下）：小人站在本格偏下，头顶自然溢出到上一格
const FEET_OFFSET_Y: float = 6.0
## 通用层的方向后缀 / 角色层的方向后缀
const COMMON_SUFFIX: Dictionary = {"south": "front", "north": "back", "east": "side"}
const CHAR_SUFFIX: Dictionary = {"south": "south", "north": "north", "east": "east"}
const DEFAULT_FACING: String = "south"
## ===== 图层间相对偏移（用户 2026-11-23 用调参器 `tools/pawn_tuner.html` 摆定）=====
## 结论：**头部系整体上移 25% 画布高度**，身体/衣物不动。
## 为什么必须上移：通用头部是**身体**的一部分，直接平铺会让脸落在胸口位置、
## 被 `apparel` 的兜帽整个盖住（表现为「小人没有脸」）。
## 这套偏移对绝大多数角色通用（同一套素材、同一套画布），换角色时沿用即可。
## 单位＝占画布边长的比例，正数向下；画布 128/256 都适用。
const LAYER_DY_RATIO: Dictionary = {
	"head": -0.25,
	"hair": -0.25,
	"headgear": -0.25,
}

static var _texture_cache: Dictionary = {}
static var _bbox_cache: Dictionary = {}

var _layers: Dictionary = {}
## 是否画「通用裸体」层（角色衣物已自带动/袖时关掉，免得白色身体从裙子里透出来）
var _show_body: bool = true
## 通用头部的额外缩放：AI 生成的角色图层里头的比例可能和 preset 头部不一样，
## 单位 JSON 里可用 `head_scale` 微调（默认 1.0）。
var _head_scale: float = 1.0
## 逐层微调（来自调参器导出）。**按朝向分开**，因为每个方向的图不一样：
##   { south: {hair: {dx, dy, sx, sy}, ...}, east: {...}, north: {...} }
## 也兼容旧写法 { hair: {...} }（视为三个方向通用）。
## dx/dy 是占画布边长的偏移比例，sx/sy 是相对画布方块的拉伸比例；
## 有这一项时**完全覆盖**该层的默认缩放与 LAYER_DY_RATIO 偏移。
var _layer_fit: Dictionary = {}
## 每个角色的层序（默认 LAYER_ORDER）；有些角色的头发要压在衣物上面，可用 JSON 覆盖。
var _layer_order: Array = LAYER_ORDER
## 归一化后的按朝向表：{ "south"/"east"/"north"/"*" : { layer: {..} } }
var _layer_fit_by_dir: Dictionary = {}
## 每层染色（白模素材用）：{"hair": "#6B4A2F", "apparel": "#7A5B3A", ...}
## 值来自单位 JSON 的 pawn.tints；按层乘到贴图上（白模 → 目标颜色）。
var _tints: Dictionary = {}
var _tint_cache: Dictionary = {}
var _facing: String = DEFAULT_FACING
var _mirrored: bool = false


## `p_layers` 形如 {body: "res://.../naked_female", head: ".../female_average_normal", apparel: ..., hair: ..., headgear: ...}。
## 每段都是**不带方向后缀**的路径（各层自己的后缀规则由本类决定）。
func setup(p_layers: Dictionary) -> void:
	_layers = p_layers.duplicate()
	_tints = _layers.get("tints", {}) if _layers.get("tints", {}) is Dictionary else {}
	_tint_cache.clear()
	_show_body = bool(_layers.get("show_body", true))
	_head_scale = float(_layers.get("head_scale", 1.0))
	var raw_fit: Variant = _layers.get("layer_fit", {})
	_layer_fit = raw_fit if raw_fit is Dictionary else {}
	_layer_fit_by_dir = _normalize_layer_fit(_layer_fit)
	var raw_order: Variant = _layers.get("layer_order", [])
	if raw_order is Array and (raw_order as Array).size() > 0:
		var valid: Array = []
		for entry: Variant in (raw_order as Array):
			var name: String = str(entry)
			if name in LAYER_ORDER and not (name in valid):
				valid.append(name)
		_layer_order = valid if valid.size() > 0 else LAYER_ORDER


## 有没有可画的小人：**通用身体**必需；配了 head 层就要有图（角色层可以缺）。
## 动物/单层小人（vol5 哈士奇）只配 body 层，没有 head 也能画。
func has_sprite() -> bool:
	var head_configured: bool = _layers.has("head")
	if head_configured and load_texture(layer_path("head")) == null:
		return false
	if _show_body:
		return load_texture(layer_path("body")) != null
	# 不画通用裸体层（角色衣物自带四肢）：必须有 head 层，否则什么都没得画
	return head_configured


## 是否绘制通用裸体层（默认 true；角色衣物自带四肢时可在单位 JSON 里写 "show_body": false）
func draws_body() -> bool:
	return _show_body


## 实际参与绘制的图层（跳过被关掉的裸体层）。
func active_layers() -> Array:
	var out: Array = []
	for layer: String in _layer_order:
		if layer == "body" and not _show_body:
			continue
		if layer == WEAPON_LAYER and not has_weapon():
			continue   # 没拿武器就不占一层
		out.append(layer)
	# 单位 JSON 里的 layer_order 可能没写 weapon（AI 角色就是手写的 5 层）：有武器就补上
	if has_weapon() and not out.has(WEAPON_LAYER):
		if weapon_below():
			out.push_front(WEAPON_LAYER)
		else:
			out.append(WEAPON_LAYER)
	elif has_weapon():
		# 已经在列表里：按本朝向的规则把它挪到最前/最后
		out.erase(WEAPON_LAYER)
		if weapon_below():
			out.push_front(WEAPON_LAYER)
		else:
			out.append(WEAPON_LAYER)
	return out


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
	# 武器是单一图（不按朝向切），其余层才有方向后缀
	if layer == WEAPON_LAYER:
		return "%s.png" % base
	# 后缀规则看**素材路径**：preset 素材用 front/side/back，角色专用素材用 south/east/north。
	# 只按层类别判断会让「preset 的 hair/apparel/headgear」去找 _south.png（不存在）→ 整层被跳过（阿廖莎没衣服）。
	var use_common: bool = COMMON_LAYERS.has(layer) or base.contains("/preset/")
	var suffix_table: Dictionary = COMMON_SUFFIX if use_common else CHAR_SUFFIX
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
	var body_bottom_frac: float = bbox.end.y / canvas_h   # 兜底：没有可见内容时用它
	# 尺度按**整体内容高**定（1.6 格），不是按身体高 —— 否则整只小人放大、宽度超过一格
	var content: Rect2 = _content_frac_bounds()
	if content.size.x <= 0.0 or content.size.y <= 0.0:
		return Rect2()
	# 两条约束取更紧的一条：宽度不超过上限、高度不超过 1.6 格
	var by_height: float = (HEIGHT_CELLS * CELL) / content.size.y
	var max_w_cells: float = _max_width_cells_for_facing()
	var by_width: float = (max_w_cells * CELL) / content.size.x
	var world: float = minf(by_height, by_width)
	# 单层动物（如 vol5 哈士奇）：三视图美术比例差很大（正面 42×107 细长、侧面 121×82 短宽），
	# 按各自朝向分别定缩放会让「转身时忽大忽小 / 侧视巨大」。改为**全朝向统一画布尺度**：
	# 取三个朝向的所有约束里最紧的一个，转身只换图不改大小（用户 2026-12-30 第 2 轮 bug 5）。
	if not _is_humanoid_layers():
		world = _uniform_body_only_world(world)
	return Rect2(
		Vector2(-world * 0.5, FEET_OFFSET_Y - body_bottom_frac * world),
		Vector2(world, world))


## 当前朝向的宽度上限（格）。用户 2026-12-30 第 2 轮 bug 5：哈士奇侧视图异常巨大 ——
## 侧视上限 SIDE_MAX_WIDTH_CELLS=3 只适用于「人形分层小人」（有 head/apparel/hair/headgear 层，
## 侧视主要由头发/披风撑宽）；只配 body 层的单层动物（哈士奇）前后左右统一按 MAX_WIDTH_CELLS（1 格）限宽，
## 否则短而宽的侧视图会按「高 1.6 格」被放大成 2~3 格宽。数据可用 pawn.max_width_cells / side_max_width_cells 覆盖。
func _max_width_cells_for_facing() -> float:
	var custom: float = float(_layers.get("max_width_cells", 0.0))
	if custom > 0.0:
		return custom
	if _facing == "east":
		var side_custom: float = float(_layers.get("side_max_width_cells", 0.0))
		if side_custom > 0.0:
			return side_custom
		if _is_humanoid_layers():
			return SIDE_MAX_WIDTH_CELLS
	return MAX_WIDTH_CELLS


## 单层（仅 body）小人：在 south/north/east 三个朝向下取统一画布世界尺寸（px）——所有朝向的
## 宽 ≤ MAX_WIDTH_CELLS（或数据覆盖 max_width_cells）、高 ≤ HEIGHT_CELLS 同时成立里最紧的那个；
## 三视图共用同一尺度，转身不忽大忽小。facing 临时切换后恢复。
func _uniform_body_only_world(fallback_world: float) -> float:
	var saved_facing: String = _facing
	var world: float = fallback_world
	var max_w_cells: float = float(_layers.get("max_width_cells", 0.0))
	if max_w_cells <= 0.0:
		max_w_cells = MAX_WIDTH_CELLS
	for facing: String in ["south", "north", "east"]:
		_facing = facing
		var bounds: Rect2 = _content_frac_bounds()
		if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
			continue
		var by_height: float = (HEIGHT_CELLS * CELL) / bounds.size.y
		var by_width: float = (max_w_cells * CELL) / bounds.size.x
		world = minf(world, minf(by_height, by_width))
	_facing = saved_facing
	return world


## 是否人形分层小人（除 body 外还有 head / apparel / hair / headgear 任一非空图层）。
func _is_humanoid_layers() -> bool:
	for layer: String in ["head", "apparel", "hair", "headgear"]:
		if not str(_layers.get(layer, "")).is_empty():
			return true
	return false


## 所有层在画布里的「并集占比」（0~1，含各层自己的偏移与头部放大）。
## 缩放就是按这个并集定的，保证**整只小人**高 1.6 格。
func _content_frac_bounds() -> Rect2:
	var union: Rect2 = Rect2()
	var first: bool = true
	for layer: String in active_layers():
		if layer == WEAPON_LAYER:
			continue   # 武器不参与尺度计算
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
	var fit: Vector4 = _layer_fit_of(layer)
	var center: Vector2 = Vector2(0.5, 0.5)
	# 以画布中心为轴心缩放（X/Y 可不同），再叠加本层偏移
	var sc: Vector2 = Vector2(fit.z, fit.w)
	var pos: Vector2 = (used.position / Vector2(canvas_w, canvas_h) - center) * sc + center
	pos += Vector2(fit.x, fit.y)
	return Rect2(pos, used.size / Vector2(canvas_w, canvas_h) * sc)


## 把 `layer_fit` 归一化成按朝向的表。
## 含 south/east/north 任一键 -> 视为按方向；否则视为三个方向通用（放在 "*" 下）。
func _normalize_layer_fit(raw: Dictionary) -> Dictionary:
	var by_dir: Dictionary = {}
	if raw.is_empty():
		return by_dir
	var dir_keys: Array = ["south", "east", "north"]
	var has_dirs: bool = false
	for key: String in dir_keys:
		if raw.has(key):
			has_dirs = true
			break
	if not has_dirs:
		by_dir["*"] = raw
		return by_dir
	for key: String in dir_keys:
		var entry: Variant = raw.get(key, null)
		if entry is Dictionary:
			by_dir[key] = entry
	return by_dir


## 取某层在当前朝向下的微调字典（西向复用东向），没有则返回空。
func _fit_entry(layer: String) -> Dictionary:
	var key: String = _facing
	var table: Variant = _layer_fit_by_dir.get(key, null)
	if not (table is Dictionary):
		table = _layer_fit_by_dir.get("*", null)
	if not (table is Dictionary):
		return {}
	var entry: Variant = (table as Dictionary).get(layer, null)
	return entry if entry is Dictionary else {}


## 某层的最终几何：Vector4(dx, dy, sx, sy)。
## 优先用 layer_fit 里的逐层微调；没有就退回「HEAD_SCALE × head_scale」+ LAYER_DY_RATIO。
func _layer_fit_of(layer: String) -> Vector4:
	var base: float = _layer_scale(layer)
	var dx: float = 0.0
	var dy: float = float(LAYER_DY_RATIO.get(layer, 0.0))
	var sx: float = base
	var sy: float = base
	var d: Dictionary = _fit_entry(layer)
	if not d.is_empty():
		dx = float(d.get("dx", dx))
		dy = float(d.get("dy", dy))
		sx = float(d.get("sx", sx))
		sy = float(d.get("sy", sy))
	return Vector4(dx, dy, sx, sy)


## 武器参数表（按朝向；`*` 表示三个方向通用；没有就是空）。
func _weapon_entry() -> Dictionary:
	var raw: Variant = _layers.get("weapon_fit", {})
	var table: Dictionary = raw if raw is Dictionary else {}
	if table.has(_facing) and table[_facing] is Dictionary:
		table = table[_facing] as Dictionary
	elif table.has("*") and table["*"] is Dictionary:
		table = table["*"] as Dictionary
	return table


## 武器层几何：Vector4(dx, dy, sx, sy)，角度另取 `weapon_rotation()`。
## 来源 `pawn.weapon_fit`（按朝向），没有就用 WEAPON_DEFAULT_FIT。
func _weapon_fit() -> Vector4:
	var entry: Dictionary = _weapon_entry()
	return Vector4(
		float(entry.get("dx", WEAPON_DEFAULT_FIT["dx"])),
		float(entry.get("dy", WEAPON_DEFAULT_FIT["dy"])),
		float(entry.get("sx", WEAPON_DEFAULT_FIT["sx"])),
		float(entry.get("sy", WEAPON_DEFAULT_FIT["sy"])))


## 武器旋转角度（度，正 = 顺时针）。默认 -18°（斜放）。
func weapon_rotation() -> float:
	return float(_weapon_entry().get("rot", WEAPON_DEFAULT_FIT["rot"]))


## 本朝向武器是否画在**最下层**（背面向镜头时被身体挡住，用户 2026-11-24 要求）。
## 默认规则：**任何小人背向（north）一律把武器放最内层**，不再依赖每个单位单独配数据——
## 敌人/后续新角色的 pawn 数据只有 body/head/apparel 路径，漏配 `weapon_below_dirs` 时
## 曾导致背对镜头武器仍画在最外层。
## 数据 `pawn.weapon_below_dirs` 仍可显式覆盖（如 ["north", ...] 或 [] 取消）。
func weapon_below() -> bool:
	if not _layers.has("weapon_below_dirs"):
		return _facing == "north"
	var raw: Variant = _layers.get("weapon_below_dirs")
	if not (raw is Array):
		return _facing == "north"
	return (raw as Array).has(_facing)


## 有没有武器贴图（没有就不画武器）。
func has_weapon() -> bool:
	return not str(_layers.get(WEAPON_LAYER, "")).is_empty()


## 运行期指定武器贴图（装备变化时用；路径不带后缀，加 .png）。
func set_weapon(sprite_path: String) -> void:
	if sprite_path.is_empty():
		_layers.erase(WEAPON_LAYER)
	else:
		_layers[WEAPON_LAYER] = sprite_path


## 武器锚点：把「被抱起来的单位」放到武器的位置上（本地坐标 center + 角度）。
## 用户口径（2026-12-05）：抱人套用和武器一样的锚点动作，所以直接复用 weapon_rect/rot。
func weapon_anchor() -> Dictionary:
	var rect: Rect2 = weapon_rect()
	var center: Vector2 = rect.get_center()
	var angle: float = deg_to_rad(weapon_rotation())
	if _mirrored:
		center.x = -center.x
		angle = -angle
	return {"center": center, "angle": angle, "available": rect.size.x > 0.0}


## 枪口点（本地坐标）：武器内容的**右缘中点**（图标默认枪口朝右），按 rot 旋转、镜像时翻 x。
## 子弹从这一点出发（用户 2026-11-24 要求）。
func muzzle_point() -> Vector2:
	var rect: Rect2 = weapon_rect()
	if rect.size.x <= 0.0:
		return Vector2.ZERO
	var texture: Texture2D = load_texture(layer_path(WEAPON_LAYER))
	var tip_frac: Vector2 = Vector2(1.0, 0.5)
	if texture != null:
		var used: Rect2 = used_rect_of(texture)
		var img: Vector2 = Vector2(float(texture.get_width()), float(texture.get_height()))
		if used.size.x > 0.0 and img.x > 0.0 and img.y > 0.0:
			tip_frac = Vector2(used.end.x / img.x, (used.position.y + used.size.y * 0.5) / img.y)
	var point: Vector2 = rect.position + tip_frac * rect.size
	var center: Vector2 = rect.get_center()
	var angle: float = deg_to_rad(weapon_rotation())
	if _mirrored:
		point.x = -point.x
		center.x = -center.x
		angle = -angle
	return center + (point - center).rotated(angle)


## 武器矩形（本地坐标）：锚定「头部内容框的下巴中点」+ 相对偏移。
## **不跟头发/衣物/头冠走** —— 用户要求绑定 preset 的头和身子。
func weapon_rect() -> Rect2:
	var canvas: Rect2 = canvas_rect()
	if canvas.size.x <= 0.0:
		return Rect2()
	var head: Rect2 = _layer_rect("head")
	var anchor: Vector2 = Vector2(0.0, -canvas.size.y * 0.5)
	if head.size.x > 0.0:
		anchor = Vector2(head.get_center().x, head.end.y)
	var fit: Vector4 = _weapon_fit()
	var center: Vector2 = anchor + Vector2(fit.x * canvas.size.x, fit.y * canvas.size.y)
	var size: Vector2 = Vector2(canvas.size.x * fit.z, canvas.size.y * fit.w)
	return Rect2(center - size * 0.5, size)
func _layer_scale(layer: String) -> float:
	if layer == "head":
		return HEAD_SCALE * _head_scale
	return HEAD_SCALE if layer in ["hair", "headgear"] else 1.0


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
	for layer: String in active_layers():
		if layer == WEAPON_LAYER:
			continue   # 武器不算「小人本体」的外接框
		var rect: Rect2 = _layer_rect(layer)
		if rect.size.x <= 0.0:
			continue
		union = rect if first else union.merge(rect)
		first = false
	return union




## 画武器（单层，斜放）。背面时由 draw_into 在身体**之前**调用；正面/侧面在之后。
func _draw_weapon(canvas_item: CanvasItem, tint: Color) -> void:
	if not has_weapon():
		return
	var weapon_texture: Texture2D = load_texture(layer_path(WEAPON_LAYER))
	if weapon_texture == null:
		return
	var wrect: Rect2 = weapon_rect()
	if wrect.size.x <= 0.0:
		return
	var wcenter: Vector2 = wrect.get_center()
	var angle: float = deg_to_rad(weapon_rotation())
	var flip: Vector2 = Vector2.ONE
	if _mirrored:
		wcenter.x = -wcenter.x
		angle = -angle
		flip = Vector2(-1.0, 1.0)
	canvas_item.draw_set_transform(wcenter, angle, flip)
	canvas_item.draw_texture_rect(
		weapon_texture,
		Rect2(Vector2(-wrect.size.x * 0.5, -wrect.size.y * 0.5), wrect.size),
		false, tint)
	# 恢复：镜像时回到镜像变换，否则单位矩阵
	canvas_item.draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0) if _mirrored else Vector2.ONE)


## 上一次 draw_into 实际画出的层（按绘制顺序）。
## 测试/调试用：「某层被漏画」和「层序错了」都能直接断言，不必靠肉眼看截图。
var last_drawn_layers: Array = []


## 在某个 CanvasItem 的 `_draw()` 里把各层画出来（底 → 顶）。
## `tint` 通过每个 draw 调用的 modulate 生效 —— **不能**用 `canvas.modulate`：
## 那个属性在 _draw 结束后才参与渲染，画完再改回去等于完全没染色。
func draw_into(canvas_item: CanvasItem, tint: Color = Color.WHITE) -> void:
	last_drawn_layers = []
	var canvas: Rect2 = canvas_rect()
	if canvas.size.x <= 0.0:
		return
	# 关键：每一层都把**整张画布**铺进同一个正方形（不是铺进它自己的内容框）。
	# 早先错写成 "铺进内容框" —— 那等于把整张 256 图压进它自己的包围盒，
	# 结果每层都被拉伸/错位（兜帽只剩一半、头发盖到脸上）。
	if _mirrored:
		canvas_item.draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
		canvas = Rect2(Vector2(-canvas.position.x - canvas.size.x, canvas.position.y), canvas.size)
	# 背面向镜头时武器在身体后面（用户 2026-11-24）：先画武器，再画身体
	if weapon_below():
		_draw_weapon(canvas_item, tint)
		if has_weapon():
			last_drawn_layers.append(WEAPON_LAYER)
	for layer: String in active_layers():
		if layer == WEAPON_LAYER:
			continue   # 武器由 _draw_weapon 单独画（顺序见 weapon_below）
		var texture: Texture2D = load_texture(layer_path(layer))
		if texture == null:
			continue
		# 每层的**缩放**与**偏移**都要在这里生效：
		# 早先只给了 dy、没给 scale —— 于是单位 JSON 里的 head_scale、
		# 以及调参器里的每层 scale 全都画不出来（改了看起来没变化）。
		var fit: Vector4 = _layer_fit_of(layer)
		var size: Vector2 = Vector2(canvas.size.x * fit.z, canvas.size.y * fit.w)
		var center: Vector2 = canvas.get_center() + Vector2(fit.x * canvas.size.x, fit.y * canvas.size.y)
		var rect: Rect2 = Rect2(center - size * 0.5, size)
		canvas_item.draw_texture_rect(texture, rect, false, tint * tint_of(layer))
		last_drawn_layers.append(layer)
	# 正面/侧面：武器压在小人之上（背面已在循环前画过）
	if not weapon_below():
		_draw_weapon(canvas_item, tint)
		if has_weapon():
			last_drawn_layers.append(WEAPON_LAYER)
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


## 某层的染色（默认白色 = 不染色）。白模素材靠它变成目标颜色。
func tint_of(layer: String) -> Color:
	if _tint_cache.has(layer):
		return _tint_cache[layer]
	var raw: Variant = _tints.get(layer, Color.WHITE)
	var color: Color = Color.WHITE
	if raw is Color:
		color = raw
	elif str(raw).begins_with("#"):
		color = Color(str(raw))
	_tint_cache[layer] = color
	return color
