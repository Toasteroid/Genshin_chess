class_name BattleScenario
extends RefCounted
## 逻辑层：把一份 JSON 战斗配置装配成「可以直接开打」的对象。
##
## 职责：读配置 → 建 GridState（格子类型 + 单位落格）→ 建 UnitState → 建武器实例 → 建随机流。
## **不含任何战斗规则**，也不在运行期持有战斗状态：
##   棋盘的唯一所有者仍是 GridState，单位状态的唯一所有者仍是 UnitState（A-17）。
##
## 为什么需要它：
##   此前每场战斗的单位都是测试里手搓的（见 test_battle_session.gd），
##   没法从配置装配一场 3v3，AI 的验收（headless 3v3 双方自动打完）就无从谈起。
##   T-104「角色配置加载器」目前只做最小可用版：单位配置 + 战斗场景配置两层。
##
## 数据约定（见 data/battles/*.json）：
##   grid_size / seed / cells[] / units[]
##   每个 unit：unit_id、side（PLAYER|ENEMY）、config（data/units/<name>.json）、
##             cell、main_weapon / side_weapon / armor（可省略，回落到单位配置的 equipment）
##             level1_override 可选，仅供测试场景微调（例如固定行动轴顺序）
##
## 装配出错不抛异常、不半途崩：全部记进 errors，调用方用 has_errors() 判断。


const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

const UNITS_DIR: String = "res://data/units/"
const DEFAULT_SEED: int = 1
const DEFAULT_GRID: Vector2i = Vector2i(20, 20)


var id: String = ""
var grid: GridState = null
var units: Array[UnitState] = []
var errors: Array[String] = []

var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _seed: int = DEFAULT_SEED
var _main_weapons: Dictionary = {}
var _side_weapons: Dictionary = {}
var _by_id: Dictionary = {}
## int -> Vector2i：配置里写的出生格，adopt_grid() 用它把单位重新落格
var _spawn_cells: Dictionary = {}
## int -> String：角色定位（shield / strike / support），决定用哪种头像框
var _roles: Dictionary = {}
## int -> String：头像资源名（对应 assets/ui/avatar/avatar_pic/<name>.png）
var _avatars: Dictionary = {}
## int -> String：显示用单位名（来自单位配置的 name），供信息面板显示
var _names: Dictionary = {}
## T-103：反应注册表（make_session 时建立，与 session.rng 共用同一条随机流）
var _reactions: ReactionRegistry = null
## T-109：装备注册表（装配时建立；护具折算与特殊装备授权都在装配期做）
var _equipment: EquipmentRegistry = null


# ---------------------------------------------------------------- 装配入口

static func from_json(path: String, balance: CombatBalance, registry: WeaponRegistry) -> BattleScenario:
	var data: Dictionary = ConfigLoader.read_json(path)
	var scenario: BattleScenario = BattleScenario.new()
	scenario._balance = balance
	scenario._registry = registry
	if data.is_empty():
		scenario.errors.append("场景配置读取失败或不是 JSON 对象：%s" % path)
		return scenario
	scenario._build(data)
	scenario.id = str(data.get("id", path.get_file().get_basename()))
	return scenario


static func from_dict(data: Dictionary, balance: CombatBalance, registry: WeaponRegistry) -> BattleScenario:
	var scenario: BattleScenario = BattleScenario.new()
	scenario._balance = balance
	scenario._registry = registry
	scenario._build(data)
	scenario.id = str(data.get("id", ""))
	return scenario


func has_errors() -> bool:
	return not errors.is_empty()


func seed_value() -> int:
	return _seed


# ---------------------------------------------------------------- 查询

func unit_by_id(unit_id: int) -> UnitState:
	return _by_id.get(unit_id, null) as UnitState


func units_of_side(side: int) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for unit: UnitState in units:
		if unit.side == side:
			out.append(unit)
	return out


## 角色定位：shield（盾卫）/ strike（输出）/ support（辅助）。缺省为空串。
func role_of(unit_id: int) -> String:
	return str(_roles.get(unit_id, ""))


## 单位显示名（来自单位配置 name）。缺省返回 `u<id>`。
func name_of(unit_id: int) -> String:
	var stored: String = str(_names.get(unit_id, ""))
	return stored if not stored.is_empty() else "u%d" % unit_id


## 头像资源名（不含路径与扩展名）。缺省为空串。
func avatar_of(unit_id: int) -> String:
	return str(_avatars.get(unit_id, ""))


## int -> UnitState 的查找器，供 OverwatchModule / WillBroadcaster 等注入使用。
func lookup() -> Callable:
	return func(unit_id: int) -> UnitState:
		return unit_by_id(unit_id)


func main_weapon_of(unit_id: int) -> WeaponState:
	return _main_weapons.get(unit_id, null) as WeaponState


func side_weapon_of(unit_id: int) -> WeaponState:
	return _side_weapons.get(unit_id, null) as WeaponState


## 该单位是否阻挡别人通行：倒地 / 死亡 / 已撤离都不阻挡（R-16）。
func occupant_blocks() -> Callable:
	return func(unit_id: int) -> bool:
		var unit: UnitState = unit_by_id(unit_id)
		if unit == null:
			return false
		return not unit.is_dead() and not unit.is_retreating() and not unit.is_downed()


# ---------------------------------------------------------------- 产物

## 建会话并开打（setup + begin）。随机流与场景 seed 绑定，会话里可通过 session.rng 复用。
func make_session() -> BattleSession:
	var session: BattleSession = BattleSession.new()
	session.setup(grid, units, _balance, DeterministicRng.new(_seed))
	session.begin()
	# T-103：反应模块的来源 = 角色配置 + 武器定义（A-04），条件闸门用同一个随机流（R-34）
	_reactions = ReactionRegistry.new().setup(grid, _balance, session.rng, lookup(), session.event_sink())
	if not _reactions.load_all():
		for reaction_error: String in _reactions.errors:
			errors.append("反应注册：" + reaction_error)
	return session


## 反应注册表。make_session() 之后可用；未建时返回 null，调用方必须显式处理（不许静默降级）。
func reaction_registry() -> ReactionRegistry:
	return _reactions


## 把装备折算进单位：护具 -> 属性修正（A-09 一份来源）；特殊装备 -> 授予技能。
## 装配期做，运行期不再碰（换装是另一个动作，将来走同样的入口）。
func _apply_equipment(unit: UnitState, armor_id: String, gear_id: String) -> void:
	if unit == null or _equipment == null:
		return
	if not armor_id.is_empty():
		var armor: Dictionary = _equipment.armor_modifiers(armor_id)
		if armor.is_empty():
			errors.append("护具 %s 未定义（单位 %d）" % [armor_id, unit.unit_id])
		else:
			unit.apply_equipment_modifier(
				str(armor["source_id"]), armor["flat"], armor["percent"], armor["multiply"])
	if not gear_id.is_empty():
		var grant: Dictionary = _equipment.grants(gear_id)
		if grant.is_empty():
			errors.append("特殊装备 %s 未定义或没有 grants（单位 %d）" % [gear_id, unit.unit_id])
		else:
			unit.grant_skill(StringName(str(grant.get("skill", ""))), grant)


## 装备注册表（供 UI 查技能图标/文案；装配后可用）。
func equipment_registry() -> EquipmentRegistry:
	return _equipment


func make_pathfinder() -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, occupant_blocks())
	return finder


## 用外部棋盘替换装配时自带的那块（典型场景：棋盘来自美术手绘的 TileMapLayer）。
## 会按配置里的出生格把每个单位重新落格；任一格不合法就返回 false 并记进 errors。
## 注意：棋盘状态的唯一所有者仍是 GridState（A-17），本方法只是「换个棋盘再落一次格」。
func adopt_grid(p_grid: GridState) -> bool:
	if p_grid == null:
		errors.append("adopt_grid: 传入的 GridState 为空")
		return false
	grid = p_grid
	var ok: bool = true
	for unit: UnitState in units:
		var cell: Vector2i = _spawn_cells.get(unit.unit_id, Vector2i(-1, -1))
		if cell.x < 0:
			errors.append("adopt_grid: 单位 %d 没有出生格" % unit.unit_id)
			ok = false
			continue
		if not grid.place_unit(unit.unit_id, cell):
			errors.append("adopt_grid: 单位 %d 无法落在 %s" % [unit.unit_id, str(cell)])
			ok = false
	return ok


# ---------------------------------------------------------------- 内部装配

func _build(data: Dictionary) -> void:
	if _balance == null:
		errors.append("CombatBalance 未提供")
		return
	if _registry == null:
		errors.append("WeaponRegistry 未提供")
		return

	# T-109：装备表（护具折算 / 特殊装备授权）。缺表不致命，但要记进 errors。
	_equipment = EquipmentRegistry.new()
	if not _equipment.load_all():
		for equipment_error: String in _equipment.errors:
			errors.append("装备注册：" + equipment_error)

	grid = GridState.new()
	grid.set_grid_size(_read_grid_size(data))

	_seed = int(data.get("seed", DEFAULT_SEED))
	if _seed <= 0:
		errors.append("seed 必须为正整数：%d" % _seed)
		_seed = DEFAULT_SEED

	_apply_cells(data.get("cells", []))
	_apply_units(data.get("units", []))


func _read_grid_size(data: Dictionary) -> Vector2i:
	var raw: Array = data.get("grid_size", []) as Array
	if raw.size() != 2:
		errors.append("grid_size 必须是 [宽, 高]，实际 %s" % str(raw))
		return DEFAULT_GRID
	var size: Vector2i = Vector2i(int(raw[0]), int(raw[1]))
	if size.x <= 0 or size.y <= 0:
		errors.append("grid_size 非法：%s" % str(size))
		return DEFAULT_GRID
	return size


func _apply_cells(entries: Array) -> void:
	for entry: Dictionary in entries:
		var coords: Array = entry.get("cell", []) as Array
		if coords.size() != 2:
			errors.append("cells 条目缺少合法的 cell：[x, y]")
			continue
		var cell: Vector2i = Vector2i(int(coords[0]), int(coords[1]))
		var kind: int = _cell_kind_from_name(str(entry.get("kind", "OPEN")))
		if kind < 0:
			errors.append("未知的格子类型：%s" % str(entry.get("kind", "")))
			continue
		if not grid.is_inside(cell):
			errors.append("cells 越界：%s" % str(cell))
			continue
		grid.set_cell_kind(cell, kind)


func _apply_units(entries: Array) -> void:
	var auto_id: int = 1
	for entry: Dictionary in entries:
		var unit_id: int = int(entry.get("unit_id", auto_id))
		auto_id = maxi(auto_id, unit_id) + 1
		if _by_id.has(unit_id):
			errors.append("unit_id 重复：%d" % unit_id)
			continue

		var side: int = _side_from_name(str(entry.get("side", "PLAYER")))
		if side < 0:
			errors.append("未知阵营：%s" % str(entry.get("side", "")))
			continue

		var config_name: String = str(entry.get("config", ""))
		if config_name.is_empty():
			errors.append("单位 %d 缺少 config" % unit_id)
			continue
		var config: Dictionary = ConfigLoader.read_json(UNITS_DIR + config_name + ".json")
		if config.is_empty():
			errors.append("单位配置读取失败：%s" % (UNITS_DIR + config_name + ".json"))
			continue
		_apply_level1_override(config, entry.get("level1_override", {}))

		var unit: UnitState = UnitState.new()
		unit.setup(unit_id, side, config)

		# JSON 里的 null 不能直接 str() —— 会变成字符串 "<null>"，制造一个不存在的武器 id。
		var equipment: Dictionary = config.get("equipment", {}) as Dictionary
		var main_id: String = _as_id(entry.get("main_weapon", equipment.get("main", "")))
		var side_id: String = _as_id(entry.get("side_weapon", equipment.get("side", "")))
		var armor_id: String = _as_id(entry.get("armor", equipment.get("armor", "")))
		var gear_id: String = _as_id(entry.get("gear", equipment.get("gear", "")))
		unit.assign_equipment(main_id, side_id, armor_id, gear_id)
		_apply_equipment(unit, armor_id, gear_id)

		if not main_id.is_empty():
			var main_state: WeaponState = _make_weapon(main_id, unit_id)
			if main_state != null:
				_main_weapons[unit_id] = main_state
				# 表现层：小人手上拿哪把（数据来自武器定义，不写在单位配置里）
				if main_state.definition != null and not main_state.definition.sprite.is_empty():
					unit.set_pawn_weapon(main_state.definition.sprite)
		if not side_id.is_empty():
			var side_state: WeaponState = _make_weapon(side_id, unit_id)
			if side_state != null:
				_side_weapons[unit_id] = side_state

		# 展示用元数据（进 JSON，不硬编码进 UI）：定位决定头像框，头像决定大头照。
		# 战斗配置可以按单位覆盖，缺省回落到单位配置。
		var role_value: String = str(entry.get("role", config.get("role", "")))
		if not role_value.is_empty():
			_roles[unit_id] = role_value
		var display_name: String = str(entry.get("name", config.get("name", "")))
		if not display_name.is_empty():
			_names[unit_id] = display_name
		var avatar_value: String = str(entry.get("avatar", config.get("avatar", "")))
		if not avatar_value.is_empty():
			_avatars[unit_id] = avatar_value

		var coords: Array = entry.get("cell", []) as Array
		if coords.size() == 2:
			var cell: Vector2i = Vector2i(int(coords[0]), int(coords[1]))
			_spawn_cells[unit_id] = cell
			if not grid.place_unit(unit_id, cell):
				errors.append("单位 %d 无法落在 %s（越界 / 地形不可走 / 该格已被占）" % [unit_id, str(cell)])
		else:
			errors.append("单位 %d 缺少合法的 cell：[x, y]" % unit_id)

		units.append(unit)
		_by_id[unit_id] = unit


func _make_weapon(weapon_id: String, unit_id: int) -> WeaponState:
	if not _registry.has_definition(weapon_id):
		errors.append("单位 %d 的武器不存在：%s" % [unit_id, weapon_id])
		return null
	return _registry.create_state(weapon_id)


func _apply_level1_override(config: Dictionary, override: Variant) -> void:
	if not (override is Dictionary):
		return
	var level1: Dictionary = config.get("level1", {}) as Dictionary
	for key: Variant in (override as Dictionary).keys():
		level1[str(key)] = (override as Dictionary)[key]
	config["level1"] = level1


## 把可选的 id 字段转成干净字符串：null / 缺失 -> ""。
func _as_id(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()


func _cell_kind_from_name(name: String) -> int:
	match name.strip_edges().to_upper():
		"OPEN": return CellKind.Type.OPEN
		"PASSABLE_COVER": return CellKind.Type.PASSABLE_COVER
		"IMPASSABLE_COVER": return CellKind.Type.IMPASSABLE_COVER
		"BLOCKER": return CellKind.Type.BLOCKER
	return -1


func _side_from_name(name: String) -> int:
	match name.strip_edges().to_upper():
		"PLAYER": return UnitState.Side.PLAYER
		"ENEMY": return UnitState.Side.ENEMY
	return -1
