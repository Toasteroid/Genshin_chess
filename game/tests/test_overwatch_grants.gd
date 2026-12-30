extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 1 守卫：监视激活条件 = 配备任意远程武器（主/副任一）；
## 优先远程主武器开火，主武器近战则用远程副武器；都不是远程 → 按钮保留但置灰，
## 悬停信息 =「监视不可用：该角色未装备远程武器」。
## 旧规则（上一轮）：靠每个角色 JSON 手写 reactions:["overwatch"]，漏配/只有副武器远程的角色用不了监视。

const ReactionRegistryClass = preload("res://scripts/core/reaction_registry.gd")
const SKILL_CATALOG = preload("res://scripts/ui/battle/skill_catalog.gd")
const SLOT_SCRIPT = preload("res://scripts/ui/battle/skill_slot.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 监视口径：任意远程武器即可（主武器优先，否则副武器）（bug 1）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var registry: ReactionRegistry = ReactionRegistryClass.new()
	registry.setup(GridState.new(), balance, DeterministicRng.new(1), Callable(), [])
	_check("反应定义加载成功（%s）" % str(registry.errors), registry.load_all())
	# 真实单位数据：所有玩家角色逐一按「主/副任一远程」核对
	var dir: DirAccess = DirAccess.open("res://data/units")
	var ranged_ok: int = 0
	var bad_grant: Array[String] = []
	var bad_deny: Array[String] = []
	var side_cases: Array[String] = []
	for fname: String in dir.get_files():
		if not fname.ends_with(".json"):
			continue
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/" + fname)
		if cfg.is_empty() or str(cfg.get("side_hint", "")) != "player":
			continue
		var unit_id: String = str(cfg.get("id", fname.trim_suffix(".json")))
		if unit_id.begins_with("vol4_training_dummy") or unit_id == "training_dummy":
			continue
		var eq: Dictionary = cfg.get("equipment", {}) as Dictionary
		var main_def: WeaponDefinition = weapons.get_definition(str(eq.get("main", ""))) if not str(eq.get("main", "")).is_empty() else null
		var side_def: WeaponDefinition = weapons.get_definition(str(eq.get("side", ""))) if eq.get("side") != null and not str(eq.get("side", "")).is_empty() else null
		var main_ranged: bool = main_def != null and not main_def.is_melee()
		var side_ranged: bool = side_def != null and not side_def.is_melee()
		var unit: UnitState = UnitState.new()
		unit.setup(1, UnitState.Side.PLAYER, cfg)
		var main_w: WeaponState = WeaponState.new(main_def) if main_def != null else null
		var side_w: WeaponState = WeaponState.new(side_def) if side_def != null else null
		var ow_w: WeaponState = SKILL_CATALOG.overwatch_weapon(main_w, side_w)
		if main_ranged or side_ranged:
			ranged_ok += 1
			if ow_w == null or not registry.can_use(unit, ow_w, &"overwatch"):
				bad_grant.append(unit_id)
			if not main_ranged and side_ranged:
				side_cases.append(unit_id)
			if main_ranged and ow_w != main_w:
				bad_grant.append(unit_id + ":应优先主武器")
		else:
			if registry.can_use(unit, main_w, &"overwatch") or registry.can_use(unit, side_w, &"overwatch"):
				bad_deny.append(unit_id)
	_check("有远程武器的玩家角色都能用监视（%d 名；缺 %s）" % [ranged_ok, str(bad_grant)],
		ranged_ok >= 6 and bad_grant.is_empty())
	_check("双近战角色不能用监视（%s）" % str(bad_deny), bad_deny.is_empty())
	# 反向：单位显式写了 reactions:["overwatch"] 但武器全近战 → 仍不授予（监视必须真的装备远程武器）
	var cfg_ex: Dictionary = ConfigLoader.read_json("res://data/units/prasatige.json")
	var u_ex: UnitState = UnitState.new()
	u_ex.setup(2, UnitState.Side.PLAYER, cfg_ex)
	var sword_def: WeaponDefinition = weapons.get_definition("sword_01")
	var sword_w: WeaponState = WeaponState.new(sword_def)
	_check("纯近战角色（无 reactions 也无需）不能用监视", not registry.can_use(u_ex, sword_w, &"overwatch"))
	# 主武器近战 + 副武器远程（安妮西娅：sword_01 + standard_pistol）→ 用副武器监视
	var cfg_side: Dictionary = ConfigLoader.read_json("res://data/units/anisya.json")
	var u_side: UnitState = UnitState.new()
	u_side.setup(3, UnitState.Side.PLAYER, cfg_side)
	var a_main: WeaponState = WeaponState.new(weapons.get_definition("sword_01"))
	var a_side: WeaponState = WeaponState.new(weapons.get_definition("standard_pistol"))
	var a_ow: WeaponState = SKILL_CATALOG.overwatch_weapon(a_main, a_side)
	_check("安妮西娅（主剑+副手枪）：ow 武器 = 副武器手枪，且注册表授予监视（%s）" % (
		a_ow.definition.id if a_ow != null and a_ow.definition != null else "null"),
		a_ow == a_side and registry.can_use(u_side, a_ow, &"overwatch"))
	# 可用性：都是远程时用主武器；不是远程时可见但置灰 + 精确文案
	u_side.set_ap(2)
	var ow_main: Dictionary = SKILL_CATALOG.availability(SKILL_CATALOG.OVERWATCH, u_side, a_main, a_side)
	_check("主近战 + 副远程：监视可用（enabled=%s）" % str(ow_main.get("enabled", false)),
		bool(ow_main.get("visible", false)) and bool(ow_main.get("enabled", false)))
	var ow_none: Dictionary = SKILL_CATALOG.availability(SKILL_CATALOG.OVERWATCH, u_ex, sword_w, null)
	_check("双近战：监视按钮保留（visible=%s）但置灰（enabled=%s），reason=「%s」" % [
		str(ow_none.get("visible", false)), str(ow_none.get("enabled", true)), str(ow_none.get("reason", ""))],
		bool(ow_none.get("visible", false)) and not bool(ow_none.get("enabled", true))
		and str(ow_none.get("reason", "")) == "监视不可用：该角色未装备远程武器")
	# 技能槽悬停信息：正好是「监视不可用：该角色未装备远程武器」
	var slot: SkillSlot = SLOT_SCRIPT.new()
	var entry: SkillCatalog.Entry = SkillCatalog.entry_of(SKILL_CATALOG.OVERWATCH)
	slot.configure(entry)
	slot.set_availability(bool(ow_none.get("visible", false)), bool(ow_none.get("enabled", false)), str(ow_none.get("reason", "")))
	_check("监视槽悬停信息 =「%s」" % slot.tooltip_text, slot.tooltip_text == "监视不可用：该角色未装备远程武器")
	slot.free()
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
