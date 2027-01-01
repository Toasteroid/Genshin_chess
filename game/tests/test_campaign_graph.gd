extends SceneTree
## 流程图扩展接口守卫：主线/节点/后果/解锁条件/错误数据。
const GraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 主线流程图 ===")
	var graph = GraphClass.new()
	_check("加载 campaign.json 成功", graph.load_from_file("res://data/campaign/campaign.json"))
	_check("无校验错误（%s）" % "; ".join(graph.errors), graph.errors.is_empty())
	_check("三条角色视角主线", graph.lines.size() == 3)
	_check("第一条主线是沃雅妮莎线", str(graph.lines[0].get("id", "")) == "vodyanitsa")
	_check("第一关是流程图节点", graph.node_of("fairy_village_01").size() > 0)
	_check("节点属于沃雅妮莎线", str(graph.node_of("fairy_village_01").get("line", "")) == "vodyanitsa")
	_check("节点有位置坐标", graph.node_of("fairy_village_01").get("pos", Vector2i(-1, -1)) == Vector2i(0, 0))
	_check("线色可读", graph.line_color("vodyanitsa").is_equal_approx(Color("#4aa8ff")))
	_check("空 requires 默认解锁", graph.is_unlocked(graph.node_of("fairy_village_01"), []))
	var gated: Dictionary = {"id": "x", "requires": ["fairy_village_01"]}
	_check("requires 未满足时锁定", not graph.is_unlocked(gated, []))
	_check("requires 满足后解锁", graph.is_unlocked(gated, ["fairy_village_01"]))
	# 后继数量/列表由 requires 反向自动推导（不再手写 next）
	_check("后继推导：vol1 → [betegale_lake_01]", graph.successors_of("fairy_village_01") == ["betegale_lake_01"])
	_check("后继推导：vol2 → [fairy_village_trainground]", graph.successors_of("betegale_lake_01") == ["fairy_village_trainground"])
	_check("后继推导：vol3 → [fairy_village_trainground_2]", graph.successors_of("fairy_village_trainground") == ["fairy_village_trainground_2"])
	_check("后继推导：vol4 → [winter_palace_01]", graph.successors_of("fairy_village_trainground_2") == ["winter_palace_01"])
	_check("后继推导：vol5 → [winter_palace_plaza]（第六章《天国与地狱》；实际 %s）" % str(graph.successors_of("winter_palace_01")),
		graph.successors_of("winter_palace_01") == ["winter_palace_plaza"])
	_check("后继推导：vol6 是终点（实际 %s）" % str(graph.successors_of("winter_palace_plaza")),
		graph.successors_of("winter_palace_plaza").is_empty())
	_check("后续节点计数：1 / 1 / 1 / 1 / 1 / 0", graph.successor_count("fairy_village_01") == 1
		and graph.successor_count("betegale_lake_01") == 1 and graph.successor_count("fairy_village_trainground") == 1
		and graph.successor_count("fairy_village_trainground_2") == 1
		and graph.successor_count("winter_palace_01") == 1
		and graph.successor_count("winter_palace_plaza") == 0)

	var broken = GraphClass.new()
	broken.load_from_dict({"lines": [{"id": "a", "name": "A"}], "nodes": [
		{"id": "n1", "line": "a", "level_path": "res://data/maps/fairy_village_01.json", "pos": [0, 0], "requires": ["missing"]}]})
	_check("前置不存在被拒", not broken.errors.is_empty())
	var legacy_next = GraphClass.new()
	legacy_next.load_from_dict({"lines": [{"id": "a", "name": "A"}], "nodes": [
		{"id": "n1", "line": "a", "level_path": "res://data/maps/fairy_village_01.json", "pos": [0, 0], "next": ["n2"]},
		{"id": "n2", "line": "a", "level_path": "res://data/maps/fairy_village_01.json", "pos": [1, 0], "requires": ["n1"]}]})
	_check("手写 next 字段已退役并被拒（后继只由 requires 推导）", not legacy_next.errors.is_empty())
	var bad_line = GraphClass.new()
	bad_line.load_from_dict({"lines": [], "nodes": [
		{"id": "n1", "line": "nope", "level_path": "res://data/maps/fairy_village_01.json", "pos": [0, 0]}]})
	_check("主线不存在被拒", not bad_line.errors.is_empty())

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
