extends RefCounted
## P1：tactical 数据 schema 常量与纯校验辅助（无状态、无战斗逻辑、不依赖场景/UI）。
## 数据面与覆盖规则见 AI升级执行文档/P1_数据层与持久状态骨架_修改思路.md。

const SOURCE_SYSTEM: String = "system_default"
const SOURCE_PROFILE: String = "profile_default"
const SOURCE_UNIT: String = "unit_json"
const SOURCE_ENTRY: String = "entry_override"
const SOURCE_LABELS: Array[String] = [SOURCE_SYSTEM, SOURCE_PROFILE, SOURCE_UNIT, SOURCE_ENTRY]

const TOP_FIELDS: Array[String] = ["tags", "role_fit", "behaviors", "threat_priority", "enabled_primitives"]
const BEHAVIOR_KEYS: Array[String] = ["prefer_band", "charge_pull", "flank_affinity", "anchor_affinity", "self_preservation", "protect_priority", "melee_bias"]
const SCALAR_BEHAVIOR_KEYS: Array[String] = ["charge_pull", "flank_affinity", "anchor_affinity", "self_preservation", "protect_priority", "melee_bias"]

const THREAT_PRIORITY_DEFAULT: float = 0.5
const THREAT_PRIORITY_MIN: float = 0.0
const THREAT_PRIORITY_MAX: float = 1.0
const ROLE_FIT_MIN: float = 0.0
const ROLE_FIT_MAX: float = 1.0
const BEHAVIOR_MIN: float = 0.0
const BEHAVIOR_MAX: float = 1.0
const PRIMITIVE_WEIGHT_MIN: float = 0.0
const PRIMITIVE_WEIGHT_MAX: float = 2.0
const PREFER_BAND_MIN: float = 0.0
const PREFER_BAND_MAX: float = 1.0

const DIRECTIVE_WEIGHT_KEYS: Array[String] = ["approach", "guard", "fire", "focus", "flank", "protect", "anchor", "retreat"]
const DIRECTIVE_CONDITION_KEYS: Array[String] = ["enemies_visible_min", "outnumbered", "has_fragile_high_value", "hp_ratio_below", "mission_tags_any", "squad_flankers_min", "squad_supports_min"]


static func system_defaults() -> Dictionary:
	return {
		"tags": [],
		"role_fit": {},
		"behaviors": {
			"prefer_band": [],
			"charge_pull": 0.0,
			"flank_affinity": 0.0,
			"anchor_affinity": 0.0,
			"self_preservation": 0.0,
			"protect_priority": 0.0,
			"melee_bias": 0.0,
		},
		"threat_priority": THREAT_PRIORITY_DEFAULT,
		"enabled_primitives": {},
	}


static func system_sources() -> Dictionary:
	return {
		"tags": SOURCE_SYSTEM,
		"behaviors.prefer_band": SOURCE_SYSTEM,
		"behaviors.charge_pull": SOURCE_SYSTEM,
		"behaviors.flank_affinity": SOURCE_SYSTEM,
		"behaviors.anchor_affinity": SOURCE_SYSTEM,
		"behaviors.self_preservation": SOURCE_SYSTEM,
		"behaviors.protect_priority": SOURCE_SYSTEM,
		"behaviors.melee_bias": SOURCE_SYSTEM,
		"threat_priority": SOURCE_SYSTEM,
	}


static func is_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))


static func is_int_like(value: Variant) -> bool:
	if not is_number(value):
		return false
	var f: float = float(value)
	return is_equal_approx(f, float(int(f)))


static func in_range(value: Variant, min_value: float, max_value: float) -> bool:
	return is_number(value) and float(value) >= min_value - 0.000001 and float(value) <= max_value + 0.000001


static func is_valid_prefer_band(value: Variant) -> bool:
	if not (value is Array):
		return false
	var arr: Array = value as Array
	if arr.is_empty():
		return true
	if arr.size() != 2:
		return false
	if not (is_number(arr[0]) and is_number(arr[1])):
		return false
	var low: float = float(arr[0])
	var high: float = float(arr[1])
	return low >= PREFER_BAND_MIN and high <= PREFER_BAND_MAX and low < high
