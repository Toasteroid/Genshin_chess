class_name CampaignProgress
extends RefCounted
## 战役进度：已通关 / 已解锁（纯数据层：只有内存状态 + 只读槽位，不直接落盘）。
##
## 存在 SaveStore 的槽位里（progress = {cleared, unlocked}）；本类只读槽位 + 改内存状态。
## **唯一落盘入口 = SaveService.save_now / Save.mark_cleared**（AGENTS §15.5 判例表「通关落盘」）。
## 以前本类 mark_cleared 直接 _store.save，和 SaveService.save_now 构成两个写入口；
## 槽位切换后两边各写各的，vol2 通关会被旧槽位的 cleared 列表覆盖（用户 2026-12-20 再次报障）。

const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var slot: int = 1
var cleared: Array[String] = []
var unlocked: Array[String] = []
var last_error: String = ""
var _store: SaveStore = null


func setup(p_store: SaveStore = null, p_slot: int = 1) -> void:
	# 没有 store 就报错，不静默自造一份（那会写到另一个目录，成为第二份真相）。
	# 只读查询（is_cleared 之类）/测试注入 UI 进度时允许无 store。
	_store = p_store
	if _store == null:
		push_error("CampaignProgress: setup 没有拿到 SaveStore（无法读盘）")
	slot = maxi(1, p_slot)


## 绑定槽位（唯一所有者是 SaveService：boot / save_to_slot / delete_slot 时同步）。
func bind_slot(p_slot: int) -> void:
	slot = maxi(1, p_slot)


## 从槽位读进度；没有存档当空进度（不报错，第一关就是空进度开始）。
## 只读：绝不写盘。
func load_progress() -> bool:
	cleared.clear()
	unlocked.clear()
	if _store == null:
		return false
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


## 存档里缓存的「已解锁」名单。
## **不是解锁判据**：判据只有一份 —— CampaignGraph.is_unlocked（campaign.json 的 requires + 已通关集合）。
## 这里只用于展示/兼容旧档；调用方不许拿它来开关卡（AGENTS §15.5 判例表「解锁关系」）。
func is_unlocked(level_id: String) -> bool:
	return unlocked.has(level_id)


## 把一次通关写进**内存状态**（纯变更，不落盘）。
## 唯一持久化入口是 SaveService.mark_cleared（更新内存 → save_now 单次写盘 → 回读验证）。
func apply_cleared(level_id: String, unlock_ids: Array = []) -> Dictionary:
	if level_id.is_empty():
		last_error = "关卡 id 为空"
		push_error("CampaignProgress: " + last_error)
		return {"ok": false, "reason": last_error}
	var level_volume: String = volume_of(level_id)
	if level_volume.is_empty():
		last_error = "未知关卡（campaign 里没有、也没有关卡文件）：" + level_id
		push_error("CampaignProgress: " + last_error)
		return {"ok": false, "reason": last_error}
	if not cleared.has(level_id):
		cleared.append(level_id)
	for id: Variant in unlock_ids:
		var sid: String = str(id)
		if not unlocked.has(sid):
			unlocked.append(sid)
	last_error = ""
	return {"ok": true, "reason": ""}


## 关卡通关后应该解锁的节点（campaign.json 里该节点的 next）
static func unlocks_after(level_id: String) -> Array:
	var graph = CampaignGraphClass.new()
	if not graph.load_from_file(CAMPAIGN_PATH):
		return []
	var node: Dictionary = graph.node_of(level_id)
	var from_volume: String = volume_of(level_id)
	var raw: Array = node.get("next", []) as Array
	var out: Array = []
	for next_id: Variant in raw:
		var to_volume: String = volume_of(str(next_id))
		if from_volume.is_empty() or to_volume.is_empty() or to_volume == from_volume:
			out.append(next_id)
			continue
		# 跨卷解锁：声明写在**被解锁的那一卷**上（content_manifest 的 volumes.vol2.unlocks_from = ["vol1"]）。
		if declared_unlocks_from(to_volume).has(from_volume):
			out.append(next_id)
			continue
		push_warning("CampaignProgress: 跨章解锁 %s（%s）未在 volumes[%s].unlocks_from 声明，已跳过" % [
			str(next_id), to_volume, to_volume])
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
