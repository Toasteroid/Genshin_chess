extends SceneTree
## 多格预留（ARCHITECTURE.md §9.3）：延迟区域轰炸的命中判定 = 落弹格 ∩ 单位 footprint（1×1 时就是锚点那格）。
## 先红后绿：改判定之前，锚点在区外、footprint 有一格在区内的单位不会被炸到。

const AreaStrikeActionClass = preload("res://scripts/core/area_strike_action.gd")

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== 区域轰炸命中判定 = footprint 相交（多格预留）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	var caster: UnitState = _unit(1, UnitState.Side.ENEMY, grid, Vector2i(8, 8))
	var victim: UnitState = _unit(2, UnitState.Side.PLAYER, grid, Vector2i(1, 1))
	# 落弹区只有一格 (2,2)：受害者的锚点 (1,1) 在区外
	caster.add_area_strike(Vector2i(2, 2), [Vector2i(2, 2)], 12, "fp_test")
	# 1×1 语义：打不到
	var hp_1x1: int = victim.get_hp()
	AreaStrikeActionClass.new(caster, [caster, victim], grid, [], balance).step()
	_check("1×1：锚点在区外 → 不吃伤", victim.get_hp() == hp_1x1)
	# 多格语义：footprint 含 (2,2) → 吃 12 点
	caster.add_area_strike(Vector2i(2, 2), [Vector2i(2, 2)], 12, "fp_test")
	_check("set_footprint 登记 2 格集合", grid.set_footprint(2, [Vector2i(1, 1), Vector2i(2, 2)]))
	AreaStrikeActionClass.new(caster, [caster, victim], grid, [], balance).step()
	_check("多格：footprint 与落弹区相交 → 吃 12 点必中伤害（hp %d → %d）" % [hp_1x1, victim.get_hp()],
		victim.get_hp() == hp_1x1 - 12)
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
		"id": "test_fp_%d" % p_id,
		"level1": {"HP": 40, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.8, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	}
	var u: UnitState = UnitState.new()
	u.setup(p_id, p_side, config)
	grid.place_unit(p_id, cell)
	return u
