extends SceneTree
## 武器定义 / 弹药 / 端到端开火结算 headless 自测。
## 运行：godot --headless --path game -s res://tests/test_attack_resolver.gd

const Attributes = preload("res://scripts/systems/combat/attribute_set.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const Resolver = preload("res://scripts/core/attack_resolver.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const Rng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

const EPS: float = 0.0001

var _checks: int = 0
var _failures: int = 0
var _weapons: WeaponRegistry
var _balance: CombatBalance


func _initialize() -> void:
	print("=== Genshin_Chess 武器 / 弹药 / 开火结算自测 ===")
	_weapons = WeaponRegistry.new()
	_check("武器定义表加载成功", _weapons.load_all())
	_balance = CombatBalance.load_from()

	_test_weapon_definitions()
	_test_weapon_state()
	_test_always_hit_in_close_range()
	_test_damage_pipeline()
	_test_burst_spends_three_bullets()
	_test_cover_and_targeting()
	_test_armor_snapshot_and_pierce()
	_test_combo()
	_test_rejections()
	_test_end_to_end()  # 两个单位互相开枪

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 辅助

func _make_unit(p_unit_id: int, p_side: int, level1: Dictionary, level2: Dictionary = {}) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(p_unit_id, p_side, {"level1": level1, "level2": level2})
	return unit


func _dummy_cell_kind(_cell: Vector2i) -> int:
	return CellKind.Type.OPEN


# ---------------------------------------------------------------- 武器定义

func _test_weapon_definitions() -> void:
	var bow: WeaponDefinition = _weapons.get_definition("bow_01")
	_check("弓 定义存在", bow != null)
	var bow_data: Dictionary = ConfigLoader.read_json("res://data/weapons/bow_01.json")
	_check("弓 ATTACK 与数据文件一致（%s）" % str(bow_data.get("attack", "?")),
		is_equal_approx(bow.attack, float(bow_data.get("attack", -1.0))))
	_check("弓 DEF_PEN = 0.05", is_equal_approx(bow.def_pen, 0.05))
	_check("弓 碎甲率 = 0.04（常见枪械 2%~8%）", is_equal_approx(bow.armor_pierce_rate, 0.04))
	_check("弓 碎甲量 = 数据", is_equal_approx(bow.armor_pierce_sum, float(bow_data.get("armor_pierce_sum", -1))))
	_check("弓 弹匣 = 数据", bow.ammo_cap == int(bow_data.get("ammo_cap", -1)))
	_check("弓 burst = 1", bow.burst == 1)
	_check("弓 有 combo 特效", bow.has_effect("combo"))

	var sniper: WeaponDefinition = _weapons.get_definition("sniper_01")
	_check("狙击枪 距离曲线有 4 段", sniper.accuracy_profile.size() == 4)

	var rifle: WeaponDefinition = _weapons.get_definition("burst_rifle")
	_check("步枪 burst = 3", rifle.burst == 3)
	var rifle_data: Dictionary = ConfigLoader.read_json("res://data/weapons/burst_rifle.json")
	_check("步枪 弹匣 = 数据", rifle.ammo_cap == int(rifle_data.get("ammo_cap", -1)))

	var sword: WeaponDefinition = _weapons.get_definition("sword_01")
	_check("剑 是近战", sword.is_melee())
	_check("剑 无限弹药", sword.has_infinite_ammo())
	_check("剑 max_range = 1", sword.max_range == 1)

	# ---- UI-18：弹道素材由**武器定义**给（表现层不自己猜），并且文件必须真的存在
	_check("弓 带弹道素材（%s）" % bow.projectile,
		bow.projectile.ends_with("arrow_small.png"))
	_check("步枪 带弹道素材（%s）" % rifle.projectile,
		rifle.projectile.ends_with("bullet_small.png"))
	_check("狙击枪 带弹道素材（%s）" % sniper.projectile,
		sniper.projectile.ends_with("bullet_big.png"))
	_check("近战不配弹道素材（空字符串）", sword.projectile.is_empty())
	var all_projectiles_exist: bool = true
	for weapon: WeaponDefinition in [bow, rifle, sniper]:
		if not ResourceLoader.exists(weapon.projectile):
			all_projectiles_exist = false
	_check("三把远程武器的弹道素材都真实存在", all_projectiles_exist)


# ---------------------------------------------------------------- 弹药

func _test_weapon_state() -> void:
	var bow: WeaponState = _weapons.create_state("bow_01")
	_check("弓 初始满弹 = 数据", bow.ammo == int(ConfigLoader.read_json("res://data/weapons/bow_01.json").get("ammo_cap", -1)))
	_check("弓 可开火", bow.can_fire())
	_check("弓 不需要换弹", not bow.needs_reload())

	_check("打 1 发实际扣 1", bow.spend(1) == 1)
	_check("剩余 cap-1", bow.ammo == bow.definition.ammo_cap - 1)
	_check("此时需要换弹", bow.needs_reload())

	_check("换弹成功", bow.reload())
	_check("换弹后 = cap", bow.ammo == bow.definition.ammo_cap)
	_check("满弹时换弹返回 false", not bow.reload())

	bow.spend(bow.definition.ammo_cap)
	_check("空弹", bow.is_empty())
	_check("空弹不能开火", not bow.can_fire())
	_check("空弹可用发数 0", bow.available_shots() == 0)

	# 近战无限弹药
	var sword: WeaponState = _weapons.create_state("sword_01")
	_check("近战永远不空", not sword.is_empty())
	_check("近战可用发数 = burst", sword.available_shots() == 1)
	_check("近战扣弹返回 0", sword.spend(5) == 0)

	# 弹匣只剩 1 发但 burst = 3 -> 只能打 1 发
	var rifle: WeaponState = _weapons.create_state("burst_rifle")
	rifle.ammo = 1
	_check("只剩1发时可用发数 = 1", rifle.available_shots() == 1)


# ---------------------------------------------------------------- 4 格内必中

func _test_always_hit_in_close_range() -> void:
	# SHOOT 极低、距离 3 -> 命中侧系数仍为 1.0（4 格内必中）
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.5, "WILL": 40})
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, {"HP": 50, "WILL": 0})
	var bow: WeaponState = _weapons.create_state("bow_01")
	var rng: DeterministicRng = Rng.new(1)

	var result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, bow,
		Vector2i(0, 0), Vector2i(3, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	_check("距离3 -> 命中率 100%", _eq(result.shots[0].hit_chance, 1.0))
	_check("距离3 -> 必定命中", result.shots[0].hit)


# ---------------------------------------------------------------- 伤害链

func _test_damage_pipeline() -> void:
	# 无增益；敌方 DEF 0（闪避 0）、无护甲、25% 减伤。
	# 期望伤害按**武器数据**算，不写死（用户会持续调平衡）。
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.99, "WILL": 40})
	var defender: UnitState = _make_unit(
		2, UnitState.Side.ENEMY,
		{"HP": 100, "WILL": 0},
		{"DEF": 0, "ARMOR": 0, "SHOOT_DIM": 0.25}
	)
	var bow: WeaponState = _weapons.create_state("bow_01")
	var rng: DeterministicRng = Rng.new(7)

	var result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, bow,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	# 期望 = 攻击 × (1 - 25%) - 护甲(0)
	var expected: float = bow.definition.attack * (1.0 - 0.25)
	_check("伤害 = %.2f × 75%% - 0 护甲 = %.2f（实际 %.2f）" % [
		bow.definition.attack, expected, result.shots[0].damage], _eq(result.shots[0].damage, expected))
	_check("HP 100 -> %d（实际 %d）" % [int(floor(100.0 - expected)), defender.get_hp()], defender.get_hp() == int(floor(100.0 - expected)))
	_check("整次开火算一次受伤事件", result.defender_damaged)

	# 护甲吃满 -> 0 伤害
	var tank: UnitState = _make_unit(
		3, UnitState.Side.ENEMY,
		{"HP": 100, "WILL": 0},
		{"ARMOR": 50}
	)
	var rng2: DeterministicRng = Rng.new(7)
	var result2: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, tank, bow,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng2, true
	)
	_check("护甲 50 吃满 -> 0 伤害", _eq(result2.shots[0].damage, 0.0))
	_check("0 伤害不算受伤事件", not result2.defender_damaged)
	_check("HP 不变", tank.get_hp() == 100)


# ---------------------------------------------------------------- 三连发

func _test_burst_spends_three_bullets() -> void:
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.99, "WILL": 40})
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, {"HP": 200, "WILL": 0})
	var rifle: WeaponState = _weapons.create_state("burst_rifle")
	var rng: DeterministicRng = Rng.new(42)

	var result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, rifle,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	_check("三连发打出 3 段", result.shots.size() == 3)
	_check("三连发消耗 3 发弹药", result.ammo_spent == 3)
	_check("弹匣 cap -> cap-3", rifle.ammo == rifle.definition.ammo_cap - 3)
	_check("三段各自独立记录命中", result.shots.size() == 3 and result.shots[2].index == 2)

	# 同一 RNG 序列可复现
	var rng_b: DeterministicRng = Rng.new(42)
	var defender_b: UnitState = _make_unit(4, UnitState.Side.ENEMY, {"HP": 200, "WILL": 0})
	var rifle_b: WeaponState = _weapons.create_state("burst_rifle")
	var result_b: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender_b, rifle_b,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng_b, true
	)
	var same: bool = true
	for i: int in result.shots.size():
		if result.shots[i].hit != result_b.shots[i].hit:
			same = false
	_check("同种子 -> 三连发结果完全一致", same)


# ---------------------------------------------------------------- 掩体

func _test_cover_and_targeting() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(10, 10))
	grid.set_cell_kind(Vector2i(5, 5), CellKind.Type.PASSABLE_COVER)
	var kind_of: Callable = Callable(grid, "cell_kind_at")

	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.98, "WILL": 40})
	var defender: UnitState = _make_unit(
		2, UnitState.Side.ENEMY,
		{"HP": 100, "WILL": 0},
		{"DEF": 20}
	)
	var bow: WeaponState = _weapons.create_state("bow_01")
	var rng: DeterministicRng = Rng.new(3)

	# 距离 5：DEG 20 -> 33.3% 闪避，加半身掩体 20% - 穿透 5% = 48.3%
	var result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, bow,
		Vector2i(1, 5), Vector2i(6, 5),
		false, kind_of, _balance, rng, true
	)
	var expected_evasion: float = 1.0 - (0.3333 + 0.20 - 0.05)
	_check("掩体+DEF 闪避计算正确",
		absf(result.shots[0].evasion - (1.0 - expected_evasion)) < 0.01)

	# 全身掩体：未探身 -> 不可选中
	var grid2: GridState = GridState.new()
	grid2.set_grid_size(Vector2i(10, 10))
	grid2.set_cell_kind(Vector2i(5, 5), CellKind.Type.IMPASSABLE_COVER)
	var kind_of2: Callable = Callable(grid2, "cell_kind_at")
	var rng2: DeterministicRng = Rng.new(3)
	var blocked: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(1, 5), Vector2i(6, 5),
		false, kind_of2, _balance, rng2, true
	)
	_check("全身掩体后未探身 -> 拒绝", blocked.rejected_reason == "no_line_of_sight")

	# 探身 -> 可以打，且 +40%
	var rng3: DeterministicRng = Rng.new(3)
	var exposed: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(1, 5), Vector2i(6, 5),
		true, kind_of2, _balance, rng3, true
	)
	_check("探身 -> 可以打（打的是掩体外侧的判定格）", exposed.rejected_reason.is_empty())

	# R-14 修正回归（用户 2026-11-22 实机报「瞄准线有红线却照样开火」）：
	# **「在监视中」不等于「能被看到」**。以前只要 exposed=true 就直接放行，等于隔墙打监视者。
	# 这里把目标周围堵死、让它没有可用探身格，再要求 exposed=true：必须仍然拒绝。
	var grid3: GridState = GridState.new()
	grid3.set_grid_size(Vector2i(10, 10))
	for c: Vector2i in [Vector2i(5, 5), Vector2i(6, 4), Vector2i(6, 6)]:
		grid3.set_cell_kind(c, CellKind.Type.IMPASSABLE_COVER)
	var kind_of3: Callable = Callable(grid3, "cell_kind_at")
	var exposed_no_peek: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(1, 5), Vector2i(6, 5),
		true, kind_of3, _balance, Rng.new(3), true
	)
	_check("监视者没有可用探身格 -> 仍然不许隔墙打（R-14 修正）",
		exposed_no_peek.rejected_reason == "no_line_of_sight")


# ---------------------------------------------------------------- 护甲快照与碎甲

func _test_armor_snapshot_and_pierce() -> void:
	# 三连发 + 100% 碎甲率，验证「整次开火用旧护甲，碎甲最后才生效」
	var custom: WeaponDefinition = WeaponDefinition.from_dict({
		"id": "test_piercer",
		"kind": "ranged",
		"attack": 10,
		"armor_pierce_rate": 1.0,
		"armor_pierce_sum": 4,
		"max_range": 10,
		"ammo_cap": 30,
		"burst": 3,
	})
	var weapon: WeaponState = WeaponState.new(custom)

	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 1.0, "WILL": 40})
	var defender: UnitState = _make_unit(
		2, UnitState.Side.ENEMY,
		{"HP": 500, "WILL": 0},
		{"ARMOR": 12}
	)
	var rng: DeterministicRng = Rng.new(11)

	var result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, weapon,
		Vector2i(0, 0), Vector2i(3, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	_check("护甲快照 = 12", _eq(result.armor_snapshot, 12.0))
	# 三段每段都是 10 - 12 -> 0，因为用的是旧护甲
	_check("三段都用旧护甲 -> 每段 0 伤", _eq(result.shots[0].damage, 0.0) and _eq(result.shots[2].damage, 0.0))
	# 三发各投一次碎甲，共削 12（封顶到当前护甲）
	_check("三发碎甲累计削 12", _eq(result.armor_pierced, 12.0))
	_check("削甲后护甲 = 0（不削成负数）", _eq(result.armor_after, 0.0))

	# 第二次开火：护甲已为 0，现在吃满伤害
	var rng2: DeterministicRng = Rng.new(11)
	var result2: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, weapon,
		Vector2i(0, 0), Vector2i(3, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng2, true
	)
	_check("护甲削光后每段吃满 10", _eq(result2.shots[0].damage, 10.0))
	_check("第二次无甲可削", _eq(result2.armor_pierced, 0.0))


# ---------------------------------------------------------------- 连击

func _test_combo() -> void:
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 1.0, "WILL": 40})
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, {"HP": 500, "WILL": 0})
	var bow: WeaponState = _weapons.create_state("bow_01")

	var rng: DeterministicRng = Rng.new(5)
	var hit_result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, bow,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	_check("命中后授予连击", hit_result.combo_available)

	# 监视射击不允许连击
	var rng3: DeterministicRng = Rng.new(5)
	var overwatch_result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng3, false
	)
	_check("监视射击不触发连击", not overwatch_result.combo_available)

	# 无 combo 特效的武器不触发
	var rifle: WeaponState = _weapons.create_state("burst_rifle")
	var rng2: DeterministicRng = Rng.new(5)
	var rifle_result: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, rifle,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng2, true
	)
	_check("步枪无 combo 特效 -> 不触发", not rifle_result.combo_available)


# ---------------------------------------------------------------- 拒绝条件

func _test_rejections() -> void:
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, {"HP": 50, "SHOOT": 0.9, "WILL": 40})
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, {"HP": 100, "WILL": 0})

	# 超出射程（弓 max_range 12，距离 13）
	var rng: DeterministicRng = Rng.new(1)
	var far: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(0, 0), Vector2i(13, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng, true
	)
	_check("超出射程 -> 拒绝", far.rejected_reason == "out_of_range")

	# 空弹匣
	var empty: WeaponState = _weapons.create_state("bow_01")
	empty.ammo = 0
	var rng2: DeterministicRng = Rng.new(1)
	var no_ammo: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, empty,
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng2, true
	)
	_check("空弹匣 -> 拒绝", no_ammo.rejected_reason == "no_ammo")
	_check("空弹匣不振消耗序列", empty.ammo == 0)

	# 目标已倒地 -> 不可选中
	var downed: UnitState = _make_unit(3, UnitState.Side.ENEMY, {"HP": 10, "WILL": 0})
	downed.apply_damage(10.0)
	downed.enter_downed(5)
	var rng3: DeterministicRng = Rng.new(1)
	var ghost: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, downed, _weapons.create_state("bow_01"),
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng3, true
	)
	_check("倒地目标 -> 拒绝", ghost.rejected_reason == "target_invalid")

	# 近战超距离
	var rng4: DeterministicRng = Rng.new(1)
	var melee_far: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("sword_01"),
		Vector2i(0, 0), Vector2i(2, 0),
		false, Callable(self, "_dummy_cell_kind"), _balance, rng4, true
	)
	_check("近战距离 2 -> 拒绝", melee_far.rejected_reason == "out_of_range")

	# 近战无视掩体：目标藏在全身掩体后且未探身，远程打不到，近战照样能砍
	var walled: GridState = GridState.new()
	walled.set_grid_size(Vector2i(10, 10))
	walled.set_cell_kind(Vector2i(1, 1), CellKind.Type.IMPASSABLE_COVER)
	var kind_walled: Callable = Callable(walled, "cell_kind_at")

	var rng5: DeterministicRng = Rng.new(1)
	var ranged_blocked: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("bow_01"),
		Vector2i(0, 0), Vector2i(2, 2),
		false, kind_walled, _balance, rng5, true
	)
	_check("远程打全身掩体后目标 -> 被拒绝", ranged_blocked.rejected_reason == "no_line_of_sight")

	var rng6: DeterministicRng = Rng.new(1)
	var melee_ok: Resolver.VolleyResult = Resolver.resolve_volley(
		attacker, defender, _weapons.create_state("sword_01"),
		Vector2i(1, 2), Vector2i(2, 2),
		false, kind_walled, _balance, rng6, true
	)
	_check("近战无视掩体 -> 可以砍（Rimworld 口径）", melee_ok.rejected_reason.is_empty())


# ---------------------------------------------------------------- 端到端：两人互射

func _test_end_to_end() -> void:
	# A（我方）用连发步枪打 B（敌方）；B 反击
	var a: UnitState = _make_unit(
		1, UnitState.Side.PLAYER,
		{"HP": 60, "SHOOT": 0.97, "STRIKE": 0.6, "WILL": 40, "MOTIVE": 120},
		{"DEF": 5, "ARMOR": 2}
	)
	var b: UnitState = _make_unit(
		2, UnitState.Side.ENEMY,
		{"HP": 45, "SHOOT": 0.95, "STRIKE": 0.5, "WILL": 0, "MOTIVE": 100},
		{"DEF": 8, "ARMOR": 3}
	)
	var rifle: WeaponState = _weapons.create_state("burst_rifle")
	var bow: WeaponState = _weapons.create_state("bow_01")
	var rng: DeterministicRng = Rng.new(20240601)
	var cell_kind: Callable = Callable(self, "_dummy_cell_kind")

	var a_cell: Vector2i = Vector2i(2, 2)
	var b_cell: Vector2i = Vector2i(6, 2)

	# A 连发步枪射击 B
	var atk: Resolver.VolleyResult = Resolver.resolve_volley(
		a, b, rifle, a_cell, b_cell, false, cell_kind, _balance, rng, true
	)
	_check("A 成功开火", atk.rejected_reason.is_empty())
	_check("A 打出 3 发", atk.shots_fired == 3)
	_check("A 消耗 3 发弹药", atk.ammo_spent == 3)
	print("    [端到端] A 对 B: 命中 %d/3，总伤 %d，B 剩余 HP %d" % [
		_count_hits(atk), atk.total_hp_damage, b.get_hp()])

	# B 反击 A
	var counter: Resolver.VolleyResult = Resolver.resolve_volley(
		b, a, bow, b_cell, a_cell, false, cell_kind, _balance, rng, true
	)
	_check("B 成功开火", counter.rejected_reason.is_empty())
	print("    [端到端] B 对 A: %s，总伤 %d，A 剩余 HP %d" % [
		"命中" if counter.any_hit else "未命中", counter.total_hp_damage, a.get_hp()])

	# 状态一致性
	_check("A 的 HP 未超过上限", a.get_hp() <= a.get_max_hp())
	_check("B 的 HP 未低于 0", b.get_hp() >= 0)
	_check("A 的弹药正确扣减", rifle.ammo == rifle.definition.ammo_cap - 3)

	# 存档往返后依然打得出一致的结果
	var saved: Dictionary = rng.to_dict()
	var rng_clone: DeterministicRng = Rng.new(0)
	rng_clone.load_from_dict(saved)
	var b2: UnitState = _make_unit(
		3, UnitState.Side.ENEMY,
		{"HP": 45, "SHOOT": 0.95, "STRIKE": 0.5, "WILL": 0, "MOTIVE": 100},
		{"DEF": 8, "ARMOR": 3}
	)
	var rifle2: WeaponState = _weapons.create_state("burst_rifle")
	var replay: Resolver.VolleyResult = Resolver.resolve_volley(
		a, b2, rifle2, a_cell, b_cell, false, cell_kind, _balance, rng_clone, true
	)
	_check("从存档 RNG 重放完全一致",
		replay.total_hp_damage == atk.total_hp_damage
		and _count_hits(replay) == _count_hits(atk))


func _count_hits(result: Resolver.VolleyResult) -> int:
	var hits: int = 0
	for shot: Resolver.ShotResult in result.shots:
		if shot.hit:
			hits += 1
	return hits


# ---------------------------------------------------------------- 断言工具

func _eq(actual: float, expected: float) -> bool:
	return absf(actual - expected) < EPS


func _expect(label: String, actual: float, expected: float) -> void:
	_checks += 1
	if _eq(actual, expected):
		print("  OK   %-46s = %.4f" % [label, actual])
	else:
		_failures += 1
		print("  FAIL %-46s = %.4f  (期望 %.4f)" % [label, actual, expected])


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
