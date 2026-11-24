class_name EquipmentRegistry
extends RefCounted
## 逻辑层：装备表（data/equipments/*.json）的加载与查询（T-109 / T-108）。
##
## 只做「读表 + 查表」：不折算属性（那是装配层调 UnitState 的入口做的事）、不造行动。
## 认不出的配置只记 errors，不崩（与 WeaponRegistry / BattleScenario 的口径一致）。

const DEFAULT_DIR: String = "res://data/equipments/"

var _definitions: Dictionary = {}
var errors: Array[String] = []


func load_all(dir: String = DEFAULT_DIR) -> bool:
	_definitions.clear()
	errors.clear()
	var index_path: String = dir + "_index.json"
	var index: Dictionary = ConfigLoader.read_json(index_path)
	if index.is_empty():
		errors.append("装备索引读不到：%s" % index_path)
		return false
	for raw_id: Variant in index.get("ids", []):
		var id: String = str(raw_id)
		var data: Dictionary = ConfigLoader.read_json("%s%s.json" % [dir, id])
		if data.is_empty():
			errors.append("装备定义读不到：%s%s.json" % [dir, id])
			continue
		var definition: EquipmentDefinition = EquipmentDefinition.from_dict(data)
		if definition.id != id:
			errors.append("装备 %s 的 id 字段与文件名不一致（%s）" % [id, definition.id])
		if definition.slot.is_empty():
			errors.append("装备 %s 缺少 slot" % id)
		if definition.is_gear() and definition.grants.is_empty():
			errors.append("特殊装备 %s 没有 grants（装备它就没有意义）" % id)
		_definitions[definition.id] = definition
	return errors.is_empty()


func definition(id: String) -> EquipmentDefinition:
	return _definitions.get(id, null) as EquipmentDefinition


func ids() -> Array:
	return _definitions.keys()


## 护具的三种修正（A-09）。非护具 / 未定义返回空字典（调用方不必判空）。
## 返回 { source_id, flat, percent, multiply }，直接递给 UnitState.apply_equipment_modifier。
func armor_modifiers(id: String) -> Dictionary:
	var definition: EquipmentDefinition = definition(id)
	if definition == null or not definition.is_armor():
		return {}
	return {
		"source_id": definition.modifier_source_id(),
		"flat": definition.flat,
		"percent": definition.percent,
		"multiply": definition.multiply,
	}


## 特殊装备授予的技能定义。非 gear / 未定义返回空字典。
func grants(id: String) -> Dictionary:
	var definition: EquipmentDefinition = definition(id)
	if definition == null or not definition.is_gear():
		return {}
	return definition.grants
