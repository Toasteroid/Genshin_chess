class_name ReactionModule
extends InterruptSource
## 逻辑层：回合外行动（反应）的**模块基类**。
##
## 用户要求：每个回合外行动都做成**单独的模块**插进去，以维持高内聚低耦合。
## 因此本基类只规定「一个反应模块必须回答的问题」，具体逻辑全在子类：
##
##   module_id()        我是谁（唯一 ID，便于日志与存档）
##   reaction_points()  我关心哪些插入点（InterruptContext.Point 列表）
##   ap_policy()        我的 AP 政策（不耗 AP / 耗全部 / 必须满 AP 才能开）
##   can_trigger()      当前这个插入点，我要不要触发（只看状态）
##   build_actions()    要触发就产出要插队的行动
##
## BattleDirector 只认识 InterruptSource，不知道任何具体反应类型。
## 新增一种回合外行动 = 新增一个 ReactionModule 子类 + 在注册处登记，
## 不需要改动战斗流程、行动栈或任何其他模块。
##
## 已知的回合外行动（全部走这一套，不写特例）：
##   监视 / 借机攻击 / 长柄武器矛墙反击 / 结阵集体反击 / 与队友的连携行动 …


## AP 政策。多数反应技能会「立刻消耗全部 AP 并结束自己回合」，
## 其中一部分还要求必须以满 AP 状态开启，因此政策必须可配。
enum ApPolicy {
	NONE,           ## 不消耗 AP（如借机攻击）
	ALL_REMAINING,  ## 消耗全部剩余 AP（AP >= 1 即可开启）
	REQUIRE_FULL,   ## 必须满 AP 才能开启，开启后消耗全部
}


## 满 AP 的数值（C5：恒为常量 2）。REQUIRE_FULL 用得上。
var full_ap: int = 2

# ---------------------------------------------------------------- 配置化（T-103）
## 这条反应来自哪份配置（data/reactions/<id>.json）。空 = 代码里直接 new 的。
var definition_id: StringName = &""
var definition_label: String = ""
## 条件语言（ARCHITECTURE §10）。null = 无条件，等价于永远成立。
var condition: Variant = null
## 配置覆盖：非空则覆盖子类的默认插入点 / AP 政策（A-03：政策必须可配）。
var reaction_points_override: Array[int] = []
var ap_policy_override: int = -1


## 生效的插入点：配置优先，否则用子类的默认。
func effective_points() -> Array:
	if not reaction_points_override.is_empty():
		return reaction_points_override
	return reaction_points()


## 生效的 AP 政策：配置优先，否则用子类的默认。
func effective_ap_policy() -> int:
	if ap_policy_override >= 0:
		return ap_policy_override
	return ap_policy()


# ---------------------------------------------------------------- 子类必须回答的问题

func module_id() -> String:
	return "reaction"


func reaction_points() -> Array:
	return []


func ap_policy() -> int:
	return ApPolicy.NONE


## 这个模块属于哪个单位（用于 AP 政策校验）。无主模块返回 null。
func owner_unit() -> UnitState:
	return null


func can_trigger(_context: InterruptContext) -> bool:
	return false


func build_actions(_context: InterruptContext) -> Array:
	return []


# ---------------------------------------------------------------- 基类统一实现

## BattleDirector 的入口。先过插入点过滤，再过 AP 政策，再过**条件闸门**，最后问子类要不要触发。
##
## 条件闸门（T-103）是「角色技能五花八门的触发条件」的唯一落点：
## 新增一个条件（血量低于 X / 士气低于 Y / 某技能开启时…）= 改 data/reactions/*.json，
## 不在这里加分支（AGENTS §8.6）。
func poll(context: InterruptContext) -> Array:
	if not effective_points().has(context.point):
		return []
	if not ap_policy_allows():
		return []
	if not conditions_met(context):
		return []
	if not can_trigger(context):
		return []
	return build_actions(context)


## 条件是否成立。没有配条件 = 成立。
## 事实快照由 core 组装（ConditionFactsBuilder），求值是 systems/conditions 的纯函数（A-12）。
func conditions_met(context: InterruptContext) -> bool:
	if condition == null:
		return true
	var facts: ConditionContext = ConditionFactsBuilder.for_interrupt(
		owner_unit(), context, Callable(self, "lookup_unit_for_conditions"))
	return ConditionEval.matches(condition, facts)


## 条件求值需要的「按 id 找单位」。子类有查找器就覆写它（监视模块有 unit_lookup）。
func lookup_unit_for_conditions(_unit_id: int) -> UnitState:
	return null


## AP 政策是否允许本模块开启。
func ap_policy_allows() -> bool:
	var unit: UnitState = owner_unit()
	# 倒地 / 死亡 / 已撤离的单位不能发起任何反应，哪怕政策是「不消耗 AP」。
	if unit != null and not unit.is_active():
		return false
	match effective_ap_policy():
		ApPolicy.NONE:
			return true
		ApPolicy.ALL_REMAINING:
			return unit != null and unit.get_ap() >= 1
		ApPolicy.REQUIRE_FULL:
			return unit != null and unit.get_ap() >= full_ap
		_:
			return true


## 按政策扣 AP。NONE 不动；其余归零。
func consume_ap() -> void:
	if effective_ap_policy() == ApPolicy.NONE:
		return
	var unit: UnitState = owner_unit()
	if unit != null:
		unit.set_ap(0)


func label() -> String:
	return module_id()
