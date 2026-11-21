extends SceneTree
## UI-02 验收：世界坐标 ↔ 棋盘格换算（BoardInteraction）。
##
## 纯函数套件：全部用静态调用 + 手工构造的 Transform2D，不需要节点树、不需要相机。
## 覆盖：格子中心、世界→格（含边界与负坐标）、越界哨兵、格子矩形、屏幕→世界/世界→屏幕。

const GRID: Vector2i = Vector2i(16, 10)

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 棋盘格换算（UI-02）===")
	_test_cell_center()
	_test_cell_of()
	_test_cell_at_bounds()
	_test_cell_rect()
	_test_screen_world()
	_test_composition()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_cell_center() -> void:
	_check("(0,0) 中心 = (16,16)", BoardInteraction.cell_center(Vector2i(0, 0)) == Vector2(16, 16))
	_check("(1,0) 中心 = (48,16)", BoardInteraction.cell_center(Vector2i(1, 0)) == Vector2(48, 16))
	_check("(15,9) 中心 = (496,304)", BoardInteraction.cell_center(Vector2i(15, 9)) == Vector2(496, 304))


func _test_cell_of() -> void:
	_check("格中心反查回原格 (0,0)", BoardInteraction.cell_of(Vector2(16, 16)) == Vector2i(0, 0))
	_check("格内右下 (31.9,31.9) 仍在 (0,0)",
		BoardInteraction.cell_of(Vector2(31.9, 31.9)) == Vector2i(0, 0))
	_check("恰好落在边界 32.0 -> (1,0)", BoardInteraction.cell_of(Vector2(32.0, 0.0)) == Vector2i(1, 0))
	_check("负坐标 -0.5 -> (-1,0)（cell_of 不做边界检查）",
		BoardInteraction.cell_of(Vector2(-0.5, 0.0)) == Vector2i(-1, 0))


func _test_cell_at_bounds() -> void:
	_check("棋盘内 (16,16) -> (0,0)", BoardInteraction.cell_at(Vector2(16, 16), GRID) == Vector2i(0, 0))
	_check("最后一格 (511,319) -> (15,9)",
		BoardInteraction.cell_at(Vector2(511, 319), GRID) == Vector2i(15, 9))
	_check("x 越界 (512,0) -> OUT_OF_BOUNDS",
		BoardInteraction.cell_at(Vector2(512, 0), GRID) == BoardInteraction.OUT_OF_BOUNDS)
	_check("y 越界 (0,320) -> OUT_OF_BOUNDS",
		BoardInteraction.cell_at(Vector2(0, 320), GRID) == BoardInteraction.OUT_OF_BOUNDS)
	_check("左/上越界 (-1,16) -> OUT_OF_BOUNDS",
		BoardInteraction.cell_at(Vector2(-1, 16), GRID) == BoardInteraction.OUT_OF_BOUNDS)
	_check("越界哨兵与 BattlePathfinder 一致",
		BoardInteraction.OUT_OF_BOUNDS == BattlePathfinder.OUT_OF_BOUNDS)


func _test_cell_rect() -> void:
	var rect: Rect2 = BoardInteraction.cell_rect(Vector2i(2, 3))
	_check("(2,3) 矩形 = (64,96,32,32)",
		rect.position == Vector2(64, 96) and rect.size == Vector2(32, 32))
	_check("矩形包含自己的中心",
		BoardInteraction.cell_rect(Vector2i(5, 5)).has_point(BoardInteraction.cell_center(Vector2i(5, 5))))


func _test_screen_world() -> void:
	var identity: Transform2D = Transform2D.IDENTITY
	_check("单位变换下屏幕=世界",
		BoardInteraction.screen_to_world(Vector2(412, 270), identity) == Vector2(412, 270))
	# 模拟 zoom=2、相机原点 (-100,-50) 的 canvas 变换：屏幕 = 2*世界 + (-100,-50)
	var cam: Transform2D = Transform2D(Vector2(2, 0), Vector2(0, 2), Vector2(-100, -50))
	_check("zoom2 世界(256,160) -> 屏幕(412,270)",
		BoardInteraction.world_to_screen(Vector2(256, 160), cam) == Vector2(412, 270))
	_check("zoom2 屏幕(412,270) -> 世界(256,160)",
		BoardInteraction.screen_to_world(Vector2(412, 270), cam) == Vector2(256, 160))


func _test_composition() -> void:
	var cam: Transform2D = Transform2D(Vector2(2, 0), Vector2(0, 2), Vector2(-100, -50))
	# 格 (2,2) 的中心世界坐标 = (80,80) -> 屏幕 (60,110)
	var screen_of_cell: Vector2 = BoardInteraction.world_to_screen(
		BoardInteraction.cell_center(Vector2i(2, 2)), cam)
	_check("格(2,2) 中心在屏幕 (60,110)", screen_of_cell == Vector2(60, 110))
	var back_cell: Vector2i = BoardInteraction.cell_at(
		BoardInteraction.screen_to_world(screen_of_cell, cam), GRID)
	_check("屏幕 -> 世界 -> 格 回到 (2,2)", back_cell == Vector2i(2, 2))
	_check("格中心往返稳定 (7,3)",
		BoardInteraction.cell_of(BoardInteraction.cell_center(Vector2i(7, 3))) == Vector2i(7, 3))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
