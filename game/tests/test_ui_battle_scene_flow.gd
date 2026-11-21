extends SceneTree
## 场景级回归：真的点一下「蓝格」，单位必须走过去。
##
## 这是 UI-04b 那条链（点击 -> ClickRouter -> MoveCommit -> PlayerActionSource -> session）的端到端断言，
## 只测纯函数是盖不住「排队了但没人把它交给 session」这类接线的错。
##
## 手法：实例化真实场景 -> 等一帧让 _ready 跑完 -> 直接调 scene._on_click(cell)（等同鼠标点格）
## -> 断言单位位置与 AP 变了。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	print("=== 场景点击链路（UI-04b 回归）===")
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		_check("场景可加载", false)
		_finish()
		return
	_scene = packed.instantiate()
	get_root().add_child(_scene)
	await process_frame
	await process_frame

	_check("场景装配出 session", _scene.session != null)
	_check("场景装配出 pathfinder", _scene.pathfinder != null)
	if _scene.session == null or _scene.pathfinder == null:
		_finish()
		return
	_check("推进到了我方回合并自动选中", _scene.selection.mode == SelectionState.Mode.UNIT)
	_check("算出了行棋范围", _scene.move_range != null and _scene.move_range.count() > 0)

	var actor: UnitState = _scene.session.current_unit()
	_check("当前是我方单位", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		_finish()
		return

	# 找一个 1 AP 档的空格（代价确定，不会因耗尽 AP 中断）
	var target: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	if _scene.move_range != null:
		for cell: Vector2i in _scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP):
			if _scene.grid.get_occupant(cell) < 0:
				target = cell
				break
	_check("场上存在可点的 1 AP 空格", target != BoardInteraction.OUT_OF_BOUNDS)
	if target == BoardInteraction.OUT_OF_BOUNDS:
		_finish()
		return

	var from_cell: Vector2i = _scene.grid.get_cell_of(actor.unit_id)
	var ap_before: int = actor.get_ap()
	var view_before: Vector2 = Vector2.ZERO
	var view = _scene._unit_views.get(actor.unit_id, null)
	if view != null:
		view_before = view.position

	# —— 等同于用鼠标点那个格子
	_scene._on_click(target)

	_check("单位真的走到了被点的格子", _scene.grid.get_cell_of(actor.unit_id) == target)
	_check("起点确实变了", _scene.grid.get_cell_of(actor.unit_id) != from_cell)
	_check("AP 从 %d 降到 %d" % [ap_before, actor.get_ap()], actor.get_ap() < ap_before)

	# 视图位置是 0.12s 的补间（UnitView.move_to），必须等一帧以上再看
	if view != null:
		await create_timer(0.3).timeout
		await process_frame
		_check("单位视图也换了位置", view.position != view_before)

	_finish()


func _finish() -> void:
	if _scene != null and is_instance_valid(_scene):
		_scene.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
