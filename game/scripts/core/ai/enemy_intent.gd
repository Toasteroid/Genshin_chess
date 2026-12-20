class_name EnemyIntent
extends RefCounted
## 逻辑层：敌人「下一手」的意图图标（用户 2026-12-06 极简口径）。
##
## 只回答一个问题：这个敌人**下一步会做什么**。四个图标穷举全部决策：
##   move   移动
##   shoot  开火（主武器 / 副武器 / 近战都算）
##   wait   待机（结束回合）
##   other  其它一切（监视 / 技能 / 换弹 / 治疗 / 开门）
##
## 与执行器同源：输入走 AiDriver.preview_inputs()，决策走 AiBrain.decide()，
## 所以「图标 == 它真要做的事」。不做逐 AP 预览、不画线、不预测第二手。

const ICON_MOVE: StringName = &"move"
const ICON_SHOOT: StringName = &"shoot"
const ICON_WAIT: StringName = &"wait"
const ICON_OTHER: StringName = &"other"
const ICON_DIR: String = "res://assets/ui/button/enemy_intent"
const ICONS: Array[StringName] = [ICON_MOVE, ICON_SHOOT, ICON_WAIT, ICON_OTHER]

static var _textures: Dictionary = {}


## 决策 -> 图标。穷举所有 Kind（新增 Kind 时编译器不会提醒，所以这里用 _ 兜 other，
## 并在 test_enemy_intent_icon 里逐个 Kind 枚举断言）。
static func icon_of(decision: AiDecision) -> StringName:
	if decision == null:
		return ICON_OTHER
	match decision.kind:
		AiDecision.Kind.MOVE:
			return ICON_MOVE
		AiDecision.Kind.ATTACK, AiDecision.Kind.COMBO:
			return ICON_SHOOT
		AiDecision.Kind.END_TURN:
			return ICON_WAIT
		_:
			return ICON_OTHER


## 图标对应的贴图路径（非法图标返回空串，调用方据此跳过绘制，不静默画错图）。
static func texture_path_of(icon: StringName) -> String:
	if not ICONS.has(icon):
		return ""
	return "%s/%s.png" % [ICON_DIR, String(icon)]


static func texture_of(icon: StringName) -> Texture2D:
	if not ICONS.has(icon):
		return null
	var path: String = texture_path_of(icon)
	if _textures.has(path):
		return _textures[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_textures[path] = tex
	return tex


## 这个单位「下一手」会做什么（图标）。拿不到决策时返回空串（调用方不画）。
static func of_unit(actor: UnitState, scenario: BattleScenario, session: BattleSession,
		pathfinder: BattlePathfinder, balance: CombatBalance, p_inputs: Dictionary) -> StringName:
	var decision: AiDecision = decide_next(actor, scenario, session, pathfinder, balance, p_inputs)
	if decision == null:
		return &""
	return icon_of(decision)


## 和 AiDriver.submit_one() **同一批输入**算一次决策（不提交、不改状态）。
static func decide_next(actor: UnitState, scenario: BattleScenario, session: BattleSession,
		pathfinder: BattlePathfinder, balance: CombatBalance, p_inputs: Dictionary) -> AiDecision:
	if actor == null or scenario == null or session == null or pathfinder == null:
		return null
	if not actor.is_active():
		return null
	var grid: GridState = scenario.grid
	if grid == null or not grid.has_unit(actor.unit_id):
		return null
	if p_inputs.is_empty():
		return null
	var weights: AiWeights = scenario.ai_weights_of(actor.unit_id)
	if weights == null:
		weights = AiWeights.load_from()
	return AiBrain.decide(
		actor, grid.get_cell_of(actor.unit_id), scenario.main_weapon_of(actor.unit_id),
		pathfinder, p_inputs.get("targets", []), grid,
		Callable(grid, "cell_kind_at"), balance, weights, p_inputs.get("allies", []),
		scenario.character_skills_of(actor.unit_id), scenario.ai_style_of(actor.unit_id),
		p_inputs.get("danger", null) as AiDangerMap,
		p_inputs.get("intent_mult", {}),
		p_inputs.get("field", null) as AiPathField, scenario)
