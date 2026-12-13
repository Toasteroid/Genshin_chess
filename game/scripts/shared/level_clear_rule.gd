class_name LevelClearRule
extends RefCounted
## 关卡「怎么算结束」的**唯一**判据（AGENTS §15.5 判例表「关卡结束条件」）。
##
## 用户口径（2026-12-13）：结束条件和**关卡类型**有关 ——
##   annihilation 歼灭型：敌人全灭（vol1 妖精村）
##   rescue       营救型：救够人 / 幸存者全部解决（vol2 贝特佳勒湖）
##   defense      防御型：守住 N 回合且守护目标存活（未来）
##   survival     生存型：撑过 N 回合（未来）
##
## 数据在关卡 JSON 顶层：
##   "clear": {"type": "rescue", "required": 3, "tiers": [...]}
##   "clear": {"type": "annihilation"}
##   "clear": {"type": "defense", "rounds": 10}
##
## 为什么放在 shared：规则是纯函数（只吃一个 ctx 字典），core（会话）与 systems（内容校验）都要用它，
## 而 systems 不许引用 core（AGENTS §8.1 单向依赖）。shared 零出边，两边都能依赖。
## 场景/剧本**不得**再写第二套「什么时候结束」的判断（比如「敌方全灭 = 胜」）。
## 新类型 = 在这里加一个分支 + 数据；禁止在场景里 if level_id。

const ANNIHILATION: String = "annihilation"
const RESCUE: String = "rescue"
const DEFENSE: String = "defense"
const SURVIVAL: String = "survival"
const TYPES: Array[String] = [ANNIHILATION, RESCUE, DEFENSE, SURVIVAL]

var type: String = ""
## 剧本闸门：什么时候允许判定结束（剧本关才有意义）
##   battle_start = 剧本喊「开战」之后才判（营救型：边打边救）
##   story_end    = 整段剧本跑完才判（歼灭型：vol1 的波次在剧本里刷，提前判会半路收摊）
##   story_start  = 一开始就判（边演边守的类型）
const GATE_BATTLE_START: String = "battle_start"
const GATE_STORY_END: String = "story_end"
const GATE_STORY_START: String = "story_start"
const GATES: Array[String] = [GATE_BATTLE_START, GATE_STORY_END, GATE_STORY_START]
var gate: String = GATE_BATTLE_START
## rescue：通关所需人数；defense / survival：需要撑/守的回合数
var required: int = 0
var rounds: int = 0
## rescue：**打到这里就收摊**（默认取最高档）——它和 required 不是一回事：
## required 是「通没通关」的线，finish_at 是「还要不要继续救」的线。
var finish_at: int = 0
var errors: Array[String] = []


## 从关卡数据读（没有 clear 段 = 装配错误，不静默退回旧行为）
static func from_level(level: Dictionary) -> LevelClearRule:
	var raw: Variant = level.get("clear", null)
	return from_data(raw)


static func from_data(raw: Variant) -> LevelClearRule:
	var rule := LevelClearRule.new()
	if raw == null:
		rule.errors.append("关卡缺少 clear 段：结束条件必须显式声明（歼灭/营救/防御/生存）")
		return rule
	if not (raw is Dictionary):
		rule.errors.append("clear 段不是字典：%s" % str(raw))
		return rule
	var data: Dictionary = raw as Dictionary
	rule.type = str(data.get("type", ""))
	if not TYPES.has(rule.type):
		rule.errors.append("未知的结束条件类型「%s」（允许：%s）" % [rule.type, ", ".join(TYPES)])
		return rule
	rule.gate = str(data.get("gate", GATE_BATTLE_START))
	if not GATES.has(rule.gate):
		rule.errors.append("未知的剧本闸门「%s」（允许：%s）" % [rule.gate, ", ".join(GATES)])
	match rule.type:
		RESCUE:
			rule.required = maxi(1, int(data.get("required", 0)))
			rule.finish_at = rule.required
			for entry: Variant in (data.get("tiers", []) as Array):
				if entry is Dictionary:
					rule.finish_at = maxi(rule.finish_at, int((entry as Dictionary).get("rescued", 0)))
		DEFENSE, SURVIVAL:
			rule.rounds = maxi(1, int(data.get("rounds", 0)))
	return rule


func is_valid() -> bool:
	return errors.is_empty()


func opens_at_story_start() -> bool:
	return gate == GATE_STORY_START


func opens_at_battle_start() -> bool:
	return gate == GATE_BATTLE_START


func opens_at_story_end() -> bool:
	return gate == GATE_STORY_END


func label() -> String:
	match type:
		ANNIHILATION: return "歼灭"
		RESCUE: return "营救"
		DEFENSE: return "防御"
		SURVIVAL: return "生存"
	return "未知"


## ctx 由 BattleSession 提供（唯一所有者是会话，规则只读）：
##   rescued / survivors_remaining / enemies_alive / pending_spawns / players_active / round / protected_alive
func complete(ctx: Dictionary) -> bool:
	if not is_valid():
		return false
	match type:
		ANNIHILATION:
			return int(ctx.get("enemies_alive", 0)) <= 0 and int(ctx.get("pending_spawns", 0)) <= 0
		RESCUE:
			var rescued: int = int(ctx.get("rescued", 0))
			var remaining: int = int(ctx.get("survivors_remaining", 0))
			# 全部解决（救走或死光）→ 收摊；或者已经救到最高档 → 不必再等
			return remaining <= 0 or (finish_at > 0 and rescued >= finish_at)
		DEFENSE:
			return int(ctx.get("round", 0)) > rounds and bool(ctx.get("protected_alive", true))
		SURVIVAL:
			return int(ctx.get("round", 0)) > rounds
	return false


## 结束时的结果标签（只允许 victory / defeat：HUD、存档、横幅都按这两个走）。
## 营救型：收摊时没救够 required = 失败（但关卡确实结束了，由 complete() 判定）。
func outcome(ctx: Dictionary) -> String:
	if type == RESCUE and int(ctx.get("rescued", 0)) < required:
		return "defeat"
	return "victory"


func failed(ctx: Dictionary) -> bool:
	if not is_valid():
		return false
	if int(ctx.get("players_active", 0)) <= 0:
		return true
	if type == DEFENSE and not bool(ctx.get("protected_alive", true)):
		return true
	return false


## 给 HUD / 结算页的一句话（不含数值，数值走 MissionObjectives）
func summary() -> String:
	match type:
		ANNIHILATION: return "歼灭全部敌人"
		RESCUE: return "救出至少 %d 名幸存者" % required
		DEFENSE: return "守住 %d 回合" % rounds
		SURVIVAL: return "撑过 %d 回合" % rounds
	return "结束条件未知"
