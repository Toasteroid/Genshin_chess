extends SceneTree
## 显式形状落弹（模块清单 §3.3）：AreaStrikeCastAction 接受形状策略给定的 cells（翔风剑行列带 / 视差双 9×9 / 45° 射线）。
## 走的是同一条落弹管线（AreaStrikeAction），不是「BOSS 区域技能」第二套结算。

const CastAction = preload("res://scripts/core/area_strike_cast_action.gd")
const StrikeAction = preload("res://scripts/core/area_strike_action.gd")

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== 显式形状落弹（explicit zones）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var caster: UnitState = _unit(1, UnitState.Side.ENEMY, grid, Vector2i(8, 8))
	var victim: UnitState = _unit(2, UnitState.Side.PLAYER, grid, Vector2i(2, 3))
	caster.begin_turn(2)
	var cast = CastAction.new(caster, [], grid, [caster, victim], [], ApEconomy.fixed_cost(2, true),
		"row_band", 12, 0, 0, true, [[Vector2i(2, 2), Vector2i(2, 3)]])
	cast.step()
	_check("显式形状（无 centers、中心格无敌人）施放成功（rejected=%s）" % cast.rejected_reason,
		cast.rejected_reason.is_empty())
	var zones: Array = caster.area_strikes()
	_check("登记 1 个落弹区、2 格（形状给的格）", zones.size() == 1
		and ((zones[0] as Dictionary).get("cells", []) as Array).size() == 2)
	var hp_before: int = victim.get_hp()
	StrikeAction.new(caster, [caster, victim], grid, [], balance).step()
	_check("区内单位吃 12 点必中伤害（hp %d → %d）" % [hp_before, victim.get_hp()],
		victim.get_hp() == hp_before - 12)
	# 用户 2026-12-30 bug 9：显式形状 + centers 同时非空（AI 决策总会带 aim 当 centers）——
	# 旧代码两段都跑：除形状格（翔风剑 5040 格）外还在 aim 格多登记了一个 radius=1 的 5 格落弹区
	#（二次伤害 + 落弹时多出一条推不出行列的 AREA_STRIKE，灵剑特效报 lines_fail）。
	var caster2: UnitState = _unit(3, UnitState.Side.ENEMY, grid, Vector2i(7, 7))
	caster2.begin_turn(2)
	var cast2 = CastAction.new(caster2, [Vector2i(2, 3)], grid, [caster2, victim], [],
		ApEconomy.fixed_cost(2, true), "row_band", 12, 1, 0, true, [[Vector2i(2, 2), Vector2i(2, 3)]])
	cast2.step()
	var zones2: Array = caster2.area_strikes()
	_check("显式形状 + centers 同时给出：只登记形状给的 1 个落弹区（旧代码 = 2 个：形状区 + aim 周圈 5 格）",
		cast2.rejected_reason.is_empty() and zones2.size() == 1
		and ((zones2[0] as Dictionary).get("cells", []) as Array).size() == 2)
	print("")
	print("检查 %d 项，失败 %d 项" % [_counts[0], _counts[1]])
	quit(1 if int(_counts[1]) > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_counts[0] = int(_counts[0]) + 1
	if ok:
		print("  OK   " + label)
	else:
		_counts[1] = int(_counts[1]) + 1
		print("  FAIL " + label)


func _unit(p_id: int, p_side: int, grid: GridState, cell: Vector2i) -> UnitState:
	var config: Dictionary = {
		"id": "test_ez_%d" % p_id,
		"level1": {"HP": 40, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, p_side, config)
	grid.place_unit(p_id, cell)
	return u
