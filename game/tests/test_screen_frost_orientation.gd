extends SceneTree
## 四边结霜朝向守卫（2026-12-25）：
## 霜花带贴图平边在 v=+1、凸起在 v=-1；屏幕平边贴边、凸起朝内，
## 因此上/下、左/右两对边的厚度方向翻转必须相反，不能“对边同向”。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 四边结霜朝向（平边贴边、凸起朝内） ===")
	var frame = preload("res://scripts/ui/screen_frost_frame.gd").new()
	# index 0 只关心厚度方向 flip_y；沿边方向的 flip_x 用于重复块交错，单独检查。
	var top: Vector2i = frame.garland_flips(true, true, 0)
	var bottom: Vector2i = frame.garland_flips(true, false, 0)
	var left: Vector2i = frame.garland_flips(false, true, 0)
	var right: Vector2i = frame.garland_flips(false, false, 0)
	_check("上边：翻转厚度方向（平边在贴图下缘 → 翻到屏幕上方）", top.y == 1)
	_check("下边：不翻厚度方向", bottom.y == 0)
	_check("左边：旋转 +90° 后不翻厚度方向（平边在屏幕左侧）", left.y == 0)
	_check("右边：翻转厚度方向（平边在屏幕右侧）", right.y == 1)
	_check("上下对边厚度方向相反", top.y != bottom.y)
	_check("左右对边厚度方向相反", left.y != right.y)
	var top_variant: Vector2i = frame.garland_flips(true, true, 1)
	var left_variant: Vector2i = frame.garland_flips(false, true, 1)
	_check("相邻霜花块只沿边方向交错翻转，不改厚度方向",
		top_variant.x == 1 and top_variant.y == top.y
		and left_variant.x == 1 and left_variant.y == left.y)
	frame.free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
