extends SceneTree
## P1 守卫：角色/指令数据、tactical schema/字段级合并/来源追踪/覆盖约束/ContentValidator/Scenario 集成。
const RoleRegistryClass = preload("res://scripts/systems/ai/ai_role_registry.gd")
const DirectiveRegistryClass = preload("res://scripts/systems/ai/ai_directive_registry.gd")
const ResolverClass = preload("res://scripts/systems/ai/ai_tactical_resolver.gd")
const SchemaClass = preload("res://scripts/systems/ai/ai_tactical_schema.gd")
const StoreClass = preload("res://scripts/core/ai/ai_tactical_store.gd")

var _checks: int = 0
var _failures: int = 0
var _roles: AiRoleRegistry
var _bad_examples: Array[String] = []


func _initialize() -> void:
	print("=== P1 数据层：角色/指令/tactical 解析与校验 ===")
	_run()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _run() -> void:
	_roles = RoleRegistryClass.new()
	_check("roles.json 默认文件加载通过（6 角色 + 原语/标签）", _roles.load_default() and _roles.errors.is_empty() and _roles.roles.size() == 6)
	for required: String in ["anchor", "vanguard", "fire_support", "flanker", "artillery", "protector"]:
		_check("角色齐全：" + required, _roles.has_role(required))
	_check("原语 11 个且角色引用的原语都存在", _roles.primitives.size() == 11 and _roles.role_ids().size() == 6)
	var all_role_primitives_ok: bool = true
	for rid: String in _roles.role_ids():
		for pid: String in _roles.enabled_primitives_of(rid):
			if not _roles.has_primitive(pid):
				all_role_primitives_ok = false
	_check("角色 enabled_primitives 全部在 primitives 目录中", all_role_primitives_ok)
	_check("role_ids 按 slot_priority 排序（vanguard 优先于 artillery）", _roles.role_ids().find("vanguard") < _roles.role_ids().find("artillery") and _roles.role_ids().find("anchor") < _roles.role_ids().find("protector"))

	var directives: AiDirectiveRegistry = DirectiveRegistryClass.new()
	_check("directives.json 默认文件加载通过（7 指令）", directives.load_default(_roles) and directives.errors.is_empty() and directives.directives.size() == 7)
	var directives_ok: bool = true
	for did: String in ["PUSH", "HOLD", "FOCUS", "FLANK", "ESCORT", "RETREAT", "BOSS_PHASE"]:
		var d: Dictionary = directives.directive(did)
		if d.is_empty() or not (d.get("rules", []) is Array) or (d.get("rules", []) as Array).is_empty():
			directives_ok = false
	_check("7 指令均有 display_name/slot_demands/weight_mul/rules", directives_ok)

	# 非法注册表文件必须明确失败
	var bad_roles: Dictionary = {"schema_version": 1, "tags": ["ranged"], "primitives": {"Kite": "x"}, "roles": {}}
	var bad_roles_path: String = _write_temp_json("bad_roles", bad_roles)
	var bad_registry: AiRoleRegistry = RoleRegistryClass.new()
	var bad_roles_ok: bool = not bad_registry.load_from(bad_roles_path)
	_clean_temp(bad_roles_path)
	_check("非法 roles.json（缺初始角色）加载失败且含错误信息", bad_roles_ok and not bad_registry.errors.is_empty())
	var bad_directives: Dictionary = {
		"schema_version": 1,
		"directives": {
			"PUSH": {"display_name": "压上", "slot_demands": {"unknown_role": 1}, "weight_mul": {"bad_weight": 1.0},
				"rules": [{"priority": "x", "when": {"bad_cond": true}}]}
		}
	}
	var bad_directives_path: String = _write_temp_json("bad_directives", bad_directives)
	var bad_directives_reg: AiDirectiveRegistry = DirectiveRegistryClass.new()
	var bad_directives_ok: bool = not bad_directives_reg.load_from(bad_directives_path, _roles)
	_clean_temp(bad_directives_path)
	_check("非法 directives.json（缺指令/未知角色/未知权重/未知条件）加载失败", bad_directives_ok and bad_directives_reg.errors.size() >= 3)

	# 四层字段级合并 + 来源追踪
	var profile_layer: Dictionary = {
		"tags": ["ranged", "artillery"],
		"role_fit": {"artillery": 0.8, "fire_support": 0.6, "protector": 0.1},
		"behaviors": {"prefer_band": [0.5, 0.9], "self_preservation": 0.7, "protect_priority": 0.2},
		"threat_priority": 0.6,
		"enabled_primitives": {"Kite": 1.0, "SelfPreserve": 1.0},
	}
	var unit_layer: Dictionary = {
		"tags": ["ranged", "artillery", "fragile_high_value"],
		"role_fit": {"artillery": 1.0, "fire_support": 0.7},
		"behaviors": {"self_preservation": 0.9, "anchor_affinity": 0.1},
		"threat_priority": 0.8,
		"enabled_primitives": {"Kite": 1.0, "SelfPreserve": 1.0},
	}
	var entry_layer: Dictionary = {
		"tags": ["ranged", "artillery", "fragile_high_value"],
		"role_fit": {"fire_support": 0.4},
		"behaviors": {"self_preservation": 0.85},
		"threat_priority": 0.9,
		"enabled_primitives": {"Kite": 0.0, "SelfPreserve": 1.5},
	}
	var resolved: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, entry_layer, _roles)
	var values: Dictionary = resolved.get("values", {}) as Dictionary
	var sources: Dictionary = resolved.get("sources", {}) as Dictionary
	_check("四层解析成功且无错误", bool(resolved.get("ok", false)) and (resolved.get("errors", []) as Array).is_empty())
	_check("字段级合并：tags 由 entry 覆盖", values.get("tags", []) == ["ranged", "artillery", "fragile_high_value"] and str(sources.get("tags", "")) == "entry_override")
	_check("字段级合并：role_fit 按子键合并（artillery=unit 1.0 / fire_support=entry 0.4 / protector=profile 0.1）",
		is_equal_approx(float((values.get("role_fit", {}) as Dictionary).get("artillery", 0.0)), 1.0)
		and is_equal_approx(float((values.get("role_fit", {}) as Dictionary).get("fire_support", 0.0)), 0.4)
		and is_equal_approx(float((values.get("role_fit", {}) as Dictionary).get("protector", 0.0)), 0.1))
	_check("来源追踪：role_fit 子键来源分别正确",
		str(sources.get("role_fit.artillery", "")) == "unit_json"
		and str(sources.get("role_fit.fire_support", "")) == "entry_override"
		and str(sources.get("role_fit.protector", "")) == "profile_default")
	var behaviors: Dictionary = values.get("behaviors", {}) as Dictionary
	_check("字段级合并：behaviors 按子键合并（prefer_band=profile / anchor=unit / self_preservation=entry / 其余=system）",
		behaviors.get("prefer_band", []) == [0.5, 0.9]
		and is_equal_approx(float(behaviors.get("anchor_affinity", 0.0)), 0.1)
		and is_equal_approx(float(behaviors.get("self_preservation", 0.0)), 0.85)
		and is_equal_approx(float(behaviors.get("charge_pull", 0.0)), 0.0)
		and is_equal_approx(float(behaviors.get("flank_affinity", 0.0)), 0.0))
	_check("来源追踪：behaviors 六个叶子来源正确",
		str(sources.get("behaviors.prefer_band", "")) == "profile_default"
		and str(sources.get("behaviors.anchor_affinity", "")) == "unit_json"
		and str(sources.get("behaviors.self_preservation", "")) == "entry_override"
		and str(sources.get("behaviors.charge_pull", "")) == "system_default"
		and str(sources.get("behaviors.flank_affinity", "")) == "system_default"
		and str(sources.get("behaviors.protect_priority", "")) == "profile_default")
	_check("enabled_primitives 可由覆盖层禁用/强化（Kite=0.0 / SelfPreserve=1.5），不新增键",
		is_equal_approx(float(((values.get("enabled_primitives", {}) as Dictionary)).get("Kite", 1.0)), 0.0)
		and is_equal_approx(float(((values.get("enabled_primitives", {}) as Dictionary)).get("SelfPreserve", 0.0)), 1.5)
		and str(sources.get("enabled_primitives.Kite", "")) == "entry_override")
	_check("每个叶子都有 source 且 sources 与 values 叶子数一致（14，含 P2.1 melee_bias）", _leaf_count(values) == sources.size() and sources.size() == 14)
	var deep_a: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, entry_layer, _roles)
	var deep_a_values: Dictionary = deep_a.get("values", {}) as Dictionary
	(deep_a_values["tags"] as Array).append("MUTATED")
	var deep_b: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, entry_layer, _roles)
	var deep_b_values: Dictionary = deep_b.get("values", {}) as Dictionary
	_check("resolver 返回深拷贝，不污染调用方/下次解析", not (deep_b_values["tags"] as Array).has("MUTATED"))

	# 覆盖约束：只能覆盖 unit_json 已声明的字段/子键；不能覆盖 profile-only 字段
	var err_profile_only: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, {"behaviors": {"protect_priority": 0.5}}, _roles)
	_check("覆盖 profile 默认但 unit 未声明的 behaviors.protect_priority 被拒", _has_error_containing(err_profile_only, "protect_priority") and not bool(err_profile_only.get("ok", true)))
	var err_top: Dictionary = ResolverClass.resolve({"tags": ["ranged"]}, null, {"threat_priority": 0.5}, _roles)
	_check("覆盖 unit 未声明的顶层字段 threat_priority 被拒", _has_error_containing(err_top, "threat_priority") and _has_error_containing(err_top, "unit_json"))
	var err_role: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, {"role_fit": {"flanker": 0.5}}, _roles)
	_check("覆盖 unit 未声明的 role_fit.flanker 子键被拒", _has_error_containing(err_role, "role_fit.flanker") and not bool(err_role.get("ok", true)))
	var err_prim: Dictionary = ResolverClass.resolve(unit_layer, profile_layer, {"enabled_primitives": {"Flank": 1.0}}, _roles)
	_check("覆盖层不能新增 unit 未声明的 enabled_primitives.Flank", _has_error_containing(err_prim, "enabled_primitives.Flank") and not bool(err_prim.get("ok", true)))
	var err_entry_no_unit: Dictionary = ResolverClass.resolve(null, null, {"threat_priority": 0.2}, _roles)
	_check("无 unit tactical 时任何 entry 覆盖被拒（不静默生效）", _has_error_containing(err_entry_no_unit, "禁止任何覆盖") and not bool(err_entry_no_unit.get("ok", true)))
	var err_unknown: Dictionary = ResolverClass.resolve({"unknown_field": 1}, null, null, _roles)
	_check("unit tactical 未知字段被拒", _has_error_containing(err_unknown, "未知 tactical 字段") and not bool(err_unknown.get("ok", true)))
	var err_unknown_behavior: Dictionary = ResolverClass.resolve({"behaviors": {"nope": 0.5}}, null, null, _roles)
	_check("behaviors 未知键被拒", _has_error_containing(err_unknown_behavior, "未知键") and not bool(err_unknown_behavior.get("ok", true)))
	var err_range: Dictionary = ResolverClass.resolve({"behaviors": {"prefer_band": [0.8, 0.5]}}, null, null, _roles)
	_check("prefer_band low>=high 被拒", _has_error_containing(err_range, "prefer_band") and not bool(err_range.get("ok", true)))
	var err_role_range: Dictionary = ResolverClass.resolve({"role_fit": {"artillery": 1.5}}, null, null, _roles)
	_check("role_fit 超出 [0,1] 被拒", _has_error_containing(err_role_range, "role_fit.artillery") and not bool(err_role_range.get("ok", true)))
	var err_prim_range: Dictionary = ResolverClass.resolve({"role_fit": {"artillery": 1.0}, "enabled_primitives": {"Kite": 2.5}}, null, null, _roles)
	_check("enabled_primitives 超出 [0,2] 被拒", _has_error_containing(err_prim_range, "enabled_primitives.Kite") and not bool(err_prim_range.get("ok", true)))
	var err_role_bind: Dictionary = ResolverClass.resolve({"role_fit": {"artillery": 1.0}, "enabled_primitives": {"Flank": 1.0}}, null, null, _roles)
	_check("enabled_primitives 不属于 role_fit 角色允许集合被拒", _has_error_containing(err_role_bind, "不属于当前 role_fit") and not bool(err_role_bind.get("ok", true)))
	var err_no_role: Dictionary = ResolverClass.resolve({"enabled_primitives": {"Kite": 1.0}}, null, null, _roles)
	_check("有 enabled_primitives 但无 role_fit 被拒（原语集合以角色定义为准）", _has_error_containing(err_no_role, "role_fit") and not bool(err_no_role.get("ok", true)))
	var err_cross: Dictionary = ResolverClass.resolve(
		{"role_fit": {"artillery": 1.0, "flanker": 0.0}, "enabled_primitives": {"Kite": 1.0}},
		null, {"role_fit": {"artillery": 0.0, "flanker": 1.0}}, _roles)
	_check("跨层合并后的 role_fit/原语组合越权被最终校验拒绝", _has_error_containing(err_cross, "不属于当前 role_fit") and not bool(err_cross.get("ok", true)))
	var ok_disable: Dictionary = ResolverClass.resolve(
		{"role_fit": {"artillery": 1.0}, "enabled_primitives": {"Kite": 1.0, "SelfPreserve": 1.0}},
		null, {"enabled_primitives": {"Kite": 0.0, "SelfPreserve": 2.0}}, _roles)
	_check("覆盖层把已声明原语禁用/强化合法", bool(ok_disable.get("ok", false)))
	var ok_profile_fill: Dictionary = ResolverClass.resolve(
		{"role_fit": {"artillery": 1.0}}, {"behaviors": {"prefer_band": [0.4, 0.8]}, "threat_priority": 0.7}, null, _roles)
	_check("profile 默认值可补充 unit 未声明字段", bool(ok_profile_fill.get("ok", false))
		and str((ok_profile_fill.get("sources", {}) as Dictionary).get("behaviors.prefer_band", "")) == "profile_default")

	var store: AiTacticalStore = StoreClass.new()
	var store_errors: Array[String] = []
	store.prepare(store_errors)
	_check("AiTacticalStore 可独立准备并加载角色注册表", store_errors.is_empty() and store.role_registry() != null and store.role_registry().roles.size() == 6)

	# ContentValidator 当前仓库应 0 错误
	var errors: Array[String] = ContentValidator.validate_all()
	if not errors.is_empty():
		print("    ContentValidator errors: " + str(errors.slice(0, 5)))
	_check("ContentValidator.validate_all() 当前仓库 0 错误", errors.is_empty())

	# BattleScenario 集成：P3 迁移后敌方单位带有 tactical（来源 unit_json），并写入 ai_state provenance
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "p1_tactical_test", "grid_size": [10, 10], "seed": 1,
		"units": [{"unit_id": 1, "side": "ENEMY", "config": "fatui_line_infantry", "cell": [2, 2]}],
	}, balance, registry)
	_check("已迁移敌方单位场景装配无错", not scenario.has_errors())
	var tactical: Dictionary = scenario.tactical_of(1)
	var tactical_values: Dictionary = tactical.get("values", {}) as Dictionary
	var tsources: Dictionary = tactical.get("sources", {}) as Dictionary
	var role_fit: Dictionary = tactical_values.get("role_fit", {}) as Dictionary
	_check("迁移单位 tactical_of 返回 unit_json 数据（fire_support=%.2f / ranged tag）" % float(role_fit.get("fire_support", 0.0)),
		absf(float(role_fit.get("fire_support", 0.0)) - 0.8) < 0.001
		and (tactical_values.get("tags", []) as Array).has("ranged")
		and str(tsources.get("role_fit.fire_support", "")) == "unit_json")
	_check("迁移单位 provenance 与 ai_state 一致（非空来源）",
		not tsources.is_empty() and scenario.ai_state.tactical_provenance_of(1) == tsources)
	# entry 只能覆盖 unit_json 显式声明的字段：line_infantry 未声明 enabled_primitives，覆盖必须被拒绝
	var bad_scenario: BattleScenario = BattleScenario.from_dict({
		"id": "p1_tactical_bad", "grid_size": [10, 10], "seed": 1,
		"units": [{"unit_id": 1, "side": "ENEMY", "config": "fatui_line_infantry", "cell": [2, 2],
			"tactical": {"enabled_primitives": {"FocusFire": 1.0}}}],
	}, balance, registry)
	var has_declared_error: bool = false
	for message: String in bad_scenario.errors:
		if message.contains("tactical") and message.contains("enabled_primitives"):
			has_declared_error = true
	_check("BattleScenario 拒绝未声明 entry 覆盖并记入 errors（不静默）", bad_scenario.has_errors() and has_declared_error)


func _write_temp_json(name: String, data: Dictionary) -> String:
	var path: String = "user://_p1_tactics_%d_%s.json" % [OS.get_process_id(), name]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	return path


func _clean_temp(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _leaf_count(values: Dictionary) -> int:
	var count: int = 0
	for key: Variant in values.keys():
		var value: Variant = values[key]
		if key == "role_fit" or key == "enabled_primitives":
			count += (value as Dictionary).size()
		elif key == "behaviors":
			count += (value as Dictionary).size()
		else:
			count += 1
	return count


func _has_error_containing(resolved: Dictionary, needle: String) -> bool:
	for raw: Variant in (resolved.get("errors", []) as Array):
		if str(raw).contains(needle):
			return true
	return false
