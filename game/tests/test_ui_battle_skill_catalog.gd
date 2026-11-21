extends SceneTree
## UI-07 验收：技能栏目录（SkillCatalog）。
##
## 纯静态套件，不需要节点树。守的契约：
##   1. 10 项齐全、id 唯一、图标文件都存在
##   2. 已实现 7 项 / 未实现 3 项，且未实现的每一项都指向一个具体任务号（A-27）
##   3. 「看不见」与「置灰」两种情况要分得清（没武器 → 隐藏；满弹匣 → 置灰）

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry = null
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 技能栏目录（UI-07）===")
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_entries()
	_test_weapon_rules()
	_test_ap_rules()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_entries() -> void:
	var entries: Array = SkillCatalog.entries()
	_check("技能表共 10 项", entries.size() == 10)
	var seen: Dictionary = {}
	var missing_icon: int = 0
	var bad_task_ref: int = 0
	for raw in entries:
		var entry: SkillCatalog.Entry = raw
		if seen.has(entry.id):
			bad_task_ref += 1
		seen[entry.id] = true
		if not FileAccess.file_exists(entry.icon_path):
			missing_icon += 1
		if not entry.implemented and entry.missing_task.is_empty():
			bad_task_ref += 1
		if entry.implemented and not entry.missing_task.is_empty():
			bad_task_ref += 1
	_check("id 唯一", seen.size() == entries.size())
	_check("每个图标文件都存在", missing_icon == 0)
	_check("未实现的项都指向具体任务号、已实现的项不带任务号", bad_task_ref == 0)
	_check("已实现 7 项（终端状态 7 可用 / 3 置灰）", SkillCatalog.implemented_count() == 7)
	_check("查不到未知技能时 entry_of 返回 null", SkillCatalog.entry_of(&"nope") == null)


func _test_weapon_rules() -> void:
	var unit: UnitState = _make_unit(1)
	unit.set_ap(2)
	var bow: WeaponState = _registry.create_state("bow_01")
	var sword: WeaponState = _registry.create_state("sword_01")

	var melee_none: Dictionary = SkillCatalog.availability(SkillCatalog.MELEE_FIRE, unit, bow, null)
	_check("只有弓时近战按钮**隐藏**", melee_none["visible"] == false)
	var melee_ok: Dictionary = SkillCatalog.availability(SkillCatalog.MELEE_FIRE, unit, sword, null)
	_check("拿剑时近战按钮可见且可用", melee_ok["visible"] and melee_ok["enabled"])

	var reload_full: Dictionary = SkillCatalog.availability(SkillCatalog.RELOAD, unit, bow, null)
	_check("满弹匣时换弹置灰", reload_full["visible"] and not reload_full["enabled"])
	bow.spend(1)
	var reload_ok: Dictionary = SkillCatalog.availability(SkillCatalog.RELOAD, unit, bow, null)
	_check("打出一发后换弹可用", reload_ok["enabled"])

	var ow: Dictionary = SkillCatalog.availability(SkillCatalog.OVERWATCH, unit, bow, null)
	_check("有弹药时监视可用", ow["enabled"])
	var empty_bow: WeaponState = _registry.create_state("bow_01")
	empty_bow.spend(empty_bow.definition.ammo_cap)
	var ow_empty: Dictionary = SkillCatalog.availability(SkillCatalog.OVERWATCH, unit, empty_bow, null)
	_check("没弹药时监视置灰", not ow_empty["enabled"])
	var ow_melee: Dictionary = SkillCatalog.availability(SkillCatalog.OVERWATCH, unit, sword, null)
	_check("近战武器不能开监视（按钮隐藏）", ow_melee["visible"] == false)


func _test_ap_rules() -> void:
	var unit: UnitState = _make_unit(2)
	var bow: WeaponState = _registry.create_state("bow_01")
	unit.set_ap(0)
	var move_no_ap: Dictionary = SkillCatalog.availability(SkillCatalog.MOVE, unit, bow, null)
	_check("AP=0 时移动置灰", not move_no_ap["enabled"])
	unit.set_ap(2)
	var move_ok: Dictionary = SkillCatalog.availability(SkillCatalog.MOVE, unit, bow, null)
	_check("AP=2 时移动可用", move_ok["enabled"])

	var crouch: Dictionary = SkillCatalog.availability(SkillCatalog.CROUCH, unit, bow, null)
	_check("未实现的蹲伏：可见但置灰", crouch["visible"] and not crouch["enabled"])
	_check("未实现的技能给出任务号", String(crouch["reason"]).contains("UI-20"))

	var dead: UnitState = _make_unit(3)
	dead.enter_downed(3)
	var any_skill: Dictionary = SkillCatalog.availability(SkillCatalog.WAIT, dead, bow, null)
	_check("倒地单位所有技能置灰", not any_skill["enabled"])


func _make_unit(unit_id: int) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, UnitState.Side.PLAYER, _config)
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
