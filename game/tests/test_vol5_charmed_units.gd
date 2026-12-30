extends SceneTree
## 用户 2026-12-30 bug 1 / bug 2 守卫：
##  · bug 1：被玩家心控的敌人（side 翻成 PLAYER、original_side 仍是 ENEMY）不受行动轴白名单排除，
##    留在 action_axis_display 里，且 is_player_controlled = true（玩家可操作它）；
##  · bug 2：波次清空判定不再把「被心控成我方」的敌人算作存活 —— 否则 A2 的 wave_cleared 1/2 永不触发，无法推进到 A5。

const WaveSpawnerClass = preload("res://scripts/ui/battle/wave_spawner.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	print("=== 心控敌人：行动轴白名单（bug 1）+ 波次清空（bug 2）===")
	_test_axis_whitelist_charmed_enemy()
	_test_session_control_helpers()
	_test_wave_cleared_ignores_charmed()
	_finish()


func _unit(unit_id: int, side: int, motive: float) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, {
		"id": "u%d" % unit_id,
		"level1": {"HP": 50, "MOTIVE": motive, "WILL": 40.0, "SHOOT": 0.8, "STRIKE": 0.5},
	})
	return unit


func _test_axis_whitelist_charmed_enemy() -> void:
	var u1: UnitState = _unit(1, UnitState.Side.PLAYER, 150.0)
	var u2: UnitState = _unit(2, UnitState.Side.PLAYER, 140.0)
	var u3: UnitState = _unit(3, UnitState.Side.PLAYER, 130.0)
	var e9: UnitState = _unit(9, UnitState.Side.ENEMY, 120.0)
	var e10: UnitState = _unit(10, UnitState.Side.ENEMY, 110.0)
	var manager: TurnManager = TurnManager.new()
	manager.setup([u1, u2, u3, e9, e10] as Array[UnitState], _balance, DeterministicRng.new(7))
	var state: Dictionary = {"allowed": [1, 2]}
	manager.axis_whitelist = func(unit_id: int) -> bool: return (state["allowed"] as Array).has(unit_id)
	manager.begin_round()
	_check("心控前：白名单外 u3 不上轴（%s）" % str(manager.action_axis_display()),
		manager.action_axis_display().has(1) and manager.action_axis_display().has(2)
		and not manager.action_axis_display().has(3) and manager.action_axis_display().has(9))
	# 沃雅妮莎心控敌方 e9：side 翻成 PLAYER、_side_before_control 记 ENEMY
	e9.set_controlled_by(2, UnitState.Side.PLAYER, 2)
	_check("心控后 side = PLAYER、original_side = ENEMY（%d/%d）" % [e9.side, e9.original_side()],
		e9.side == UnitState.Side.PLAYER and e9.original_side() == UnitState.Side.ENEMY)
	manager.begin_round()
	_check("心控敌人 e9 出现在行动轴（%s）——旧代码被白名单排除、看不到它" % str(manager.action_axis_display()),
		manager.action_axis_display().has(9))
	_check("白名单外的原我方 u3 仍不在轴（%s）" % str(manager.action_axis_display()),
		not manager.action_axis_display().has(3))
	_check("未被心控的敌人 e10 仍在轴（%s）" % str(manager.action_axis_display()),
		manager.action_axis_display().has(10))
	# 心控到期：side 还原 ENEMY，original_side 回到 ENEMY，作为普通敌人仍在轴
	for i: int in 2:
		e9.tick_control_turn()
	_check("心控到期：side=ENEMY / original_side=ENEMY / 仍在轴（%d/%d/%s）" % [
		e9.side, e9.original_side(), str(manager.action_axis_display())],
		e9.side == UnitState.Side.ENEMY and e9.original_side() == UnitState.Side.ENEMY
		and manager.action_axis_display().has(9))


func _test_session_control_helpers() -> void:
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "charmed_axis_case", "grid_size": [16, 12], "seed": 5, "units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2]},
			{"unit_id": 2, "config": "semion", "side": "PLAYER", "cell": [3, 2]},
			{"unit_id": 9, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [12, 6]},
		]}, _balance, weapons)
	_check("场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	session.set_controlled_units([1])
	var e9: UnitState = s.unit_by_id(9)
	_check("白名单 [1]：原我方 u2 不可上轴/不可操作",
		not session.is_on_turn_axis(2) and not session.is_player_controlled(2))
	e9.set_controlled_by(1, UnitState.Side.PLAYER, 2)
	_check("心控敌人 is_player_controlled = true（旧代码 false → 走到它的回合会被当白名单外自动跳过）",
		session.is_player_controlled(9))
	_check("心控敌人 is_on_turn_axis 不需特判（白名单判定只看原我方）",
		session.is_on_turn_axis(9))
	session.turn_manager.begin_round()
	_check("会话行动轴显示含心控敌人 9（%s）" % str(session.turn_manager.action_axis_display()),
		session.turn_manager.action_axis_display().has(9)
		and not session.turn_manager.action_axis_display().has(2))


func _test_wave_cleared_ignores_charmed() -> void:
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var s: BattleScenario = BattleScenario.from_dict({
		"id": "charmed_wave_case", "grid_size": [20, 12], "seed": 7, "units": [
			{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [2, 2]},
			{"unit_id": 2, "config": "semion", "side": "PLAYER", "cell": [4, 2]},
		]}, _balance, weapons)
	_check("波次场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var waves: Array = [
		{"id": 1, "trigger": {"type": "start"}, "units": [
			{"config": "fatui_line_infantry", "side": "ENEMY", "cell": [15, 5]},
			{"config": "fatui_line_infantry", "side": "ENEMY", "cell": [15, 7]}]},
		{"id": 2, "trigger": {"type": "wave_cleared", "wave": 1}, "units": [
			{"config": "fatui_line_infantry", "side": "ENEMY", "cell": [17, 5]}]},
	]
	var director: WaveDirector = WaveDirector.new()
	_check("波次定义通过校验（%s）" % str(director.errors), director.setup_from_waves(waves))
	var session: BattleSession = s.make_session()
	var spawner: WaveSpawner = WaveSpawnerClass.new()
	_check("WaveSpawner 装配", spawner.setup(director, s, s.grid, session))
	spawner.start()
	spawner.tick(1)
	var wave1_ids: Array = spawner.unit_ids_of(1)
	_check("第 1 波刷出 2 名敌人（%s）" % str(wave1_ids), wave1_ids.size() == 2)
	if wave1_ids.size() < 2:
		return
	var a: UnitState = s.unit_by_id(int(wave1_ids[0]))
	var b: UnitState = s.unit_by_id(int(wave1_ids[1]))
	# a 被玩家心控（side → PLAYER）；b 被直接打死（HP 归零）
	a.set_controlled_by(1, UnitState.Side.PLAYER, 2)
	b.apply_direct_hp_loss(999)
	_check("a 心控成我方（side=%d）/ b 阵亡（dead=%s）" % [a.side, str(b.is_dead())],
		a.side == UnitState.Side.PLAYER and b.is_dead())
	spawner.tick(2)
	_check("心控敌人不再算本波存活：alive_in_wave(1)=%d（旧代码 = 1）" % spawner.alive_in_wave(1),
		spawner.alive_in_wave(1) == 0)
	_check("第 1 波判清空 → 第 2 波自动刷出（%d 只）" % spawner.unit_ids_of(2).size(),
		spawner.unit_ids_of(2).size() == 1)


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
