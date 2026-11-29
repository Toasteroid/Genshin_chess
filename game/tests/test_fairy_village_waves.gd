extends SceneTree
## P0-3 内容级守卫：妖精村真实地图 + 真实 3 波敌人 + 新愚人众数据。
## 不测 UI，只测「地图加载 → 初始单位 → WAVE 1/2/3 生成 → 清空链路」。

const BATTLE: String = "res://data/maps/fairy_village_01.json"
const MAP: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _scenario: BattleScenario = null
var _spawner: WaveSpawner = null
var _failures: int = 0


func _initialize() -> void:
	print("=== 妖精村 115×90 三波生成 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var map: MapData = MapData.from_json(MAP)
	_check("地图干净（%s）" % str(map.errors), map.is_clean())
	_check("尺寸 115×90", map.width == 115 and map.height == 90)
	var grid: GridState = MapLoader.load_grid(map)
	_check("MapLoader 出 GridState", grid != null)
	var scenario: BattleScenario = BattleScenario.from_json(BATTLE, balance, registry)
	_scenario = scenario
	_check("战场配置装配（%s）" % str(scenario.errors), not scenario.has_errors())
	_check("adopt_grid", scenario.adopt_grid(grid))
	var initial: int = scenario.units.size()
	_check("初始单位 2 人", initial == 2)

	var raw: Dictionary = ConfigLoader.read_json(BATTLE)
	var wave_counts: Dictionary = _wave_counts(raw)
	var director: WaveDirector = WaveDirector.new()
	_check("三波配置合法", director.setup_from_waves(raw.get("waves", [])))
	var spawner: WaveSpawner = WaveSpawner.new()
	_spawner = spawner
	_check("WaveSpawner 装配", spawner.setup(director, scenario, grid))
	spawner.start()
	_check("开局不刷 WAVE1（等战斗流程开始）", scenario.units.size() == initial)
	spawner.notify_flow_started(1)
	_check("进入战斗流程后 WAVE1 生成 %d 个" % wave_counts[1], scenario.units.size() == initial + int(wave_counts[1]))
	_check("WAVE1 单位配置正确",
		_count_name("愚人众线列军") == 3 and _count_name("愚人众游击兵") == 3)

	_kill_wave(1)
	spawner.tick(1)
	_check("WAVE1 清空后 WAVE2 生成 %d 个" % wave_counts[2], scenario.units.size() == initial + 13 + (int(wave_counts[1]) - 6))
	_check("WAVE2 含队长", _count_name("第七近卫军队长") == 1)
	_check("精英敌人有 fatui_rifle", _main_weapon_ok("第七近卫军队长"))

	_kill_wave(2)
	spawner.tick(1)
	_check("WAVE2 清空后 WAVE3 生成 %d 个" % wave_counts[3], scenario.units.size() == initial + 16 + (int(wave_counts[1]) - 6) + (int(wave_counts[2]) - 7))
	_check("WAVE3 是 3 个纵火者", _count_name("第七近卫军纵火者") == 3)
	_check("纵火者有 fatui_rifle", _main_weapon_ok("第七近卫军纵火者"))

	_kill_wave(3)
	spawner.tick(1)
	_check("三波全清空", director.is_finished())
	_check("没有波次生成错误", spawner.errors.is_empty())

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 每波单位数（含友军）：从数据推导，避免以后加人就把测试写死
func _wave_counts(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for wave: Dictionary in (raw.get("waves", []) as Array):
		out[int(wave.get("id", 0))] = (wave.get("units", []) as Array).size()
	return out


func _count_name(name: String) -> int:
	var n: int = 0
	for unit: UnitState in _scenario.units:
		if _scenario.name_of(unit.unit_id) == name:
			n += 1
	return n


func _main_weapon_ok(name: String) -> bool:
	for unit: UnitState in _scenario.units:
		if _scenario.name_of(unit.unit_id) == name:
			return _scenario.main_weapon_of(unit.unit_id) != null
	return false


func _kill_wave(wave_id: int) -> void:
	for unit_id: int in _spawner._wave_units.get(wave_id, []):
		var u: UnitState = _scenario.unit_by_id(unit_id)
		if u != null:
			u.apply_damage(9999.0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
