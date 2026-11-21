extends SceneTree
## UI-09 验收：上方角色栏（头像框 + 大头照 + HP/WILL 双条）。
##
## 素材规范（用户 2026-11-21）：三种头像框与所有大头照统一为 **256×256**；
## 归一化副本在 assets/ui/avatar/normalized/，原图保留。
## 这里既验「数据有没有正确指到素材」，也验「素材尺寸是否统一」。

const SCENARIO_PATH: String = "res://data/battles/skirmish_3v3_arena.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 上方角色栏（UI-09）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(SCENARIO_PATH, balance, registry)
	if scenario == null or scenario.has_errors():
		_check("场景装配成功", false)
		print("检查 %d 项，失败 %d 项" % [_checks, _failures])
		quit(1)
		return
	_test_scenario_metadata(scenario)
	_test_frames()
	_test_portraits()
	_test_missing_assets()
	_test_vitals(scenario)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 头像/定位必须来自数据（JSON），不能在 UI 里硬编码。
func _test_scenario_metadata(scenario: BattleScenario) -> void:
	_check("我方 u1 的定位 = shield", scenario.role_of(1) == "shield")
	_check("我方 u1 的头像 = Layla-shield", scenario.avatar_of(1) == "Layla-shield")
	_check("我方 u2 的定位 = support", scenario.role_of(2) == "support")
	_check("我方 u2 的头像 = Linnea-support", scenario.avatar_of(2) == "Linnea-support")
	_check("敌方 u12 的定位 = strike", scenario.role_of(12) == "strike")
	_check("未知单位返回空串而不是崩", scenario.role_of(999) == "" and scenario.avatar_of(999) == "")


## 三种头像框都要能按定位选中，且尺寸统一 256x256。
func _test_frames() -> void:
	var portrait: HeroPortrait = HeroPortrait.new()
	for role: String in ["shield", "strike", "support"]:
		portrait.configure(role, "Layla-shield")
		_check("%s 定位能加载头像框" % role, portrait.has_frame())
		_check("%s 的框路径正确（%s）" % [role, portrait.frame_path.get_file()],
			portrait.frame_path.ends_with("avatar_frame_%s.png" % role))
		_check("%s 的框来自 button/（已覆盖回原位）" % role,
			portrait.frame_path.contains("/avatar_frame") and portrait.frame_path.contains("/button/"))
		# 三种框形状不同：裁剪窗口必须跟着变（曾用统一的白色圆角矩形，结果整块变白）
		var expected: String = "diamond" if role == "shield" else ("circle" if role == "strike" else "square")
		_check("%s 的裁剪窗口形状 = %s（实际 %s）" % [role, expected, portrait.window_shape],
			portrait.window_shape == expected)
		_check("%s 的内窗比例在合理范围（%.2f）" % [role, portrait.window_inset],
			portrait.window_inset > 0.0 and portrait.window_inset < 0.3)
		_check("%s 的框尺寸统一为 256x256（实际 %s）" % [role, str(portrait.frame_size())],
			portrait.frame_size() == Vector2i(256, 256))
	portrait.free()


## 不同角色换不同大头照，尺寸同样统一。
func _test_portraits() -> void:
	var portrait: HeroPortrait = HeroPortrait.new()
	var names: Array[String] = ["Layla-shield", "Linnea-support", "Sandrone-strike",
		"Nicole-shield", "Vesna-strike", "Vodyanitsa-support"]
	for name_value: String in names:
		portrait.configure("shield", name_value)
		_check("头像 %s 能加载" % name_value, portrait.has_portrait())
		_check("头像 %s 来自 avatar_pic（已覆盖回原位）" % name_value,
			portrait.portrait_path.contains("/avatar_pic/"))
		_check("头像 %s 尺寸为 256x256（实际 %s）" % [name_value, str(portrait.portrait_size())],
			portrait.portrait_size() == Vector2i(256, 256))
	portrait.configure("shield", "Layla-shield")
	# 真遮罩：大头照必须是「裁剪节点」的子节点，且裁剪节点只做裁剪不显示自己
	_check("大头照被真正裁剪（clip_children 生效）", portrait.is_portrait_masked())
	var first_path: String = portrait.portrait_path
	portrait.configure("strike", "Sandrone-strike")
	_check("换角色会换头像（%s -> %s）" % [first_path.get_file(), portrait.portrait_path.get_file()],
		portrait.portrait_path != first_path)
	portrait.free()


## 素材缺失时必须安静降级，不能崩（美术可能还没做完）。
func _test_missing_assets() -> void:
	var portrait: HeroPortrait = HeroPortrait.new()
	portrait.configure("nonexistent_role", "nonexistent_avatar")
	_check("缺图时不崩且 has_frame 为 false", not portrait.has_frame())
	_check("缺图时 has_portrait 为 false", not portrait.has_portrait())
	portrait.configure("", "")
	_check("空配置也不崩", not portrait.has_frame() and not portrait.has_portrait())
	portrait.free()


## 双条：比例与文字必须跟随单位真实数值。
func _test_vitals(scenario: BattleScenario) -> void:
	var unit: UnitState = scenario.unit_by_id(1)
	var bar: VitalsBars = VitalsBars.new()
	bar.configure(unit)
	var max_hp: int = unit.get_max_hp()
	_check("满血时 HP 比例 = 1.0", absf(bar.hp_ratio() - 1.0) < 0.001)
	_check("HP 文字为 满血/满血（%s）" % bar.hp_text(),
		bar.hp_text() == "%d/%d" % [max_hp, max_hp])
	_check("WILL 文字非空（%s）" % bar.will_text(), not bar.will_text().is_empty())

	unit.apply_damage(45.0)
	bar.configure(unit)
	var expect: float = float(unit.get_hp()) / float(max_hp)
	_check("受伤后 HP 比例跟随（%.3f）" % bar.hp_ratio(), absf(bar.hp_ratio() - expect) < 0.001)
	_check("受伤后 HP 比例确实下降", bar.hp_ratio() < 1.0)
	_check("受伤后 HP 文字同步（%s）" % bar.hp_text(),
		bar.hp_text() == "%d/%d" % [unit.get_hp(), max_hp])

	# WILL 满值必须来自单位（每个角色不同），不许写死 100
	var max_will: float = unit.get_will_max()
	_check("WILL 满值来自单位接口（%.1f）" % max_will, max_will > 0.0)
	_check("WILL 文字写成 当前/满值（%s）" % bar.will_text(),
		bar.will_text() == "%d/%d" % [int(round(unit.get_will())), int(round(max_will))])
	_check("WILL 比例 = 当前/满值（%.3f）" % bar.will_ratio(),
		absf(bar.will_ratio() - clampf(unit.get_will() / max_will, 0.0, 1.0)) < 0.001)
	# 满值不是 100 时，用 100 归一会算错 —— 直接验证这一点
	var different: UnitState = _make_unit_with_will(500, 60.0)
	bar.configure(different)
	_check("满值 60 的角色：开局比例为 1.0（若写死 100 会得到 0.6）",
		absf(bar.will_ratio() - 1.0) < 0.001)
	different.change_will(-30.0)
	bar.configure(different)
	_check("扣 30 后比例为 0.5", absf(bar.will_ratio() - 0.5) < 0.001)

	bar.configure(null)
	_check("传 null 清空（比例 0、文字 -）",
		bar.hp_ratio() == 0.0 and bar.hp_text() == "-")
	bar.free()


## 造一个 WILL 满值指定的单位（验证「满值不是 100」时比例仍然正确）。
func _make_unit_with_will(unit_id: int, will_value: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, UnitState.Side.PLAYER, {
		"level1": {"HP": 90, "SPEED": 5, "SHOOT": 0.9, "STRIKE": 0.5,
			"WILL": will_value, "MOTIVE": 100},
		"level2": {"DEF": 3, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0, "ARMOR": 0,
			"SHIELD": 0, "DMGMUL": 0.0, "DMGPLUS": 0},
	})
	return unit


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
