class_name BattleSaveCoordinator
extends RefCounted

const PauseMenuClass = preload("res://scripts/ui/battle/pause_menu.gd")
const SaveSlotPickerClass = preload("res://scripts/ui/battle/save_slot_picker.gd")
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")
## 表现层：关卡内存档与暂停（从 BattleScene 拆出的模块 6）。
##
## 职责：① 战斗自动存档（每 3 秒落一次盘，Save 服务内部还有节流）；
##       ② 胜利后清掉战斗快照（再进来是打完的关卡，不是回到一半）；
##       ③ 当前局面 → 存档快照；ESC 菜单 / 存档槽位面板的装配与导航；
##       ④ 「继续战斗」写档（选槽 → 带关卡与队伍信息落盘）。
##
## 依赖方向：ui/battle（表现）→ systems/save（Save 服务，按 /root/Save 路径取，不用全局标识符）
##          + core（BattleSnapshot 捕获）。不改战斗状态。

var _parent: Node = null
## 场景侧的只读状态提供：{"session","scenario","grid","director","spawner","chapter","story_active"}
var _state: Callable = Callable()
## 场景侧写档需要补的关卡信息：level_id / map_path / pending_party
var _level_info: Callable = Callable()

var pause_menu = null
var slot_picker = null
var _autosave_tick: int = 0
var _victory_saved: bool = false


func setup(parent: Node, state: Callable, level_info: Callable) -> void:
	_parent = parent
	_state = state
	_level_info = level_info


## 取存档服务（Autoload Save）。用路径取而不是全局标识符：
## 全局标识符要求编译期就能解析 autoload，headless 脚本模式下会报 "Identifier not found"。
func save_service() -> Node:
	if _parent == null:
		return null
	return _parent.get_node_or_null("/root/Save")


## 当前局面 -> 存档快照（保存用；没有在战斗就返回空）。
func build_snapshot() -> Dictionary:
	var s: Dictionary = _state.call() if _state.is_valid() else {}
	if s.get("session") == null or s.get("scenario") == null or s.get("grid") == null:
		return {}
	return BattleSnapshot.capture(s["scenario"], s["grid"], s["director"], s["spawner"],
		str(s.get("chapter", "")), s["session"])


## 剧本是否在推进（战斗阶段的判定条件之一）
func story_active() -> bool:
	var s: Dictionary = _state.call() if _state.is_valid() else {}
	var host = s.get("story_host")
	return host != null and host.active


## 战斗自动存档：每 180 帧（约 3 秒）落一次盘（Save 内部还有 6 秒节流），中途退出可以「继续战斗」。
## 只在真的在打（本回合系统已就绪、未分胜负）时存。
func maybe_autosave() -> void:
	# 测试/headless 进程不自动存档：避免污染玩家档位，也避免测试里每 3 秒拼一次快照
	if SaveStoreClass.is_headless_process():
		return
	var service: Node = save_service()
	if service == null:
		return
	_autosave_tick += 1
	if _autosave_tick % 180 != 0:
		return
	var s: Dictionary = _state.call() if _state.is_valid() else {}
	if s.get("session") == null or s.get("scenario") == null or s.get("grid") == null:
		return
	if s["session"].is_over() or not story_active():
		return
	var snapshot: Dictionary = build_snapshot()
	if snapshot.is_empty():
		return
	var result: Dictionary = service.autosave_battle(snapshot)
	if not bool(result.get("ok", true)):
		push_warning("BattleScene: 自动存档失败：%s" % str(result.get("reason", "")))


## 胜利：清掉存档里的战斗快照（再进来就是打完的关卡，而不是回到一半）
func maybe_clear_saved_battle() -> void:
	if SaveStoreClass.is_headless_process() or _victory_saved:
		return
	var s: Dictionary = _state.call() if _state.is_valid() else {}
	var session = s.get("session")
	if session == null:
		return
	var service: Node = save_service()
	if service == null:
		return
	if not session.is_over() or session.over_text() != "victory":
		return
	_victory_saved = true
	service.clear_battle()


# ---------------------------------------------------------------- 暂停菜单 / 存档槽位

## 关卡内 ESC 菜单：懒创建（测试场景也要有，所以不塞进某个特定构建函数）
func ensure_pause_menu() -> void:
	if _parent == null:
		return
	var pause_layer: CanvasLayer = _parent.get_node_or_null("PauseLayer") as CanvasLayer
	if pause_layer == null:
		pause_layer = CanvasLayer.new()
		pause_layer.name = "PauseLayer"
		# 60 曾被故事层/底部条盖住（用户 2026-12-06 截图：对话框压住保存面板）：直接拉到最上面
		pause_layer.layer = 1000
		_parent.add_child(pause_layer)
	if pause_menu == null or not is_instance_valid(pause_menu):
		pause_menu = PauseMenuClass.new()
		pause_menu.name = "PauseMenu"
		pause_layer.add_child(pause_menu)
		pause_menu.resume_requested.connect(resume_from_pause)
		pause_menu.save_requested.connect(open_save_picker)
		pause_menu.action_requested.connect(handle_pause_action)
	if slot_picker == null or not is_instance_valid(slot_picker):
		slot_picker = SaveSlotPickerClass.new()
		slot_picker.name = "SaveSlotPicker"
		pause_layer.add_child(slot_picker)
		slot_picker.slot_chosen.connect(on_slot_chosen)
		slot_picker.cancelled.connect(close_save_picker)


func is_pause_open() -> bool:
	return pause_menu != null and pause_menu.visible


func is_picker_open() -> bool:
	return slot_picker != null and slot_picker.visible


## 打开 ESC 菜单（暂停整棵树）
func open_pause_menu() -> void:
	ensure_pause_menu()
	pause_menu.visible = true
	slot_picker.visible = false
	if _tree() != null:
		_tree().paused = true


## 关闭菜单，回到战斗
## 保证未暂停（唯一写入口）：给「换场景 / 读档进入」这类入口用，
## 它们以前直接写 get_tree().paused，等于第二份真相（AGENTS §15.5 判例表「暂停状态」）。
func force_resume(reason: String = "") -> void:
	if not _tree().paused:
		return
	_tree().paused = false
	if not reason.is_empty():
		print("[暂停] 强制解除：%s" % reason)


func resume_from_pause() -> void:
	if slot_picker != null and slot_picker.visible:
		slot_picker.visible = false
	if pause_menu != null:
		pause_menu.visible = false
	if _tree() != null:
		_tree().paused = false


## 保存：选槽位
func open_save_picker() -> void:
	ensure_pause_menu()
	var service: Node = save_service()
	if service == null:
		return
	slot_picker.open(service.store, "")
	pause_menu.visible = false


func close_save_picker() -> void:
	if slot_picker != null:
		slot_picker.visible = false
	if pause_menu != null:
		pause_menu.visible = true


func on_slot_chosen(slot: int) -> void:
	var service: Node = save_service()
	if service == null:
		Reject.warn("保存", "存档服务未启动", "")
		return
	var snapshot: Dictionary = build_snapshot()
	if snapshot.is_empty():
		Reject.warn("保存", "当前不在战斗中，没有可保存的局面", "")
		return
	var info: Dictionary = _level_info.call() if _level_info.is_valid() else {}
	# 存档必须知道「这是哪一关」：直接进战斗（没有经过选人页）时由战场补上
	if str(service.data.level_id).is_empty():
		service.data.level_id = str(info.get("level_id", ""))
		service.data.map_path = str(info.get("map_path", ""))
		if (service.data.party as Array).is_empty():
			for member: Variant in (info.get("pending_party", []) as Array):
				service.data.party.append((member as Dictionary).duplicate(true))
	var result: Dictionary = service.save_to_slot(slot, snapshot, slot_picker.typed_name())
	if bool(result.get("ok", false)):
		slot_picker.visible = false
		pause_menu.visible = true
		pause_menu.show_toast("已保存到存档 %02d" % slot)
	else:
		Reject.warn("保存", "写档失败：%s" % str(result.get("reason", "")), "")


func handle_pause_action(action_id: String) -> void:
	if _tree() == null:
		return
	match action_id:
		"load_save":
			_tree().paused = false
			_tree().change_scene_to_file("res://scenes/ui/saves.tscn")
		"new_game":
			_tree().paused = false
			_tree().change_scene_to_file("res://scenes/ui/level_select.tscn")
		"settings":
			_tree().paused = false
			_tree().change_scene_to_file("res://scenes/ui/settings.tscn")
		"codex":
			_tree().paused = false
			_tree().change_scene_to_file("res://scenes/ui/codex.tscn")
		"quit":
			_tree().paused = false
			_tree().quit()
		_:
			Reject.warn("菜单", "关卡内菜单暂不支持该动作：%s" % action_id, "")


func _tree() -> SceneTree:
	if _parent == null:
		return null
	return _parent.get_tree()
