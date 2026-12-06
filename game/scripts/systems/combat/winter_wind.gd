class_name WinterWind
extends RefCounted
## 薇斯纳【冬之凯风】：自身行动之前，上一轮/本轮的最近两次「非等待行动」里
## 同时出现冰元素友方与风元素友方（顺序不限）→ 给薇斯纳 DMGPLUS+4（一次性，攻击后消耗）。

const ELEMENTS: Array[String] = ["cryo", "anemo"]


## 参数不写 UnitState 类型标注：systems 不依赖 core（AGENTS §8.1 / test_architecture）。
static func should_activate(vesna, recent: Array) -> bool:
	if vesna == null or not vesna.has_passive("winter_wind"):
		return false
	var elements: Dictionary = {}
	var taken: int = 0
	for i: int in range(recent.size() - 1, -1, -1):
		var unit = recent[i]
		if unit == null or unit == vesna or unit.side != vesna.side or unit.is_gone():
			continue
		elements[unit.element] = true
		taken += 1
		if taken >= 2:
			break
	return elements.has("cryo") and elements.has("anemo")
