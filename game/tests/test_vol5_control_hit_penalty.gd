extends SceneTree
## vol5【心灵的终结】的第二个效果：**被控制单位每 1 点 WILL 降低 1% 命中率**
##（doc/关卡说明/复仇者们/新增敌人单位（小型）.md 第 210 行）。
## 唯一出口 = AttackResolver._prepare（preview_volley / resolve_volley 共用）→ 预判与真开火永远一致。
## 规则只在「被敌方心控」（is_enemy_controlled）时生效：玩家控制敌人（伴尔共沦）不受影响，vol2 行为不变。

const AttackResolverClass = preload("res://scripts/core/attack_resolver.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	print("=== vol5 被心控单位的命中惩罚 ===")
	_test_formula()
	_test_ranged_and_melee()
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


func _test_formula() -> void:
	_check("参数来自数据面 balance.json（will.controlled_hit_penalty_per_will = 0.01，实际 %s）" % str(_balance.controlled_hit_penalty_per_will),
		absf(_balance.controlled_hit_penalty_per_will - 0.01) < 0.0001)
	_check("公式：每 1 点 WILL 降低 1%%（WILL 50 → 0.50，实际 %s）" % str(CombatHitChance.controlled_penalty(50.0, 0.01)),
		absf(CombatHitChance.controlled_penalty(50.0, 0.01) - 0.5) < 0.0001)
	_check("WILL 超过 100 也不会返回负数（WILL 200 → 2.0，钳制由调用方做）",
		CombatHitChance.controlled_penalty(200.0, 0.01) >= 0.0)


## 真链路：preview_volley（与 resolve_volley 共用 _prepare）。
func _test_ranged_and_melee() -> void:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(12, 10))
	var attacker: UnitState = UnitState.new()
	attacker.setup(1, UnitState.Side.PLAYER, {
		"level1": {"HP": 10, "SHOOT": 0.9, "STRIKE": 0.9, "SPEED": 4, "DEF": 0, "WILL": 50}, "level2": {}})
	attacker.set_ap(2)
	var defender: UnitState = UnitState.new()
	defender.setup(2, UnitState.Side.ENEMY, {"level1": {"HP": 20, "DEF": 0, "STRIKE": 0.5, "SHOOT": 0.5}, "level2": {}})
	grid.place_unit(1, Vector2i(1, 1))
	grid.place_unit(2, Vector2i(4, 1))
	var open_cell: Callable = Callable(func(_cell: Vector2i) -> int: return CellKind.Type.OPEN)
	var rifle: WeaponState = _weapons.create_state("fatui_rifle")
	var melee: WeaponState = _weapons.create_state("husky_bite")
	var before_ranged: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, rifle, Vector2i(1, 1), Vector2i(4, 1), false, open_cell, _balance)
	var before_melee: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, melee, Vector2i(1, 1), Vector2i(2, 1), false, open_cell, _balance)
	_check("基线：未被控时远程预判命中 %.3f > 0.9" % before_ranged.hit_chance, before_ranged.legal and before_ranged.hit_chance > 0.9)
	_check("基线：未被控时近战预判命中 %.3f = 0.9" % before_melee.hit_chance, before_melee.legal and absf(before_melee.hit_chance - 0.9) < 0.001)
	# 敌方心控：WILL 50 → -50 个百分点
	attacker.set_controlled_by(2, UnitState.Side.ENEMY, 1)
	var after_ranged: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, rifle, Vector2i(1, 1), Vector2i(4, 1), false, open_cell, _balance)
	var after_melee: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, melee, Vector2i(1, 1), Vector2i(2, 1), false, open_cell, _balance)
	_check("被敌方心控：远程命中 %.3f → %.3f（-%.3f = WILL 50 × 1%%）" % [
		before_ranged.hit_chance, after_ranged.hit_chance, before_ranged.hit_chance - after_ranged.hit_chance],
		absf((before_ranged.hit_chance - after_ranged.hit_chance) - 0.5) < 0.001)
	_check("被敌方心控：近战命中 %.3f → %.3f（同一条惩罚，不分远近）" % [before_melee.hit_chance, after_melee.hit_chance],
		absf((before_melee.hit_chance - after_melee.hit_chance) - 0.5) < 0.001)
	# 玩家控制敌人（伴尔共沦）：不罚 —— vol2 的既有平衡不变
	attacker.clear_controlled()
	attacker.set_controlled_by(3, UnitState.Side.PLAYER, 0)
	var player_ctrl: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, rifle, Vector2i(1, 1), Vector2i(4, 1), false, open_cell, _balance)
	_check("玩家控制（伴尔共沦）：远程命中 %.3f 与基线一致（%.3f）" % [player_ctrl.hit_chance, before_ranged.hit_chance],
		absf(player_ctrl.hit_chance - before_ranged.hit_chance) < 0.001)
	# 控制到期后回到基线
	attacker.clear_controlled()
	attacker.tick_control_turn()
	var restored: AttackResolver.VolleyPreview = AttackResolver.preview_volley(
		attacker, defender, rifle, Vector2i(1, 1), Vector2i(4, 1), false, open_cell, _balance)
	_check("控制到期后命中回到基线 %.3f" % restored.hit_chance,
		absf(restored.hit_chance - before_ranged.hit_chance) < 0.001)
