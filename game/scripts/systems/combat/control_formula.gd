class_name ControlFormula
extends RefCounted
## 沃雅妮莎【伴尔共沦】的成功率与限制（纯函数，参数来自单位属性/位阶）。
##
## 依据 doc/人物技能/沃雅妮莎.md：
##   初始 115% 基础命中率，敌人每 1 点意志降低 1%；
##   不可控制 BOSS 与位阶 Inscribed 的敌人（Normal/Elite 可以）。

static func success_chance(target_will: float) -> float:
	return clampf(1.15 - maxf(0.0, target_will) * 0.01, 0.0, 1.0)


## 位阶门槛：非 BOSS / 非 Inscribed
static func can_control(rank: String) -> bool:
	var normalized: String = rank.strip_edges().to_lower()
	return normalized != "inscribed" and normalized != "boss"
