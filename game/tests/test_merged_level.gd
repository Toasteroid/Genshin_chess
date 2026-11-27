extends SceneTree
## 合并导出的单文件：同一份 JSON 同时被 MapData / BattleScenario / LevelContract 读取。
const FIXTURE: String = "res://tests/fixtures/merged_level.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry


func _initialize() -> void:
	print("=== 合并关卡单文件读取（MapData / BattleScenario / LevelContract） ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("平衡参数加载", _balance != null)
	_check("武器表加载", _registry.load_all())

	var map: MapData = MapData.from_json(FIXTURE)
	_check("MapData 解析干净（%s）" % str(map.errors), map.is_clean())
	_check("MapData 尺寸 60×40", map.width == 60 and map.height == 40)
	_check("MapData 有地形层", map.has_layer("terrain"))

	var scenario: BattleScenario = BattleScenario.from_json(FIXTURE, _balance, _registry)
	_check("BattleScenario 无装配错误（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("BattleScenario 读同一尺寸 60×40", scenario.grid.get_grid_size() == Vector2i(60, 40))
	_check("BattleScenario 装配 1 个单位", scenario.units.size() == 1)

	var contract: LevelContract = LevelContract.new()
	_check("LevelContract 读取合并文件", contract.load_from_file(FIXTURE))
	_check("LevelContract 自动把自身作为地图（%s）" % contract.map_res, contract.map_res == FIXTURE)
	_check("LevelContract grid_size 60×40", contract.grid_size == Vector2i(60, 40))
	_check("LevelContract 单位 1 个", contract.units.size() == 1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
