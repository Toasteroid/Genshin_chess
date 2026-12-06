extends Control
## 存档页 = 主页「继续游戏」的目标页（用户口径）。
##
## 职责：列出**真实**槽位（SaveStore.list_slots），点一个就继续那一局。
##   有战斗快照 → 直接回战场（BattleRequest 带快照，走 retry_data 恢复链）；
##   只有关卡存档 → 去选关页挑关卡。
## 空槽位保持禁用（不产生「点了没反应」的按钮）。

const CONFIG_PATH: String = "res://data/ui/saves.json"
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
const CampaignGraphClass = preload("res://scripts/systems/campaign/campaign_graph.gd")
const CAMPAIGN_PATH: String = "res://data/campaign/campaign.json"
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const BATTLE_SCENE: String = "res://scenes/battle/battle.tscn"
const LEVEL_SELECT: String = "res://scenes/ui/level_select.tscn"

@onready var _grid: GridContainer = %SlotGrid
@onready var _back_button: Button = %BackButton

var _config: Dictionary = {}
## 关卡 id -> 中文标题（来自 campaign 流程图节点）
var _titles: Dictionary = {}
## 可注入（测试用独立目录）；为空时用 Save 服务的槽位目录
var store = null
## 真实流程：用 /root/Save 服务；测试注入 store 时保持为空
var _service: Node = null
var rows: Array[Dictionary] = []


func _ready() -> void:
	_config = ConfigLoader.read_json(CONFIG_PATH)
	_load_titles()
	_grid.columns = int(_config.get("columns", 5))
	if store == null:
		_service = get_node_or_null("/root/Save")
		if _service != null:
			_service.ensure()
			store = _service.store
		else:
			store = SaveStoreClass.new()
	_build_slots()
	_back_button.pressed.connect(_on_back_pressed)


## 关卡中文名：campaign 流程图节点的 title（找不到就退回 id）
func _load_titles() -> void:
	var graph = CampaignGraphClass.new()
	if not graph.load_from_file(CAMPAIGN_PATH):
		push_warning("SavesPage: 关卡表读不出来：%s" % "; ".join(graph.errors))
		return
	for raw: Variant in graph.nodes:
		var node: Dictionary = raw as Dictionary
		_titles[str(node.get("id", ""))] = str(node.get("title", ""))


func _level_title(level_id: String) -> String:
	var title: String = str(_titles.get(level_id, ""))
	return level_id if title.is_empty() else title


func _build_slots() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	rows = store.list_slots()
	var by_slot: Dictionary = {}
	for row: Dictionary in rows:
		by_slot[int(row.get("slot", 0))] = row
	var slot_count: int = int(_config.get("slot_count", 50))
	for index: int in slot_count:
		var slot: int = index + 1
		var button: Button = Button.new()
		button.name = "Slot%02d" % slot
		button.custom_minimum_size = Vector2(150.0, 64.0)
		if by_slot.has(slot):
			var row: Dictionary = by_slot[slot]
			# 存档 01 / 妖精村 第一关 / 章节 · 时间
			var chapter: String = str(row.get("chapter", ""))
			var stamp: String = str(row.get("updated_at", ""))
			var custom: String = str(row.get("name", ""))
			var title: String = custom if not custom.is_empty() else _level_title(str(row.get("level_id", "")))
			button.text = "存档 %02d\n%s\n%s" % [slot, title,
				("%s   %s" % [chapter, stamp]) if not chapter.is_empty() else stamp]
			button.disabled = false
			button.pressed.connect(_on_slot_pressed.bind(slot))
		else:
			button.text = "存档 %02d\n（空）" % slot
			button.disabled = true
		_grid.add_child(button)


## 槽位数（测试用）
func slot_button_count() -> int:
	return _grid.get_child_count()


func enabled_slots() -> Array[int]:
	var out: Array[int] = []
	for slot: int in range(1, slot_button_count() + 1):
		var button: Button = _grid.get_child(slot - 1) as Button
		if button != null and not button.disabled:
			out.append(slot)
	return out


## 读取某个槽位并准备继续（不改场景，方便测试断言）。
## 返回 {ok, scene, reason}；scene 是接下来可以跳的页面。
func resume_slot(slot: int) -> Dictionary:
	# 用服务读档：把「当前槽位」切到这一格，之后的自动存档写回同一个槽位，
	# 不会出现「从 3 号档继续，自动存档却覆盖 1 号档」。
	if _service != null:
		_service.boot(slot)
		store = _service.store
	var data = store.load_slot(slot)
	if data == null:
		var reason: String = "槽位 %d 读不出来：%s" % [slot, store.last_error()]
		push_error("SavesPage: " + reason)
		return {"ok": false, "scene": "", "reason": reason}
	if data.level_id.is_empty():
		var reason2: String = "槽位 %d 没有关卡 id" % slot
		push_error("SavesPage: " + reason2)
		return {"ok": false, "scene": "", "reason": reason2}
	BattleRequestClass.set_pending(data.level_id, data.map_path, data.party, data.battle)
	var target: String = BATTLE_SCENE if not (data.battle as Dictionary).is_empty() else LEVEL_SELECT
	return {"ok": true, "scene": target, "reason": ""}


func _on_slot_pressed(slot: int) -> void:
	var result: Dictionary = resume_slot(slot)
	if not bool(result.get("ok", false)):
		return
	get_tree().change_scene_to_file(str(result.get("scene", "")))


func _on_back_pressed() -> void:
	var target: String = String(_config.get("home_scene", ""))
	if not target.is_empty():
		get_tree().change_scene_to_file(target)
