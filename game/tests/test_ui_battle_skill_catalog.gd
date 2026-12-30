extends SceneTree
## UI-07 验收：技能栏目录（SkillCatalog）。
##
## 纯静态套件，不需要节点树。守的契约：
##   1. 10 项齐全、id 唯一、图标文件都存在
##   2. 已实现 10 项（UI-20/21/22 上线后无置灰项），未实现的项必须指向任务号（A-27）
##   3. 「看不见」与「置灰」两种情况要分得清（没武器 → 隐藏；满弹匣 → 置灰）

var _checks: int = 0
var _failures: int = 0
var _registry: WeaponRegistry = null
var _hediff_registry: HediffRegistry = null
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 技能栏目录（UI-07）===")
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_hediff_registry = HediffRegistry.new()
	_hediff_registry.load_all()
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_entries()
	_test_weapon_rules()
	_test_ap_rules()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_entries() -> void:
	var entries: Array = SkillCatalog.entries()
	_check("技能表共 11 项（含开门/关门）", entries.size() == 11)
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
	_check("已实现 11 项（含开门/关门）", SkillCatalog.implemented_count() == 11)
	_check("查不到未知技能时 entry_of 返回 null", SkillCatalog.entry_of(&"nope") == null)
	var door_unit: UnitState = _make_unit(1)
	var door_hidden: Dictionary = SkillCatalog.availability(SkillCatalog.DOOR, door_unit, null, null, false)
	var door_shown: Dictionary = SkillCatalog.availability(SkillCatalog.DOOR, door_unit, null, null, true)
	_check("不在门边时开门按钮隐藏", not door_hidden["visible"])
	_check("门边时开门按钮可见且可用", door_shown["visible"] and door_shown["enabled"])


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
	# 用户 2026-12-30 第 2 轮 bug 1：没有远程武器 → 监视按钮保留（visible）但置灰，悬停文案固定
	_check("双近战武器：监视按钮保留但置灰，文案=「监视不可用：该角色未装备远程武器」",
		ow_melee["visible"] == true and ow_melee["enabled"] == false
		and str(ow_melee["reason"]) == "监视不可用：该角色未装备远程武器")
	var ow_side: Dictionary = SkillCatalog.availability(SkillCatalog.OVERWATCH, unit, sword, bow)
	_check("主武器近战 + 副武器远程：监视可用（用副武器）", ow_side["visible"] and ow_side["enabled"])


func _test_ap_rules() -> void:
	var unit: UnitState = _make_unit(2)
	var bow: WeaponState = _registry.create_state("bow_01")
	unit.set_ap(0)
	var move_no_ap: Dictionary = SkillCatalog.availability(SkillCatalog.MOVE, unit, bow, null)
	_check("AP=0 时移动置灰", not move_no_ap["enabled"])
	unit.set_ap(2)
	var move_ok: Dictionary = SkillCatalog.availability(SkillCatalog.MOVE, unit, bow, null)
	_check("AP=2 时移动可用", move_ok["enabled"])

	# UI-20 上线后：蹲伏是可用的；AP=0 时置灰
	var crouch: Dictionary = SkillCatalog.availability(SkillCatalog.CROUCH, unit, bow, null)
	_check("蹲伏已实现：AP 够时可见且可用", crouch["visible"] and crouch["enabled"])
	unit.set_ap(0)
	var crouch_no_ap: Dictionary = SkillCatalog.availability(SkillCatalog.CROUCH, unit, bow, null)
	_check("AP=0 时蹲伏置灰并说明 AP 不足",
		not crouch_no_ap["enabled"] and String(crouch_no_ap["reason"]).contains("AP"))
	unit.set_ap(2)

	# 已蹲伏时不能再蹲（不白花 AP）
	var crouch_def: HediffDefinition = _hediff_registry.get_definition("crouch_other")
	if crouch_def != null:
		unit.apply_hediff(crouch_def)
		var already: Dictionary = SkillCatalog.availability(SkillCatalog.CROUCH, unit, bow, null)
		_check("已蹲伏时蹲伏置灰", not already["enabled"])
		_check("原因写明「已经在蹲伏」（%s）" % str(already["reason"]),
			String(already["reason"]).contains("蹲伏"))

	# 副武器：没有副武器就隐藏；有远程副武器 + 有弹药才可用（UI-22）
	var sub_none: Dictionary = SkillCatalog.availability(SkillCatalog.SUB_FIRE, unit, bow, null)
	_check("没有副武器时副武器按钮隐藏", not sub_none["visible"])
	var side: WeaponState = _registry.create_state("burst_rifle")
	var sub_ok: Dictionary = SkillCatalog.availability(SkillCatalog.SUB_FIRE, unit, bow, side)
	_check("有远程副武器时可用", sub_ok["visible"] and sub_ok["enabled"])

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