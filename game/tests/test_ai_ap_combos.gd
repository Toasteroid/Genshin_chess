extends SceneTree
## AI 两个 AP 的所有组合（攻击 / 技能 / 移动）——公示必须覆盖它真要做的每一手。
##
## 用户报障（2026-12-06）：两个 AP 是「技能 + 移动」时，意图只显示技能（而且是黄圈）。
## 根因：预览第二手时没有模拟「第一手把技能用掉了」，AI 的选技能门槛（CD）看不出它刚放过，
## 于是第二手又挑同一个技能 -> 两段同格（黄圈盖住蓝圈），真正的移动根本没被公示。
##
## 本套件从**规则层**逐种决策穷举（缺陷就在这一层），再用真场景做专项回归：
##   ① 每种 Kind 的「是否结束回合」与 AP 代价（决定还能不能有第二段、第二段是什么）；
##   ② 每种 Kind 的显示形态（蓝/黄序号、路径、是否开火双线、目标格）；
##   ③ 专项：0 AP 自身技能 + 满 AP 的敌人必须公示「技能(蓝) + 移动(黄)」两段；
##   ④ 移动 + 攻击：第二段从第一段落点出发、目标格不同、画开火双线。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== AI 两 AP 组合：攻击 / 技能 / 移动 的公示规则 ===")
	_scene = Scene.instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(8)
	for i: int in 3:
		_scene.story_runner.skip_chapter()
		await _frames(2)
	_scene._story_battle_start()
	await _frames(8)
	await _scene._advance_until_player_turn()
	_test_ends_turn_and_cost()
	_test_display_shapes()
	_test_skill_then_move()
	_test_move_then_attack()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	_scene.queue_free()
	await _frames(2)
	quit(1 if _failures > 0 else 0)


## ① 是否结束回合 + AP 代价：决定「还能不能有第二段」
func _test_ends_turn_and_cost() -> void:
	var scenario = _scene.scenario
	var actor: UnitState = _find_enemy_with_skill(scenario)
	_check("找到带主动技能的敌人（规则表用）", actor != null)
	if actor == null:
		return
	for kind: int in [AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO,
			AiDecision.Kind.OVERWATCH, AiDecision.Kind.END_TURN]:
		var decision: AiDecision = AiDecision.make(kind, "unit_test")
		_check("%s 会结束回合（只有蓝段）" % AiDecision.kind_name(kind),
			AiIntentBoard._ends_turn(decision, actor, scenario))
	for kind2: int in [AiDecision.Kind.MOVE, AiDecision.Kind.RELOAD, AiDecision.Kind.HEAL,
			AiDecision.Kind.OPEN_DOOR]:
		var decision2: AiDecision = AiDecision.make(kind2, "unit_test")
		_check("%s 不结束回合（可以有黄段）" % AiDecision.kind_name(kind2),
			not AiIntentBoard._ends_turn(decision2, actor, scenario))
	var checked: int = 0
	for raw: Variant in scenario.character_skills_of(actor.unit_id):
		var skill: CharacterSkill = raw as CharacterSkill
		if skill == null or skill.is_passive():
			continue
		var skill_decision: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AIM, "unit_test")
		skill_decision.skill_id = skill.id
		_check("技能 %s 的 AP 代价 == 数据（%d）" % [str(skill.id), skill.ap_cost],
			AiIntentBoard._ap_cost_of(skill_decision, actor, scenario) == maxi(0, skill.ap_cost))
		_check("技能 %s 是否结束回合 == 数据（%s）" % [str(skill.id), str(skill.ends_turn)],
			AiIntentBoard._ends_turn(skill_decision, actor, scenario) == skill.ends_turn)
		checked += 1
	_check("至少核对了 1 个敌方技能（%d）" % checked, checked >= 1)


## ② 显示形态
func _test_display_shapes() -> void:
	var scenario = _scene.scenario
	var actor: UnitState = _find_enemy_with_skill(scenario)
	if actor == null:
		return
	var cell: Vector2i = _scene.grid.get_cell_of(actor.unit_id)
	var dest: Vector2i = _free_neighbour(cell)
	var move_step: Dictionary = AiIntentBoard._step_of(actor, cell,
		_decision_move(dest), _scene.grid, 1)
	_check("移动段：ap_index=1（蓝）", int(move_step.get("ap_index", 0)) == 1)
	_check("移动段：不是开火双线", not bool(move_step.get("fire", true)))
	var move_path: Array = move_step.get("path", []) as Array
	_check("移动段：路径含起点（%s）" % str(move_path),
		move_path.size() == 2 and move_path[0] == cell)
	_check("移动段：目标格 = 落点", move_step.get("target_cell") == dest)
	var target: UnitState = null
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			target = unit
			break
	if target != null:
		var attack_step: Dictionary = AiIntentBoard._step_of(actor, cell,
			_decision_attack(target.unit_id), _scene.grid, 2)
		_check("攻击段：ap_index=2（黄）", int(attack_step.get("ap_index", 0)) == 2)
		_check("攻击段：画开火双线", bool(attack_step.get("fire", false)))
		_check("攻击段：目标格 = 目标脚下",
			attack_step.get("target_cell") == _scene.grid.get_cell_of(target.unit_id))
		_check("攻击段：标签是攻击", str(attack_step.get("label", "")) == "攻击")
	var skill: CharacterSkill = _first_active_skill(actor, scenario)
	if skill != null:
		var skill_decision: AiDecision = AiDecision.make(AiDecision.Kind.SKILL_AIM, "unit_test")
		skill_decision.skill_id = skill.id
		skill_decision.skill_label = skill.display_name
		var skill_step: Dictionary = AiIntentBoard._step_of(actor, cell, skill_decision, _scene.grid, 1)
		_check("技能段：目标格 = 自己脚下", skill_step.get("target_cell") == cell)
		_check("技能段：标签是技能中文名（%s）" % str(skill_step.get("label", "")),
			str(skill_step.get("label", "")) == skill.display_name)
		_check("技能段：不是开火双线", not bool(skill_step.get("fire", true)))
	_check("蓝/黄颜色不同", IntentStyle.color_of(1) != IntentStyle.color_of(2))


## ③ 专项回归（用户报障）
func _test_skill_then_move() -> void:
	var scenario = _scene.scenario
	var actor: UnitState = _find_enemy_with_skill(scenario)
	_check("找到用于「技能+移动」的敌人", actor != null)
	if actor == null:
		return
	var saved_ap: int = actor.get_ap()
	actor.begin_turn(2)
	var plan: Array = _scene._preview_steps_for(actor)
	actor.set_ap(saved_ap)
	_check("满 AP 时公示 3 手（技能 + 两次移动，实际 %d 手：%s）" % [plan.size(), _describe(plan)],
		plan.size() >= 3)
	if plan.size() < 3:
		return
	# 用户口径（2026-12-06 明确）：精确瞄准(0AP) 和第一次移动都是**蓝**，第二次移动是**黄**
	var first: Dictionary = plan[0] as Dictionary
	var second: Dictionary = plan[1] as Dictionary
	var third: Dictionary = plan[2] as Dictionary
	_check("第一手是技能（%s）" % str(first.get("label", "")),
		str(first.get("label", "")) not in ["移动", "攻击", "待机"])
	_check("第一手是蓝（ap_index=%d）" % int(first.get("ap_index", 0)),
		int(first.get("ap_index", 0)) == 1)
	_check("第二手是第一次移动（%s）" % str(second.get("label", "")), str(second.get("label", "")) == "移动")
	_check("第一次移动也是蓝（ap_index=%d）" % int(second.get("ap_index", 0)),
		int(second.get("ap_index", 0)) == 1)
	_check("第二次移动被画出来了（%s）" % str(third.get("label", "")), str(third.get("label", "")) == "移动")
	_check("第二次移动是黄（ap_index=%d）" % int(third.get("ap_index", 0)),
		int(third.get("ap_index", 0)) == 2)
	_check("第二次移动带真实路径（%d 格）" % (third.get("path", []) as Array).size(),
		(third.get("path", []) as Array).size() >= 2)
	_check("三手目标格两两不同（不会叠成黄圈）",
		first.get("target_cell") != second.get("target_cell")
			and second.get("target_cell") != third.get("target_cell"))
	# 颜色只看「已经花掉几个 AP」：花掉 1 AP 之后剩下的手全是黄
	var after_spent: Array = _scene._preview_steps_for(actor, 1)
	var all_yellow: bool = not after_spent.is_empty()
	for raw: Variant in after_spent:
		if int((raw as Dictionary).get("ap_index", 0)) != 2:
			all_yellow = false
	_check("已经花掉 1 AP 时，剩下的手全是黄（%d 手）" % after_spent.size(), all_yellow)
	# 花掉 2 AP（这一回合到此为止）：就算还有余手也必须是黄的，绝不能出现「蓝手」
	var spent_all: Array = _scene._preview_steps_for(actor, 2)
	var still_blue: int = 0
	for raw2: Variant in spent_all:
		if int((raw2 as Dictionary).get("ap_index", 0)) == 1:
			still_blue += 1
	_check("已花 2 AP 时不再出现蓝手（%d 手，蓝 %d）" % [spent_all.size(), still_blue], still_blue == 0)


## ④ 移动 + 攻击
func _test_move_then_attack() -> void:
	var scenario = _scene.scenario
	var actor: UnitState = _find_enemy_with_skill(scenario)
	if actor == null:
		return
	var cell: Vector2i = _scene.grid.get_cell_of(actor.unit_id)
	var dest: Vector2i = _free_neighbour(cell)
	var target: UnitState = null
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			target = unit
			break
	if dest.x < 0 or target == null:
		_check("移动 + 攻击用例的前置条件（落点/目标）", false)
		return
	var move_step: Dictionary = AiIntentBoard._step_of(actor, cell, _decision_move(dest), _scene.grid, 1)
	var attack_step: Dictionary = AiIntentBoard._step_of(actor, dest,
		_decision_attack(target.unit_id), _scene.grid, 2)
	_check("移动 -> 攻击：两段目标格不同", move_step.get("target_cell") != attack_step.get("target_cell"))
	_check("移动 -> 攻击：第二段从第一段落点出发（%s）" % str(attack_step.get("from_cell", "")),
		attack_step.get("from_cell") == dest)
	_check("移动 -> 攻击：第二段是开火双线", bool(attack_step.get("fire", false)))
	_check("移动 -> 攻击：两段序号 1/2", int(move_step.get("ap_index", 0)) == 1
		and int(attack_step.get("ap_index", 0)) == 2)


func _decision_move(dest: Vector2i) -> AiDecision:
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.MOVE, "unit_test")
	decision.dest_cell = dest
	decision.path = [dest] as Array[Vector2i]
	return decision


func _decision_attack(target_id: int) -> AiDecision:
	var decision: AiDecision = AiDecision.make(AiDecision.Kind.ATTACK, "unit_test")
	decision.target_unit_id = target_id
	return decision


# ---------------------------------------------------------------- 工具
func _find_enemy_with_skill(scenario) -> UnitState:
	for unit: UnitState in scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		if _first_active_skill(unit, scenario) != null:
			return unit
	return null


func _first_active_skill(unit: UnitState, scenario) -> CharacterSkill:
	for raw: Variant in scenario.character_skills_of(unit.unit_id):
		var skill: CharacterSkill = raw as CharacterSkill
		if skill != null and not skill.is_passive():
			return skill
	return null


func _free_neighbour(cell: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var target: Vector2i = cell + offset
		if not _scene.grid.is_inside(target) or _scene.grid.is_prop(target):
			continue
		if _scene.grid.get_occupant(target) == -1 and _scene.grid.is_terrain_walkable(target):
			return target
	return Vector2i(-1, -1)


func _describe(steps: Array) -> String:
	var parts: Array[String] = []
	for raw: Variant in steps:
		var st: Dictionary = raw as Dictionary
		parts.append("%s(ap%d,%s,n%d)" % [str(st.get("label", "")), int(st.get("ap_index", 0)),
			str(st.get("target_cell", "")), (st.get("path", []) as Array).size()])
	return ", ".join(parts)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
