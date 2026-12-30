extends SceneTree
## 用户 2026-12-30 第 2 轮 bug 9 / bug 10 守卫（剧本结构 + 真实 StoryHost/Port/Views/UnitView 演出路径）：
##  bug 9：元帅被击杀后不显示尸体（unit JSON death_visual="stand"），小人立刻以【平常移动速度】
##         （stage_walk：host.move_seconds 每格，视觉先沿真实寻路路径走完再落逻辑格，非瞬移）
##         移动到地图中部上边缘 (62,1) 后消失（remove_unit recycle）；
##  bug 10：阿廖莎出现后：
##         (1) 移动到薇斯纳 Alter 小人的正下方 2 格（relative_to 102 + offset [0,2]，薇斯纳战中是动态位置）；
##         (2) 阿廖莎背对镜头（face=north）、薇斯纳正对镜头（face=south，锁朝向往北后退），
##             两人一起后退到地图中部上方边缘（薇斯纳 (62,1)、阿廖莎 (62,3)），不消失；
##         (3) 播放台词（172 行起），台词之后切 CG（背景 Vesna_Alyosha.png）。

const LEVEL_PATH: String = "res://data/maps/winter_palace_01.json"

class StageHost extends Node2D:
	var pacing_enabled: bool = true
	var move_seconds: float = 0.02
	var presentation_log: Array = []

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _chapter_of(level: Dictionary, chapter_id: String) -> Dictionary:
	for raw: Variant in (level.get("script", {}) as Dictionary).get("chapters", []):
		var c: Dictionary = raw as Dictionary
		if str(c.get("id", "")) == chapter_id:
			return c
	return {}


func _run() -> void:
	print("=== vol5 终章演出：元帅走位消失 + 阿廖莎/薇斯纳后退演出（bug 9/10）===")
	var level: Dictionary = ConfigLoader.read_json(LEVEL_PATH)
	_test_script_structure(level)
	await _test_marshal_walk_off(level)
	await _test_alyosha_vesna_staging(level)
	_finish()


# ---------------------------------------------------------------- 1. 剧本结构
func _test_script_structure(level: Dictionary) -> void:
	var def: ScriptDefinition = ScriptDefinition.from_dict(level.get("script", {}))
	_check("剧本定义通过校验（errors=%s）" % str(def.errors), def != null and def.is_valid())
	var chapters: Dictionary = {}
	for raw: Variant in (level.get("script", {}) as Dictionary).get("chapters", []):
		var c: Dictionary = raw as Dictionary
		chapters[str(c.get("id", ""))] = c.get("steps", []) as Array
	# ---- 决战章：击杀元帅 → 站立走位到 (62,1) → 消失 ----
	var boss: Array = chapters.get("vol5_5_boss", []) as Array
	var boss_ops: Array[String] = []
	for raw_s: Variant in boss:
		boss_ops.append(str((raw_s as Dictionary).get("op", "wait")))
	var wait_idx: int = boss_ops.find("wait")
	var move_idx: int = -1
	var marshal_walk: Dictionary = {}
	var marshal_remove_idx: int = -1
	for i: int in boss.size():
		var st: Dictionary = boss[i] as Dictionary
		if str(st.get("op", "")) == "move_unit" and int(st.get("unit", -1)) == 101:
			move_idx = i
			marshal_walk = st
		if str(st.get("op", "")) == "remove_unit" and int(st.get("unit", -1)) == 101:
			marshal_remove_idx = i
	_check("vol5_5_boss：先等待 unit_dead(fatui_psychics_marshal)，再让元帅走位（move=%d）" % move_idx,
		wait_idx >= 0 and move_idx > wait_idx and any_wait_type(boss, "unit_dead"))
	_check("vol5_5_boss：元帅走到地图中部上边缘 (62,1) 且带演出站立姿态 stage_pose（%s）" % str(marshal_walk),
		int(marshal_walk.get("unit", -1)) == 101
		and _cell_is(marshal_walk.get("cell", []), 62, 1) and bool(marshal_walk.get("stage_pose", false)))
	_check("vol5_5_boss：元帅到达后才 remove_unit(recycle=true)（走位 %d < 移除 %d）" % [move_idx, marshal_remove_idx],
		marshal_remove_idx > move_idx and _has_cell_reached(boss, 101, 62, 1))
	_check("vol5_5_boss：不再有旧的「2 回合 ROUND_START → enemies_leave」自动撤军", not any_wait_type(boss, "ROUND_START") and not boss_ops.has("enemies_leave"))
	# ---- 阿廖莎之死章 ----
	var after: Array = chapters.get("vol5_6_after", []) as Array
	var spawn_idx: int = -1
	var relative_idx: int = -1
	var relative_wait_idx: int = -1
	var vesna_move_idx: int = -1
	var alyosha_move_idx: int = -1
	var vesna_move: Dictionary = {}
	var alyosha_move: Dictionary = {}
	var remove_vesna: bool = false
	var remove_alyosha: bool = false
	var dialogue_start_idx: int = -1
	var background_idx: int = -1
	for i2: int in after.size():
		var st2: Dictionary = after[i2] as Dictionary
		var op: String = str(st2.get("op", ""))
		if op == "spawn_unit":
			var entry: Dictionary = st2.get("entry", {}) as Dictionary
			if str(entry.get("config", "")) == "alyosha":
				spawn_idx = i2
				_check("阿廖莎在 (62,44) 生成且固定 unit_id=103（%s）" % str(entry),
					int(entry.get("unit_id", -1)) == 103 and _cell_is(entry.get("cell", []), 62, 44))
		elif op == "move_unit":
			var uid: int = int(st2.get("unit", -1))
			if uid == 103 and int(st2.get("relative_to", -1)) == 102 and st2.has("offset"):
				var off: Array = st2.get("offset", []) as Array
				if off.size() == 2 and int(off[0]) == 0 and int(off[1]) == 2:
					relative_idx = i2
			if uid == 102 and _cell_is(st2.get("cell", []), 62, 1):
				vesna_move_idx = i2
				vesna_move = st2
			if uid == 103 and _cell_is(st2.get("cell", []), 62, 3):
				alyosha_move_idx = i2
				alyosha_move = st2
		elif op == "remove_unit":
			if int(st2.get("unit", -1)) == 102:
				remove_vesna = true
			if int(st2.get("unit", -1)) == 103:
				remove_alyosha = true
		elif op == "say" or op == "narrate":
			if dialogue_start_idx < 0 and str(st2.get("text", "")).begins_with("西蒙大哥"):
				dialogue_start_idx = i2
		elif op == "set_background":
			if str(st2.get("image", "")).contains("Vesna_Alyosha"):
				background_idx = i2
	# 相对 wait：cell_reached relative_to=102 offset=[0,2]
	for raw_w: Variant in after:
		var ws: Dictionary = raw_w as Dictionary
		var w: Variant = ws.get("wait", null)
		if w is Dictionary:
			var wd: Dictionary = w as Dictionary
			if str(wd.get("type", "")) == "cell_reached" and int(wd.get("unit", -1)) == 103 \
					and int(wd.get("relative_to", -1)) == 102:
				relative_wait_idx = 1
	_check("(10)(1) 阿廖莎移动到薇斯纳正下方 2 格：relative_to=102 / offset=[0,2]（move idx=%d，wait=%d）" % [
		relative_idx, relative_wait_idx],
		relative_idx > spawn_idx and spawn_idx >= 0 and relative_wait_idx == 1)
	_check("(10)(2) 薇斯纳后退到地图中部上方边缘 (62,1)：正对镜头 face=south、锁朝向 keep_facing（%s）" % str(vesna_move),
		vesna_move_idx > relative_idx and str(vesna_move.get("face", "")) == "south" and bool(vesna_move.get("keep_facing", false)))
	_check("(10)(2) 阿廖莎一起后退到 (62,3)（正下方 2 格）：背对镜头 face=north、锁朝向 keep_facing（%s）" % str(alyosha_move),
		alyosha_move_idx > vesna_move_idx and str(alyosha_move.get("face", "")) == "north" and bool(alyosha_move.get("keep_facing", false)))
	_check("(10)(2) 演出后两人**不消失**：章节内没有 remove_unit(102) / remove_unit(103)（vesna=%s alyosha=%s）" % [
		str(remove_vesna), str(remove_alyosha)], not remove_vesna and not remove_alyosha)
	_check("(10)(3) 两人就位后才播放台词（对话 idx=%d > 后退 idx=%d），台词后切 CG 背景（bg idx=%d）" % [
		dialogue_start_idx, alyosha_move_idx, background_idx],
		dialogue_start_idx > alyosha_move_idx and alyosha_move_idx > 0 and background_idx > dialogue_start_idx)
	# ---- 尾声：我方小队退场（保留） ----
	var epi: Array = chapters.get("vol5_7_epilogue", []) as Array
	var moved_ids: Array[int] = []
	var removed_ids: Array[int] = []
	for raw_e: Variant in epi:
		var es: Dictionary = raw_e as Dictionary
		if str(es.get("op", "")) == "move_unit":
			moved_ids.append(int(es.get("unit", -1)))
		elif str(es.get("op", "")) == "remove_unit":
			removed_ids.append(int(es.get("unit", -1)))
	_check("尾声：我方 8 人走向中侧下方并退场（moved=%d removed=%d）" % [moved_ids.size(), removed_ids.size()],
		moved_ids.size() == 8 and removed_ids.size() == 8)
	# ---- 第 6 波固定 unit_id ----
	var waves: Array = level.get("waves", []) as Array
	var wave6: Dictionary = waves[5] as Dictionary if waves.size() >= 6 else {}
	var ids: Dictionary = {}
	for raw_wv: Variant in (wave6.get("units", []) as Array):
		var wu: Dictionary = raw_wv as Dictionary
		ids[str(wu.get("config", ""))] = int(wu.get("unit_id", -1))
	_check("第 6 波元帅/薇斯纳带固定 unit_id（101/102；%s）" % str(ids),
		int(ids.get("fatui_psychics_marshal", -1)) == 101 and int(ids.get("Vesna_alter", -1)) == 102)


func any_wait_type(steps: Array, type_or_kind: String) -> bool:
	for raw: Variant in steps:
		var st: Dictionary = raw as Dictionary
		var w: Variant = st.get("wait", null)
		if w is Dictionary:
			var wd: Dictionary = w as Dictionary
			if str(wd.get("type", "")) == type_or_kind or str(wd.get("kind", "")) == type_or_kind:
				return true
	return false


func _has_cell_reached(steps: Array, unit_id: int, x: int, y: int) -> bool:
	for raw: Variant in steps:
		var st: Dictionary = raw as Dictionary
		var w: Variant = st.get("wait", null)
		if w is Dictionary:
			var wd: Dictionary = w as Dictionary
			if str(wd.get("type", "")) == "cell_reached" and int(wd.get("unit", -1)) == unit_id \
					and _cell_is(wd.get("cell", []), x, y):
				return true
	return false


func _cell_is(raw: Variant, x: int, y: int) -> bool:
	return raw is Array and (raw as Array).size() == 2 and int((raw as Array)[0]) == x and int((raw as Array)[1]) == y


# ---------------------------------------------------------------- 2. 真实场景装配
func _make_real_world(extra_units: Array) -> Dictionary:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var level: Dictionary = ConfigLoader.read_json(LEVEL_PATH)
	var units: Array = []
	for raw_u: Variant in (level.get("units", []) as Array):
		var u: Dictionary = raw_u as Dictionary
		units.append({"unit_id": int(u.get("unit_id", 0)), "config": str(u.get("config", "")),
			"side": "PLAYER", "cell": u.get("cell", [0, 0])})
	units.append_array(extra_units)
	var s: BattleScenario = BattleScenario.from_dict({"id": "finale_stage", "grid_size": [150, 50], "seed": 7, "units": units}, balance, weapons)
	if s == null or s.has_errors():
		return {"errors": s.errors if s != null else ["null"]}
	var map_data: MapData = MapData.from_json(LEVEL_PATH)
	var grid: GridState = MapLoader.load_grid(map_data)
	if not s.adopt_grid(grid):
		return {"errors": s.errors}
	s.hediff_lookup = Callable(hediffs, "get_definition")
	var session: BattleSession = s.make_session()
	return {"scenario": s, "session": session, "grid": grid, "level": level, "balance": balance}


func _make_host(world: Dictionary, chapter_id: String) -> Dictionary:
	var host_node: StageHost = StageHost.new()
	root.add_child(host_node)
	var unit_layer: Node2D = Node2D.new()
	host_node.add_child(unit_layer)
	var camera_node: Camera2D = Camera2D.new()
	root.add_child(camera_node)
	var cam: BattleCameraController = BattleCameraController.new()
	root.add_child(cam)
	cam.setup(camera_node, world["grid"])
	var s: BattleScenario = world["scenario"]
	var session: BattleSession = world["session"]
	var grid: GridState = world["grid"]
	var pf: BattlePathfinder = s.make_pathfinder()
	var views_dict: Dictionary = {}
	var markers: Array[Node2D] = []
	var unit_views: BattleUnitViews = BattleUnitViews.new()
	unit_views.setup(host_node, unit_layer, grid, pf, s, views_dict, markers, Color(0.35, 0.62, 0.95), Color(0.92, 0.42, 0.35))
	unit_views.spawn_all(s)
	var port: StoryActionPort = StoryActionPort.new()
	port.setup(s, session, grid)
	port.bind_views(unit_views, cam)
	var level: Dictionary = world["level"]
	var chapter: Dictionary = _chapter_of(level, chapter_id)
	var test_level: Dictionary = {"units": level.get("units", []), "script": {"version": 1, "retry": "chapter", "chapters": [chapter]}}
	var host: BattleStoryHost = BattleStoryHost.new()
	var ok: bool = host.start(test_level, session, s, grid, null, root, func(_text: String) -> void: pass, port, Callable(), chapter_id)
	return {"ok": ok, "host": host, "port": port, "unit_views": unit_views, "views": views_dict, "host_node": host_node, "camera": cam, "camera_node": camera_node}


func _pump(host: BattleStoryHost, frames: int) -> void:
	for _i: int in frames:
		await process_frame
		if host == null or not host.active:
			return
		host.tick(1.0 / 60.0)
		if host.view != null and host.view.is_busy():
			host.view.advance()


func _cleanup(h: Dictionary) -> void:
	var host: BattleStoryHost = h.get("host", null) as BattleStoryHost
	if host != null and host.view != null and is_instance_valid(host.view):
		host.view.queue_free()
	var host_node: Node = h.get("host_node", null) as Node
	if host_node != null and is_instance_valid(host_node):
		host_node.queue_free()
	var cam: Node = h.get("camera", null) as Node
	if cam != null and is_instance_valid(cam):
		cam.queue_free()
	var cam_node: Node = h.get("camera_node", null) as Node
	if cam_node != null and is_instance_valid(cam_node):
		cam_node.queue_free()
	await process_frame


# ---------------------------------------------------------------- 3. bug 9 真实施演
func _test_marshal_walk_off(level: Dictionary) -> void:
	var world: Dictionary = _make_real_world([{"unit_id": 101, "config": "fatui_psychics_marshal", "side": "ENEMY", "cell": [62, 30]}])
	_check("bug 9 场景装配干净（%s）" % str(world.get("errors", [])), not world.has("errors"))
	if world.has("errors"):
		return
	var grid: GridState = world["grid"]
	var h: Dictionary = _make_host(world, "vol5_5_boss")
	_check("bug 9 真实 StoryHost 启动成功", bool(h.get("ok", false)))
	if not bool(h.get("ok", false)):
		return
	var host: BattleStoryHost = h["host"]
	var views: Dictionary = h["views"]
	var marshal_view: UnitView = views.get(101, null) as UnitView
	var marshal: UnitState = (world["scenario"] as BattleScenario).unit_by_id(101)
	_check("元帅视图存在且 death_visual=stand（数据面：死亡不画尸体）",
		marshal_view != null and marshal.death_visual() == "stand")
	# 推进对白（150-165）到 wait unit_dead
	for _i: int in 1200:
		await process_frame
		host.tick(1.0 / 60.0)
		if host.view.is_busy():
			host.view.advance()
		if str(host.runner.current_wait().get("type", "")) == "unit_dead":
			break
	_check("推进对白后进入 wait unit_dead（%s）" % str(host.runner.current_wait()),
		str(host.runner.current_wait().get("type", "")) == "unit_dead")
	# 击杀：立刻不显示尸体（旧代码这里画压暗躯体+叉）
	marshal.force_death()
	_check("元帅被击杀（dead=%s）" % str(marshal.is_dead()), marshal.is_dead())
	_check("被击杀瞬间不显示尸体（draws_corpse=%s；旧代码 true → 红）" % str(marshal_view.draws_corpse()),
		not marshal_view.draws_corpse())
	var start_cell: Vector2i = Vector2i(62, 30)
	var target_cell: Vector2i = Vector2i(62, 1)
	var start_pos: Vector2 = BoardInteraction.cell_center(start_cell)
	var target_pos: Vector2 = BoardInteraction.cell_center(target_cell)
	var saw_pose: bool = false
	var saw_walking: bool = false
	var saw_mid_position: bool = false
	var logical_held_while_walking: bool = false
	var logical_reached_top: bool = false
	var view_reached_top: bool = false
	var view_target_is_top: bool = false
	var last_view_pos: Vector2 = Vector2.ZERO
	var removed: bool = false
	var corpse_ever_drawn: bool = false
	var view_seen_before_remove: bool = false
	var follow_vec2_ok: bool = true
	var follow_tracks_view: bool = true
	var camera_moved_frames: int = 0
	var last_cam_pos: Vector2 = (h["camera_node"] as Camera2D).global_position
	var cam_ctrl_m: BattleCameraController = h["camera"] as BattleCameraController
	var deadline: int = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if host.active:
			host.tick(1.0 / 60.0)
			if host.view.is_busy():
				host.view.advance()
		if grid.has_unit(101):
			view_seen_before_remove = true
			last_view_pos = marshal_view.position
			if marshal_view.draws_corpse():
				corpse_ever_drawn = true
			if marshal_view.is_staging_pose():
				saw_pose = true
			var cam_now: Vector2 = (h["camera_node"] as Camera2D).global_position
			if cam_now.distance_to(last_cam_pos) > 0.01:
				camera_moved_frames += 1
				last_cam_pos = cam_now
			if marshal_view.is_stage_walking() and cam_ctrl_m != null and cam_ctrl_m.is_following():
				var followed: Variant = cam_ctrl_m._follow.call()
				if not (followed is Vector2):
					follow_vec2_ok = false
				elif (followed as Vector2).distance_to(marshal_view.position) > 1.0:
					follow_tracks_view = false
			if marshal_view.is_stage_walking():
				saw_walking = true
				if marshal_view.position.distance_to(start_pos) > 2.0 \
						and marshal_view.position.distance_to(target_pos) > 2.0:
					saw_mid_position = true
				if grid.get_cell_of(101) == start_cell:
					logical_held_while_walking = true
				if marshal_view.target_position().distance_to(target_pos) <= 0.75:
					view_target_is_top = true
			if grid.get_cell_of(101) == target_cell:
				logical_reached_top = true
			if marshal_view.position.distance_to(target_pos) <= 2.0:
				view_reached_top = true
		elif view_seen_before_remove:
			# 移除发生在到达后的下一 tick：用移除前最后一帧的视图位置确认确实走到了上边缘 (62,1)
			if last_view_pos.distance_to(target_pos) <= 4.0:
				view_reached_top = true
			removed = not grid.has_unit(101) and not views.has(101)
			break
		if host.runner.finished_once and removed:
			break
	_check("元帅小人以站立姿态走位（stage_pose=%s）且不画尸体（corpse_ever_drawn=%s）" % [str(saw_pose), str(corpse_ever_drawn)],
		saw_pose and not corpse_ever_drawn)
	_check("元帅走位是【平常移动速度】逐格走（非瞬移）：walking=%s / 中途位置=%s / 走位中逻辑格仍在原地=%s" % [
		str(saw_walking), str(saw_mid_position), str(logical_held_while_walking)],
		saw_walking and saw_mid_position and logical_held_while_walking)
	_check("元帅走到地图中部上边缘 (62,1) 后才消失（走位终点=上边缘 %s / 到达=%s / removed=%s）" % [
		str(view_target_is_top), str(view_reached_top or logical_reached_top), str(removed)],
		view_target_is_top and removed)
	_check("(4) 镜头跟随视图连续位置（provider 返回 Vector2=%s / 与小人视图位置一致=%s / 相机逐帧移动 %d 帧）" % [
		str(follow_vec2_ok), str(follow_tracks_view), camera_moved_frames],
		follow_vec2_ok and follow_tracks_view and camera_moved_frames >= 10)
	_check("章节跑完（finished=%s）" % str(host.runner.finished_once), host.runner.finished_once)
	await _cleanup(h)


# ---------------------------------------------------------------- 4. bug 10 真实施演
func _test_alyosha_vesna_staging(level: Dictionary) -> void:
	var vesna_start: Vector2i = Vector2i(63, 29)   # 偏离中线：验证相对位置是动态取的
	var world: Dictionary = _make_real_world([{"unit_id": 102, "config": "Vesna_alter", "side": "ENEMY", "cell": [vesna_start.x, vesna_start.y]}])
	_check("bug 10 场景装配干净（%s）" % str(world.get("errors", [])), not world.has("errors"))
	if world.has("errors"):
		return
	var grid: GridState = world["grid"]
	var h: Dictionary = _make_host(world, "vol5_6_after")
	_check("bug 10 真实 StoryHost 启动成功", bool(h.get("ok", false)))
	if not bool(h.get("ok", false)):
		return
	var host: BattleStoryHost = h["host"]
	var views: Dictionary = h["views"]
	var scenario: BattleScenario = world["scenario"]
	var vesna_view: UnitView = views.get(102, null) as UnitView
	var expected_relative: Vector2i = vesna_start + Vector2i(0, 2)
	var alyosha_spawned: bool = false
	var alyosha_view: UnitView = null
	var alyosha_pawn_ok: bool = false
	var alyosha_body_path: String = ""
	var relative_arrived: bool = false
	var relative_walk_paced: bool = false
	var alyosha_logical_held: bool = false
	var both_walking: bool = false
	var vesna_face_locked: bool = false
	var alyosha_face_locked: bool = false
	var facing_held_during_retreat: bool = false
	var retreat_logical_held: bool = false
	var retreat_mid_views: bool = false
	var arrived_top: bool = false
	var top_positions_kept_during_dialogue: bool = false
	var background_after_arrived: bool = false
	var background_before_arrived: bool = false
	var dialogue_after_arrived: bool = false
	var first_dialogue_text: String = ""
	var vesna_pos_before_retreat: Vector2i = Vector2i(-1, -1)
	var alyosha_pos_before_retreat: Vector2i = Vector2i(-1, -1)
	var was_arrived: bool = false
	var top_102: Vector2i = BoardInteraction.cell_center(Vector2i(62, 1))
	var top_103: Vector2i = BoardInteraction.cell_center(Vector2i(62, 3))
	var deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var busy_now: bool = false
		if host.active:
			host.tick(1.0 / 60.0)
			busy_now = host.view.is_busy()
			if arrived_top and busy_now and first_dialogue_text.is_empty():
				first_dialogue_text = host.view.current_text()
			if busy_now:
				host.view.advance()
		if not alyosha_spawned and scenario.unit_by_id(103) != null and grid.has_unit(103):
			alyosha_spawned = true
			alyosha_view = views.get(103, null) as UnitView
			var a_inst: UnitState = scenario.unit_by_id(103)
			if alyosha_view != null and is_instance_valid(alyosha_view) and a_inst != null:
				alyosha_body_path = alyosha_view.pawn_layer_path("body")
				alyosha_pawn_ok = alyosha_view.unit == a_inst and a_inst.config_id == "alyosha" \
					and alyosha_body_path.contains("preset/bodies/naked_male") \
					and not alyosha_body_path.contains("fatui_line_infantry")
		if alyosha_view != null and is_instance_valid(alyosha_view):
			# (1) 相对走位：走到薇斯纳正下方 2 格（动态锚点）
			if not relative_arrived:
				if alyosha_view.is_stage_walking():
					if grid.get_cell_of(103) == Vector2i(62, 44) and alyosha_view.position.distance_to(BoardInteraction.cell_center(Vector2i(62, 44))) > 2.0:
						alyosha_logical_held = true
					if alyosha_view.position.distance_to(BoardInteraction.cell_center(expected_relative)) > 2.0 \
							and alyosha_view.position.y < BoardInteraction.cell_center(Vector2i(62, 44)).y - 2.0:
						relative_walk_paced = true
				# 第一段走位落格后同一 tick 内剧本可能已开始后退走位（grid 已到相对格、但 view 正在走第二段）
				if grid.get_cell_of(103) == expected_relative and grid.get_cell_of(102) == vesna_start:
					relative_arrived = true
					vesna_pos_before_retreat = grid.get_cell_of(102)
					alyosha_pos_before_retreat = grid.get_cell_of(103)
			else:
				# (2) 一起后退
				if not was_arrived:
					if vesna_view.is_stage_walking() and alyosha_view.is_stage_walking():
						both_walking = true
					if vesna_view.is_stage_walking() and vesna_view.facing() == "south" and vesna_view.is_facing_locked():
						vesna_face_locked = true
					if alyosha_view.is_stage_walking() and alyosha_view.facing() == "north" and alyosha_view.is_facing_locked():
						alyosha_face_locked = true
					if vesna_view.is_stage_walking() and vesna_view.facing() == "south" \
							and alyosha_view.is_stage_walking() and alyosha_view.facing() == "north":
						facing_held_during_retreat = true
					if grid.get_cell_of(102) == vesna_pos_before_retreat and grid.get_cell_of(103) == alyosha_pos_before_retreat:
						retreat_logical_held = true
					if vesna_view.position.distance_to(top_102) > 2.0 \
							and alyosha_view.position.distance_to(top_103) > 2.0:
						retreat_mid_views = true
				if grid.get_cell_of(102) == Vector2i(62, 1) and grid.get_cell_of(103) == Vector2i(62, 3) \
						and not vesna_view.is_stage_walking() and not alyosha_view.is_stage_walking():
					if not arrived_top:
						arrived_top = true
						was_arrived = true
				if arrived_top:
					if host.view.has_background():
						background_after_arrived = true
					if busy_now:
						dialogue_after_arrived = true
					if grid.get_cell_of(102) == Vector2i(62, 1) and grid.get_cell_of(103) == Vector2i(62, 3) \
							and views.has(102) and views.has(103) and not vesna_view.is_stage_walking():
						top_positions_kept_during_dialogue = true
		if host.view.has_background() and not arrived_top:
			background_before_arrived = true
		if host.runner.finished_once:
			break
	_check("(3) 阿廖莎小人素材正确：不是愚人众线列军（unit=alyosha / body=%s）" % alyosha_body_path,
		alyosha_pawn_ok)
	_check("(10)(1) 阿廖莎先走到薇斯纳（动态位置 %s）正下方 2 格 %s（到达=%s）" % [
		str(vesna_start), str(expected_relative), str(relative_arrived)],
		alyosha_spawned and relative_arrived and vesna_pos_before_retreat == vesna_start
		and alyosha_pos_before_retreat == expected_relative)
	_check("(10)(1) 相对走位按普通速度逐格走（走位中逻辑格仍在 (62,44)=%s / 视图中途=%s）" % [
		str(alyosha_logical_held), str(relative_walk_paced)], alyosha_logical_held and relative_walk_paced)
	_check("(10)(2) 两人**一起**后退（同帧都在走=%s）+ 走位中逻辑格留在原地=%s + 视图中途位置=%s" % [
		str(both_walking), str(retreat_logical_held), str(retreat_mid_views)],
		both_walking and retreat_logical_held and retreat_mid_views)
	_check("(10)(2) 阿廖莎背对镜头（north）=%s / 薇斯纳正对镜头（south）=%s / 后退中朝向保持=%s" % [
		str(alyosha_face_locked), str(vesna_face_locked), str(facing_held_during_retreat)],
		alyosha_face_locked and vesna_face_locked and facing_held_during_retreat)
	_check("(10)(2) 一起后退到地图中部上方边缘：薇斯纳 (62,1) / 阿廖莎 (62,3)（arrived=%s）" % str(arrived_top), arrived_top)
	_check("(10)(2) 到顶后**不消失**、台词期间保持站位与视图（%s）" % str(top_positions_kept_during_dialogue),
		top_positions_kept_during_dialogue and grid.has_unit(102) and grid.has_unit(103)
		and not (scenario.unit_by_id(102) as UnitState).is_gone()
		and not (scenario.unit_by_id(103) as UnitState).is_gone())
	_check("(10)(3) 就位后播放台词（%s，首句「%s」）→ 台词之后才切 CG 背景（arrived 后 bg=%s；arrived 前 bg=%s）" % [
		str(dialogue_after_arrived), first_dialogue_text.substr(0, 16), str(background_after_arrived), str(background_before_arrived)],
		dialogue_after_arrived and not first_dialogue_text.is_empty()
		and background_after_arrived and not background_before_arrived)
	_check("阿廖莎之死章节跑完（finished=%s）" % str(host.runner.finished_once), host.runner.finished_once)
	await _cleanup(h)
