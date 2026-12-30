extends SceneTree
## 用户 2026-12-30 bug 6 守卫：
##  · 幽灵：被显形后旧代码在「评估/开火之前」先逃跑（TacticalAi 早退 return flee）→ 我方近身追逼时只会乱跑、永不开枪；
##    现口径：显形只收紧走位（leash），照常「能打就打」，没得打才逃；隐形时正常开火。
##  · 政委：spec 写明是近战冲锋单位（主武器 heavysmg 却是远程）——
##    旧代码按默认远程风格卡射程射击、且远距离就扔【冷峻无情的至冬人】；
##    现口径：tactical.behaviors.melee_bias 高（数据驱动，无风格开关）→ AI 用副武器 longsword 评估/攻击（冲锋贴身近战），
##    【冷峻无情的至冬人】带 ai_near_range=4，只在近身接敌后施放。

const AiDriverClass = preload("res://scripts/core/ai/ai_driver.gd")
const AiWeightsClass = preload("res://scripts/core/ai/ai_weights.gd")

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
	print("=== AI：幽灵（显形不再只会逃）+ 政委（近战冲锋 / 近身恐惧）===")
	_test_ghost_revealed_attacks()
	_test_ghost_hidden_attacks()
	_test_commissar_melee_charge()
	_finish()


func _make_session(enemies: Array, players: Array, size: Vector2i = Vector2i(40, 20)) -> Array:
	var units: Array = []
	for i: int in enemies.size():
		units.append({"unit_id": i + 1, "config": enemies[i], "side": "ENEMY", "cell": [12 + i, 8]})
	for i: int in players.size():
		units.append({"unit_id": 10 + i, "config": players[i], "side": "PLAYER", "cell": [22, 6 + i * 3],
			"level1_override": {"HP": 999}})
	var s: BattleScenario = BattleScenario.from_dict({"id": "ai_case", "grid_size": [size.x, size.y], "seed": 3, "units": units}, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s == null or s.has_errors():
		return [null, null, null, s]
	var session: BattleSession = s.make_session()
	var driver: AiDriver = AiDriverClass.new(_balance, AiWeightsClass.load_from())
	return [session, s, driver, null]


func _test_ghost_hidden_attacks() -> void:
	var made: Array = _make_session(["fatui_ghost"], ["vodyanitsa"])
	if made[0] == null:
		_check("隐形幽灵：场景装配失败 %s" % str(made[3].errors if made[3] != null else []), false)
		return
	var session: BattleSession = made[0]
	var s: BattleScenario = made[1]
	var driver: AiDriver = made[2]
	var ghost: UnitState = s.unit_by_id(1)
	_check("幽灵入场带隐形（untargetable=%s）" % str(ghost.is_untargetable()), ghost.is_untargetable())
	var attacks: int = 0
	for step: int in 120:
		var state: int = session.advance()
		if state == BattleSession.State.WAITING_INPUT:
			var actor: UnitState = session.current_unit()
			if actor == null:
				break
			if actor.side == UnitState.Side.PLAYER:
				session.end_turn()
			else:
				var d: AiDecision = driver.submit_one(session, s, s.make_pathfinder())
				if d.kind == AiDecision.Kind.ATTACK and actor.unit_id == ghost.unit_id:
					attacks += 1
				if d.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
					session.end_turn()
		if session.is_over():
			break
	_check("隐形幽灵正常开火（ATTACK 决策 %d 次）" % attacks, attacks >= 1)


func _test_ghost_revealed_attacks() -> void:
	var made: Array = _make_session(["fatui_ghost"], ["vodyanitsa"])
	if made[0] == null:
		return
	var session: BattleSession = made[0]
	var s: BattleScenario = made[1]
	var driver: AiDriver = made[2]
	var ghost: UnitState = s.unit_by_id(1)
	var player: UnitState = s.unit_by_id(10)
	var pf: BattlePathfinder = s.make_pathfinder()
	ghost.remove_hediff("ghost_veil")
	_check("幽灵被显形（untargetable=%s）" % str(ghost.is_untargetable()), not ghost.is_untargetable())
	var attacks: int = 0
	var moves: int = 0
	for step: int in 200:
		var state: int = session.advance()
		if state == BattleSession.State.WAITING_INPUT:
			var actor: UnitState = session.current_unit()
			if actor == null:
				break
			if actor.side == UnitState.Side.PLAYER:
				session.end_turn()
			else:
				# 模拟 A5 小队追逼：每个幽灵**回合开始**（AP 满格 2）把玩家单位贴到幽灵相邻格
				# （藏匿 _would_reveal_immediately → 被跳过；回合中幽灵甩开后不再粘着）
				var gcell: Vector2i = s.grid.get_cell_of(ghost.unit_id)
				var pcell: Vector2i = s.grid.get_cell_of(player.unit_id)
				if ghost.get_ap() == 2 and BoardMetrics.chebyshev(gcell, pcell) > 1:
					s.grid.remove_unit(player.unit_id)
					for raw_d: Variant in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
							Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
						var adj: Vector2i = gcell + (raw_d as Vector2i)
						if s.grid.is_inside(adj) and s.grid.get_occupant(adj) < 0 and s.grid.is_terrain_walkable(adj):
							s.grid.place_unit(player.unit_id, adj)
							pf.sync_cells([pcell, adj])
							break
				var d: AiDecision = driver.submit_one(session, s, pf)
				if actor.unit_id == ghost.unit_id:
					if d.kind == AiDecision.Kind.ATTACK:
						attacks += 1
					elif d.kind == AiDecision.Kind.MOVE:
						moves += 1
				if d.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
					session.end_turn()
		if session.is_over():
			break
	_check("被显形且被贴身追逼的幽灵仍会开枪（ATTACK=%d / MOVE=%d；旧代码只会逃跑 → ATTACK=0）" % [attacks, moves],
		attacks >= 1)


func _test_commissar_melee_charge() -> void:
	var made: Array = _make_session(["fatui_commissar"], ["vodyanitsa"])
	if made[0] == null:
		return
	var session: BattleSession = made[0]
	var s: BattleScenario = made[1]
	var driver: AiDriver = made[2]
	var commissar: UnitState = s.unit_by_id(1)
	var player: UnitState = s.unit_by_id(10)
	var commissar_behaviors: Dictionary = (s.tactical_of(commissar.unit_id).get("values", {}) as Dictionary).get("behaviors", {}) as Dictionary
	_check("政委近战取向来自 tactical 数据（melee_bias≥0.65，无风格开关）", float(commissar_behaviors.get("melee_bias", 0.0)) >= 0.65)
	var longsword: WeaponDefinition = _weapons.get_definition("longsword")
	var melee_reach: int = maxi(1, longsword.max_range) if longsword != null else 1
	var attacked_distances: Array[int] = []
	var fear_casts_far: int = 0
	var fear_casts_near: int = 0
	for step: int in 400:
		var state: int = session.advance()
		var comm_cell: Vector2i = s.grid.get_cell_of(commissar.unit_id)
		var p_cell: Vector2i = s.grid.get_cell_of(player.unit_id)
		var dist: int = BoardMetrics.chebyshev(comm_cell, p_cell) if comm_cell.x >= 0 and p_cell.x >= 0 else 99
		if state == BattleSession.State.WAITING_INPUT:
			var actor: UnitState = session.current_unit()
			if actor == null:
				break
			if actor.side == UnitState.Side.PLAYER:
				session.end_turn()
			else:
				var d: AiDecision = driver.submit_one(session, s, s.make_pathfinder())
				if actor.unit_id == commissar.unit_id and d.kind == AiDecision.Kind.ATTACK:
					attacked_distances.append(dist)
				if actor.unit_id == commissar.unit_id and d.skill_id == &"fatui_commissar_cold_winter":
					# 决策时刻（施放前）的实际距离：必须近身（≤ ai_near_range=4）
					if dist <= 4:
						fear_casts_near += 1
					else:
						fear_casts_far += 1
				if d.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
					session.end_turn()
		if session.is_over():
			break
	var melee_attacks: int = 0
	for dd: int in attacked_distances:
		if dd <= melee_reach:
			melee_attacks += 1
	_check("政委冲锋贴身近战：ATTACK 距离 = %s（近战内 ≤%d 的 %d 次；旧代码按远程主武器卡射程射击）" % [
		str(attacked_distances), melee_reach, melee_attacks],
		melee_attacks >= 1)
	_check("【冷峻无情的至冬人】只在近身（≤4 格）施放：近 %d 次 / 远 %d 次（旧代码远距离就扔）" % [
		fear_casts_near, fear_casts_far],
		fear_casts_near >= 1 and fear_casts_far == 0)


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
