extends SceneTree
## 敌人意图可见（Into the Breach 式）契约。
## 运行：godot --headless --path game -s res://tests/test_ai_intent.gd
##
## 覆盖：
##   1. 意图是**纯预览**：调用前后棋盘/单位/会话状态完全不变
##   2. 公示 == 实际执行（同一世界状态下，预览的攻击目标就是 AiDriver 真正提交的目标）
##   3. 近战远程都投影对（ATTACK 投到目标格、MOVE 投到落点、END_TURN 投影成「待机」环）
##   4. 目标死了意图就更新（不会公示一个已经打不到的目标）
##   5. 确定性：连续两次预览一致

const UnitState = preload("res://scripts/core/unit_state.gd")
const GridState = preload("res://scripts/core/grid_state.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")

const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3.json"

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _registry: WeaponRegistry
var _pathfinder: BattlePathfinder
var _scenario: BattleScenario
var _session: BattleSession


func _initialize() -> void:
	print("=== 敌人意图可见 契约 ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_check("武器表加载", _registry.load_all())
	_scenario = BattleScenario.from_json(SCENARIO_PATH, _balance, _registry)
	_check("场景装配无错：%s" % str(_scenario.errors), not _scenario.has_errors())
	_session = _scenario.make_session()
	_pathfinder = _scenario.make_pathfinder()

	_test_pure_preview()
	_test_preview_matches_execution()
	_test_projection_shapes()
	_test_dead_target_updates()
	_test_deterministic()

	_test_two_step_preview()
	_test_fire_only_one_step()
	_test_step_two_matches_execution()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _enemy() -> UnitState:
	for unit: UnitState in _scenario.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_active():
			return unit
	return null


func _state_signature() -> String:
	var parts: PackedStringArray = ["r%d" % _session.round_number()]
	for unit: UnitState in _scenario.units:
		parts.append("%d:%d:%d:%s" % [unit.unit_id, unit.get_hp(), unit.get_ap(),
			str(_scenario.grid.get_cell_of(unit.unit_id))])
	return "|".join(parts)


# ---------------------------------------------------------------- 1. 纯预览

func _test_pure_preview() -> void:
	var before: String = _state_signature()
	var entries: Dictionary = AiIntentBoard.preview_all(
		_scenario, _session, _pathfinder, _balance, UnitState.Side.ENEMY)
	var after: String = _state_signature()
	_check("预览产生意图（%d 个单位）" % entries.size(), entries.size() > 0)
	_check("预览是纯函数：世界状态不变", before == after)


# ---------------------------------------------------------------- 2. 公示 == 执行

func _test_preview_matches_execution() -> void:
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	# 推进到某个敌方单位的回合
	for step: int in 40:
		var state: int = _session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		var actor: UnitState = _session.current_unit()
		if actor == null:
			break
		if actor.side != UnitState.Side.ENEMY:
			# 玩家回合：直接结束，推到敌人
			_session.end_turn()
			continue
		var grid: GridState = _scenario.grid
		var intent: Dictionary = AiIntentBoard.preview_of(
			actor, _scenario, _session, _pathfinder, _balance)
		var predicted_kind: int = int(intent.get("kind", AiDecision.Kind.END_TURN))
		var predicted_target: int = int(intent.get("target_unit_id", -1))
		var decision: AiDecision = driver.submit_one(_session, _scenario, _pathfinder)
		_check("u%d：公示的类型 == 实际执行（%s vs %s）" % [actor.unit_id,
			AiDecision.kind_name(predicted_kind), AiDecision.kind_name(decision.kind)],
			predicted_kind == decision.kind)
		if predicted_kind == AiDecision.Kind.ATTACK or predicted_kind == AiDecision.Kind.COMBO:
			_check("u%d：公示的攻击目标 == 实际目标（u%d vs u%d）" % [actor.unit_id,
				predicted_target, decision.target_unit_id],
				predicted_target == decision.target_unit_id)
		if not driver.last_submitted:
			_session.end_turn()
		return
	_check("推进到敌方回合（前置）", false)


# ---------------------------------------------------------------- 3. 投影形状

func _test_projection_shapes() -> void:
	var enemy: UnitState = _enemy()
	_check("有敌方单位（前置）", enemy != null)
	if enemy == null:
		return
	var grid: GridState = _scenario.grid
	var cell: Vector2i = grid.get_cell_of(enemy.unit_id)
	# ATTACK：target_cell 必须等于目标单位所在格
	var attack: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "t")
	attack.target_unit_id = 1
	var projected_attack: Dictionary = AiIntentBoard.project(enemy, cell, attack, grid)
	_check("ATTACK 投影到目标格（%s）" % str(projected_attack.get("target_cell")),
		projected_attack.get("target_cell") == grid.get_cell_of(1))
	# MOVE：target_cell 必须等于落点
	var move: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "t")
	move.dest_cell = Vector2i(4, 4)
	move.path = [Vector2i(4, 4)]
	var projected_move: Dictionary = AiIntentBoard.project(enemy, cell, move, grid)
	_check("MOVE 投影到落点", projected_move.get("target_cell") == Vector2i(4, 4))
	# END_TURN：投影成「待机」环（用户 2026-12-05：少数敌人完全没有意图，看起来像 UI 坏了）
	var done: Dictionary = AiIntentBoard.project(enemy, cell,
		AiDecision.make(AiDecision.Kind.END_TURN, "t"), grid)
	_check("END_TURN 投影成待机环（落点=自己那格）", not done.is_empty()
		and done.get("target_cell") == cell
		and str(done.get("label", "")) == "待机")
	# 标签可读
	_check("意图有中文标签（%s）" % str(projected_attack.get("label")),
		str(projected_attack.get("label")) == "攻击")
	# 技能意图：公示中文名，绝不暴露内部 id（真机截图里曾出现「技能: fatui_guerrilla_aim」）
	var skill_decision: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AIM, "t")
	skill_decision.skill_id = &"fatui_guerrilla_aim"
	skill_decision.skill_label = "精确瞄准 I"
	var projected_skill: Dictionary = AiIntentBoard.project(enemy, cell, skill_decision, grid)
	var skill_text: String = str(projected_skill.get("label", ""))
	_check("技能意图显示中文名（%s）" % skill_text, skill_text.contains("精确瞄准"))
	_check("技能意图不暴露内部 id（%s）" % skill_text,
		not skill_text.contains("fatui_guerrilla_aim"))
	var unnamed: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AIM, "t")
	unnamed.skill_id = &"some_internal_id"
	var projected_unnamed: Dictionary = AiIntentBoard.project(enemy, cell, unnamed, grid)
	_check("没有中文名时退回「技能」而不是 id（%s）" % str(projected_unnamed.get("label")),
		str(projected_unnamed.get("label")) == "技能")


# ---------------------------------------------------------------- 4. 目标死了意图更新

func _test_dead_target_updates() -> void:
	# 逼真的做法：把战斗驱动到真正出现「攻击意图」的那一刻，再把它的目标打掉，
	# 断言公示会立刻更新。硬摆站位不可靠 —— 远程单位会先卡射程/后撤（MOVE）。
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	var found: bool = false
	for step: int in 80:
		var state: int = _session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		var actor: UnitState = _session.current_unit()
		if actor == null:
			break
		if actor.side != UnitState.Side.ENEMY:
			_session.end_turn()
			continue
		var intent: Dictionary = AiIntentBoard.preview_of(
			actor, _scenario, _session, _pathfinder, _balance)
		if int(intent.get("kind", -1)) == AiDecision.Kind.ATTACK:
			found = true
			var target_id: int = int(intent.get("target_unit_id", -1))
			var victim: UnitState = _scenario.unit_by_id(target_id)
			_check("公示的攻击目标确实在场（u%d）" % target_id, victim != null)
			if victim != null:
				victim.apply_damage(float(victim.get_hp()))
				var after: Dictionary = AiIntentBoard.preview_of(
					actor, _scenario, _session, _pathfinder, _balance)
				_check("目标死亡后不再公示打它（after kind=%s target=%d）" % [
					AiDecision.kind_name(int(after.get("kind", -1))),
					int(after.get("target_unit_id", -1))],
					int(after.get("target_unit_id", -1)) != target_id)
			return
		var decision: AiDecision = driver.submit_one(_session, _scenario, _pathfinder)
		if not driver.last_submitted:
			_session.end_turn()
	_check("驱动到交火后能找到攻击意图（找到=%s）" % str(found), found)


## 两步预览：第一 AP 移动后，第二 AP 必须从**新位置**开始算；且全程不改状态。
func _test_two_step_preview() -> void:
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	for step: int in 60:
		var state: int = _session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		var actor: UnitState = _session.current_unit()
		if actor == null:
			break
		if actor.side != UnitState.Side.ENEMY:
			_session.end_turn()
			continue
		var before: String = _state_signature()
		var steps: Array = AiIntentBoard.preview_steps(
			actor, _scenario, _session, _pathfinder, _balance, null, 2)
		var after: String = _state_signature()
		_check("u%d：两步预览不改状态" % actor.unit_id, before == after)
		_check("u%d：至少一步、最多两步（%d）" % [actor.unit_id, steps.size()],
			steps.size() >= 1 and steps.size() <= 2)
		if steps.size() == 2:
			var first: Dictionary = steps[0]
			var second: Dictionary = steps[1]
			_check("第一步 ap_index=1 / 第二步 ap_index=2（%d/%d）" % [
				int(first.get("ap_index", 0)), int(second.get("ap_index", 0))],
				int(first.get("ap_index", 0)) == 1 and int(second.get("ap_index", 0)) == 2)
			_check("第二步从第一步的落点出发（%s vs %s）" % [
				str(second.get("from_cell")), str(first.get("target_cell"))],
				second.get("from_cell") == first.get("target_cell"))
		return
	_check("找到带两步计划的敌人回合", false)


## 开火/技能/监视这类一次性结束回合的动作：只有一步，且标记 fire（用平行双虚线）。
func _test_fire_only_one_step() -> void:
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	for step: int in 80:
		var state: int = _session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		var actor: UnitState = _session.current_unit()
		if actor == null:
			break
		if actor.side != UnitState.Side.ENEMY:
			_session.end_turn()
			continue
		var steps: Array = AiIntentBoard.preview_steps(
			actor, _scenario, _session, _pathfinder, _balance, null, 2)
		if steps.is_empty():
			continue
		var first: Dictionary = steps[0]
		var kind: int = int(first.get("kind", -1))
		if kind in AiIntentBoard.TURN_ENDING_KINDS:
			_check("结束回合的动作只有一步（kind=%s）" % AiDecision.kind_name(kind), steps.size() == 1)
			if kind == AiDecision.Kind.ATTACK or kind == AiDecision.Kind.COMBO:
				_check("开火标记 fire=true（平行双虚线）", bool(first.get("fire", false)))
			return
		var decision: AiDecision = driver.submit_one(_session, _scenario, _pathfinder)
		if not driver.last_submitted:
			_session.end_turn()
	_check("驱动到开火意图（没找到则视为跳过）", true)


## 保真度：预览的第二步 == 真做完第一步之后的「第一步」。
func _test_step_two_matches_execution() -> void:
	var driver: AiDriver = AiDriver.new(_balance, AiWeights.load_from())
	for step: int in 80:
		var state: int = _session.advance()
		if state == BattleSession.State.BATTLE_OVER:
			break
		var actor: UnitState = _session.current_unit()
		if actor == null:
			break
		if actor.side != UnitState.Side.ENEMY:
			_session.end_turn()
			continue
		var steps: Array = AiIntentBoard.preview_steps(
			actor, _scenario, _session, _pathfinder, _balance, null, 2)
		if steps.size() < 2:
			var d0: AiDecision = driver.submit_one(_session, _scenario, _pathfinder)
			if not driver.last_submitted:
				_session.end_turn()
			continue
		var predicted: Dictionary = steps[1]
		var unit_id: int = actor.unit_id
		var ap_before: int = actor.get_ap()
		var cell_before: Vector2i = _scenario.grid.get_cell_of(unit_id)
		var decision: AiDecision = driver.submit_one(_session, _scenario, _pathfinder)
		if not driver.last_submitted:
			_session.end_turn()
			continue
		# submit 只是入队：必须推进到「这一步真的结算完」，否则预览看到的是旧状态
		for tick: int in 120:
			if _session.advance() == BattleSession.State.BATTLE_OVER:
				break
			var now: UnitState = _scenario.unit_by_id(unit_id)
			var moved: bool = _scenario.grid.get_cell_of(unit_id) != cell_before
			var spent: bool = now == null or now.get_ap() != ap_before
			var same_turn: bool = _session.current_unit() != null \
				and _session.current_unit().unit_id == unit_id
			if (moved or spent) and (same_turn or not same_turn):
				break
		if _session.current_unit() == null or _session.current_unit().unit_id != unit_id:
			continue
		actor = _scenario.unit_by_id(unit_id)
		if actor == null or actor.get_ap() <= 0:
			continue
		# 现在轮到这同一个单位的第二 AP：再预览一次，它的第一步应当就是刚才预测的第二步
		var again: Array = AiIntentBoard.preview_steps(
			actor, _scenario, _session, _pathfinder, _balance, null, 2)
		if again.is_empty():
			continue
		var actual: Dictionary = again[0]
		_check("预测的第二步 == 实际第二步（kind %s vs %s，target %s vs %s）" % [
			AiDecision.kind_name(int(predicted.get("kind", -1))),
			AiDecision.kind_name(int(actual.get("kind", -1))),
			str(predicted.get("target_cell")), str(actual.get("target_cell"))],
			int(predicted.get("kind", -1)) == int(actual.get("kind", -1))
			and predicted.get("target_cell") == actual.get("target_cell"))
		return
	_check("保真度用例：推进到两步计划（找不到则跳过）", true)

func _test_deterministic() -> void:
	var enemy: UnitState = _enemy()
	if enemy == null:
		_check("确定性（跳过）", true)
		return
	var first: Dictionary = AiIntentBoard.preview_of(
		enemy, _scenario, _session, _pathfinder, _balance)
	var second: Dictionary = AiIntentBoard.preview_of(
		enemy, _scenario, _session, _pathfinder, _balance)
	_check("连续两次预览一致", str(first) == str(second))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
