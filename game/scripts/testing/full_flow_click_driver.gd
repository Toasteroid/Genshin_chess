class_name FullFlowClickDriver
extends CanvasLayer
## 可复用的真实 UI 点击驱动（只用于测试/演示，不进入生产入口）。
## - 真实运行游戏，不使用 headless；
## - 通过真实 InputEventMouseButton / InputEventKey 驱动 UI；
## - 每一步在屏幕上显示：动作、状态、失败原因、Reject 日志。
## - 流程用 JSON 描述（地图/单位通过 id/格坐标绑定），不写死某张地图的战斗规则。

signal finished(ok: bool)

const LAYER: int = 200

var battle: Node = null
var flow: Dictionary = {}
var steps: Array = []
var index: int = 0
var running: bool = false
var failed: bool = false

var _panel: PanelContainer = null
var _title: Label = null
var _status: Label = null
var _log_view: RichTextLabel = null
var _logs: Array[String] = []
var _last_step: String = ""


func setup(p_battle: Node, p_flow: Dictionary) -> void:
	battle = p_battle
	flow = p_flow
	steps = (p_flow.get("steps", []) as Array).duplicate(true)
	_build_overlay()


func start() -> void:
	if running:
		return
	running = true
	index = 0
	_run.call_deferred()


func _run() -> void:
	_log("START flow=%s" % str(flow.get("id", "unnamed")))
	while running and index < steps.size():
		var step: Dictionary = steps[index]
		var action: String = str(step.get("action", ""))
		_set_status("步骤 %d/%d：%s" % [index + 1, steps.size(), _describe(step)], false)
		await _frames(2)
		var ok: bool = await _execute(step)
		if not ok:
			_fail("步骤 %d 失败：%s" % [index + 1, _describe(step)])
			return
		index += 1
	if running:
		_set_status("完成：已到达流程终点", false)
		_log("PASS flow=%s steps=%d" % [str(flow.get("id", "")), steps.size()])
		running = false
		finished.emit(true)


func _execute(step: Dictionary) -> bool:
	match str(step.get("action", "")):
		"wait":
			await _seconds(float(step.get("seconds", 0.5)))
			return true
		"wait_for":
			return await _wait_condition(step)
		"wait_objective":
			return await _wait_condition({"condition": "objective_contains",
				"contains": step.get("contains", ""), "timeout": step.get("timeout", 20.0),
				"advance_dialogue": true})
		"advance_dialogue":
			return await _advance_dialogue(int(step.get("limit", 80)))
		"click_story":
			await _click_story()
			return true
		"click_cell":
			var cell: Vector2i = _cell(step.get("cell", []))
			if cell == BoardInteraction.OUT_OF_BOUNDS:
				return false
			await _click_world(cell)
			await _frames(2)
			return true
		"move_to":
			return await _move_to(_cell(step.get("cell", [])), float(step.get("timeout", 20.0)))
		"click_actor":
			var actor_id: int = int(step.get("unit", flow.get("actor_id", 1)))
			var actor_cell: Vector2i = _actor_cell(actor_id)
			if actor_cell == BoardInteraction.OUT_OF_BOUNDS:
				return false
			await _click_world(actor_cell)
			await _frames(2)
			return true
		"click_skill":
			var slot: Control = _skill_slot(str(step.get("id", "")))
			if slot == null or not slot.visible:
				_log("找不到可见技能按钮：%s" % str(step.get("id", "")))
				return false
			_log("点击技能 %s @ %s" % [str(step.get("id", "")), str(slot.get_global_rect())])
			await _click_control(slot)
			_log("技能点击后 armed=%s" % str(battle.intents.target_intents.armed_slot))
			await _frames(2)
			return true
		"follow_unit":
			return await _follow_unit(step)
		"click_nearest_target":
			var target_cell: Vector2i = _nearest_target()
			if target_cell == BoardInteraction.OUT_OF_BOUNDS:
				return false
			_log("点击靶子 %s" % str(target_cell))
			await _click_world(target_cell)
			_log("靶子点击后 armed=%s targets=%d" % [
				str(battle.intents.target_intents.armed_slot),
				battle.scenario.targets.remaining()])
			await _frames(2)
			return true
		"press_key":
			var key: int = _keycode(str(step.get("key", "F")))
			await _press_key(key)
			return true
		"assert":
			var ok_assert: bool = _check_condition(step)
			if not ok_assert:
				_log("断言失败：%s" % _describe(step))
			return ok_assert
		_:
			_log("未知动作：%s" % str(step.get("action", "")))
			return false


func _advance_dialogue(limit: int) -> bool:
	# 开火/移动后的下一句可能晚一两帧才出现；先等一拍再判断 busy。
	await _frames(4)
	var guard: int = 0
	var idle: int = 0
	while running and guard < limit:
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			guard += 1
			idle = 0
		else:
			idle += 1
			if idle > 40:
				break
		await _frames(2)
	if guard >= limit:
		_log("对话推进超过 %d 次，疑似卡住" % limit)
		return false
	_log("对话推进完成（%d 次点击）" % guard)
	return true


## 跟着带路 NPC 走：玩家不瞬移；只把“下一步落点”转换成真实棋盘点击。
## 直到 leader 到达目标格并稳定一段时间，且玩家仍在 max_gap 内。
func _follow_unit(step: Dictionary) -> bool:
	var leader_id: int = int(step.get("leader", 2))
	var follower_id: int = int(step.get("follower", flow.get("actor_id", 1)))
	var target_cell: Vector2i = _cell(step.get("target", [31, 78]))
	var max_gap: int = int(step.get("max_gap", 4))
	var timeout: float = float(step.get("timeout", 45.0))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	var stable: int = 0
	while running and Time.get_ticks_msec() < until:
		var leader_cell: Vector2i = _actor_cell(leader_id)
		var follower_cell: Vector2i = _actor_cell(follower_id)
		if leader_cell == target_cell:
			stable += 1
			if stable >= 30 and BoardMetrics.chebyshev(leader_cell, follower_cell) <= max_gap:
				_log("跟随完成：leader=%s follower=%s" % [str(leader_cell), str(follower_cell)])
				return true
		else:
			stable = 0
		if battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			await _frames(2)
			continue
		if BoardMetrics.chebyshev(leader_cell, follower_cell) > max_gap:
			_log("follow gap=%d leader=%s actor=%s" % [
				BoardMetrics.chebyshev(leader_cell, follower_cell), str(leader_cell), str(follower_cell)])
			var follower: UnitState = _actor(follower_id)
			if follower != null and follower.get_ap() <= 0:
				await _click_skill_id("end_turn")
				await _frames(8)
				continue
			var dest: Vector2i = _follow_step_toward(leader_cell, follower_cell)
			_log("follow step -> %s" % str(dest))
			if dest != BoardInteraction.OUT_OF_BOUNDS:
				await _click_world(dest)
				await _frames(8)
				continue
		await _frames(2)
	_log("跟随超时：leader=%s follower=%s target=%s" % [
		str(_actor_cell(leader_id)), str(_actor_cell(follower_id)), str(target_cell)])
	return false


## 只走「离 leader 更近的相邻一格」。一格一步，避免把整条远路径塞给一次点击。
func _follow_step_toward(leader_cell: Vector2i, follower_cell: Vector2i) -> Vector2i:
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var follower_unit: UnitState = _actor(1)
	if battle.pathfinder != null and follower_unit != null:
		var path: Array[Vector2i] = battle.pathfinder.find_path(
			follower_cell, leader_cell, follower_unit.is_flying())
		if not path.is_empty() and path[0] != follower_cell:
			return path[0]
	# 允许“距离不增加”的横向/纵向格：leader 在对角时，单轴一步的切比雪夫距离不变。
	var best_d: int = BoardMetrics.chebyshev(follower_cell, leader_cell) + 1
	for dir: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
		var cell: Vector2i = follower_cell + dir
		if not battle.grid.is_inside(cell) or not battle.grid.is_terrain_walkable(cell):
			continue
		if battle.grid.get_occupant(cell) >= 0:
			continue
		var d: int = BoardMetrics.chebyshev(cell, leader_cell)
		if d < best_d:
			best_d = d
			best = cell
	return best


func _click_skill_id(id_text: String) -> void:
	var slot: Control = _skill_slot(id_text)
	if slot != null and slot.visible:
		await _click_control(slot)
		await _frames(3)


func _follow_destination(leader_cell: Vector2i, follower_cell: Vector2i) -> Vector2i:
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var best_d: int = 1 << 30
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = leader_cell + Vector2i(dx, dy)
				if not battle.grid.is_inside(cell):
					continue
				if not battle.grid.is_terrain_walkable(cell) or battle.grid.get_occupant(cell) >= 0:
					continue
				var d: int = BoardMetrics.chebyshev(cell, follower_cell)
				if d < best_d:
					best_d = d
					best = cell
		if best != BoardInteraction.OUT_OF_BOUNDS:
			return best
	return best


func _move_to(cell: Vector2i, timeout: float) -> bool:
	if cell == BoardInteraction.OUT_OF_BOUNDS:
		return false
	var actor_id: int = int(flow.get("actor_id", 1))
	_log("移动 u%d -> %s" % [actor_id, str(cell)])
	await _click_world(cell)
	_log("移动点击已发送")
	await _frames(3)
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < until:
		if _actor_cell(actor_id) == cell:
			_log("已到达 %s" % str(cell))
			return true
		await _frames(2)
	_log("移动超时：u%d 仍在 %s，目标 %s" % [actor_id,
		str(_actor_cell(actor_id)), str(cell)])
	return false


func _wait_condition(step: Dictionary) -> bool:
	var timeout: float = float(step.get("timeout", 20.0))
	var until: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while running and Time.get_ticks_msec() < until:
		if _check_condition(step):
			return true
		var auto_advance: bool = bool(step.get("advance_dialogue", false)) 			or str(step.get("condition", "")) == "chapter"
		if auto_advance and battle.story_view != null and battle.story_view.is_busy():
			await _click_story()
			await _frames(2)
			continue
		await _frames(2)
	_log("等待超时：%s；当前=chapter %s / objective %s" % [
		_describe(step), _chapter(), _objective()])
	return false


func _check_condition(step: Dictionary) -> bool:
	match str(step.get("condition", "")):
		"objective_contains":
			return _objective().contains(str(step.get("contains", "")))
		"chapter":
			return _chapter() == str(step.get("chapter", ""))
		"story_busy":
			return battle.story_view != null and battle.story_view.is_busy()
		"unit_at":
			return _actor_cell(int(step.get("unit", 1))) == _cell(step.get("cell", []))
		"ap":
			var u: UnitState = _actor(int(step.get("unit", 1)))
			return u != null and u.get_ap() == int(step.get("value", 1))
		"targets_remaining":
			return battle.scenario.targets != null \
				and battle.scenario.targets.remaining() == int(step.get("value", 0))
		"not_tutorial":
			return _chapter() not in ["tutorial_1", "tutorial_2", "tutorial_3", ""]
		"on_overwatch":
			var ow_unit: UnitState = _actor(int(step.get("unit", 1)))
			return ow_unit != null and ow_unit.is_on_overwatch()
		_:
			return false


func _click_world(cell: Vector2i) -> void:
	var viewport: Viewport = battle.get_viewport()
	var viewport_pos: Vector2 = viewport.get_canvas_transform() * BoardInteraction.cell_center(cell)
	await _click_at(_to_window(viewport_pos))


func _click_control(control: Control) -> void:
	await _click_at(_to_window(control.get_global_rect().get_center()))


func _click_story() -> void:
	var viewport: Viewport = battle.get_viewport()
	await _click_at(_to_window(viewport.get_visible_rect().get_center()))


func _to_window(viewport_pos: Vector2) -> Vector2:
	var vp: Viewport = battle.get_viewport()
	var window_size: Vector2 = Vector2(battle.get_window().size)
	var viewport_size: Vector2 = vp.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return viewport_pos
	return viewport_pos * (window_size / viewport_size)


func _click_at(screen_pos: Vector2) -> void:
	# 不抢系统鼠标：只向游戏窗口投递像素点击事件。
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = screen_pos
	down.global_position = screen_pos
	Input.parse_input_event(down)
	await _frames(1)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = screen_pos
	up.global_position = screen_pos
	Input.parse_input_event(up)
	await _frames(1)


func _press_key(keycode: int) -> void:
	var down: InputEventKey = InputEventKey.new()
	down.keycode = keycode
	down.pressed = true
	Input.parse_input_event(down)
	await _frames(1)
	var up: InputEventKey = InputEventKey.new()
	up.keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(1)


func _skill_slot(id_text: String) -> Control:
	if battle.skill_bar == null:
		return null
	return battle.skill_bar.slot_of(StringName(id_text))


func _nearest_target() -> Vector2i:
	if battle.scenario == null or battle.scenario.targets == null:
		return BoardInteraction.OUT_OF_BOUNDS
	var actor_cell: Vector2i = _actor_cell(int(flow.get("actor_id", 1)))
	var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var best_d: int = 1 << 30
	for c: Vector2i in battle.scenario.targets.cells():
		# 目标不能被底部 HUD/技能栏盖住；否则像素点击会打到技能按钮（会误切武器）。
		var viewport_pos: Vector2 = battle.get_viewport().get_canvas_transform() * BoardInteraction.cell_center(c)
		if viewport_pos.y > 940.0:
			continue
		if battle.hud != null and battle.hud.skill_bar != null 				and battle.hud.skill_bar.get_global_rect().has_point(viewport_pos):
			continue
		var d: int = absi(c.x - actor_cell.x) + absi(c.y - actor_cell.y)
		if d < best_d:
			best_d = d
			best = c
	return best


func _actor_cell(unit_id: int) -> Vector2i:
	if battle.grid == null:
		return BoardInteraction.OUT_OF_BOUNDS
	return battle.grid.get_cell_of(unit_id)


func _actor(unit_id: int) -> UnitState:
	return battle.scenario.unit_by_id(unit_id) if battle.scenario != null else null


func _chapter() -> String:
	return battle.story_runner.current_chapter() if battle.story_runner != null else ""


func _objective() -> String:
	return battle.story_view.objective_text() if battle.story_view != null else ""


func _cell(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return BoardInteraction.OUT_OF_BOUNDS


func _keycode(text: String) -> int:
	match text.to_upper():
		"F": return KEY_F
		"R": return KEY_R
		"SPACE": return KEY_SPACE
		"ESC": return KEY_ESCAPE
		_: return KEY_NONE


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _seconds(duration: float) -> void:
	await get_tree().create_timer(maxf(duration, 0.01)).timeout


func _describe(step: Dictionary) -> String:
	var text: String = str(step.get("action", ""))
	for key: String in ["id", "contains", "chapter", "cell", "unit", "condition", "value"]:
		if step.has(key):
			text += " %s=%s" % [key, str(step[key])]
	return text


func _set_status(text: String, is_error: bool) -> void:
	_last_step = text
	if _status != null:
		_status.text = text
		_status.modulate = Color(1, 0.42, 0.36) if is_error else Color(0.78, 0.92, 1.0)


func _log(line: String) -> void:
	var stamped: String = "[%s] %s" % [Time.get_time_string_from_system(), line]
	_logs.append(stamped)
	if _logs.size() > 12:
		_logs.pop_front()
	print("[FullFlow] " + line)
	if _log_view != null:
		_log_view.text = "\n".join(_logs)


func _fail(reason: String) -> void:
	failed = true
	running = false
	_log("FAIL " + reason)
	for rejection: String in Reject.recent().slice(maxi(0, Reject.recent().size() - 5)):
		_log("REJECT " + rejection)
	_set_status("失败：" + reason + "\n当前章节：" + _chapter() + " / 目标：" + _objective(), true)
	finished.emit(false)


func _build_overlay() -> void:
	layer = LAYER
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = PanelContainer.new()
	_panel.position = Vector2(18, 18)
	_panel.size = Vector2(620, 190)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.035, 0.055, 0.88)
	style.border_color = Color(0.35, 0.7, 1.0, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_title = Label.new()
	_title.text = "FULL-FLOW CLICK DRIVER"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_title)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 14)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_status)
	_log_view = RichTextLabel.new()
	_log_view.custom_minimum_size = Vector2(596, 120)
	_log_view.fit_content = false
	_log_view.scroll_active = false
	_log_view.add_theme_font_size_override("normal_font_size", 12)
	_log_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_log_view)
	_set_status("等待启动", false)
