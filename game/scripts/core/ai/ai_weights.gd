class_name AiWeights
extends RefCounted
## 数据层视图：AI 的全部可调权重（data/ai/weights.json）。
##
## 立场：AI 的行为倾向也是「可调数值」，所以和战斗平衡一样放配置，
## 代码里不留魔法数字（AGENTS.md §3.2 的同一精神）。
## 本类不认识任何单位 / 棋盘，只负责把 JSON 变成强类型字段。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const DEFAULT_PATH: String = "res://data/ai/weights.json"

## 每点期望 HP 伤害值多少分
var hp_damage: float = 1.0
## 每点期望护盾伤害值多少分（打盾有价值，但不如打血）
var shield_damage: float = 0.35
## 期望能打掉目标全部 HP 时的一次性奖励
var lethal: float = 30.0
## 目标越残血越优先：×(1 − hp/max_hp)
var low_hp: float = 6.0
## 落点「从这里能开火」的奖励（决定 AI 是否愿意为了射击去移动）
var move_fire_bonus: float = 40.0
## 掩体闪避百分比 × 此值（例如 +20% 掩体 = 20×0.3 分）
var cover_scale: float = 12.0
## 每个「打不到我」的敌人给的奖励（站在挡视线的地形后面）
var safe_from_enemy: float = 8.0
## 每接近最近敌人 1 格的奖励（保证 AI 会主动缩短距离，战斗不会僵持）
var approach_scale: float = 1.5
## 每走 1 格的成本（省 AP、少走弯路）
var travel_penalty: float = 0.5
## T-111：**为了更好射击位置而移动**要高出「原地开火」多少比例才值得走（0.15 = 15%）
## 太小会让 AI 为了零点几分的差别反复走位，太大则永远不动（退化成 v1）。
var reposition_margin: float = 0.15


static func from_dict(data: Dictionary) -> AiWeights:
	var weights: AiWeights = AiWeights.new()
	weights.hp_damage = float(data.get("hp_damage", weights.hp_damage))
	weights.shield_damage = float(data.get("shield_damage", weights.shield_damage))
	weights.lethal = float(data.get("lethal", weights.lethal))
	weights.low_hp = float(data.get("low_hp", weights.low_hp))
	weights.move_fire_bonus = float(data.get("move_fire_bonus", weights.move_fire_bonus))
	weights.cover_scale = float(data.get("cover_scale", weights.cover_scale))
	weights.safe_from_enemy = float(data.get("safe_from_enemy", weights.safe_from_enemy))
	weights.approach_scale = float(data.get("approach_scale", weights.approach_scale))
	weights.travel_penalty = float(data.get("travel_penalty", weights.travel_penalty))
	weights.reposition_margin = float(data.get("reposition_margin", weights.reposition_margin))
	return weights


## 读不到配置时退回类内默认值（不静默失败：会 push_error 提示）。
static func load_from(path: String = DEFAULT_PATH) -> AiWeights:
	var data: Dictionary = ConfigLoader.read_json(path)
	if data.is_empty():
		push_error("AiWeights: 权重配置读取失败，使用内置默认值：%s" % path)
		return AiWeights.new()
	return from_dict(data)


func to_dict() -> Dictionary:
	return {
		"hp_damage": hp_damage,
		"shield_damage": shield_damage,
		"lethal": lethal,
		"low_hp": low_hp,
		"move_fire_bonus": move_fire_bonus,
		"cover_scale": cover_scale,
		"safe_from_enemy": safe_from_enemy,
		"approach_scale": approach_scale,
		"travel_penalty": travel_penalty,
		"reposition_margin": reposition_margin,
	}
