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
				# 帕拉萨提【双翼复仇者】：数值来自技能配置，不在代码里写死。
				var shield_value: float = float(skill.get("shield", 0.0))
				var armor_value: float = float(skill.get("armor", 0.0))
				if shield_value > 0.0:
					unit.add_shield_skill_cap(shield_value)
					unit.apply_skill_shield(shield_value)
				if not is_zero_approx(armor_value):
					unit.attributes.set_modifier("passive:prasatige_wings", {"ARMOR": armor_value}, {}, {})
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
