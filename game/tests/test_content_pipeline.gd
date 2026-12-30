extends SceneTree
## 内容管线：schema、校验器、注册表、AI profile。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 内容管线 ===")
	var validator = preload("res://scripts/systems/assembly/content_validator.gd")
	var errors: Array[String] = validator.validate_all()
	_check("全量内容校验无错误（%s）" % str(errors), errors.is_empty())
	# 红牌清单里最隐蔽的一条是「缺 volume 字段」：不报错、不崩溃，只是归属静默失控。
	# 报错文案必须直接点名怎么修（用户 2026-12-07 关切），而不是只报 schema 不匹配。
	var hint: String = validator.missing_volume_hint("res://data/units/example.json")
	_check("缺 volume 的报错点名了修法（%s）" % hint.left(48),
		hint.contains("归属失控") and hint.contains("volume") and hint.contains("shared"))

	var registry = preload("res://scripts/systems/assembly/content_registry.gd")
	var config: Dictionary = registry.load_unit_config("alyosha")
	_check("Registry 解析单位配置", not config.is_empty() and str(config.get("id", "")) == "alyosha")
	_check("单位配置带 schema_version", int(config.get("schema_version", 0)) >= 1)
	_check("单位配置带 ai_profile", str(config.get("ai_profile", "")) == "default")
	# 用户 2026-12-30 第 2 轮 bug 1：监视改由「配备任意远程武器」自动授予（data/reactions/overwatch.json
	# requires_ranged_weapon），角色 JSON 不再重复写 reactions:["overwatch"]（旧数据写的会被视为平行数据面）。
	var wreg_mon: WeaponRegistry = WeaponRegistry.new()
	wreg_mon.load_all()
	var alyosha_main: WeaponDefinition = wreg_mon.get_definition(str((config.get("equipment", {}) as Dictionary).get("main", "")))
	_check("阿廖莎装备远程主武器且角色 JSON 不再重复声明 overwatch 反应（改由武器自动授予）",
		alyosha_main != null and not alyosha_main.is_melee()
		and not (config.get("reactions", []) as Array).has("overwatch"))
	var skill_ids: Array = config.get("skills", []) as Array
	_check("单位技能已拆成独立 ID", not skill_ids.is_empty() and skill_ids[0] is String)
	var skill_data: Dictionary = registry.load_skill(str(skill_ids[0]))
	_check("技能文件可按 ID 解析", not skill_data.is_empty() and int(skill_data.get("schema_version", 0)) >= 1)
	var manifest: Dictionary = registry.load_level_json("res://data/content_manifest.json")
	_check("content manifest 可解析", not manifest.is_empty()
		and (manifest.get("categories", {}) as Dictionary).has("skills"))

	var balance: CombatBalance = CombatBalance.load_from()
	var registry_w = WeaponRegistry.new()
	registry_w.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "pipeline", "grid_size": [10, 8], "seed": 1,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 2], "main_weapon": "fatui_rifle"},
		],
	}, balance, registry_w)
	_check("场景装配无错", not scenario.has_errors())
	var weights: AiWeights = scenario.ai_weights_of(1)
	_check("单位 AI profile 可解析", weights != null and is_equal_approx(weights.hp_damage, 1.0))
	var map_data: MapData = registry.load_map_data("res://data/maps/fairy_village_01.json")
	_check("Registry 解析地图", map_data != null and map_data.is_clean())
	# ---- 内容纪律：一个敌人一件事（每个单位必须写清唯一主导压力）
	_test_pressure_rule(validator)
	var migration = preload("res://scripts/systems/assembly/content_migration.gd")
	var migrated: Dictionary = migration.migrate_unit({"id": "legacy", "skills": []}, "legacy")
	_check("v0 内容可迁移到 v1", int(migrated.get("schema_version", 0)) == 1
		and str(migrated.get("ai_profile", "")) == "default")
	var future: Dictionary = migration.migrate_unit({"id": "future", "schema_version": 99}, "future")
	_check("过高 schema 被拒绝", future.is_empty())
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 「一个敌人/一个单位一件事」：pressure 必填、非空、不过长；真实数据必须全都有。
func _test_pressure_rule(validator) -> void:
	_check("pressure 必填（缺 = 报错）", not validator.pressure_error({}).is_empty())
	_check("pressure 纯空格也报错", not validator.pressure_error({"pressure": "   "}).is_empty())
	_check("pressure 合法值通过", validator.pressure_error({"pressure": "区域封锁"}).is_empty())
	var too_long: String = "太".repeat(validator.PRESSURE_MAX_LEN + 1)
	_check("pressure 过长报错（%d 字）" % too_long.length(),
		not validator.pressure_error({"pressure": too_long}).is_empty())
	# 真实内容：data/units 下每个单位都要有 pressure
	var dir: DirAccess = DirAccess.open("res://data/units")
	var missing: Array[String] = []
	if dir != null:
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while not file_name.is_empty():
			if file_name.ends_with(".json"):
				var data: Dictionary = ConfigLoader.read_json("res://data/units/" + file_name)
				if not validator.pressure_error(data).is_empty():
					missing.append(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
	_check("所有单位都写了 pressure（缺：%s）" % str(missing), missing.is_empty())


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
