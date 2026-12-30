extends SceneTree
## 用户 2026-12-31 bug 4 守卫：镜头跟随必须平滑（不再跟着「格子中心」一跳一跳）。
## 旧实现：follow provider 被强制当 Vector2i（格子坐标），每 32px 换一个目标 → 配合 lerp 一顿一顿。
## 新实现：provider 可直接返回 Vector2 连续世界坐标（演出走位取视图实时位置），指数平滑（帧率无关）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 镜头跟随平滑（bug 4）===")
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(100, 60))
	var cam_node: Camera2D = Camera2D.new()
	root.add_child(cam_node)
	var ctrl: BattleCameraController = BattleCameraController.new()
	root.add_child(ctrl)
	ctrl.setup(cam_node, grid, Vector2(1280, 720))
	cam_node.global_position = Vector2(800.0, 800.0)
	# ① 连续 Vec2 目标：相机逐帧跟住（每帧都有位移、没有格子级台阶跳变）
	# GDScript lambda 对局部变量按值捕获 → 用 Dictionary 容器让目标逐帧被外部修改
	var state: Dictionary = {"target": Vector2(800.0, 800.0)}
	ctrl.follow_unit(func() -> Vector2: return state["target"] as Vector2)
	var xs: Array[float] = []
	for i: int in 140:
		state["target"] = (state["target"] as Vector2) + Vector2(4.0, 0.0)   # 240px/s 匀速移动
		ctrl._process(1.0 / 60.0)
		xs.append(cam_node.global_position.x)
	var deltas: Array[float] = []
	var zero_frames: int = 0
	for i2: int in range(1, xs.size()):
		var d: float = xs[i2] - xs[i2 - 1]
		if i2 > 30:
			deltas.append(d)
			if d < 0.2:
				zero_frames += 1
	var d_min: float = 1e9
	var d_max: float = -1e9
	for d2: float in deltas:
		d_min = minf(d_min, d2)
		d_max = maxf(d_max, d2)
	_check("连续 Vector2 跟随：每一帧都在动（%d 帧中停滞帧=%d；旧代码 Vec2 目标会类型错误/跳格）" % [
		deltas.size(), zero_frames], deltas.size() >= 100 and zero_frames == 0)
	_check("位移平滑无台阶：帧位移 min=%.2f / max=%.2f px（比值 %.2f < 1.35，无格子跳变）" % [
		d_min, d_max, d_max / maxf(d_min, 0.001)], d_min > 0.5 and d_max / maxf(d_min, 0.001) < 1.35)
	var fractional: int = 0
	for x: float in xs:
		if absf(x - round(x / 32.0) * 32.0) > 1.0:
			fractional += 1
	_check("相机位置是连续小数（非格子步进；%d/%d 帧不在格点上）" % [fractional, xs.size()],
		fractional > xs.size() / 2)
	# ② 帧率无关：同一固定目标 1 秒后，30fps 与 120fps 收敛位置一致
	var cam_a: Camera2D = Camera2D.new()
	var cam_b: Camera2D = Camera2D.new()
	root.add_child(cam_a)
	root.add_child(cam_b)
	var ctrl_a: BattleCameraController = BattleCameraController.new()
	var ctrl_b: BattleCameraController = BattleCameraController.new()
	root.add_child(ctrl_a)
	root.add_child(ctrl_b)
	ctrl_a.setup(cam_a, grid, Vector2(1280, 720))
	ctrl_b.setup(cam_b, grid, Vector2(1280, 720))
	cam_a.global_position = Vector2(800.0, 800.0)
	cam_b.global_position = Vector2(800.0, 800.0)
	ctrl_a.follow_unit(func() -> Vector2: return Vector2(1100.0, 800.0))
	ctrl_b.follow_unit(func() -> Vector2: return Vector2(1100.0, 800.0))
	for i3: int in 30:
		ctrl_a._process(1.0 / 30.0)
	for i4: int in 120:
		ctrl_b._process(1.0 / 120.0)
	_check("帧率无关指数平滑：30fps 1s x=%.2f / 120fps 1s x=%.2f（差 %.2f px < 1）" % [
		cam_a.global_position.x, cam_b.global_position.x, absf(cam_a.global_position.x - cam_b.global_position.x)],
		absf(cam_a.global_position.x - cam_b.global_position.x) < 1.0)
	# ③ 兼容旧 Vector2i provider（格子坐标）仍可用
	cam_a.global_position = Vector2(800.0, 800.0)
	ctrl_a.follow_unit(func() -> Vector2i: return Vector2i(20, 10))
	for i5: int in 120:
		ctrl_a._process(1.0 / 60.0)
	var want_cell: Vector2 = Vector2(20 * 32 + 16, 10 * 32 + 16)
	_check("旧 Vector2i 格子 provider 兼容：镜头收敛到格心（距 %.2f px）" % [
		cam_a.global_position.distance_to(want_cell)], cam_a.global_position.distance_to(want_cell) < 2.0)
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
