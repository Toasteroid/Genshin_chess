extends SceneTree
## 回归：UnitView 的位移补间不许叠加。
##
## 背景（用户 2026-11-21 报的 bug）：「敌人打我一枪，我的角色直接瞬移回去了」。
## 根因：`move_to()` 每次新建 tween 却不 kill 旧的，旧 tween 继续朝**过期目标**跑；
## 场景在每次推进后都会对齐一次位置，于是新旧补间互相拉扯 —— 追帧看起来就是瞬移回去。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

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

	_test_status_icons()
	_view.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## UI-19：状态指示器图标（阵亡 / 倒地 / 撤离 / 眩晕）。
## 用户 2026-11-23 按 RimWorld 口径提的三条（本用例逐条守）：
##   ① 阵亡的叉**打在身上**（不画到旁边）；
##   ② 其余状态在**本格右上角**且**会晃动**；
##   ③ **不垫黑底**、**不越出本格**。
func _test_status_icons() -> void:
	_check("右上角图标尺寸 = 13（源 36 的 0.36×，保证不越格）",
		is_equal_approx(UnitView.STATUS_ICON_SIZE, 13.0))
	_check("晃动幅度 > 0（否则就是钉死不动）", UnitView.STATUS_BOB_AMPLITUDE > 0.0)
	_check("晃动速度 > 0", UnitView.STATUS_BOB_SPEED > 0.0)
	_check("不画黑底（旧的 STATUS_ICON_BACKDROP 已移除）",
		not ("STATUS_ICON_BACKDROP" in UnitView.new()))
	_check("四个图标素材都存在",
		ResourceLoader.exists(UnitView.status_icon_path(UnitView.ICON_DEAD))
		and ResourceLoader.exists(UnitView.status_icon_path(UnitView.ICON_DOWNED))
		and ResourceLoader.exists(UnitView.status_icon_path(UnitView.ICON_FLEEING))
		and ResourceLoader.exists(UnitView.status_icon_path(UnitView.ICON_STUN)))

	var view: UnitView = UnitView.new()
	get_root().add_child(view)
	var unit: UnitState = UnitState.new()
	unit.setup(98, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/layla.json"))
	view.configure(unit, Color.WHITE)
	_check("健康单位没有状态图标", view.status_icon_paths().is_empty())

	# 倒地
	unit.enter_downed(4)
	var downed_icons: PackedStringArray = view.status_icon_paths()
	_check("倒地 -> 显示 pawnisdown", downed_icons.has(
		UnitView.status_icon_path(UnitView.ICON_DOWNED)))
	_check("倒地图标纹理真的加载出来",
		view.icon_texture(UnitView.status_icon_path(UnitView.ICON_DOWNED)) != null)

	# 眩晕：由 Hediff 推导（本项目 Hediff id 约定），不是独立的布尔状态
	var stun_unit: UnitState = UnitState.new()
	stun_unit.setup(97, UnitState.Side.ENEMY, ConfigLoader.read_json("res://data/units/layla.json"))
	view.configure(stun_unit, Color.WHITE)
	_check("没有眩晕 Hediff 时不是眩晕", not view.is_stunned())
	stun_unit.apply_hediff(HediffDefinition.from_dict({"id": UnitView.STUN_HEDIFF_ID, "duration_turns": 2}))
	_check("挂上 stun Hediff -> is_stunned", view.is_stunned())
	_check("眩晕 -> 显示 stun 图标",
		view.status_icon_paths().has(UnitView.status_icon_path(UnitView.ICON_STUN)))

	# 阵亡
	var dead_unit: UnitState = UnitState.new()
	dead_unit.setup(96, UnitState.Side.ENEMY, ConfigLoader.read_json("res://data/units/layla.json"))
	dead_unit.apply_damage(9999.0)
	view.configure(dead_unit, Color.WHITE)
	_check("阵亡 -> 显示 pawnisdead",
		view.status_icon_paths().has(UnitView.status_icon_path(UnitView.ICON_DEAD)))
	_check("阵亡仍能刷新（不崩）", view.hp_text().contains("/"))

	# ---- ① 阵亡叉打在身上：它**不该**出现在「右上角浮动图标」列表里
	view.configure(dead_unit, Color.WHITE)
	_check("阵亡叉不在右上角浮动列表里（它画在身上）",
		not view.floating_icon_paths().has(UnitView.status_icon_path(UnitView.ICON_DEAD)))

	# ---- ②③ 右上角图标：落在本格内 + 会动
	view.configure(unit, Color.WHITE)   # unit 仍是倒地状态
	var floaters: PackedStringArray = view.floating_icon_paths()
	_check("倒地 -> 右上角浮动图标含 pawnisdown",
		floaters.has(UnitView.status_icon_path(UnitView.ICON_DOWNED)))
	var cell_half: float = UnitView.CELL_SIZE * 0.5
	var all_inside: bool = true
	for i: int in floaters.size():
		var rect: Rect2 = view.status_icon_rect(i)
		if rect.position.x < -cell_half or rect.end.x > cell_half or rect.position.y < -cell_half or rect.end.y > cell_half:
			all_inside = false
	_check("所有右上角图标都在本格内（一格 %d）" % int(UnitView.CELL_SIZE), all_inside)
	_check("单个图标贴在本格右上角",
		view.status_icon_rect(0).get_center().x > 0.0 and view.status_icon_rect(0).get_center().y < 0.0)

	# 晃动：相位推进后位置改变（手动 tick，不依赖真实帧）
	var before: float = view.icon_bob_offset()
	view._process(0.1)
	view._process(0.1)
	_check("相位推进后图标会晃动（%+.2f -> %+.2f）" % [before, view.icon_bob_offset()],
		not is_equal_approx(before, view.icon_bob_offset()))
	# 任何相位都不许越格（幅度过大就会糊到隔壁格）
	var still_inside: bool = true
	for i: int in 40:
		view._process(0.05)
		for idx: int in floaters.size():
			var r: Rect2 = view.status_icon_rect(idx)
			if r.position.y < -cell_half or r.end.y > cell_half:
				still_inside = false
	_check("晃到任何相位都不越出本格", still_inside)

	# 健康单位不推进相位（_process 里没有图标就直接返回，省掉每帧重绘）
	var healthy: UnitState = UnitState.new()
	healthy.setup(95, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/layla.json"))
	view.configure(healthy, Color.WHITE)
	var phase: float = view.icon_bob_offset()
	view._process(0.5)
	_check("健康单位不推进晃动相位", is_equal_approx(phase, view.icon_bob_offset()))

	# 兜底：素材路径不存在时返回 null，但语义路径照旧给出来（_draw 会画自绘符号）
	_check("不存在的图标 -> 纹理为 null（走自绘兜底）",
		view.icon_texture(UnitView.status_icon_path("__nope__.png")) == null)
	view.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
