extends SceneTree
## 回归：UnitView 的位移补间不许叠加。
##
## 背景（用户 2026-11-21 报的 bug）：「敌人打我一枪，我的角色直接瞬移回去了」。
## 根因：`move_to()` 每次新建 tween 却不 kill 旧的，旧 tween 继续朝**过期目标**跑；
## 场景在每次推进后都会对齐一次位置，于是新旧补间互相拉扯 —— 追帧看起来就是瞬移回去。

var _checks: int = 0
var _failures: int = 0
var _view: UnitView = null


func _initialize() -> void:
	print("=== 单位视图位移补间（不叠加）===")
	_run.call_deferred()


func _run() -> void:
	_view = UnitView.new()
	get_root().add_child(_view)
	await process_frame

	# 血量数字：用户 2026-11-21 看不出 12 点伤害（血条只有 3px 变化），所以必须显示数字。
	# 这个数字直接来自 unit.get_hp()，是「画面是否反映真实血量」的可断言代理。
	var unit: UnitState = UnitState.new()
	unit.setup(99, UnitState.Side.PLAYER,
		ConfigLoader.read_json("res://data/units/layla.json"))
	_view.configure(unit, Color.WHITE)
	var max_hp: int = unit.get_max_hp()
	_check("血量数字显示满血（%s）" % _view.hp_text(),
		_view.hp_text() == "%d/%d" % [max_hp, max_hp])
	unit.apply_damage(12.0)
	_check("受伤后血量数字立刻变化（%s）" % _view.hp_text(),
		_view.hp_text() == "%d/%d" % [unit.get_hp(), max_hp])
	_check("数字确实比满血少", unit.get_hp() < max_hp)

	_view.snap_to(Vector2(16, 16))
	_check("snap_to 立刻落位", _view.position == Vector2(16, 16))
	_check("snap_to 后目标位置同步", _view.target_position() == Vector2(16, 16))

	# 连续两次移动：第二次必须取消第一次
	_view.move_to(Vector2(200, 200))
	_check("移动开始后目标位置立刻变成终点", _view.target_position() == Vector2(200, 200))
	_view.move_to(Vector2(400, 16))
	_check("第二次移动覆盖目标", _view.target_position() == Vector2(400, 16))

	# 等补间跑完：必须停在第二个目标，**不能**回到第一个目标
	await create_timer(0.5).timeout
	_check("最终停在第二个目标（不是被旧补间拉回第一个）",
		_view.position.distance_to(Vector2(400, 16)) < 0.5)

	# 重复发同一个目标不应新建补间（idempotent）
	_view.move_to(Vector2(400, 16))
	await create_timer(0.2).timeout
	_check("重复同一目标不改变结果", _view.position.distance_to(Vector2(400, 16)) < 0.5)

	# 中途再改目标：必须往新目标走，不能停在旧目标
	_view.move_to(Vector2(16, 400))
	await create_timer(0.05).timeout
	_view.move_to(Vector2(16, 16))
	await create_timer(0.5).timeout
	_check("中途改目标后停在最新目标", _view.position.distance_to(Vector2(16, 16)) < 0.5)

	_view.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
