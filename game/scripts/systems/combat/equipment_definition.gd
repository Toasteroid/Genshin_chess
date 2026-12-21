class_name EquipmentDefinition
extends RefCounted
## 数据层：装备的静态定义（res://data/equipments/*.json）。
##
## 依据 A-09（修正以「来源」为单位整份登记/整份移除）+ T-109（护具加成）+ T-108（绷带）。
## 两种槽位：
##   slot = "armor"  —— 护具：把 flat / percent / multiply 折进 AttributeSet（A-09 的三种修饰）
##   slot = "gear"   —— 特殊装备：不折属性，改为**授予技能**（grants）
##
## 不做什么：不读文件（registry 的事）、不认识 UnitState、不含任何公式。

var id: String = ""
var slot: String = ""
var label: String = ""
var flat: Dictionary = {}
var percent: Dictionary = {}
var multiply: Dictionary = {}
## 特殊装备授予的技能（slot=gear 时有效）：
##   {skill, kind, label, icon, amount, uses_per_battle, ap_cost, ends_turn, deny_when_full}
var grants: Dictionary = {}
## 开发者模式专属（仅 DevMode 开启时可选/可装配；普通模式隐藏并拒绝）
var dev_only: bool = false


static func from_dict(data: Dictionary) -> EquipmentDefinition:
	var out: EquipmentDefinition = EquipmentDefinition.new()
	out.id = str(data.get("id", ""))
	out.slot = str(data.get("slot", ""))
	out.label = str(data.get("label", out.id))
	out.flat = (data.get("flat", {}) as Dictionary).duplicate()
	out.percent = (data.get("percent", {}) as Dictionary).duplicate()
	out.multiply = (data.get("multiply", {}) as Dictionary).duplicate()
	out.grants = (data.get("grants", {}) as Dictionary).duplicate()
	out.dev_only = bool(data.get("dev_only", false))
	return out


func is_armor() -> bool:
	return slot == "armor"


func is_gear() -> bool:
	return slot == "gear"


## 护具的修正来源 id（A-09：一个来源一份登记，换装时整份移除）。
func modifier_source_id() -> String:
	return "equip:" + id
