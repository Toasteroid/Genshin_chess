class_name PassiveSkills
extends RefCounted

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const HediffDefinitionClass = preload("res://scripts/systems/combat/hediff_definition.gd")
## 被动技能在单位入场时一次性应用（数据驱动：看单位 JSON 的 skills[].effect）。
## 只改 UnitState 的公开入口（护盾/属性/被动标记/飞行），不碰场景与 UI。

## 参数不写 UnitState 类型标注：systems 不依赖 core（AGENTS §8.1 / test_architecture），靠文档约定字段。
static func apply(unit, config: Dictionary) -> void:
	for raw: Variant in (config.get("skills", []) as Array):
		var skill: Dictionary = {}
		if raw is String:
			skill = ConfigLoader.read_json("res://data/skills/" + str(raw) + ".json")
		elif raw is Dictionary:
			skill = raw as Dictionary
		if skill.is_empty():
			continue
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
			"chainsaw":
				# 安妮西娅【链锯】：近战基础命中率（STRIKE）加成，数值来自技能配置
				unit.attributes.set_modifier("passive:chainsaw",
					{AttributeSet.STRIKE: float(skill.get("strike_bonus", 0.35))}, {}, {})
				unit.add_passive("chainsaw")
			"opportunist":
				unit.add_passive("opportunist")
			"terrain_tactic":
				# 阿廖莎【地形战术】后半段：自身在场时敌人失衡移动每格损失生命（真实伤害）。
				# 数值唯一来源：技能 JSON 的 damage_per_tile（与地形战术每格扣 2 HP 是同一条规则）。
				var per_tile: int = maxi(0, int(skill.get("damage_per_tile", 0)))
				if per_tile > 0:
					unit.set_imbalance_loss_per_tile(per_tile)
					unit.add_passive("imbalance_aura")
			"start_hediff":
				# 通用入场 Hediff（幽灵【无实体】【幽灵隐现】等）：Hediff id 来自技能配置。
				var hediff_id: String = str(skill.get("hediff", ""))
				var data: Dictionary = ConfigLoader.read_json("res://data/hediffs/" + hediff_id + ".json")
				if hediff_id.is_empty() or data.is_empty():
					push_error("PassiveSkills: start_hediff 定义缺失：%s（单位 %s）" % [hediff_id, str(unit.get("unit_id"))])
				else:
					var definition: HediffDefinitionClass = HediffDefinitionClass.from_dict(data)
					unit.apply_hediff(definition)
					unit.add_passive("hediff:" + hediff_id)
