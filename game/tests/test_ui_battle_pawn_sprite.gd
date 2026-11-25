extends SceneTree
## UI-17 验收：棋盘上的分层小人（竖直切片，目前只有 Layla 有素材）。
##
## 守的是这几件事：
##   1. 尺寸口径：**高 1.6 格**（RimWorld 口径），宽随素材、不硬压变形；
##   2. 脚底站在本格内，头顶**溢出到上一格**（这是要的效果，不是 bug）；
##   3. 三层（body / hair / headgear）用**同一个画布矩形**，所以严丝合缝；
##   4. 3 向素材 + 西向翻转；
##   5. **素材缺失就退回自绘圆点**，不许崩、不许空白。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== UI-17 分层小人（PawnSprite）===")
	_test_layla_layers()
	_test_weapon_layer()
	_test_weapon_muzzle_and_order()
	await _test_weapon_actually_drawn()
	_test_geometry()
	_test_facing()
	_test_fallback()
	_test_unit_view_integration()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)




## 真跑一遍 draw_into 的探针（CanvasItem 只能在 _draw 里画）。
## 用途：抓「某一层根本没画」这类 bug —— 2026-11-24 就发生过武器层的绘制调用被删丢。
class CanvasProbe:
	extends Node2D
	var sprite: PawnSprite = null
	var drawn: Array = []
	func _draw() -> void:
		if sprite != null:
			sprite.draw_into(self)
			drawn = sprite.last_drawn_layers.duplicate()


func _layla_layers() -> Dictionary:
	var config: Dictionary = ConfigLoader.read_json("res://data/units/layla.json")
	return config.get("pawn", {}) as Dictionary


func _make_sprite() -> PawnSprite:
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(_layla_layers())
	return sprite


## 1. 素材齐全：三段路径 × 三个方向都在
func _test_layla_layers() -> void:
	var layers: Dictionary = _layla_layers()
	_check("Layla 配了 5 层（通用身体/头部 + 角色衣物/头发/头冠）",
		PawnSprite.BODY_LAYERS.size() == 5
		and layers.has("body") and layers.has("head") and layers.has("apparel")
		and layers.has("hair") and layers.has("headgear"))
	_check("通用身体用的是 preset/bodies 里的裸体（不是角色衣物）",
		str(layers["body"]).contains("preset/bodies/naked_female")
		and str(layers["head"]).contains("preset/heads/female"))
	var sprite: PawnSprite = _make_sprite()
	_check("能识别出有小人素材", sprite.has_sprite())
	var missing: PackedStringArray = PackedStringArray()
	for direction: String in ["south", "north", "east"]:
		sprite.set_facing(direction)
		for layer: String in PawnSprite.LAYER_ORDER:
			if layer == PawnSprite.WEAPON_LAYER:
				continue   # 武器是单一图，不分方向（单独断言）
			var path: String = sprite.layer_path(layer)
			if path.is_empty() or not ResourceLoader.exists(path):
				missing.append("%s/%s" % [direction, layer])
	_check("三个方向 × 三层素材都存在（缺：%s）" % str(missing), missing.is_empty())


## 2. 几何：高 1.6 格、脚底在本格内、三层同框
func _test_geometry() -> void:
	var sprite: PawnSprite = _make_sprite()
	var body: Rect2 = sprite.body_rect()
	var rect: Rect2 = sprite.content_rect()
	# 尺度口径（用户 2026-11-23 纠正两次）：
	#   ① 按**整体**定尺度，不是按身体（按身体会把整只放大 33%，宽度超过一格）；
	#   ② 宽度**硬上限 1 格**；本套素材整体宽高比 ~0.75，所以宽度先到顶，高度约 1.47 格。
	_check("整体宽 = 1 格上限（%.2f 格）" % (rect.size.x / PawnSprite.CELL),
		rect.size.x <= PawnSprite.MAX_WIDTH_CELLS * PawnSprite.CELL + 0.01)
	_check("整体高不超过 1.6 格（%.2f 格）" % (rect.size.y / PawnSprite.CELL),
		rect.size.y <= PawnSprite.HEIGHT_CELLS * PawnSprite.CELL + 0.01)
	_check("身体比整体小（头发/兜帽叠在上面）", rect.size.y > body.size.y)
	_check("身体宽约 0.7 格（%.2f 格）" % (body.size.x / PawnSprite.CELL),
		body.size.x / PawnSprite.CELL > 0.55 and body.size.x / PawnSprite.CELL < 0.9)

	# 头部系必须整体上移：通用头部是「身体」的一部分，平铺会让脸落在胸口、被兜帽盖住
	# （用户 2026-11-23 用调参器摆定：head/hair/headgear 各 -25% 画布）。
	_check("头部系有整体上移（head dy = %.2f）" % float(PawnSprite.LAYER_DY_RATIO.get("head", 0.0)),
		float(PawnSprite.LAYER_DY_RATIO.get("head", 0.0)) <= -0.1)
	var head_rect: Rect2 = sprite._layer_rect("head")
	_check("头部中心明显高于身体中心（脸在兜帽开口处，不在胸口）",
		head_rect.get_center().y < body.get_center().y - 5.0)
	_check("头部底边不高于身体顶边太多（头是坐在肩上的，不是飘着）",
		head_rect.end.y > body.position.y - 1.0)
	_check("宽度随素材、不硬压（%.1f px ≈ %.2f 格）" % [rect.size.x, rect.size.x / PawnSprite.CELL],
		rect.size.x > PawnSprite.CELL * 0.8 and rect.size.x < PawnSprite.CELL * 1.5)
	_check("脚底落在本格内（y=%.1f < 半格 16）" % rect.end.y,
		rect.end.y <= PawnSprite.CELL * 0.5)
	_check("头顶溢出到上一格（y=%.1f < -16）" % rect.position.y,
		rect.position.y < -PawnSprite.CELL * 0.5)
	# 居中口径：**按画布居中**（与 RimWorld 一致），不是按身体内容居中 ——
	# 素材里的身体本身在画布上偏了 1px（128 画布），换算到棋盘约 0.7px，属正常。
	_check("身体左右基本居中（偏差 %.2f px）" % absf(body.position.x + body.size.x * 0.5),
		absf(body.position.x + body.size.x * 0.5) < 1.0)
	var canvas: Rect2 = sprite.canvas_rect()
	_check("画布矩形是正方形（三层共用一张 256×256 画布）",
		is_equal_approx(canvas.size.x, canvas.size.y))
	# 头部系上移 25% 后，头冠会略微超出画布方块的上沿 —— 这是预期的（往上长，不往下掉）。
	# 真正要守的是：**脚不会跑出画布**（底部必须在画布方块之内）。
	_check("内容底边不超出画布方块（脚不会掉出去）",
		rect.end.y <= canvas.end.y + 0.5)
	_check("内容左右不超出画布方块",
		rect.position.x >= canvas.position.x - 0.5 and rect.end.x <= canvas.end.x + 0.5)


## 3. 朝向：三向素材 + 西向翻转
func _test_facing() -> void:
	var sprite: PawnSprite = _make_sprite()
	_check("默认朝南", sprite.facing() == "south")
	sprite.set_facing("north")
	_check("朝北：通用层用 back（%s）" % sprite.layer_path("body").get_file(),
		sprite.layer_path("body").ends_with("_back.png"))
	_check("朝北：角色层用 north（%s）" % sprite.layer_path("apparel").get_file(),
		sprite.layer_path("apparel").ends_with("_north.png"))
	sprite.set_facing("east")
	_check("朝东：通用层用 side（%s）" % sprite.layer_path("head").get_file(),
		sprite.layer_path("head").ends_with("_side.png"))
	_check("朝东：角色层用 east（%s）" % sprite.layer_path("hair").get_file(),
		sprite.layer_path("hair").ends_with("_east.png"))
	sprite.set_facing("west")
	_check("西向没有素材 -> 用 side 翻转",
		sprite.is_mirrored() and sprite.layer_path("body").ends_with("_side.png"))
	sprite.set_facing("east")
	_check("东向不翻转", not sprite.is_mirrored())
	# 按位移自动转身
	sprite.advance_facing(Vector2(10, 0))
	_check("向右走 -> 朝东", sprite.facing() == "east")
	sprite.advance_facing(Vector2(-10, 0))
	_check("向左走 -> 朝西（翻转）", sprite.facing() == "east" and sprite.is_mirrored())
	sprite.advance_facing(Vector2(0, 10))
	_check("向下走 -> 朝南", sprite.facing() == "south" and not sprite.is_mirrored())
	sprite.advance_facing(Vector2(0, -10))
	_check("向上走 -> 朝北", sprite.facing() == "north")
	sprite.advance_facing(Vector2.ZERO)
	_check("原地不动不改朝向", sprite.facing() == "north")


## 4. 兜底：没有素材 / 配置为空 -> 不画小人
func _test_fallback() -> void:
	var empty_sprite: PawnSprite = PawnSprite.new()
	empty_sprite.setup({})
	_check("空配置 -> has_sprite 为假", not empty_sprite.has_sprite())
	_check("空配置 -> 内容矩形为空", empty_sprite.content_rect().size.y <= 0.0)
	var broken: PawnSprite = PawnSprite.new()
	broken.setup({"body": "res://assets/ui/pawns/game_char_body/__nobody__"})
	_check("素材路径不存在 -> has_sprite 为假（退回圆点）", not broken.has_sprite())


## 5. 接进 UnitView：Layla 有小人、别人还是圆点、血条挂到头顶
func _test_unit_view_integration() -> void:
	var layla: UnitState = UnitState.new()
	layla.setup(1, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/layla.json"))
	var view: UnitView = UnitView.new()
	get_root().add_child(view)
	view.configure(layla, Color.WHITE)
	_check("Layla 的视图拿到了分层小人", view.pawn_sprite() != null)
	var bar_y: float = view._bar_offset_y()
	_check("血条挂在**头顶上方**（bar_y=%.1f < 头顶 %.1f）" % [bar_y, view.pawn_sprite().content_rect().position.y],
		bar_y < view.pawn_sprite().content_rect().position.y)

	# 反例：没配 pawn 的单位必须退回圆点（不能空着）
	# 用「没有 pawn 段」的合成配置 —— 不能再借某个角色来测兜底：
	# 六个角色现在都配了小人，借谁都测不出「素材缺失」这条路（2026-11-23 这里因此失败过）。
	var no_pawn_config: Dictionary = {
		"level1": { "HP": 10, "SPEED": 4, "SHOOT": 0.7, "STRIKE": 0.7, "WILL": 40, "MOTIVE": 80 },
	}
	var other: UnitState = UnitState.new()
	other.setup(2, UnitState.Side.PLAYER, no_pawn_config)
	view.configure(other, Color.WHITE)
	_check("没配小人素材的单位 -> 退回自绘圆点", view.pawn_sprite() == null)

	# 宽度口径（用户 2026-11-23 定）：正面/背面 ≤1.00 格；侧视不限宽（头发/披风决定）
	var wide_layers: Dictionary = {
		"body": "res://assets/ui/pawns/preset/bodies/naked_female",
		"head": "res://assets/ui/pawns/preset/heads/female/female_average_normal",
		"hair": "res://assets/ui/pawns/game_char_hair/vesna",
	}
	var wide: PawnSprite = PawnSprite.new()
	wide.setup(wide_layers)
	wide.set_facing("south")
	var south_rect: Rect2 = wide.content_rect()
	_check("正面宽度 ≤1 格（%.2f）" % (south_rect.size.x / PawnSprite.CELL),
		south_rect.size.x <= PawnSprite.MAX_WIDTH_CELLS * PawnSprite.CELL + 0.01)
	wide.set_facing("north")
	_check("背面宽度 ≤1 格（%.2f）" % (wide.content_rect().size.x / PawnSprite.CELL),
		wide.content_rect().size.x <= PawnSprite.MAX_WIDTH_CELLS * PawnSprite.CELL + 0.01)
	wide.set_facing("east")
	var east_rect: Rect2 = wide.content_rect()
	_check("侧面允许超过 1 格宽（上限 %.1f 格，实测 %.2f）" % [PawnSprite.SIDE_MAX_WIDTH_CELLS, east_rect.size.x / PawnSprite.CELL],
		east_rect.size.x <= PawnSprite.SIDE_MAX_WIDTH_CELLS * PawnSprite.CELL + 0.01)
	_check("侧面高度仍受 ≤1.6 格约束",
		east_rect.size.y <= PawnSprite.HEIGHT_CELLS * PawnSprite.CELL + 0.01)

	# ---- layer_fit 按朝向生效：三个方向的图不一样，参数必须分开（用户 2026-11-23 要求）
	var plain_layers: Dictionary = {
		"body": "res://assets/ui/pawns/preset/bodies/naked_female",
		"head": "res://assets/ui/pawns/preset/heads/female/female_average_normal",
		"hair": "res://assets/ui/pawns/game_char_hair/layla",
	}
	var fit_layers: Dictionary = plain_layers.duplicate()
	fit_layers["layer_fit"] = { "east": { "hair": { "sx": 2.0, "sy": 1.0 } } }
	var plain: PawnSprite = PawnSprite.new()
	plain.setup(plain_layers)
	var fitted: PawnSprite = PawnSprite.new()
	fitted.setup(fit_layers)
	# 同一个朝向、同一张图：只差 layer_fit，比较才有意义
	# 注意：canvas_rect() 是按「内容并集」反推的，拉伸一层会让整体尺度变化，
	# 所以要比**占画布的比例**（_layer_frac），不能比世界坐标里的像素。
	plain.set_facing("east")
	fitted.set_facing("east")
	var plain_east: Rect2 = plain._layer_frac("hair")
	var fitted_east: Rect2 = fitted._layer_frac("hair")
	_check("layer_fit 作用于指定朝向（东向宽度 = 2×）",
		absf(fitted_east.size.x - plain_east.size.x * 2.0) < 0.001)
	_check("layer_fit 只改指定的轴（东向高度不变）",
		absf(fitted_east.size.y - plain_east.size.y) < 0.001)
	# 未配置的朝向不受影响
	plain.set_facing("south")
	fitted.set_facing("south")
	_check("未配置的朝向沿用默认缩放",
		absf(fitted._layer_frac("hair").size.x - plain._layer_frac("hair").size.x) < 0.001)
	# 旧写法（不分方向）仍然有效
	var flat_layers: Dictionary = plain_layers.duplicate()
	flat_layers["layer_fit"] = { "hair": { "sx": 1.5, "sy": 1.5 } }
	var flat_sprite: PawnSprite = PawnSprite.new()
	flat_sprite.setup(flat_layers)
	flat_sprite.set_facing("north")
	plain.set_facing("north")
	_check("旧写法（不分方向）三个方向通用",
		absf(flat_sprite._layer_frac("hair").size.x - plain._layer_frac("hair").size.x * 1.5) < 0.001)

	# ---- 转向：移动时必须转身（用户 2026-11-23 报「只会机械平移」）
	view.configure(layla, Color.WHITE)
	var sprite: PawnSprite = view.pawn_sprite()
	_check("Layla 视图有小人可转身", sprite != null)
	if sprite != null:
		view.move_to(view.position + Vector2(40.0, 0.0), 0.01)
		_check("向右走 -> 朝东（不镜像）", sprite.facing() == "east" and not sprite.is_mirrored())
		view.move_to(view.position + Vector2(-40.0, 0.0), 0.01)
		_check("向左走 -> 朝西（= 东向镜像）", sprite.facing() == "east" and sprite.is_mirrored())
		view.move_to(view.position + Vector2(0.0, -40.0), 0.01)
		_check("向上走 -> 朝北（显示背部）", sprite.facing() == "north")
		view.move_to(view.position + Vector2(0.0, 40.0), 0.01)
		_check("向下走 -> 朝南（正面）", sprite.facing() == "south")
		view.move_to(view.position + Vector2(-40.0, -10.0), 0.01)
		_check("斜向以横轴为主 -> 朝西", sprite.is_mirrored())
		view.move_to(view.position + Vector2(5.0, -40.0), 0.01)
		_check("斜向以纵轴为主 -> 朝北", sprite.facing() == "north" and not sprite.is_mirrored())
	# 复位成「没有小人素材」的单位，后面那条血条断言还等着它
		view.configure(other, Color.WHITE)
	_check("退回圆点时血条仍在默认高度（%.1f）" % view._bar_offset_y(),
		is_equal_approx(view._bar_offset_y(), -UnitView.BAR_OFFSET))
	view.queue_free()




## 武器层（用户 2026-11-24）：单一图、锚定头部下巴、**不跟头发/衣物/头冠走**、最上层、可旋转。
func _test_weapon_layer() -> void:
	var layers: Dictionary = _layla_layers().duplicate(true)
	# 这个套件只验证几何关系，用一套最小的 fit（head 与 apparel 各一项）
	if not layers.has("layer_fit"):
		layers["layer_fit"] = {"south": {
			"head": {"dy": 0.0}, "apparel": {"dx": 0.0, "dy": 0.0}}}
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(layers)
	_check("没配武器时 has_weapon() = false", not sprite.has_weapon())
	_check("没配武器时武器层不在 active_layers", not sprite.active_layers().has(PawnSprite.WEAPON_LAYER))
	sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	_check("配了武器后 has_weapon() = true", sprite.has_weapon())
	# ① 单一图：三个朝向都指向同一个文件
	var first: String = ""
	var same: bool = true
	for direction: String in ["south", "east", "north"]:
		sprite.set_facing(direction)
		var path: String = sprite.layer_path(PawnSprite.WEAPON_LAYER)
		if first.is_empty():
			first = path
		elif path != first:
			same = false
	_check("武器贴图不分朝向（三方向同一个文件）", same)
	_check("武器贴图路径 = 基础路径 + .png", first.ends_with("assaultrifle.png"))
	# ② 最上层（单位数据里 north 是「武器压底」，这里固定朝南再看）
	sprite.set_facing("south")
	var active: Array = sprite.active_layers()
	_check("武器画在最后（最上层）", active.size() > 0 and active[active.size() - 1] == PawnSprite.WEAPON_LAYER)
	# ③ 锚定头部：改 head 的 dy，武器跟着动同样的量
	sprite.set_facing("south")
	var before: Rect2 = sprite.weapon_rect()
	var canvas: Rect2 = sprite.canvas_rect()
	var fit: Dictionary = (layers["layer_fit"] as Dictionary)["south"] as Dictionary
	var head_entry: Dictionary = (fit["head"] as Dictionary).duplicate()
	var head_dy_before: float = float(head_entry.get("dy", 0.0))
	head_entry["dy"] = head_dy_before + 0.1
	fit["head"] = head_entry
	var moved: PawnSprite = PawnSprite.new()
	moved.setup(layers)
	moved.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	var after: Rect2 = moved.weapon_rect()
	_check("头部下移 0.1 画布 → 武器也下移 0.1 画布（%.1f vs %.1f）" % [
		before.position.y, after.position.y],
		absf((after.position.y - before.position.y) - 0.1 * canvas.size.y) < 0.5)
	# ④ 锚定公式：武器中心 = **头部内容框下巴中点** + weapon_fit × 画布
	#    （谁要是把锚点改到 apparel/hair 上，这一条立刻红）
	var sp4: PawnSprite = PawnSprite.new()
	sp4.setup(layers.duplicate(true))
	sp4.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	sp4.set_facing("south")
	var c4: Rect2 = sp4.canvas_rect()
	var h4: Rect2 = sp4._layer_rect("head")
	var f4: Vector4 = sp4._weapon_fit()
	var anchor4: Vector2 = Vector2(h4.get_center().x, h4.end.y)
	var expected4: Vector2 = anchor4 + Vector2(f4.x * c4.size.x, f4.y * c4.size.y)
	_check("武器锚定「头部下巴中点 + 相对偏移」（%s vs %s）" % [str(sp4.weapon_rect().get_center()), str(expected4)],
		sp4.weapon_rect().get_center().is_equal_approx(expected4))
	# ⑤ 绑定的是头部：改 apparel/hair 的偏移后，武器相对头部下巴的偏移仍然 = fit
	var layers2: Dictionary = layers.duplicate(true)
	var f2: Dictionary = (layers2["layer_fit"] as Dictionary)["south"] as Dictionary
	var ap: Dictionary = (f2.get("apparel", {}) as Dictionary).duplicate()
	ap["dx"] = float(ap.get("dx", 0.0)) + 0.2
	ap["dy"] = float(ap.get("dy", 0.0)) + 0.2
	f2["apparel"] = ap
	var sp5: PawnSprite = PawnSprite.new()
	sp5.setup(layers2)
	sp5.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	sp5.set_facing("south")
	var c5: Rect2 = sp5.canvas_rect()
	var h5: Rect2 = sp5._layer_rect("head")
	var rel5: Vector2 = (sp5.weapon_rect().get_center() - Vector2(h5.get_center().x, h5.end.y)) / c5.size
	_check("改衣物偏移后，武器相对头部的偏移不变（%s vs 期望 %s）" % [str(rel5), str(Vector2(f4.x, f4.y))],
		rel5.is_equal_approx(Vector2(f4.x, f4.y)))

	# ⑤ 武器不参与整体尺度
	var no_w: PawnSprite = PawnSprite.new()
	no_w.setup(_layla_layers())
	var with_w: PawnSprite = PawnSprite.new()
	with_w.setup(_layla_layers())
	with_w.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	_check("加武器不改变小人本体外接框",
		no_w.content_rect().size.is_equal_approx(with_w.content_rect().size))
	# ⑥ 旋转参数（没配 weapon_fit 时才用默认 -18°；配了就以配置为准）
	var bare_w: PawnSprite = PawnSprite.new()
	bare_w.setup({
		"body": layers["body"], "head": layers["head"],
		"weapon": "res://assets/equipment/weaponranged/assaultrifle",
	})
	_check("没配 weapon_fit 时默认斜放 -18°", is_equal_approx(bare_w.weapon_rotation(), -18.0))
	_check("配了 weapon_fit 时以配置为准（vodyanitsa south 56.5）",
		not is_equal_approx(with_w.weapon_rotation(), -18.0))
	with_w.setup({
		"body": layers["body"], "head": layers["head"],
		"apparel": layers["apparel"], "hair": layers["hair"],
		"weapon": "res://assets/equipment/weaponranged/assaultrifle",
		"weapon_fit": {"south": {"rot": 12.0}},
	})
	_check("weapon_fit.rot 可覆盖角度", is_equal_approx(with_w.weapon_rotation(), 12.0))




## 用户 2026-11-24 的两条新要求：
## ① 背面向镜头时武器画在**最下层**（被身体挡住）；正面/侧面在最上层。
## ② 子弹从**枪口**出发（不是小人中心）。
func _test_weapon_muzzle_and_order() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/vodyanitsa.json")
	var layers: Dictionary = (cfg.get("pawn", {}) as Dictionary).duplicate(true)
	_check("vodyanitsa 配了三个方向的 weapon_fit", (layers.get("weapon_fit", {}) as Dictionary).size() == 3)
	_check("vodyanitsa 的 weapon_below_dirs 含 north",
		(layers.get("weapon_below_dirs", []) as Array).has("north"))
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(layers)
	sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	# ① 分层：北向在最下层，南/东在最上层
	sprite.set_facing("north")
	var north_layers: Array = sprite.active_layers()
	_check("背面：武器画在最下层（第 0 层）", north_layers.size() > 0 and north_layers[0] == PawnSprite.WEAPON_LAYER)
	sprite.set_facing("south")
	var south_layers: Array = sprite.active_layers()
	_check("正面：武器画在最上层（最后一层）",
		south_layers.size() > 0 and south_layers[south_layers.size() - 1] == PawnSprite.WEAPON_LAYER)
	sprite.set_facing("east")
	var east_layers: Array = sprite.active_layers()
	_check("侧面：武器画在最上层",
		east_layers.size() > 0 and east_layers[east_layers.size() - 1] == PawnSprite.WEAPON_LAYER)
	# ② 枪口：不等于武器框中心；在枪管那一端；镜像后翻到另一侧
	sprite.set_facing("south")
	var rect: Rect2 = sprite.weapon_rect()
	var muzzle: Vector2 = sprite.muzzle_point()
	_check("枪口点不是武器中心", muzzle.distance_to(rect.get_center()) > 2.0)
	_check("枪口点仍在武器框附近（不放飞到天外）",
		rect.grow(6.0).has_point(muzzle))
	# 东向 rot≈0.2：枪口应在中心右侧（图标枪口朝右）
	sprite.set_facing("east")
	var east_rect: Rect2 = sprite.weapon_rect()
	var east_muzzle: Vector2 = sprite.muzzle_point()
	_check("侧面（rot≈0）枪口在中心右侧", east_muzzle.x > east_rect.get_center().x)
	sprite.set_facing("west")
	var west_muzzle: Vector2 = sprite.muzzle_point()
	_check("镜像（西向）枪口翻到左侧", west_muzzle.x < 0.0)
	# rot 改了，枪口跟着转（同一个框，不同角度 -> 不同点）
	var a: PawnSprite = PawnSprite.new()
	a.setup({"body": layers["body"], "head": layers["head"],
		"weapon": "res://assets/equipment/weaponranged/assaultrifle",
		"weapon_fit": {"south": {"rot": 0.0}}})
	var b: PawnSprite = PawnSprite.new()
	b.setup({"body": layers["body"], "head": layers["head"],
		"weapon": "res://assets/equipment/weaponranged/assaultrifle",
		"weapon_fit": {"south": {"rot": 90.0}}})
	_check("rot 改变会带动枪口旋转", not a.muzzle_point().is_equal_approx(b.muzzle_point()))




## 用户 2026-11-24：武器在游戏里**根本没被画出来**（draw_into 漏了调用）。
## 这里真的跑一次 _draw，断言实际绘制顺序里包含武器、且顺序正确。
func _test_weapon_actually_drawn() -> void:
	var layers: Dictionary = _layla_layers().duplicate(true)
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(layers)
	sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	var probe: CanvasProbe = CanvasProbe.new()
	probe.sprite = sprite
	get_root().add_child(probe)
	# 朝南：武器最后画
	sprite.set_facing("south")
	probe.drawn = []
	probe.queue_redraw()
	await process_frame
	await process_frame
	_check("朝南：draw_into 真的画了武器（实际 %s）" % str(probe.drawn),
		probe.drawn.has(PawnSprite.WEAPON_LAYER))
	_check("朝南：武器是最后画的",
		probe.drawn.size() > 0 and probe.drawn[probe.drawn.size() - 1] == PawnSprite.WEAPON_LAYER)
	_check("朝南：本体 5 层都在绘制顺序里",
		probe.drawn.size() == 6)
	# 朝北（数据里 weapon_below_dirs = north）：武器最先画
	sprite.set_facing("north")
	probe.drawn = []
	probe.queue_redraw()
	await process_frame
	await process_frame
	_check("朝北：武器最先画（在最下层，实际 %s）" % str(probe.drawn),
		probe.drawn.size() > 0 and probe.drawn[0] == PawnSprite.WEAPON_LAYER)
	probe.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)