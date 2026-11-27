class_name UnitConfigReader
extends RefCounted
## 纯解释层：单位配置的「初始化段」拆出来（level1/2/3、装备、反应、小人图层）。
## 只返回数据，不创建 UnitState，也不做任何状态修改。


## 返回 {level1, level2, level3, reactions, equipment, pawn}（全部为副本/新数组）
static func read_setup(config: Dictionary) -> Dictionary:
	var reactions: Array[String] = []
	for raw: Variant in (config.get("reactions", []) as Array):
		reactions.append(str(raw))
	var equipment: Dictionary = config.get("equipment", {}) as Dictionary
	return {
		"level1": (config.get("level1", {}) as Dictionary).duplicate(true),
		"level2": (config.get("level2", {}) as Dictionary).duplicate(true),
		"level3": (config.get("level3", {}) as Dictionary).duplicate(true),
		"reactions": reactions,
		"equipment": {
			"main": str(equipment.get("main", "")),
			"side": str(equipment.get("side", "")),
			"armor": str(equipment.get("armor", "")),
		},
		"pawn": (config.get("pawn", {}) as Dictionary).duplicate(true),
	}
