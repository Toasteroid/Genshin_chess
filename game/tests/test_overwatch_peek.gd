extends SceneTree
## 监视 + 探身（R-46 / R-47 / R-51 / R-52）的回归验收。
##
## 用户 2026-11-24 实机报：Linnea（我方，监视中）在 Nicole 走进「探身后才有 LoS」的格子时**没有开枪**。
## 根因：`OverwatchModule.can_trigger()` 只按监视者**真实格子**判视线，而结算走的是
## `CombatPeek.resolve_positions()`（会探身）—— 门禁与结算不是同一份判定位置。
##
## 覆盖：
##   ① 探身后可见的格子 -> 监视必须开枪（并且结算真的接受，门禁与结算一致）
##   ② 不贴着掩体（R-52）不能靠探身打
##   ③ 站在掩体上（R-51）不能靠探身打
##   ④ 移动中途触发 -> 目标暂停移动、开枪后继续走完全程
##   ⑤ 不给**移动者**凭空造探身格（以前硬编码 defender_is_exposed=true 的坑）
##   ⑥ 移动者自己在监视时才暴露（R-47）—— 这才是用户截图里那一枪合法的原因

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const MoveAction = preload("res://scripts/core/move_action.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== 监视 + 探身回归（R-46/47/51/52）===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_test_peek_visible_must_fire()
	_test_not_hugging_no_peek()
	_test_standing_on_cover_no_peek()
	_test_mid_move_pause_and_resume()
	_test_no_invented_peek_for_mover()
	_test_mover_on_overwatch_is_exposed()
	_test_peek_attack_does_not_trigger_overwatch()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 探身后可见
func _test_peek_visible_must_fire() -> void:
	# 棋盘 12×3：墙在 (3,1)。监视者 (2,1) 贴着墙；移动者走到 (4,0)。
	# 真实格子看不见 (4,0)（射线穿过 (3,1) 的墙），但探到 (2,0) 就看得见。
	var world: Dictionary = _world(Vector2i(2, 1), Vector2i(3, 1))
	var module: OverwatchModule = world["module"] as OverwatchModule
	var grid: GridState = world["grid"] as GridState
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, 20, Vector2i(5, 0), Vector2i(4, 0), -1)
	_check("探身后可见的格子 -> 门禁放行", module.can_trigger(context))
	
	var finished: bool = _drive_move(world, [Vector2i(4, 0)])
	_check("整场跑完未失控", finished)
	_check("监视真的开了一枪（实际 %d）" % module.results.size(), module.results.size() == 1)
	if module.results.size() == 1:
		var volley: AttackResolver.VolleyResult = module.results[0]
		_check("结算没有拒绝（门禁与结算用的是同一份判定位置）：%s" % volley.rejected_reason,
			volley.rejected_reason.is_empty())
		_check("这一枪是从探身格打出去的", volley.chain != null and volley.chain.attacker_peeked)
		_check("判定格就是 (2,0)（实际 %s）" % str(volley.chain.attacker_cell),
			volley.chain != null and volley.chain.attacker_cell == Vector2i(2, 0))
	_check("开完枪监视状态清空", not (world["shooter"] as UnitState).is_on_overwatch())
	

# ---------------------------------------------------------------- ② 不贴掩体
func _test_not_hugging_no_peek() -> void:
	# 监视者离墙 2 格（R-52 不成立）-> 不允许靠探身打
	var world: Dictionary = _world(Vector2i(1, 1), Vector2i(3, 1))
	var module: OverwatchModule = world["module"] as OverwatchModule
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, 20, Vector2i(5, 0), Vector2i(4, 0), -1)
	_check("没贴着掩体 -> 门禁不放行（R-52）", not module.can_trigger(context))
	

# ---------------------------------------------------------------- ③ 站在掩体上
func _test_standing_on_cover_no_peek() -> void:
	# 监视者自己站在半身掩体上（R-51）-> 不允许靠探身打
	var world: Dictionary = _world(Vector2i(2, 1), Vector2i(3, 1))
	var grid: GridState = world["grid"] as GridState
	grid.set_cell_kind(Vector2i(2, 1), CellKind.Type.PASSABLE_COVER)
	var module: OverwatchModule = world["module"] as OverwatchModule
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, 20, Vector2i(5, 0), Vector2i(4, 0), -1)
	_check("站在掩体上 -> 门禁不放行（R-51）", not module.can_trigger(context))
	

# ---------------------------------------------------------------- ④ 中途暂停
func _test_mid_move_pause_and_resume() -> void:
	# 路径 (5,2)->(4,1)->(4,0)：前两格真实视线都被墙挡、也没有探身格；最后一格才可见。
	var world: Dictionary = _world(Vector2i(2, 1), Vector2i(3, 1))
	var module: OverwatchModule = world["module"] as OverwatchModule
	var grid: GridState = world["grid"] as GridState
	var mover: UnitState = world["mover"] as UnitState
	grid.place_unit(mover.unit_id, Vector2i(6, 2))
	var finished: bool = _drive_move(world, [Vector2i(5, 2), Vector2i(4, 1), Vector2i(4, 0)])
	_check("整场跑完未失控", finished)
	_check("只在最后一格开了一枪（实际 %d）" % module.results.size(), module.results.size() == 1)
	_check("开完枪后移动继续走完（终点 %s）" % str(grid.get_cell_of(mover.unit_id)),
		grid.get_cell_of(mover.unit_id) == Vector2i(4, 0))
	

# ---------------------------------------------------------------- ⑤ 不凭空造探身
func _test_no_invented_peek_for_mover() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 3))
	for y: int in 3:
		for x: int in 12:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	grid.set_cell_kind(Vector2i(5, 1), CellKind.Type.IMPASSABLE_COVER)
	var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
	var hidden: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 1), Vector2i(6, 1), false, cell_kind_of)
	_check("目标不在监视 -> 判定位置就是它真实站的格子",
		hidden["defender_los_cell"] == Vector2i(6, 1) and not hidden["defender_peeked"])
	var exposed: Dictionary = CombatPeek.resolve_positions(
		Vector2i(2, 1), Vector2i(6, 1), true, cell_kind_of)
	_check("目标在监视 -> 判定位置挪到探身格（R-47）",
		exposed["defender_los_cell"] != Vector2i(6, 1) and exposed["defender_peeked"])
	

# ---------------------------------------------------------------- ⑥ 监视者暴露
func _test_mover_on_overwatch_is_exposed() -> void:
	# 目标躲在自己掩体后 (6,1)，墙在 (5,1)；监视者在 (2,1)（不贴那堵墙）。
	var world: Dictionary = _world(Vector2i(2, 1), Vector2i(5, 1))
	var module: OverwatchModule = world["module"] as OverwatchModule
	var grid: GridState = world["grid"] as GridState
	var mover: UnitState = world["mover"] as UnitState
	grid.place_unit(mover.unit_id, Vector2i(6, 1))
	var context: InterruptContext = InterruptContext.make(
		InterruptContext.Point.MOVE_TILE, 20, Vector2i(5, 1), Vector2i(6, 1), -1)
	_check("目标没在监视 -> 打不到（被自己掩体挡住）", not module.can_trigger(context))
	mover.set_on_overwatch(true)
	_check("目标在监视（探身暴露）-> 打得到（R-47）", module.can_trigger(context))
	

## 边界条件（用户 2026-11-24 提问）：
## A 在掩体后探身监视（因此暴露），B 也在掩体后、探身正好能打到暴露的 A。
## 问：B 的探身/开火会触发 A 的监视打击吗？
##
## 实测答案：**不会**。监视只挂在 MOVE_TILE 插入点上（R-32），
## 探身是「判定位置」的变化、开火是 SHOT_RESOLVED / DAMAGE_DEALT —— 都不是移动。
## 这正是「监视暴露」有意义的原因：探身监视的人可以被先手打掉，而它的监视救不了自己。
func _test_peek_attack_does_not_trigger_overwatch() -> void:
	# A=(2,1) 贴墙 (3,1) 监视；B=(6,0) 在掩体外侧。A 的探身格是 (2,0)，从那里看得见 B。
	var world: Dictionary = _world(Vector2i(2, 1), Vector2i(3, 1))
	var grid: GridState = world["grid"] as GridState
	var shooter_a: UnitState = world["shooter"] as UnitState
	var mover_b: UnitState = world["mover"] as UnitState
	grid.place_unit(mover_b.unit_id, Vector2i(6, 0))

	# ① 暴露是**真实**的：B 能打到暴露的 A（判定位置 = A 的探身格）
	var preview: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		mover_b, shooter_a, _weapons.create_state("bow_01"),
		Vector2i(6, 0), Vector2i(2, 1), true, Callable(grid, "cell_kind_at"), _balance)
	_check("B 能打到暴露的 A（监视暴露有代价）", preview.legal)
	_check("A 的判定位置确实是探身格（实际 %s）" % str(preview.defender_los_cell),
		preview.defender_peeked and preview.defender_los_cell == Vector2i(2, 0))

	# ② B **开火**不会触发 A 的监视（插入点里没有 MOVE_TILE）
	var recorder: PointRecorder = PointRecorder.new()
	var director: BattleDirector = BattleDirector.new()
	director.register_source(recorder)
	director.register_source(world["module"] as InterruptSource)
	var events: Array = []
	var attack: AttackAction = AttackAction.new(
		mover_b, shooter_a, _weapons.create_state("bow_01"),
		Vector2i(6, 0), Vector2i(2, 1), true,
		Callable(grid, "cell_kind_at"), _balance, Rng.new(5), events)
	director.push(attack)
	director.run()
	var module: OverwatchModule = world["module"] as OverwatchModule
	_check("B 开火没有开出 MOVE_TILE 插入点", not recorder.points.has(InterruptContext.Point.MOVE_TILE))
	_check("A 的监视**没有**开火（实际 %d 次）" % module.results.size(), module.results.is_empty())
	_check("A 仍然处于监视状态（没被打断）", shooter_a.is_on_overwatch())

	# ③ 对照：同样是这个位置，B 用**移动**走过去就会挨打
	var world2: Dictionary = _world(Vector2i(2, 1), Vector2i(3, 1))
	var grid2: GridState = world2["grid"] as GridState
	var module2: OverwatchModule = world2["module"] as OverwatchModule
	var mover2: UnitState = world2["mover"] as UnitState
	grid2.place_unit(mover2.unit_id, Vector2i(6, 2))
	var finished: bool = _drive_move(world2, [Vector2i(6, 1)])
	_check("同一位置改成「走过去」-> 监视立刻开火（实际 %d 次）" % module2.results.size(),
		finished and module2.results.size() == 1)


## 记录插入点用（不插队）。
class PointRecorder extends InterruptSource:
	var points: Array = []

	func poll(context: InterruptContext) -> Array:
		points.append(context.point)
		return []


# ---------------------------------------------------------------- 辅助
## 造一个 12×3 的棋盘：一片空地 + 一堵墙。返回监视者 / 移动者 / 模块。
func _world(shooter_cell: Vector2i, wall_cell: Vector2i) -> Dictionary:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 3))
	for y: int in 3:
		for x: int in 12:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	grid.set_cell_kind(wall_cell, CellKind.Type.IMPASSABLE_COVER)
	var shooter: UnitState = _unit(10, UnitState.Side.PLAYER, 40)
	var mover: UnitState = _unit(20, UnitState.Side.ENEMY, 40)
	grid.place_unit(shooter.unit_id, shooter_cell)
	grid.place_unit(mover.unit_id, Vector2i(8, 0))
	var units: Dictionary = {10: shooter, 20: mover}
	var lookup: Callable = func(id: int) -> UnitState: return units.get(id, null)
	var module: OverwatchModule = OverwatchModule.new(
		shooter, _weapons.create_state("bow_01"), grid, _balance, Rng.new(99), lookup)
	shooter.set_on_overwatch(true)
	shooter.set_ap(0)   # 开启监视时 AP 已付清
	return {"grid": grid, "shooter": shooter, "mover": mover, "module": module}


## 让移动者沿 path 走，返回行动栈是否正常跑完。
func _drive_move(world: Dictionary, path: Array[Vector2i]) -> bool:
	var grid: GridState = world["grid"] as GridState
	var mover: UnitState = world["mover"] as UnitState
	var on_enter: Callable = func(u: int, c: Vector2i) -> void:
		grid.place_unit(u, c)
	var is_alive: Callable = func(u: int) -> bool:
		return mover.is_active()
	var director: BattleDirector = BattleDirector.new()
	director.register_source(world["module"] as InterruptSource)
	director.push(MoveAction.new(mover.unit_id, path, on_enter, is_alive, 100.0))
	return director.run()


func _unit(p_id: int, p_side: int, p_hp: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, {
		"level1": {"HP": p_hp, "MOTIVE": 100.0, "WILL": 40.0, "SHOOT": 0.99, "STRIKE": 0.5, "SPEED": 4},
		"level2": {"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0},
	})
	unit.begin_turn(2)
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
