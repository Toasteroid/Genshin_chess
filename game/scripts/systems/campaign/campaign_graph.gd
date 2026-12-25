class_name CampaignGraph
extends RefCounted
## 主线流程图数据（扩展接口）：角色视角主线 + 关卡节点 + 解锁条件。
## 边唯一来源 = `requires`（前置）；后继 `next` 由本类反向自动推导（不再手写/维护第二份后继表）。
## 只解析与校验；怎么画（流程图/列表）由 UI 决定 —— 高内聚低耦合。

var lines: Array[Dictionary] = []
var nodes: Array[Dictionary] = []
var errors: Array[String] = []


func load_from_file(path: String) -> bool:
	errors.clear()
	if not FileAccess.file_exists(path):
		errors.append("流程图文件不存在：%s" % path)
		push_error("CampaignGraph: " + errors[0])
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("流程图 JSON 解析失败：%s" % path)
		push_error("CampaignGraph: " + errors[0])
		return false
	return load_from_dict(parsed)


func load_from_dict(data: Dictionary) -> bool:
	errors.clear()
	lines.clear()
	nodes.clear()
	for entry: Variant in data.get("lines", []):
		if entry is Dictionary:
			lines.append({"id": str(entry.get("id", "")), "name": str(entry.get("name", "")), "color": str(entry.get("color", "#4aa8ff"))})
	for entry: Variant in data.get("nodes", []):
		if not (entry is Dictionary):
			continue
		var node_entry: Dictionary = entry as Dictionary
		var node_id: String = str(node_entry.get("id", ""))
		if node_entry.has("next"):
			# 边只有一份真相：requires。手写 next 会和 requires 漂移（vol2 后继 vol3 被漏写 → 后续 0 个节点）。
			errors.append("节点 %s 使用了已退役的 next 字段：后继由 requires 自动推导" % node_id)
		var pos_raw: Variant = node_entry.get("pos", [0, 0])
		var pos: Vector2i = Vector2i.ZERO
		if pos_raw is Array and (pos_raw as Array).size() == 2:
			pos = Vector2i(int((pos_raw as Array)[0]), int((pos_raw as Array)[1]))
		var requires: Array[String] = []
		for required_id: Variant in node_entry.get("requires", []):
			requires.append(str(required_id))
		nodes.append({
			"id": node_id,
			"line": str(node_entry.get("line", "")),
			"title": str(node_entry.get("title", "")),
			"description": str(node_entry.get("description", "")),
			"level_path": str(node_entry.get("level_path", "")),
			"pos": pos,
			"next": [],
			"requires": requires,
		})
	# 后继（next）自动推导：所有 requires 里包含本节点的节点，按 nodes 顺序排列。
	for node: Dictionary in nodes:
		var next_ids: Array[String] = []
		var id: String = str(node.get("id", ""))
		for other: Dictionary in nodes:
			if str(other.get("id", "")) == id:
				continue
			for req: Variant in (other.get("requires", []) as Array):
				if str(req) == id:
					next_ids.append(str(other.get("id", "")))
					break
		node["next"] = next_ids
	_validate()
	for message: String in errors:
		push_error("CampaignGraph: " + message)
	return errors.is_empty()


## 默认关卡（数据驱动）：流程图里的第一个节点。
## 生产 UI 不许写死具体地图（AGENTS §12.2）——「没经过选关直接进选人页」时用这个兜底。
func first_node() -> Dictionary:
	return nodes[0] if not nodes.is_empty() else {}


func default_level_path() -> String:
	return str(first_node().get("level_path", ""))


func node_of(node_id: String) -> Dictionary:
	for node: Dictionary in nodes:
		if str(node.get("id", "")) == node_id:
			return node
	return {}


## 后继节点数量/列表（由 requires 反向自动推导，唯一来源）。
func successors_of(node_id: String) -> Array[String]:
	var node: Dictionary = node_of(node_id)
	var out: Array[String] = []
	for next_id: Variant in node.get("next", []):
		out.append(str(next_id))
	return out


func successor_count(node_id: String) -> int:
	return successors_of(node_id).size()


func nodes_of_line(line_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node: Dictionary in nodes:
		if str(node.get("line", "")) == line_id:
			out.append(node)
	return out


func line_of(line_id: String) -> Dictionary:
	for line: Dictionary in lines:
		if str(line.get("id", "")) == line_id:
			return line
	return {}


func line_color(line_id: String) -> Color:
	var line: Dictionary = line_of(line_id)
	return Color(str(line.get("color", "#4aa8ff")))


## 解锁：requires 里的节点都已在通关列表里（空 requires = 默认解锁）。
func is_unlocked(node: Dictionary, cleared: Array[String]) -> bool:
	for required_id: String in node.get("requires", []):
		if not cleared.has(required_id):
			return false
	return true


func is_valid() -> bool:
	return errors.is_empty()


func _validate() -> void:
	var line_ids: Dictionary = {}
	for line: Dictionary in lines:
		var line_id: String = str(line.get("id", ""))
		if line_id.is_empty():
			errors.append("主线缺少 id")
		line_ids[line_id] = true
	var node_ids: Dictionary = {}
	for node: Dictionary in nodes:
		var node_id: String = str(node.get("id", ""))
		if node_id.is_empty():
			errors.append("节点缺少 id")
		elif node_ids.has(node_id):
			errors.append("重复的节点 id：%s" % node_id)
		node_ids[node_id] = true
		if not line_ids.has(str(node.get("line", ""))):
			errors.append("节点 %s 的主线不存在：%s" % [node_id, node.get("line", "")])
		var level_path: String = str(node.get("level_path", ""))
		if level_path.is_empty() or not FileAccess.file_exists(level_path):
			errors.append("节点 %s 的关卡文件不存在：%s" % [node_id, level_path])
	for node: Dictionary in nodes:
		for next_id: String in node.get("next", []):
			if not node_ids.has(next_id):
				errors.append("节点 %s 的后继不存在：%s" % [node.get("id", ""), next_id])
		for required_id: String in node.get("requires", []):
			if not node_ids.has(required_id):
				errors.append("节点 %s 的前置不存在：%s" % [node.get("id", ""), required_id])
			elif required_id == str(node.get("id", "")):
				errors.append("节点 %s 的前置不能是自己" % node.get("id", ""))
