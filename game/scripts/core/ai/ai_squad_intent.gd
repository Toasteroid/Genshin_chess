class_name AiSquadIntent
extends RefCounted
## 逻辑层：战略层「这一波整体打什么算盘」——一个**极小的行为树**。
##
## 为什么现在才加：单位级效用决策（TacticalAi + 风格模块）已经能打好每一手，
## 缺的是「整波统一意图」这种信息（伏击波要守、清场波要压、被压制时要缩）。
## 按用户口径「只在需要时」：本层默认关闭（AiWeights.squad_intent_enabled=false），
## 关卡/遭遇需要时在 profile 里打开，只调**权重乘数**，不碰单位级决策。
##
## 行为树形状（选择器 Selector：第一个满足条件的行为胜出）：
##   root(Selector)
##     ├─ 条件：被压制（人数劣势 或 有人残血）      → 行为 HOLD（收拢、吃掩体、别再冒进）
##     ├─ 条件：有可见敌人 且 人数不劣势             → 行为 PUSH（压上去、集火）
##     └─ 兜底                                       → 行为 HOLD
## 说明：这是数据/条件驱动的选择器，不是往 TacticalAi 里加 if ——
## 单位级决策完全不知道「意图」存在，只拿到一组权重乘数。

enum Intent { PUSH, HOLD }

## 情境快照（纯值对象，便于单测与日志）
class Situation extends RefCounted:
	var allies_alive: int = 0
	var enemies_alive: int = 0
	var wounded_allies: int = 0
	var enemies_visible: int = 0

	func outnumbered() -> bool:
		return enemies_alive > allies_alive

	func label() -> String:
		return "我方%d 敌方%d 残血%d 可见%d" % [
			allies_alive, enemies_alive, wounded_allies, enemies_visible]


## 行为树本体：返回本回合的意图。纯函数、无状态。
static func select(situation: Situation) -> int:
	if situation == null:
		return Intent.HOLD
	# 条件 1：被压制 -> HOLD
	if situation.outnumbered() or situation.wounded_allies > 0:
		return Intent.HOLD
	# 条件 2：有可见敌人且人数不劣势 -> PUSH
	if situation.enemies_visible > 0:
		return Intent.PUSH
	# 兜底：HOLD
	return Intent.HOLD


## 意图 -> 权重乘数。缺省 1.0（不改任何行为）。
## 键与 TacticalPosition 的打分项对应：band / guard / approach / overwatch / fire。
static func weight_multipliers(intent: int) -> Dictionary:
	match intent:
		Intent.PUSH:
			return {
				"band": 1.0,
				"guard": 0.7,        # 压上去：没那么怕被看见
				"approach": 2.0,     # 打不到就更快地压上
				"overwatch": 0.8,
				"fire": 1.2,
			}
		_:
			return {
				"band": 1.15,        # 守：更愿意待在射程边缘
				"guard": 1.6,        # 守：更看重掩体/不被看见
				"approach": 0.6,     # 守：不主动拉近
				"overwatch": 1.3,    # 守：更愿意卡点监视
				"fire": 1.0,
			}


static func intent_name(intent: int) -> String:
	match intent:
		Intent.PUSH:
			return "PUSH"
		Intent.HOLD:
			return "HOLD"
	return "UNKNOWN"


## 按场景现算情境快照（只读；供调用方在回合开始时取一次）。
static func situation_of(scenario: BattleScenario, grid: GridState, side: int,
		wounded_ratio: float = 0.5) -> Situation:
	var situation: Situation = Situation.new()
	if scenario == null or grid == null:
		return situation
	for unit: UnitState in scenario.units:
		if not unit.is_active():
			continue
		if unit.side == side:
			situation.allies_alive += 1
			var max_hp: int = unit.get_max_hp()
			if max_hp > 0 and float(unit.get_hp()) / float(max_hp) < wounded_ratio:
				situation.wounded_allies += 1
		else:
			situation.enemies_alive += 1
	return situation
