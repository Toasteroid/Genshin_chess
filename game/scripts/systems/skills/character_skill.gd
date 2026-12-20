class_name CharacterSkill
extends RefCounted

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
## 角色技能定义（从 data/units/<id>.json 的 skills 数组读入；纯数据 + 校验）。
##
## 只描述「技能是什么」；「怎么结算」在 systems/combat 的公式与 core 的动作里。
## effect 为空 = 只有文案、机制未实现（技能栏不显示；数据先保留）。

const KNOWN_EFFECTS: Array[String] = [
	"splitter", "self_hediff", "control", "control_passive", "sea_suicide", "headhunt", "flail",
	"terrain_tactic", "high_ground",
	# 被动 effect 由 PassiveSkills 执行；仍是已实现机制，不应被校验器判未知。
	"burning", "wings", "bloodline", "retaliate", "flying_on_spawn", "control_immune", "winter_wind",
	# 抱起（第二关救援）：关系与判定在 core/carry_action.gd，是公用机制，不是地图专属。
	"carry",
	# vol3 精英 NPC：安妮西娅 / 马克西姆
	"chainsaw", "slam", "whirlwind", "crowbar", "opportunist", "middle_finger",
	# vol3 新敌人：燃烧羽翼 / 塔卫盾击 / 异变者火箭 / 龟裂皮肤 / 幽灵被动
	"area_strike", "shield_bash", "rocket_burst", "self_shield", "start_hediff",
]

var id: StringName = &""
var display_name: String = ""
var kind: String = "active"      ## active / passive
var cd: int = 0
var ap_cost: int = 1
var ends_turn: bool = false
var range_tiles: String = ""
var targets: String = ""
var effect: String = ""
var hediff: String = ""
var max_targets: int = 1
var segments: int = 1
var per_segment: int = 0
## 地形战术：冰块飞行格数/每格伤害，来自技能配置
var max_tiles: int = 0
var damage_per_tile: int = 0
## 居高临下：允许的开火次数
var shots: int = 0
## 被动 wings：护盾/护甲加成
var shield: float = 0.0
var armor: float = 0.0
## 方向型技能（地形战术）可选的方向长度：默认 1，配置可写 2
var direction_range: int = 1
## 范围/距离/基础伤害（圆范围技能与路径技能共用；数据来自技能配置）
var radius: float = 0.0
var max_distance: float = 0.0
var damage: int = 0
## 每场战斗使用次数上限（0 = 不限；如异变者【明媚的春光】每场 1 次）。
var uses_per_battle: int = 0
## 技能 AP 配置是 [2,1] 这类可选档位（实际消耗 = min(剩余 AP, 2) 并结束回合）。
var ap_variable: bool = false
## 该技能的飞行循环特效是否用本技能 id（如安妮西娅【翔坠】空中蓄力）
var flying_effect: bool = false
var icon: String = ""
var description: String = ""
var quote: String = ""
var implemented: bool = false


static func from_dict(raw: Dictionary) -> CharacterSkill:
	var skill: CharacterSkill = CharacterSkill.new()
	skill.id = StringName(str(raw.get("id", "")))
	skill.display_name = str(raw.get("name", ""))
	skill.kind = str(raw.get("kind", "active"))
	skill.cd = maxi(0, int(raw.get("cd", 0)))
	var raw_ap: Variant = raw.get("ap", 1)
	var ap_value: int = 1
	if raw_ap is Array:
		# "AP 1 或 2"：取最低可用值判断能否点；实际消耗由动作按剩余 AP 决定
		var list: Array = raw_ap
		ap_value = 2
		skill.ap_variable = true
		for item: Variant in list:
			ap_value = mini(ap_value, int(item))
	elif raw_ap is int or raw_ap is float:
		ap_value = int(raw_ap)
	skill.ap_cost = clampi(ap_value, 0, 2)
	skill.ends_turn = bool(raw.get("end_turn", false))
	skill.range_tiles = str(raw.get("range", ""))
	skill.targets = str(raw.get("targets", ""))
	skill.effect = str(raw.get("effect", ""))
	skill.hediff = str(raw.get("hediff", ""))
	skill.max_targets = maxi(1, int(raw.get("max_targets", 1)))
	skill.segments = maxi(1, int(raw.get("segments", 1)))
	skill.per_segment = maxi(0, int(raw.get("per_segment", 0)))
	skill.max_tiles = maxi(0, int(raw.get("max_tiles", 0)))
	skill.damage_per_tile = maxi(0, int(raw.get("damage_per_tile", 0)))
	skill.shots = maxi(0, int(raw.get("shots", 0)))
	skill.shield = maxf(0.0, float(raw.get("shield", 0.0)))
	skill.armor = maxf(0.0, float(raw.get("armor", 0.0)))
	skill.direction_range = maxi(1, int(raw.get("direction_range", 1)))
	skill.radius = maxf(0.0, float(raw.get("radius", 0.0)))
	skill.max_distance = maxf(0.0, float(raw.get("max_distance", 0.0)))
	skill.damage = maxi(0, int(raw.get("damage", 0)))
	skill.uses_per_battle = maxi(0, int(raw.get("uses_per_battle", 0)))
	skill.flying_effect = bool(raw.get("flying_effect", false))
	skill.icon = str(raw.get("icon", ""))
	skill.description = str(raw.get("description", ""))
	skill.quote = str(raw.get("quote", ""))
	skill.implemented = KNOWN_EFFECTS.has(skill.effect)
	return skill


## 读一份单位配置里的全部技能；非法条目跳过并在 errors 里说明（不静默）。
static func read_all(unit_config: Dictionary, errors: Array[String] = []) -> Array[CharacterSkill]:
	var out: Array[CharacterSkill] = []
	for raw: Variant in (unit_config.get("skills", []) as Array):
		var skill_data: Dictionary = {}
		if raw is String:
			skill_data = ConfigLoader.read_json("res://data/skills/" + str(raw) + ".json")
			if skill_data.is_empty():
				errors.append("技能文件缺失/损坏：%s" % str(raw))
				continue
		elif raw is Dictionary:
			skill_data = raw as Dictionary
		else:
			errors.append("技能条目不是对象/ID")
			continue
		var skill: CharacterSkill = from_dict(skill_data)
		if skill.id.is_empty() or skill.display_name.is_empty():
			errors.append("技能缺 id/name：%s" % str(raw))
			continue
		out.append(skill)
	return out


func is_passive() -> bool:
	return kind == "passive"
