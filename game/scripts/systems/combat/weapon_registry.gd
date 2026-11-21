class_name WeaponRegistry
extends RefCounted
## 数据层：武器定义表。从 res://data/weapons/_index.json 读取列表并逐个加载。


const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var _definitions: Dictionary = {}


func load_all(index_path: String = "res://data/weapons/_index.json") -> bool:
	_definitions.clear()
	var index: Dictionary = ConfigLoader.read_json(index_path)
	if index.is_empty():
		push_error("WeaponRegistry: 索引读取失败 %s" % index_path)
		return false

	var base_dir: String = index_path.get_base_dir()
	var ok: bool = true
	for file_name: String in (index.get("files", []) as Array):
		var path: String = "%s/%s" % [base_dir, file_name]
		var data: Dictionary = ConfigLoader.read_json(path)
		if data.is_empty():
			push_error("WeaponRegistry: 定义读取失败 %s" % path)
			ok = false
			continue
		var definition: WeaponDefinition = WeaponDefinition.from_dict(data)
		if not definition.is_valid():
			push_error("WeaponRegistry: 定义缺少 id %s" % path)
			ok = false
			continue
		_definitions[definition.id] = definition
	return ok


func get_definition(weapon_id: String) -> WeaponDefinition:
	return _definitions.get(weapon_id, null) as WeaponDefinition


func has_definition(weapon_id: String) -> bool:
	return _definitions.has(weapon_id)


## 按 ID 造一个满弹的武器实例。
func create_state(weapon_id: String) -> WeaponState:
	var definition: WeaponDefinition = get_definition(weapon_id)
	if definition == null:
		return null
	return WeaponState.new(definition)
