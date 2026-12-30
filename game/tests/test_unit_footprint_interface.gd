extends SceneTree
## 多格预留接口（ARCHITECTURE.md §9）：GridState.get_cells_of / set_footprint 的 1×1 退化语义。
## 这些接口是给「多格单位 / 多格 BOSS / 特殊部位 BOSS」留的数据口；本测试只钉住当前 1×1 行为。

var _counts: Array = [0, 0]


func _initialize() -> void:
	print("=== 多格预留接口（GridState footprint）===")
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 10))
	_check("未落位单位 get_cells_of 为空", grid.get_cells_of(7).is_empty())
	_check("place_unit 成功", grid.place_unit(7, Vector2i(4, 4)))
	_check("1×1 单位 get_cells_of = [锚点]", grid.get_cells_of(7) == [Vector2i(4, 4)])
	_check("get_cell_of 语义不变（仍是锚点）", grid.get_cell_of(7) == Vector2i(4, 4))
	_check("set_footprint 含锚点的合法集合被接受", grid.set_footprint(7, [Vector2i(4, 4), Vector2i(5, 4)]))
	_check("get_cells_of 返回登记的 2 格集合", grid.get_cells_of(7) == [Vector2i(4, 4), Vector2i(5, 4)])
	_check("锚点在 get_cell_of 不变", grid.get_cell_of(7) == Vector2i(4, 4))
	# 多格 footprint 必须进快照（BattleTransaction 悔棋回滚走 duplicate_state）
	var dup: GridState = grid.duplicate_state()
	_check("duplicate_state 保留多格 footprint", dup.get_cells_of(7) == [Vector2i(4, 4), Vector2i(5, 4)])
	_check("多格时 to_dict 带 footprints 段", (grid.to_dict().get("footprints", []) as Array).size() == 1)
	var g2: GridState = GridState.new()
	g2.set_grid_size(Vector2i(8, 8))
	g2.place_unit(1, Vector2i(2, 2))
	_check("1×1 网格的 to_dict 不写 footprints 键（存档形状不变）", not g2.to_dict().has("footprints"))
	_check("不含锚点的集合被拒", not grid.set_footprint(7, [Vector2i(6, 6)]))
	_check("越界格子被拒", not grid.set_footprint(7, [Vector2i(4, 4), Vector2i(99, 99)]))
	_check("未落位单位 set_footprint 被拒", not grid.set_footprint(8, [Vector2i(1, 1)]))
	grid.remove_unit(7)
	_check("remove_unit 后 get_cells_of 为空", grid.get_cells_of(7).is_empty())
	_check("remove_unit 后该格无占用", grid.get_occupant(Vector2i(4, 4)) == -1)
	# 多格 / 特殊部位预留：CombatTarget.hit_cell / part_id 与 UnitState.part_at / parts_state 的 1×1 退化语义
	var target: CombatTarget = CombatTarget.for_unit(null, {}, Vector2i(5, 5))
	_check("CombatTarget.hit_cell 记录命中格（多格预留）", target.hit_cell == Vector2i(5, 5))
	_check("CombatTarget.part_id 默认空（无部位 = 整只单位）", target.part_id == "")
	var bare: CombatTarget = CombatTarget.for_unit(null)
	_check("CombatTarget.hit_cell 缺省 (-1,-1)", bare.hit_cell == Vector2i(-1, -1))
	var unit: UnitState = UnitState.new()
	_check("1×1 单位 part_at_offset 返回 {}（整只）", unit.part_at_offset(Vector2i(3, 3)).is_empty())
	_check("1×1 单位 parts_state 为空", unit.parts_state().is_empty())
	var shot: AttackResolver.ShotResult = AttackResolver.ShotResult.new()
	_check("ShotResult.part_id 默认空（部位预留字段）", shot.part_id == "")
	# 部位数据面（ARCHITECTURE §9.2）：unit JSON 的 parts[] 读进 UnitState，按「相对锚点的偏移」查
	var boss: UnitState = UnitState.new()
	boss.setup(99, UnitState.Side.ENEMY, {
		"id": "probe_parts", "level1": {"HP": 60, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
		"parts": [{"id": "core", "cells": [[1, 0], [1, 1]], "hp": 20, "hp_max": 20}],
	})
	_check("parts[] 读进 UnitState（parts_state 1 个）", boss.parts_state().size() == 1)
	_check("part_at_offset((1,0)) 命中 core（hp=20）", str(boss.part_at_offset(Vector2i(1, 0)).get("id", "")) == "core"
		and int(boss.part_at_offset(Vector2i(1, 0)).get("hp", 0)) == 20)
	_check("part_at_offset((1,1)) 也命中 core", str(boss.part_at_offset(Vector2i(1, 1)).get("id", "")) == "core")
	_check("part_at_offset 锚点 (0,0) 不命中任何部位", boss.part_at_offset(Vector2i(0, 0)).is_empty())
	_check("无 parts 配置的单位 parts_state 为空（1×1 退化）", unit.parts_state().is_empty())
	# 部位伤害 + 部位 hp 存档（ARCHITECTURE §9.3）
	_check("apply_part_damage(\"core\", 5) 返回实际扣掉的 5", boss.apply_part_damage("core", 5.0) == 5)
	_check("部位 hp 20 → 15", int(boss.part_at_offset(Vector2i(1, 0)).get("hp", 0)) == 15)
	_check("不存在的部位 id 返回 0", boss.apply_part_damage("no_such", 5.0) == 0)
	var saved: Dictionary = boss.to_dict()
	_check("to_dict 带 parts 段（id + hp）", saved.get("parts", []) is Array
		and (saved.get("parts", []) as Array).size() == 1
		and int(((saved.get("parts", []) as Array)[0] as Dictionary).get("hp", -1)) == 15)
	_check("无部位单位的 to_dict 不写 parts 键（存档形状不变）", not unit.to_dict().has("parts"))
	# BOSS 固定行动循环数据面（模块清单 §3.12）：unit JSON 的 action_cycle 读进 UnitState.action_cycle
	var cycler: UnitState = UnitState.new()
	cycler.setup(98, UnitState.Side.ENEMY, {
		"id": "probe_cycle", "level1": {"HP": 60, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
		"action_cycle": ["a", "b", "c", "d"],
	})
	_check("action_cycle 读进 UnitState（4 项、顺序不变）", cycler.action_cycle.size() == 4
		and cycler.action_cycle[0] == "a" and cycler.action_cycle[3] == "d")
	_check("无 action_cycle 的单位是空表（走自由 AI）", unit.action_cycle.is_empty())
	_check("BattleEvent 词表：PART_DAMAGED / PART_DESTROYED 有 kind_name",
		BattleEvent.kind_name(BattleEvent.Kind.PART_DAMAGED) == "PART_DAMAGED"
		and BattleEvent.kind_name(BattleEvent.Kind.PART_DESTROYED) == "PART_DESTROYED")
	var boss2: UnitState = UnitState.new()
	boss2.setup(99, UnitState.Side.ENEMY, {
		"id": "probe_parts", "level1": {"HP": 60, "MOTIVE": 100, "WILL": 40, "SHOOT": 0.5, "STRIKE": 0.5},
		"level2": {"DEF": 0, "ARMOR": 0, "SHIELD": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
		"parts": [{"id": "core", "cells": [[1, 0], [1, 1]], "hp": 20, "hp_max": 20}],
	})
	boss2.load_from_dict(saved, Callable())
	_check("读档后部位 hp 仍是 15（hp_max 20）", int(boss2.part_at_offset(Vector2i(1, 0)).get("hp", 0)) == 15
		and int(boss2.part_at_offset(Vector2i(1, 0)).get("hp_max", 0)) == 20)
	# 多格落位入口 place_unit_cells（ARCHITECTURE §9.3）
	var g5: GridState = GridState.new()
	g5.set_grid_size(Vector2i(12, 10))
	_check("place_unit_cells 成功放 2 格单位", g5.place_unit_cells(5, [Vector2i(6, 6), Vector2i(7, 6)], Vector2i(6, 6)))
	_check("footprint 两格都登记占用", g5.get_occupant(Vector2i(6, 6)) == 5 and g5.get_occupant(Vector2i(7, 6)) == 5)
	_check("get_cells_of 返回 2 格、get_cell_of 返回锚点", g5.get_cells_of(5) == [Vector2i(6, 6), Vector2i(7, 6)]
		and g5.get_cell_of(5) == Vector2i(6, 6))
	_check("别人不能落位到 footprint 的副格", not g5.place_unit(6, Vector2i(7, 6)))
	_check("锚点不在 cells 里被拒", not g5.place_unit_cells(7, [Vector2i(2, 2)], Vector2i(3, 3)))
	_check("越界格被拒", not g5.place_unit_cells(7, [Vector2i(2, 2), Vector2i(99, 2)], Vector2i(2, 2)))
	g5.remove_unit(5)
	_check("remove_unit 清掉 footprint 两格的占用",
		g5.get_occupant(Vector2i(6, 6)) == -1 and g5.get_occupant(Vector2i(7, 6)) == -1)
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
