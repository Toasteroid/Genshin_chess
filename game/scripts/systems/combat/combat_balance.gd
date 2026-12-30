class_name CombatBalance
extends RefCounted
## 数据层：战斗平衡参数的强类型视图。把 data/combat/balance.json 解析成具名字段，
## 避免下游到处写 data["evasion"]["defense_softness"] 这种字符串链。


const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var defense_softness: float = 40.0
var evasion_min: float = 0.0
var evasion_max: float = 1.0

var free_range: int = 4

var cover_full: float = 0.40
var cover_half: float = 0.20

var damage_floor: float = 0.0

var retreat_base: float = 0.3
var retreat_per_point: float = 0.01
var retreat_min: float = 0.1
var will_loss_damaged: int = 1
var will_loss_downed: int = 15
var will_loss_death_extra: int = 15
var will_witness_range: int = 15
## 被敌方心控（心灵的终结）时每 1 点 WILL 降低的命中率（百分点）
var controlled_hit_penalty_per_will: float = 0.01

var ap_max: int = 2

var downed_turns_min: int = 4
var downed_turns_max: int = 8


static func from_dict(data: Dictionary) -> CombatBalance:
	var balance: CombatBalance = CombatBalance.new()

	var evasion: Dictionary = data.get("evasion", {}) as Dictionary
	balance.defense_softness = float(evasion.get("defense_softness", 40.0))
	balance.evasion_min = float(evasion.get("min", 0.0))
	balance.evasion_max = float(evasion.get("max", 1.0))

	var range_cfg: Dictionary = data.get("range", {}) as Dictionary
	balance.free_range = int(range_cfg.get("free_range", 4))

	var cover: Dictionary = data.get("cover", {}) as Dictionary
	balance.cover_full = float(cover.get("full", 0.40))
	balance.cover_half = float(cover.get("half", 0.20))

	var damage: Dictionary = data.get("damage", {}) as Dictionary
	balance.damage_floor = float(damage.get("floor", 0.0))

	var will: Dictionary = data.get("will", {}) as Dictionary
	balance.retreat_base = float(will.get("retreat_base", 0.3))
	balance.retreat_per_point = float(will.get("retreat_per_point", 0.01))
	balance.retreat_min = float(will.get("retreat_min", 0.1))
	balance.will_loss_damaged = int(will.get("loss_on_damaged", 1))
	balance.will_loss_downed = int(will.get("loss_on_downed", 15))
	balance.will_loss_death_extra = int(will.get("loss_on_death_extra", 15))
	balance.will_witness_range = int(will.get("witness_range", 15))
	balance.controlled_hit_penalty_per_will = float(will.get("controlled_hit_penalty_per_will", 0.01))

	var ap: Dictionary = data.get("ap", {}) as Dictionary
	balance.ap_max = int(ap.get("max", 2))

	var downed: Dictionary = data.get("downed", {}) as Dictionary
	balance.downed_turns_min = int(downed.get("turns_min", 4))
	balance.downed_turns_max = int(downed.get("turns_max", 8))

	return balance


static func load_from(path: String = "res://data/combat/balance.json") -> CombatBalance:
	return from_dict(ConfigLoader.read_json(path))
