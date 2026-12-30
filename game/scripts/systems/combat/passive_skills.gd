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
			"military_law":
				# vol5 愚人众指挥官【军法】（模块清单 §3.8）：被心控的友方单位立刻被处决（ControlAction._enforce_military_law）
				unit.add_passive("military_law")
			"immune_hediff_family":
				# vol5 生化兵【滤毒罐】：免疫某族 Hediff 的持续伤害（settle_hediff_at 读 immune_families）
				for raw_family: Variant in (skill.get("immune_families", []) as Array):
					unit.add_immune_family(str(raw_family))
			"aura":
				# 【指挥】等在场光环：记下本单元发出的光环 Hediff id，实际挂/摘由 core/aura_field.gd 同步。
				unit.set_aura_hediff_id(str(skill.get("aura_hediff", "")))
				unit.add_passive("aura")
			"multi_shot":
				# 【一心三用】：一次普通射击同时打 N 个目标（N 来自技能 JSON 的 targets）。
				var shot_targets: int = maxi(1, int(skill.get("targets", 1)))
				unit.set_multi_shot_targets(shot_targets)
				unit.add_passive("multi_shot")
			"authority_era":
				# vol5 巴格拉米扬元帅【威权时代】：HP 每次下降 → 立刻在本次其他单位行动后获得 1 个额外回合
				# （AP 全部用于移动；调度在 BattleSession._begin_extra_turn_if_pending，决策在 TacticalAi）
				unit.add_passive("authority_era")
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
			"slip":
				# 车尔尼【脚底抹油】：回合结束站在浅水/沙地 → 下一大回合必定最先行动且该回合 SPEED+5。
				# 地形前缀来自技能配置；判定在 TurnEndAction（由 BattleSession 注入 terrain_name_of）。
				var prefixes: Array = skill.get("terrain_prefixes", ["watershallow", "sand"])
				if prefixes is Array and not (prefixes as Array).is_empty():
					unit.configure_slip(prefixes as Array)
					unit.add_passive("slip")
			"focus":
				# 西蒙【专注】：对同一目标第 1/2/3+ 次「命中」依次 110%/125%/160%（每发命中即计次）
				var multipliers: Array = skill.get("multipliers", [1.1, 1.25, 1.6])
				if multipliers is Array and not (multipliers as Array).is_empty():
					unit.configure_focus(multipliers as Array)
					unit.add_passive("focus")
			"vicissitude":
				# 西蒙【沧桑】：移动距离 -2（SPEED -2）、主动性 -35（MOTIVE -35）、最终闪避 +45%
				unit.attributes.set_modifier("passive:semion_vicissitude",
					{AttributeSet.SPEED: float(skill.get("speed_delta", -2.0)),
					 AttributeSet.MOTIVE: float(skill.get("motive_delta", -35.0))}, {}, {})
				unit.set_static_evasion_bonus(float(skill.get("final_evasion_bonus", 0.45)))
				unit.add_passive("vicissitude")
			"evade":
				# 萨拉【腾挪】：直线距离小于 5 格的敌人攻击时额外最终闪避 +67.5%
				unit.set_near_evasion(float(skill.get("evasion_within", 5.0)),
					float(skill.get("evasion_bonus", 0.675)))
				unit.add_passive("evade")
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
