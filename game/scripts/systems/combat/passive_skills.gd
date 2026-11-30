class_name PassiveSkills
extends RefCounted
## 被动技能在单位入场时一次性应用（数据驱动：看单位 JSON 的 skills[].effect）。
## 只改 UnitState 的公开入口（护盾/属性/被动标记/飞行），不碰场景与 UI。

static func apply(unit: UnitState, config: Dictionary) -> void:
	for raw: Variant in (config.get("skills", []) as Array):
		if not (raw is Dictionary):
			continue
		var skill: Dictionary = raw as Dictionary
		match str(skill.get("effect", "")):
			"wings":
				# 帕拉萨提【双翼复仇者】：一次性 15 盾 + ARMOR+3
				unit.add_shield_skill_cap(15.0)
				unit.apply_skill_shield(15.0)
				unit.attributes.set_modifier("passive:prasatige_wings", {"ARMOR": 3.0}, {}, {})
				unit.add_passive("wings")
			"flying_on_spawn":
				unit.set_flying(-1)
				unit.add_passive("flying_on_spawn")
			"control_immune":
				unit.add_passive("control_immune")
			"retaliate":
				unit.add_passive("retaliate")
			"bloodline":
				unit.add_passive("bloodline")
			"winter_wind":
				unit.add_passive("winter_wind")
