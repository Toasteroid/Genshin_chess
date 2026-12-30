class_name ControlFormula
extends RefCounted
## 沃雅妮莎【伴尔共沦】的成功率与限制（纯函数，参数来自单位属性/位阶）。
##
## 依据 doc/人物技能/沃雅妮莎.md：
##   初始 115% 基础命中率，敌人每 1 点意志降低 1%；
##   不可控制 BOSS 与位阶 Inscribed 的敌人（Normal/Elite 可以）。

## 默认值 = 沃雅妮莎【伴尔共沦】口径（115% 基础 - 每点意志 1%）。
## 敌方【心灵的终结】/【心灵的终结·I】用同一公式，只把基础概率换成 90% / 100%（技能 JSON 的 chance_base）。
const DEFAULT_BASE: float = 1.15
const DEFAULT_WILL_PENALTY: float = 0.01


static func success_chance(
	target_will: float,
	base: float = DEFAULT_BASE,
	will_penalty: float = DEFAULT_WILL_PENALTY
) -> float:
	return clampf(base - maxf(0.0, target_will) * maxf(0.0, will_penalty), 0.0, 1.0)


## 位阶门槛：非 BOSS / 非 Inscribed
static func can_control(rank: String) -> bool:
	var normalized: String = rank.strip_edges().to_lower()
	return normalized != "inscribed" and normalized != "boss"
