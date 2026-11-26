class_name BattleRequest
extends RefCounted
## 选人界面 → 战斗场景的一次性请求（进程内静态）。
## 为什么不用 Autoload：它没有跨场景的状态归属，用完即弃；加 Autoload 会污染白名单（AGENTS 8.5）。

static var level_id: String = ""
static var map_path: String = ""
static var party: Array[Dictionary] = []


static func set_pending(p_level_id: String, p_map_path: String, p_party: Array[Dictionary]) -> void:
	level_id = p_level_id
	map_path = p_map_path
	party = p_party.duplicate(true)


static func has_pending() -> bool:
	return not level_id.is_empty()


## 取走并清空（战斗场景只消费一次）
static func take() -> Dictionary:
	var out: Dictionary = {"level_id": level_id, "map_path": map_path, "party": party.duplicate(true)}
	level_id = ""
	map_path = ""
	party.clear()
	return out
