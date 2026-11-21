class_name HediffRegistry
extends RefCounted
## 数据层：Hediff 定义表。从 res://data/hediffs/_index.json 读取列表并逐个加载。
##
## 只做「按 ID 取定义」这一件事，不持有任何单位状态。


const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var _definitions: Dictionary = {}  ## String -> HediffDefinition


## 加载索引与全部定义。返回是否全部成功。
func load_all(index_path: String = "res://data/hediffs/_index.json") -> bool:
	_definitions.clear()
	var index: Dictionary = ConfigLoader.read_json(index_path)
	if index.is_empty():
		push_error("HediffRegistry: 索引读取失败 %s" % index_path)
		return false

	var base_dir: String = index_path.get_base_dir()
	var ok: bool = true
	for file_name: String in (index.get("files", []) as Array):
		var path: String = "%s/%s" % [base_dir, file_name]
		var data: Dictionary = ConfigLoader.read_json(path)
		if data.is_empty():
			push_error("HediffRegistry: 定义读取失败 %s" % path)
			ok = false
			continue
		var definition: HediffDefinition = HediffDefinition.from_dict(data)
		if not definition.is_valid():
			push_error("HediffRegistry: 定义缺少 id %s" % path)
			ok = false
			continue
		_definitions[definition.id] = definition
	return ok


func get_definition(hediff_id: String) -> HediffDefinition:
	return _definitions.get(hediff_id, null) as HediffDefinition


func has_definition(hediff_id: String) -> bool:
	return _definitions.has(hediff_id)


func ids() -> Array[String]:
	var out: Array[String] = []
	for key: String in _definitions.keys():
		out.append(key)
	out.sort()
	return out
