class_name ConfigLoader
extends RefCounted
## 数据层：把 res:// 下的 JSON 配置读成 Dictionary。
## 只做读取与校验，不持有状态、不引用任何表现层或逻辑层脚本。


static func read_json(res_path: String) -> Dictionary:
	if res_path.is_empty():
		push_error("ConfigLoader: 配置路径为空")
		return {}
	var file: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		push_error("ConfigLoader: 无法打开配置 %s" % res_path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ConfigLoader: 配置 %s 不是 JSON 对象" % res_path)
		return {}
	return parsed as Dictionary