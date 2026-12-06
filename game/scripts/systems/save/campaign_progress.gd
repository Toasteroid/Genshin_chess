class_name CampaignProgress
extends RefCounted
## 战役进度：已通关 / 已解锁（数据层，唯一写入入口）。
##
## 存在 SaveStore 的槽位里（progress = {cleared, unlocked}），本类只做「读 + 记一次通关」，
## 不碰 UI、不碰战斗。关卡/选关只通过这里读写进度（AGENTS §8.3）。

const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const SaveDataClass = preload("res://scripts/systems/save/save_data.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var slot: int = 1
var cleared: Array[String] = []
var unlocked: Array[String] = []
var last_error: String = ""
var _store: SaveStore = null


func setup(p_store: SaveStore = null, p_slot: int = 1) -> void:
	_store = p_store if p_store != null else SaveStoreClass.new()
	slot = maxi(1, p_slot)


## 读槽位；没有存档就当空进度（不报错，第一关就是空进度开始）
func load_progress() -> bool:
	cleared.clear()
	unlocked.clear()
	var data = _store.load_slot(slot)
	if data == null:
		return true
	var raw: Dictionary = {}
	if data.progress is Dictionary:
		raw = data.progress
	for id: Variant in (raw.get("cleared", []) as Array):
		cleared.append(str(id))
	for id: Variant in (raw.get("unlocked", []) as Array):
		unlocked.append(str(id))
	return true


func is_cleared(level_id: String) -> bool:
	return cleared.has(level_id)


func is_unlocked(level_id: String) -> bool:
	return unlocked.has(level_id)


## 记一次通关：写入 cleared，并把 unlocks 记进 unlocked；返回 {ok, reason}
func mark_cleared(level_id: String, unlock_ids: Array = []) -> Dictionary:
	if level_id.is_empty():
		last_error = "关卡 id 为空"
		push_error("CampaignProgress: " + last_error)
		return {"ok": false, "reason": last_error}
	var level_volume: String = volume_of(level_id)
	if level_volume.is_empty():
		last_error = "未知关卡（campaign 里没有、也没有关卡文件）：" + level_id
		push_error("CampaignProgress: " + last_error)
		return {"ok": false, "reason": last_error}
	var data = _store.load_slot(slot)
	if data == null:
		data = SaveDataClass.new()
		data.slot = slot
	data.level_id = level_id
	var progress: Dictionary = data.progress if data.progress is Dictionary else {}
	var cleared_list: Array = progress.get("cleared", []) as Array
	var unlocked_list: Array = progress.get("unlocked", []) as Array
	if not cleared_list.has(level_id):
		cleared_list.append(level_id)
	for id: Variant in unlock_ids:
		if not unlocked_list.has(str(id)):
			unlocked_list.append(str(id))
	progress["cleared"] = cleared_list
	progress["unlocked"] = unlocked_list
	data.progress = progress
	var result: Dictionary = _store.save(data)
	if not bool(result.get("ok", false)):
		last_error = "存档写入失败：%s" % str(result.get("reason", ""))
		push_error("CampaignProgress: " + last_error)
		return {"ok": false, "reason": last_error}
	load_progress()
	return {"ok": true, "reason": ""}


## 关卡通关后应该解锁的节点（campaign.json 里该节点的 next）
static func unlocks_after(level_id: String) -> Array:
	var graph = CampaignGraphClass.new()
	if not graph.load_from_file(CAMPAIGN_PATH):
		return []
	var node: Dictionary = graph.node_of(level_id)
	var from_volume: String = volume_of(level_id)
	var raw: Array = node.get("next", []) as Array
	var declared: Array = declared_unlocks_from(from_volume)
	var out: Array = []
	for next_id: Variant in raw:
		var to_volume: String = volume_of(str(next_id))
		if from_volume.is_empty() or to_volume.is_empty() or to_volume == from_volume or declared.has(to_volume):
			out.append(next_id)
			continue
		push_warning("CampaignProgress: 跨章解锁 %s（%s）未在 volumes[%s].unlocks_from 声明，已跳过" % [
			str(next_id), to_volume, from_volume])
	return out


## 关卡属于哪一卷（DEVELOPMENT.md §2）：先查 campaign 节点，再回退到关卡文件的 volume。
static func volume_of(level_id: String) -> String:
	if level_id.is_empty():
		return ""
	var graph = CampaignGraphClass.new()
	if graph.load_from_file(CAMPAIGN_PATH):
		var node: Dictionary = graph.node_of(level_id)
		var node_volume: String = str(node.get("volume", ""))
		if not node_volume.is_empty():
			return node_volume
	var map_path: String = "res://data/maps/%s.json" % level_id
	if not FileAccess.file_exists(map_path):
		return ""
	var data: Dictionary = ConfigLoader.read_json(map_path)
	return str(data.get("volume", ""))


## 该卷在 content_manifest 里声明过的"可以解锁我的前序卷"。
static func declared_unlocks_from(volume: String) -> Array:
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var entry: Dictionary = volumes.get(volume, {}) as Dictionary
	return entry.get("unlocks_from", []) as Array