class_name AiCombatStyle
extends RefCounted
## 逻辑层：AI 战斗风格模块的**通用接口**（v2.1，2026-12-05）。
##
## 为什么要拆模块：
##   远程（卡射程边缘/后撤）与近战（冲脸贴人）本质是两套站位逻辑；以后一定会有
##   「特殊的敌人 / 特殊的我方单位」（自爆、炮台、绕后、只打精英……）。
##   把这些差异关在**一个模块**里，新增特殊逻辑 = 新增一个模块并登记，
##   而不是在 TacticalAi / TacticalPosition 里加 if。
##
## 约定（全部是静态方法，模块无状态、可复用、可单测）：
##   id()              : 风格 id（数据里 ai_style 用它选模块；&"" 表示自动）
##   matches()         : 自动匹配（没写 ai_style 时按武器/单位判断）
##   band_value()      : 站位价值（射程带 / 冲锋距离）——**主要扩展点**
##   target_bonus()    : 目标选择的额外偏好（默认 0；特殊单位可覆盖）
##   move_reason()     : 决策原因文案（战报/日志可读）
##   allow_door_route(): 打不到人时是否允许走「门可穿越最短路」兜底
##
## 新增一个模块的步骤：
##   1. 复制 ai_style_ranged.gd 改 id/matches/band_value；
##   2. 在 AiStyleRegistry.BUILTIN 里登记（或运行时 register() —— 测试就这么插桩）；
##   3. 单位数据里写 "ai_style": "<id>" 即可启用。
## 本接口**不涉及**战斗公式、不读写棋盘：数值一律来自 AiWeights。

## 风格 id；&"" 表示「不是具体风格」（接口本身不实现 matches）。
static func id() -> StringName:
	return &""


## 该模块能否自动接这个单位（武器/单位属性判定）。没写 ai_style 时按顺序试。
static func matches(_actor: UnitState, _weapon: WeaponState) -> bool:
	return false


## 站在 cell 的站位价值（正=好位置）。targets 是全部敌人。
## 这个模块的「射程带」是否必须先有视线才算数。
##   远程 = true（隔着墙没有射程带可言，硬算会把 AI 骗到墙角）
##   近战 = false（冲锋距离本身就是意义，隔着墙也要朝门走）
static func band_uses_los() -> bool:
	return false


## route_steps：到最近敌人的**路线距离**（沿可走格、门可开）；0 = 调用方没有距离场，
## 模块退回自己的度量（直线/切比雪夫）。生产里一律传路线距离 —— 见 AiPathField。
static func band_value(_cell: Vector2i, _targets: Array, _grid: GridState,
		_weapon: WeaponState, _weights: AiWeights, route_steps: int = 0) -> float:
	return 0.0


## 目标选择的额外偏好分（叠加在 AiTargetScorer 的 DPR 分上）。
static func target_bonus(_preview: AttackResolver.VolleyPreview, _target: UnitState,
		_weights: AiWeights) -> float:
	return 0.0


## 走位决策的原因文案（写进 AiDecision.reason，便于战报与排查）。
static func move_reason() -> String:
	return "tactical_move"


## 贪心扫不到出路时，是否允许走「门可穿越最短路」兜底。
static func allow_door_route() -> bool:
	return true


## 是否「显形后立刻逃跑」：阶段策略（如幽灵）在失去不可被攻击状态时优先拉开距离。
static func flee_when_revealed() -> bool:
	return false


## 模块自述（日志/测试断言用）。
static func describe() -> String:
	return "%s(%s)" % [id(), "通用接口"]
