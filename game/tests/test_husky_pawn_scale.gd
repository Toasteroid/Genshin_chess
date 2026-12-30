extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 5 守卫：哈士奇（单层 body 动物小人）侧视图异常巨大。
## 根因：PawnSprite.canvas_rect 用「整体内容高 = 1.6 格」定缩放，侧视宽度上限沿用人类侧视的 3 格
## （SIDE_MAX_WIDTH_CELLS，本意是头发的宽度）→ 短而宽的哈士奇侧视图被放大到 2~3 格宽。
## 口径：只有人形分层小人（有 head/apparel/hair/headgear 层）走 3 格侧视上限；单层动物前后左右统一 ≤1 格宽。

const PawnSpriteClass = preload("res://scripts/ui/battle/pawn_sprite.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 哈士奇小人侧视图尺寸（bug 5）===")
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_husky.json")
	var pawn_layers: Dictionary = cfg.get("pawn", {}) as Dictionary
	var sizes: Dictionary = {}
	for facing: String in ["south", "north", "east"]:
		var sprite: PawnSprite = PawnSpriteClass.new()
		sprite.setup(pawn_layers.duplicate())
		sprite.set_facing(facing)
		var rect: Rect2 = sprite.canvas_rect()
		var used: Rect2 = sprite.used_rect_of(sprite.load_texture(sprite.layer_path("body")))
		var content_w_cells: float = rect.size.x * (used.size.x / float(sprite.load_texture(sprite.layer_path("body")).get_width())) / 32.0
		var content_h_cells: float = rect.size.y * (used.size.y / float(sprite.load_texture(sprite.layer_path("body")).get_height())) / 32.0
		sizes[facing] = {"canvas": rect.size, "w": content_w_cells, "h": content_h_cells}
	var east: Dictionary = sizes["east"]
	var south: Dictionary = sizes["south"]
	var north: Dictionary = sizes["north"]
	_check("哈士奇侧视图内容宽 ≤1.0 格（实际 %.2f 格；旧代码 ≈%.2f 格）" % [float(east["w"]), float(east["w"])],
		float(east["w"]) <= 1.02)
	_check("哈士奇侧视图高度不超过 1.6 格（实际 %.2f 格）" % float(east["h"]), float(east["h"]) <= 1.62)
	# 三视图共用同一画布尺度（转身不忽大忽小）：内容像素/画布像素比一致
	# 哈士奇素材：正面内容 42×107、侧面 121×82、背面 45×105（128 画布）
	var scale_south: float = float(south["h"]) / (107.0 / 128.0)
	var scale_east: float = float(east["w"]) / (121.0 / 128.0)
	var scale_north: float = float(north["h"]) / (105.0 / 128.0)
	_check("哈士奇正/背/侧统一画布尺度、转身不变大变小（尺度 南 %.2f / 北 %.2f / 东 %.2f 格画布）" % [
		scale_south, scale_north, scale_east],
		absf(scale_south - scale_east) <= 0.06 and absf(scale_south - scale_north) <= 0.06)
	_check("哈士奇整体是「小狗」尺寸而非人高（正面高 %.2f 格 ≤1.1）" % float(south["h"]), float(south["h"]) <= 1.1)
	# 人形分层小人仍走人类侧视上限（不能被误伤）
	var ghost_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_ghost.json")
	var gh: PawnSprite = PawnSpriteClass.new()
	gh.setup((ghost_cfg.get("pawn", {}) as Dictionary).duplicate())
	gh.set_facing("east")
	var gh_rect: Rect2 = gh.canvas_rect()
	_check("人形分层小人（幽灵）侧视仍正常出画布（宽 %.2f 格 ≤3）" % (gh_rect.size.x / 32.0),
		gh_rect.size.x > 0.0 and gh_rect.size.x <= 3.0 * 32.0 + 1.0)
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
