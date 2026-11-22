extends SceneTree
## BattleScenario 自测：JSON 战斗配置 -> 可运行的棋盘 / 单位 / 武器 / 随机流。
## 运行：godot --headless --path game -s res://tests/test_battle_scenario.gd
##
## 覆盖：
##   1. 合法场景装配（格子类型 / 单位落格 / 阵营 / 武器实例 / seed）
##   2. make_session()：开局不结束、行动轴按 MOTIVE 排第一位
##   3. make_pathfinder()：占用阻挡 + 地形不可走 + 倒地者不阻挡（R-16）
##   4. 装配错误一律进 errors，不崩（越界 / 未知阵营 / 未知武器 / 重复 id / 缺 config / 读不到的 JSON）
##   5. 同一 seed 的随机流可复现（R-34）

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

const SCENARIO_PATH: String = "res://data/battles/skirmish_3v3.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


func _initialize() -> void:
	print("=== Genshin_Chess BattleScenario 自测 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("平衡参数加载", _balance != null)
	_check("武器表加载", _registry.load_all())

	_test_valid_scenario()
	_test_session_start()
	_test_pathfinder()
	_test_occupant_blocks()
	_test_rng_reproducible()
	_test_assembly_errors()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _load() -> BattleScenario:
	return BattleScenario.from_json(SCENARIO_PATH, _balance, _registry)


func _dict_from(json_text: String) -> Dictionary:
	return JSON.parse_string(json_text) as Dictionary


func _load_with_seed(seed_value: int) -> BattleScenario:
	var data: Dictionary = ConfigLoader.read_json(SCENARIO_PATH)
	data["seed"] = seed_value
	return BattleScenario.from_dict(data, _balance, _registry)


# ---------------------------------------------------------------- 1. 合法场景

func _test_valid_scenario() -> void:
	var scenario: BattleScenario = _load()
	_check("合法场景无装配错误：%s" % str(scenario.errors), not scenario.has_errors())
	_check("场景 id 正确", scenario.id == "skirmish_3v3")
	_check("棋盘尺寸 16x10", scenario.grid.get_grid_size() == Vector2i(16, 10))
	_check("seed 取自配置 20261121", scenario.seed_value() == 20261121)
	_check("装配出 6 个单位", scenario.units.size() == 6)
	_check("玩家 3 人", scenario.units_of_side(UnitState.Side.PLAYER).size() == 3)
	_check("敌方 3 人", scenario.units_of_side(UnitState.Side.ENEMY).size() == 3)

	# 格子类型
	_check("不可通过掩体已写入棋盘",
		scenario.grid.get_cell_kind(Vector2i(7, 0)) == CellKind.Type.IMPASSABLE_COVER)
	_check("纯障碍已写入棋盘",
		scenario.grid.get_cell_kind(Vector2i(11, 7)) == CellKind.Type.BLOCKER)
	_check("未登记的格子仍是空地",
		scenario.grid.get_cell_kind(Vector2i(0, 0)) == CellKind.Type.OPEN)

	# 落格
	var u1: UnitState = scenario.unit_by_id(1)
	_check("单位 1 落在 (2,3)", u1 != null and scenario.grid.get_cell_of(1) == Vector2i(2, 3))
	_check("该格占用登记为单位 1", scenario.grid.get_occupant(Vector2i(2, 3)) == 1)
	_check("单位 1 是我方", u1.side == UnitState.Side.PLAYER)
	_check("单位 11 是敌方", scenario.unit_by_id(11).side == UnitState.Side.ENEMY)

	# level1_override 生效（只影响 MOTIVE，其余仍来自 data/units/layla.json）
	_check("override 改了 MOTIVE（130）", is_equal_approx(u1.attributes.get_final(AttributeSet.MOTIVE), 130.0))
	var layla_hp: int = int((ConfigLoader.read_json("res://data/units/layla.json").get("level1", {}) as Dictionary).get("HP", -1))
	_check("override 没影响 HP（仍来自 layla.json 的 %d）" % layla_hp, u1.get_max_hp() == layla_hp)

	# 武器实例
	var bow: WeaponState = scenario.main_weapon_of(1)
	_check("单位 1 拿到弓实例", bow != null and bow.definition.id == "bow_01")
	_check("弓有远程射程", bow.definition.max_range > 1 and not bow.definition.is_melee())
	_check("弓的弹匣非空", bow.available_shots() > 0)
	var sword: WeaponState = scenario.main_weapon_of(3)
	_check("近战武器无限弹药", sword != null and sword.has_infinite_ammo())
	_check("没有副武器的单位返回 null", scenario.side_weapon_of(1) == null)
	# 每个单位都有独立实例，不共享弹药
	_check("同型号武器是各自独立的实例",
		scenario.main_weapon_of(1) != scenario.main_weapon_of(11))


# ---------------------------------------------------------------- 2. 会话

func _test_session_start() -> void:
	var scenario: BattleScenario = _load()
	var session: BattleSession = scenario.make_session()
	_check("会话开局未结束", session != null and not session.is_over())
	_check("大回合从 1 开始", session.round_number() == 1)
	# 注意：`session.current_unit()` 要等 `advance()` 之后才有值；开局看行动轴要用 TurnManager。
	# （这里原来写成 current_unit().unit_id，触发了 null 访问，导致本函数后面的断言全被跳过）
	_check("行动轴第一位是 MOTIVE 最高的我方单位（130）",
		session.turn_manager.current_id() == 1)

	# 2026-11-21 用户报「Vesna 主动性最高却不是先手」：arena 里其实被 level1_override 盖掉了。
	# 这条用例锁死「行动轴完全由各单位配置里的 MOTIVE 决定」。
	var arena: BattleScenario = BattleScenario.from_json(
		"res://data/battles/skirmish_3v3_arena.json", _balance, _registry)
	if arena != null and not arena.has_errors():
		var arena_session: BattleSession = BattleSession.new()
		arena_session.setup(arena.grid, arena.units, _balance, DeterministicRng.new(9))
		arena_session.begin()
		var expected: Array = []
		for unit: UnitState in arena.units:
			expected.append({
				"id": unit.unit_id,
				"motive": unit.attributes.get_final(AttributeSet.MOTIVE),
				"player": unit.side == UnitState.Side.PLAYER,
			})
		expected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a["motive"]), float(b["motive"])):
				return float(a["motive"]) > float(b["motive"])
			if bool(a["player"]) != bool(b["player"]):
				return bool(a["player"])
			return int(a["id"]) < int(b["id"]))
		var expected_ids: Array[int] = []
		for entry: Dictionary in expected:
			expected_ids.append(int(entry["id"]))
		var axis: Array[int] = arena_session.turn_manager.action_axis()
		_check("arena 的行动轴 = 按各单位配置的 MOTIVE 排序（%s vs %s）" % [str(axis), str(expected_ids)],
			axis == expected_ids)
		_check("MOTIVE 最高者先手（u12 = 150）", axis.size() > 0 and axis[0] == 12)
	var state: int = session.advance()
	_check("推进后阻塞在单位回合处", state == BattleSession.State.WAITING_INPUT)
	_check("随机流已注入会话", session.rng != null)
	_check("会话拿到了同一批单位对象", session.units.size() == 6)


# ---------------------------------------------------------------- 3. 寻路

func _test_pathfinder() -> void:
	var scenario: BattleScenario = _load()
	var finder: BattlePathfinder = scenario.make_pathfinder()
	_check("寻路器就绪", finder.is_ready())
	_check("其他单位占据的格子是固体（敌方 11 在 (13,3)）",
		finder.is_cell_solid(Vector2i(13, 3)) and finder.is_occupant_solid(Vector2i(13, 3)))
	_check("不可通过掩体是固体", finder.is_cell_solid(Vector2i(7, 0)))
	_check("可通过掩体不是固体", not finder.is_cell_solid(Vector2i(5, 5)))

	var path: Array[Vector2i] = finder.find_path(Vector2i(2, 3), Vector2i(12, 3))
	_check("能走到空地 (12,3)", not path.is_empty() and path[path.size() - 1] == Vector2i(12, 3))
	_check("走不到被敌人占住的 (13,3)", finder.find_path(Vector2i(2, 3), Vector2i(13, 3)).is_empty())


# ---------------------------------------------------------------- 4. 占用策略

func _test_occupant_blocks() -> void:
	var scenario: BattleScenario = _load()
	var blocks: Callable = scenario.occupant_blocks()
	_check("活着的单位阻挡通行", bool(blocks.call(11)))
	_check("不存在的单位不阻挡", not bool(blocks.call(999)))

	# 敌人不会倒地（R-15），所以「倒地者不阻挡」必须拿我方单位验证
	var downed: UnitState = scenario.unit_by_id(1)
	downed.enter_downed(4)
	_check("我方单位可以进入倒地", downed.is_downed())
	_check("倒地者不阻挡通行（R-16）", not bool(blocks.call(1)))
	var finder: BattlePathfinder = scenario.make_pathfinder()
	_check("寻路器在倒地者所在格不再是固体", not finder.is_cell_solid(scenario.grid.get_cell_of(1)))

	# 对照：仍然站着的单位继续阻挡
	_check("未倒地的单位仍然阻挡（对照）", bool(blocks.call(2)))

	var doomed: UnitState = scenario.unit_by_id(13)
	doomed.apply_damage(9999.0)
	_check("敌方 HP 归零立刻死亡（R-15）", doomed.is_dead())
	_check("死亡者不阻挡通行", not bool(blocks.call(13)))


# ---------------------------------------------------------------- 5. 随机流

func _test_rng_reproducible() -> void:
	var a: float = _load().make_session().rng.roll_float()
	var b: float = _load().make_session().rng.roll_float()
	_check("同一 seed -> 第一个随机数相同（R-34）", a == b)

	var s3: BattleSession = _load().make_session()
	var first: float = s3.rng.roll_float()
	var second: float = s3.rng.roll_float()
	_check("推进随机流后结果改变", first == a and second != first)

	var other: float = _load_with_seed(99).make_session().rng.roll_float()
	_check("不同 seed -> 不同结果", other != a)


# ---------------------------------------------------------------- 6. 装配错误

func _test_assembly_errors() -> void:
	# 读不到的 JSON
	var missing: BattleScenario = BattleScenario.from_json("res://data/battles/no_such_file.json", _balance, _registry)
	_check("读不到配置 -> 记录错误", missing.has_errors() and missing.units.is_empty())

	# 未知阵营 / 未知武器 / 越界 / 重复 id / 缺 config
	var bad: Dictionary = _dict_from(JSON.stringify({
		"grid_size": [10, 8],
		"seed": 7,
		"cells": [{"cell": [1, 1], "kind": "NOT_A_KIND"}],
		"units": [
			{"unit_id": 1, "side": "SIDEWAYS", "config": "layla", "cell": [1, 1], "main_weapon": "bow_01"},
			{"unit_id": 2, "side": "PLAYER", "config": "layla", "cell": [2, 2], "main_weapon": "no_such_weapon"},
			{"unit_id": 3, "side": "PLAYER", "config": "layla", "cell": [99, 99], "main_weapon": "bow_01"},
			{"unit_id": 3, "side": "PLAYER", "config": "layla", "cell": [3, 3], "main_weapon": "bow_01"},
			{"unit_id": 4, "side": "PLAYER", "cell": [4, 4], "main_weapon": "bow_01"},
			{"unit_id": 5, "side": "PLAYER", "config": "no_such_unit", "cell": [5, 5], "main_weapon": "bow_01"}
		]
	}))
	var broken: BattleScenario = BattleScenario.from_dict(bad, _balance, _registry)
	_check("非法格子类型被记错", _has_error_containing(broken, "格子类型"))
	_check("未知阵营被记错", _has_error_containing(broken, "阵营"))
	_check("未知武器被记错", _has_error_containing(broken, "武器不存在"))
	_check("越界落格被记错", _has_error_containing(broken, "无法落在"))
	_check("重复 unit_id 被记错", _has_error_containing(broken, "unit_id 重复"))
	_check("缺 config 被记错", _has_error_containing(broken, "缺少 config"))
	_check("读不到单位配置被记错", _has_error_containing(broken, "单位配置读取失败"))
	_check("出错的单位不会乱入战场", broken.units.size() == 2)
	_check("越界场景没有崩：棋盘仍是配置尺寸", broken.grid.get_grid_size() == Vector2i(10, 8))

	# 非法 grid_size 回落到默认
	var no_size: BattleScenario = BattleScenario.from_dict(
		{"units": [], "seed": 1}, _balance, _registry)
	_check("缺失 grid_size 回落到 20x20", no_size.grid.get_grid_size() == Vector2i(20, 20))
	_check("缺失 grid_size 记录错误", _has_error_containing(no_size, "grid_size"))


func _has_error_containing(scenario: BattleScenario, fragment: String) -> bool:
	for message: String in scenario.errors:
		if message.contains(fragment):
			return true
	return false


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
