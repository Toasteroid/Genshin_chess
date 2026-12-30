extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 6 守卫：工程兵【火力支援】= 以 3 名我方作战人员为中心，各自标定 3×3 轰炸区。
## 根因：AI 选中心时把「落在前一个 3×3 内的其它目标」标 covered 跳过 → 两个目标挨着站时只登记 1 个轰炸区。
## 守卫：相邻 2 名玩家 → 真实 AI 施放后 pending 2 个落弹区（各 9 格）= 预警层 2 个区；3 名 → 3 个区。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")
const AreaStrikeCastActionClass = preload("res://scripts/core/area_strike_cast_action.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry


func _initialize() -> void:
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	print("=== 工程兵【火力支援】：每个目标各一个 3×3 轰炸区（bug 6）===")
	_test_centers(2, 2)
	_test_centers(3, 3)
	_test_real_cast()
	_finish()


func _test_centers(player_count: int, want_zones: int) -> void:
	# 玩家紧挨着站：旧代码 covered 去重会把其它目标吞掉只剩 1 个
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(20, 12))
	var targets: Array = []
	for i: int in player_count:
		var u: UnitState = UnitState.new()
		u.setup(10 + i, UnitState.Side.PLAYER, {"id": "t%d" % i, "level1": {"HP": 20, "MOTIVE": 100, "WILL": 50}})
		grid.place_unit(10 + i, Vector2i(6 + i, 6))
		targets.append(u)
	var skill: CharacterSkill = CharacterSkill.from_dict(ConfigLoader.read_json("res://data/skills/fatui_meteorology_fire_support.json"))
	var centers: Array[int] = AiSkillPicker._pick_area_centers(targets, grid, maxi(1, int(round(skill.radius))), skill.skip_corners, maxi(1, skill.max_targets))
	_check("%d 名紧挨着的目标 → 选中 %d 个落弹中心（实际 %s；旧代码相邻只有 1 个）" % [
		player_count, want_zones, str(centers)], centers.size() == want_zones)


func _test_real_cast() -> void:
	# 真实 AI：工程兵面对 2 名紧挨着的玩家 → 施放火力支援 → 登记 2 个落弹区（各 3×3=9 格）
	var s: BattleScenario = BattleScenario.from_dict({"id": "fire_support_probe", "grid_size": [24, 14], "seed": 5, "units": [
		{"unit_id": 1, "config": "fatui_meteorology", "side": "ENEMY", "cell": [4, 6]},
		{"unit_id": 10, "config": "vodyanitsa", "side": "PLAYER", "cell": [12, 6], "level1_override": {"HP": 999}},
		{"unit_id": 11, "config": "semion", "side": "PLAYER", "cell": [13, 6], "level1_override": {"HP": 999}},
	]}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("场景装配干净（%s）" % str(s.errors if s != null else ["null"]), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	var pf: BattlePathfinder = s.make_pathfinder()
	var engineer: UnitState = s.unit_by_id(1)
	var cast_done: bool = false
	var zones_snapshot: Array = []
	for step: int in 200:
		var st: int = session.advance()
		if engineer.has_area_strike() and not cast_done:
			cast_done = true
			zones_snapshot = engineer.area_strikes().duplicate(true)
			break
		if st == BattleSession.State.WAITING_INPUT:
			var actor: UnitState = session.current_unit()
			if actor == null:
				break
			if actor.side == UnitState.Side.PLAYER:
				session.end_turn()
			else:
				var d: AiDecision = driver.submit_one(session, s, pf)
				if d.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
					session.end_turn()
		if session.is_over():
			break
	var sizes: Array = []
	for z in zones_snapshot:
		sizes.append(((z as Dictionary).get("cells", []) as Array).size())
	_check("火力支援真实施放：登记 2 个落弹区、各 9 格（实际 zones=%d sizes=%s；旧代码只有 1 个区）" % [
		zones_snapshot.size(), str(sizes)], zones_snapshot.size() == 2 and sizes == [9, 9])
	# 预警层：2 个区都要显示
	var zones_typed: Array = []
	for z2 in zones_snapshot:
		var zd: Dictionary = z2 as Dictionary
		var cells: Array = []
		for c in (zd.get("cells", []) as Array):
			if c is Vector2i:
				cells.append(c)
		zones_typed.append({"center": zd.get("center", Vector2i.ZERO), "cells": cells, "damage": zd.get("damage", 12), "label": zd.get("label", "")})
	engineer.clear_area_strikes()
	for z3 in zones_typed:
		var zd3: Dictionary = z3 as Dictionary
		engineer.add_area_strike(zd3["center"] as Vector2i, zd3["cells"] as Array, 12, str(zd3["label"]))
	var warning: AreaWarningLayer = AreaWarningLayer.new()
	root.add_child(warning)
	warning.setup([engineer])
	var styles: Array = warning.zone_styles()
	_check("预警层画出 2 个轰炸区（%s）" % str(styles), styles.size() == 2 and warning.warning_cells().size() == 18)
	warning.queue_free()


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
