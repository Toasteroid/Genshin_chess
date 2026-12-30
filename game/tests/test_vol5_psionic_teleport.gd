extends SceneTree
## 用户 2026-12-31 bug（2）守卫：决战开场灵能传送
##  · 原剧本 150-151 行【特效：地图上展开一个巨大的灵能法阵…元帅，与薇斯纳…】是**舞台描述不是台词** → 不进游戏文本；
##  · 实际演出：① 不在中央区域（x50..74 中央 25×50）的我方单位脚下出现灵能漩涡贴图（game_material job imy9yv3d66ff453）；
##             ② 随后这些人被传送到广场中心空地（传送前摇期间不传送；传送后全部在中央区域内、视图贴格心、面向北侧 BOSS）。
## 真实入口：真实冬季宫殿地图 + 真实 StoryRunner/BattleStoryHost/StoryActionPort/UnitViews/Camera/PsionicVortexLayer。

const LEVEL_PATH: String = "res://data/maps/winter_palace_01.json"
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const VORTEX_PATH: String = "res://assets/ui/char_skill_assets/shared/psionic_vortex.png"
const VORTEX_JOB: String = "imy9yv3d66ff453"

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


func _chapter_of(level: Dictionary, chapter_id: String) -> Dictionary:
	for raw: Variant in (level.get("script", {}) as Dictionary).get("chapters", []):
		var c: Dictionary = raw as Dictionary
		if str(c.get("id", "")) == chapter_id:
			return c
	return {}


func _raw_cell(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


func _run() -> void:
	print("=== vol5 决战开场：移除舞台描述文本 + 灵能漩涡 + 传送中央区域 ===")
	var level: Dictionary = ConfigLoader.read_json(LEVEL_PATH)
	_test_script_and_asset(level)
	await _test_real_story_flow(level)
	await _test_port_fallback_and_failure(level)
	await _test_real_battle_scene_refresh()
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 数据/资产
func _test_script_and_asset(level: Dictionary) -> void:
	var chapter: Dictionary = _chapter_of(level, "vol5_5_boss")
	var steps: Array = chapter.get("steps", []) as Array
	var def: ScriptDefinition = ScriptDefinition.from_dict(level.get("script", {}))
	_check("剧本定义通过校验（errors=%s）" % str(def.errors), def != null and def.is_valid())
	var bad_texts: Array[String] = []
	for raw: Variant in steps:
		var st: Dictionary = raw as Dictionary
		var op: String = str(st.get("op", ""))
		if op == "say" or op == "narrate":
			var text: String = str(st.get("text", ""))
			if text.contains("灵能法阵") or text.contains("特效：") or text.contains("与一众妖精士兵正面相对") \
					or text.contains("第七近卫军最强大的灵能士兵：伊万"):
				bad_texts.append(text)
	_check("vol5_5_boss 不再把 150-151 行舞台描述当台词/旁白（命中 %d 条：%s）" % [bad_texts.size(), str(bad_texts).substr(0, 160)],
		bad_texts.is_empty())
	var ops: Array[String] = []
	var vortex: Dictionary = {}
	var teleport: Dictionary = {}
	var vortex_idx: int = -1
	var wait_idx: int = -1
	var teleport_idx: int = -1
	var focus_idx: int = -1
	var first_say_idx: int = -1
	var last_say_idx: int = -1
	var post_focus_idx: int = -1
	var unit_dead_idx: int = -1
	for i: int in steps.size():
		var st2: Dictionary = steps[i] as Dictionary
		var op2: String = str(st2.get("op", ""))
		ops.append(op2 if not op2.is_empty() else "wait")
		if op2 == "psionic_vortex":
			vortex = st2
			vortex_idx = i
		elif op2 == "psionic_teleport":
			teleport = st2
			teleport_idx = i
		elif op2 == "camera" and str(st2.get("mode", "")) == "focus" and focus_idx < 0 and teleport_idx >= 0:
			focus_idx = i
		elif op2 == "camera" and str(st2.get("mode", "")) == "focus" and focus_idx >= 0 and i > focus_idx and post_focus_idx < 0:
			post_focus_idx = i
		elif (op2 == "say" or op2 == "narrate"):
			if first_say_idx < 0:
				first_say_idx = i
			last_say_idx = i
		elif op2.is_empty():
			var wd2: Variant = st2.get("wait", null)
			if wd2 is Dictionary and str((wd2 as Dictionary).get("type", "")) == "unit_dead":
				unit_dead_idx = i
	var wait_seconds: float = 0.0
	if vortex_idx >= 0 and vortex_idx + 1 < steps.size():
		var next_wait: Variant = (steps[vortex_idx + 1] as Dictionary).get("wait", null)
		if next_wait is Dictionary:
			wait_idx = vortex_idx + 1
			wait_seconds = float((next_wait as Dictionary).get("seconds", 0.0))
	_check("vol5_5_boss 顺序：灵能漩涡(%d) → 等待 %.1fs(%d) → 传送(%d) → 镜头对准BOSS(%d) → 对白(%d..%d) → 镜头转回战场(%d) → wait unit_dead(%d)" % [
		vortex_idx, wait_seconds, wait_idx, teleport_idx, focus_idx, first_say_idx, last_say_idx, post_focus_idx, unit_dead_idx],
		vortex_idx == 0 and wait_idx == 1 and wait_seconds >= 1.0 and teleport_idx > wait_idx
		and focus_idx > teleport_idx and first_say_idx > focus_idx
		and post_focus_idx > last_say_idx and unit_dead_idx > post_focus_idx)
	var pre_focus_cells: Array = (steps[focus_idx] as Dictionary).get("cells", []) as Array
	var post_focus_cells: Array = (steps[post_focus_idx] as Dictionary).get("cells", []) as Array
	_check("镜头1对准 BOSS 两排蜡烛（cells=%s → 中心 (63,22)）/ 台词后镜头2转回战场（cells=%s → 中心 (63,31)）" % [
		str(pre_focus_cells), str(post_focus_cells)],
		_focus_center(pre_focus_cells) == Vector2i(63, 22) and _focus_center(post_focus_cells) == Vector2i(63, 31))
	var v_area: Array = vortex.get("area", []) as Array
	var t_area: Array = teleport.get("area", []) as Array
	var t_dest_area: Array = teleport.get("dest_area", []) as Array
	var t_dest_cells: Array = teleport.get("dest_cells", []) as Array
	_check("灵能漩涡参数：area=%s / side=%s / effect=%s" % [str(v_area), str(vortex.get("side", "")), str(vortex.get("effect", ""))],
		v_area.size() == 4 and int(v_area[0]) == 50 and int(v_area[1]) == 0 and int(v_area[2]) == 25 and int(v_area[3]) == 50
		and str(vortex.get("side", "")) == "PLAYER" and str(vortex.get("effect", "")) == "psionic_vortex")
	_check("传送参数：同一中央区域 area / 中央内部 dest_area / 只传 PLAYER / 面向 north / 优先落点 %d 个" % t_dest_cells.size(),
		t_area == v_area and t_dest_area.size() == 4 and int(t_dest_area[0]) == 51 and int(t_dest_area[2]) == 23
		and str(teleport.get("side", "")) == "PLAYER" and str(teleport.get("face", "")) == "north"
		and t_dest_cells.size() == 8 and _raw_cell(teleport.get("anchor", [])) == Vector2i(62, 38))
	# ---- 用户 2026-12-30 位置口径（地标对齐）：BOSS 在蜡烛排、我方在象棋桌附近 ----
	var wave6: Dictionary = (level.get("waves", []) as Array)[5] as Dictionary
	var spawn_by_cfg: Dictionary = {}
	for raw_wu: Variant in (wave6.get("units", []) as Array):
		var wu: Dictionary = raw_wu as Dictionary
		spawn_by_cfg[str(wu.get("config", ""))] = _raw_cell(wu.get("cell", []))
	var vesna_cell: Vector2i = spawn_by_cfg.get("Vesna_alter", Vector2i(-1, -1)) as Vector2i
	var marshal_cell: Vector2i = spawn_by_cfg.get("fatui_psychics_marshal", Vector2i(-1, -1)) as Vector2i
	var geom: Dictionary = ConfigLoader.read_json("res://tools/mapgen/maps/winter_palace_01.map.json")
	var candle_rows: Dictionary = {}
	var chess_cells: Array[Vector2i] = []
	for raw_prop: Variant in (geom.get("props", []) as Array):
		var prop: Dictionary = raw_prop as Dictionary
		var item: String = str(prop.get("item", ""))
		var px: int = int(prop.get("x", -1))
		var py: int = int(prop.get("y", -1))
		if px < 50 or px > 74:
			continue
		if item == "furniture:atwood_candles" and (px == 60 or px == 64):
			candle_rows[py] = true
		elif item == "furniture:chesstable":
			chess_cells.append(Vector2i(px, py))
	_check("BOSS 站位按地标：薇斯纳=%s = 中侧正中间 x63（用户确认对称轴）+最上一排蜡烛 y18（蜡烛行=%s）；元帅=%s = x63+上数第二排蜡烛 y24" % [
		str(vesna_cell), str(candle_rows.keys()), str(marshal_cell)],
		vesna_cell == Vector2i(63, 18) and marshal_cell == Vector2i(63, 24)
		and candle_rows.has(18) and candle_rows.has(24))
	var chess_row: int = 38
	var dest_rows_ok: bool = t_dest_cells.size() == 8
	var dest_centered: bool = t_dest_cells.size() == 8
	for raw_dc: Variant in t_dest_cells:
		var dc: Vector2i = _raw_cell(raw_dc)
		if absi(dc.y - chess_row) > 2:
			dest_rows_ok = false
		if dc.x < 55 or dc.x > 69:
			dest_centered = false
	_check("我方传送落点与两个象棋桌（%s，行 %d）大致齐平：落点行=%s（差 ≤2 行)/居中 x55..69=%s" % [
		str(chess_cells), chess_row, str(_dest_rows(t_dest_cells)), str(dest_centered)],
		chess_cells.has(Vector2i(53, 38)) and chess_cells.has(Vector2i(71, 38))
		and dest_rows_ok and dest_centered)
	_check("新动作已登记：StoryActions/SkipPlanner（漩涡 DROP 表现 / 传送 REPLAY 世界副作用）",
		StoryActions.has_action("psionic_vortex") and StoryActions.has_action("psionic_teleport")
		and StorySkipPlanner.policy_of("psionic_vortex") == StorySkipPlanner.Policy.DROP
		and StorySkipPlanner.policy_of("psionic_teleport") == StorySkipPlanner.Policy.REPLAY
		and StorySkipPlanner.unclassified_ops(StoryActions.ALL).is_empty())
	var effects: Dictionary = ConfigLoader.read_json("res://data/skill_effects.json")
	var effect: Dictionary = effects.get("psionic_vortex", {}) as Dictionary
	var image_conf: Dictionary = effect.get("image", {}) as Dictionary
	var comment: String = str(effect.get("_comment", ""))
	_check("特效配置 psionic_vortex：路径=%s / scale=%.3f / 记录 game_material job %s" % [
		str(image_conf.get("path", "")), float(image_conf.get("scale", 0.0)), VORTEX_JOB],
		str(image_conf.get("path", "")) == VORTEX_PATH and float(image_conf.get("scale", 0.0)) > 0.0
		and comment.contains(VORTEX_JOB))
	var exists: bool = ResourceLoader.exists(VORTEX_PATH) and FileAccess.file_exists(VORTEX_PATH)
	var tex: Texture2D = load(VORTEX_PATH) as Texture2D if exists else null
	_check("灵能漩涡贴图已导入可用（%s，%dx%d，import sidecar=%s）" % [
		VORTEX_PATH, tex.get_width() if tex != null else 0, tex.get_height() if tex != null else 0,
		str(FileAccess.file_exists(VORTEX_PATH + ".import"))],
		exists and tex != null and tex.get_width() >= 512 and tex.get_height() >= 512
		and FileAccess.file_exists(VORTEX_PATH + ".import"))


# ---------------------------------------------------------------- ② 真实剧本入口
func _make_real_world(level: Dictionary, center_inside_uid: int) -> Dictionary:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var units: Array = []
	for raw_u: Variant in (level.get("units", []) as Array):
		var u: Dictionary = raw_u as Dictionary
		var cell: Array = u.get("cell", [0, 0]) as Array
		if int(u.get("unit_id", 0)) == center_inside_uid:
			cell = [61, 27]   # 已在中央区域内的我方（不应出现漩涡，也不应被传送）
		units.append({"unit_id": int(u.get("unit_id", 0)), "config": str(u.get("config", "")),
			"side": "PLAYER", "cell": cell})
	units.append({"unit_id": 101, "config": "fatui_psychics_marshal", "side": "ENEMY", "cell": [63, 24]})
	units.append({"unit_id": 102, "config": "Vesna_alter", "side": "ENEMY", "cell": [63, 18]})
	var s: BattleScenario = BattleScenario.from_dict({"id": "psionic_teleport_stage", "grid_size": [150, 50], "seed": 7, "units": units}, balance, weapons)
	if s == null or s.has_errors():
		return {"errors": s.errors if s != null else ["null"]}
	var map_data: MapData = MapData.from_json(LEVEL_PATH)
	var grid: GridState = MapLoader.load_grid(map_data)
	if not s.adopt_grid(grid):
		return {"errors": s.errors}
	s.hediff_lookup = Callable(hediffs, "get_definition")
	var session: BattleSession = s.make_session()
	return {"scenario": s, "session": session, "grid": grid, "level": level}


func _test_real_story_flow(level: Dictionary) -> void:
	var world: Dictionary = _make_real_world(level, 1)
	_check("真实场景装配干净（%s）" % str(world.get("errors", [])), not world.has("errors"))
	if world.has("errors"):
		return
	var s: BattleScenario = world["scenario"]
	var session: BattleSession = world["session"]
	var grid: GridState = world["grid"]
	var host_node: StageHost = StageHost.new()
	root.add_child(host_node)
	var map_layer: Node2D = Node2D.new()
	host_node.add_child(map_layer)
	var unit_layer: Node2D = Node2D.new()
	host_node.add_child(unit_layer)
	var vortex_layer: PsionicVortexLayer = PsionicVortexLayer.new()
	map_layer.add_child(vortex_layer)
	var camera_node: Camera2D = Camera2D.new()
	root.add_child(camera_node)
	var cam: BattleCameraController = BattleCameraController.new()
	root.add_child(cam)
	cam.setup(camera_node, grid)
	var pf: BattlePathfinder = s.make_pathfinder()
	var views_dict: Dictionary = {}
	var markers: Array[Node2D] = []
	var unit_views: BattleUnitViews = BattleUnitViews.new()
	unit_views.setup(host_node, unit_layer, grid, pf, s, views_dict, markers, Color(0.35, 0.62, 0.95), Color(0.92, 0.42, 0.35))
	unit_views.spawn_all(s)
	var port: StoryActionPort = StoryActionPort.new()
	port.setup(s, session, grid)
	port.bind_views(unit_views, cam)
	port.bind_story_fx(vortex_layer)
	var chapter: Dictionary = _chapter_of(level, "vol5_5_boss")
	var test_level: Dictionary = {"units": level.get("units", []), "script": {"version": 1, "retry": "chapter", "chapters": [chapter]}}
	var logs: Array[String] = []
	var host: BattleStoryHost = BattleStoryHost.new()
	var ok: bool = host.start(test_level, session, s, grid, null, root,
		func(text: String) -> void: logs.append(text), port, Callable(), "vol5_5_boss")
	_check("真实 StoryHost 启动 vol5_5_boss 成功", ok)
	if not ok:
		return
	var outside_before: Array[int] = []
	for uid: int in range(2, 9):
		outside_before.append(uid)
	var start_cells: Dictionary = {}
	for raw_id: Variant in outside_before:
		start_cells[int(raw_id)] = grid.get_cell_of(int(raw_id))
	var u1_start: Vector2i = grid.get_cell_of(1)
	var saw_vortex: bool = false
	var vortex_count: int = 0
	var vortex_positions: Array[Vector2] = []
	var vortex_texture_ok: bool = false
	var vortex_alpha_ok: bool = false
	var vortex_meta_ok: bool = true
	var vortex_before_teleport_ok: bool = false
	var teleported: bool = false
	var teleported_cells: Dictionary = {}
	var vortex_after_teleport: int = -1
	var deadline: int = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if host.active:
			host.tick(1.0 / 60.0)
			if host.view != null and host.view.is_busy():
				host.view.advance()
		var count_now: int = vortex_layer.vortex_count()
		if count_now > 0:
			if not saw_vortex:
				saw_vortex = true
				vortex_count = count_now
				vortex_positions = vortex_layer.vortex_positions()
				for child: Node in vortex_layer.get_children():
					if child is Sprite2D and child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == "psionic_vortex":
						var sp: Sprite2D = child as Sprite2D
						if sp.texture != null and sp.texture.resource_path == VORTEX_PATH:
							vortex_texture_ok = true
					else:
						vortex_meta_ok = false
				# 漩涡出现期间（等待 1.2s 内）还没有传送：所有应传送单位仍在原格
				var still_old: bool = true
				for raw_id2: Variant in outside_before:
					if grid.get_cell_of(int(raw_id2)) != start_cells[int(raw_id2)]:
						still_old = false
				vortex_before_teleport_ok = still_old
			# 淡入 tween 逐帧推进：持续观察直到有可见 alpha
			for child2: Node in vortex_layer.get_children():
				if child2 is Sprite2D and (child2 as Sprite2D).modulate.a > 0.0:
					vortex_alpha_ok = true
		# 传送判据：u2 进入中央区域（原来在西侧 x=2）
		if not teleported and grid.get_cell_of(2) != start_cells[2] and grid.get_cell_of(2).x >= 50:
			teleported = true
			for raw_id3: Variant in outside_before:
				teleported_cells[int(raw_id3)] = grid.get_cell_of(int(raw_id3))
		if teleported:
			# 再等几帧让 clear 生效
			await process_frame
			vortex_after_teleport = vortex_layer.vortex_count()
			break
		if not host.active and not teleported:
			break
	_check("① 真实演出：所有不在中央区域的我方脚下出现灵能漩涡（count=%d，预期 7；u1 已在中央不算）" % vortex_count,
		saw_vortex and vortex_count == 7)
	_check("① 漩涡贴图 = game_material psionic_vortex（texture=%s / 可见 alpha=%s / fx_kind 元数据=%s）" % [
		str(vortex_texture_ok), str(vortex_alpha_ok), str(vortex_meta_ok)],
		vortex_texture_ok and vortex_alpha_ok and vortex_meta_ok)
	var u1_pos: Vector2 = BoardInteraction.cell_center(u1_start)
	var vortex_covers_outside: bool = true
	var vortex_excludes_inside: bool = true
	for raw_id4: Variant in outside_before:
		var want: Vector2 = BoardInteraction.cell_center(start_cells[int(raw_id4)] as Vector2i)
		var hit: bool = false
		for pos: Vector2 in vortex_positions:
			if pos.distance_to(want) <= 1.0:
				hit = true
		if not hit:
			vortex_covers_outside = false
	for pos2: Vector2 in vortex_positions:
		if pos2.distance_to(u1_pos) <= 1.0:
			vortex_excludes_inside = false
	_check("① 漩涡位置 = 7 名区域外我方的脚下（覆盖=%s / 不含已在中央的 u1=%s）" % [str(vortex_covers_outside), str(vortex_excludes_inside)],
		vortex_positions.size() == 7 and vortex_covers_outside and vortex_excludes_inside)
	_check("① 漩涡期间尚未传送（传送前摇 1.2s）：7 人仍在原格=%s" % str(vortex_before_teleport_ok), vortex_before_teleport_ok)
	_check("② 随后这些人被传送到中央区域（teleported=%s / cells=%s）" % [str(teleported), str(teleported_cells)],
		teleported and teleported_cells.size() == 7)
	var all_inside: bool = true
	var unique_cells: Dictionary = {}
	var preferred_cells: Array = (chapter.get("steps", []) as Array)[2].get("dest_cells", []) as Array
	var used_preferred: int = 0
	for raw_id5: Variant in outside_before:
		var c: Vector2i = teleported_cells.get(int(raw_id5), Vector2i(-99, -99)) as Vector2i
		if c.x < 50 or c.x > 74 or c.y < 0 or c.y > 49:
			all_inside = false
		if unique_cells.has(c):
			all_inside = false
		unique_cells[c] = true
		for raw_p: Variant in preferred_cells:
			if _raw_cell(raw_p) == c:
				used_preferred += 1
	_check("② 传送后 7 人全部在中央广场区域内且互不重叠（all_inside=%s / 唯一格 %d）" % [str(all_inside), unique_cells.size()],
		all_inside and unique_cells.size() == 7)
	_check("② 落点采用剧本优先格 dest_cells（命中 %d/7）" % used_preferred, used_preferred == 7)
	_check("② 已经在中央区域的 u1 没有被传送（%s -> %s）" % [str(u1_start), str(grid.get_cell_of(1))],
		grid.get_cell_of(1) == u1_start)
	var bosses_stay: bool = grid.get_cell_of(101) == Vector2i(63, 24) and grid.get_cell_of(102) == Vector2i(63, 18)
	_check("② 敌方（元帅 101 / 薇斯纳 102）不被传送（%s / %s）" % [str(grid.get_cell_of(101)), str(grid.get_cell_of(102))],
		bosses_stay)
	var party_rows_ok: bool = true
	for raw_pc: Variant in teleported_cells.values():
		var pc: Vector2i = raw_pc as Vector2i
		if absi(pc.y - 38) > 2:
			party_rows_ok = false
	_check("② 7 名被传送我方落点与象棋桌（行 38）齐平（差 ≤2 行）=%s（cells=%s）" % [str(party_rows_ok), str(teleported_cells)],
		party_rows_ok)
	var views_ok: bool = true
	var facing_ok: bool = true
	for raw_id6: Variant in outside_before:
		var uid: int = int(raw_id6)
		var view: UnitView = views_dict.get(uid, null) as UnitView
		var want_cell: Vector2i = grid.get_cell_of(uid)
		if view == null or view.position.distance_to(BoardInteraction.cell_center(want_cell)) > 0.75:
			views_ok = false
		if view == null or view.facing() != "north":
			facing_ok = false
	_check("② 小人视图立即贴到新格心（%s）/ 传送到广场中心后全部面向 north（%s）" % [str(views_ok), str(facing_ok)],
		views_ok and facing_ok)
	_check("② 传送后灵能漩涡清空（剩余 %d）" % vortex_after_teleport, vortex_after_teleport == 0)
	var center_want: Vector2 = BoardInteraction.cell_center(Vector2i(63, 22))
	_check("② 镜头对准 BOSS 站位区域（相机位置=%s，目标≈%s 中心 (63,22)）" % [str(camera_node.global_position), str(center_want)],
		camera_node.global_position.distance_to(center_want) <= 48.0)
	var unreached_warn: bool = false
	for line: String in logs:
		if line.contains("动作未实现") or line.contains("失败"):
			unreached_warn = true
	_check("真实 StoryHost 执行新动作无「动作未实现/失败」记录（logs=%s）" % str(logs).substr(0, 220), not unreached_warn)
	if host.view != null and is_instance_valid(host.view):
		host.view.queue_free()
	host_node.queue_free()
	cam.queue_free()
	camera_node.queue_free()
	await process_frame


# ---------------------------------------------------------------- ③ 落点回退/失败
func _test_port_fallback_and_failure(level: Dictionary) -> void:
	var world: Dictionary = _make_real_world(level, 1)
	if world.has("errors"):
		return
	var s: BattleScenario = world["scenario"]
	var session: BattleSession = world["session"]
	var grid: GridState = world["grid"]
	var host_node: StageHost = StageHost.new()
	root.add_child(host_node)
	var layer: Node2D = Node2D.new()
	host_node.add_child(layer)
	var views_dict: Dictionary = {}
	var markers: Array[Node2D] = []
	var unit_views: BattleUnitViews = BattleUnitViews.new()
	var pf: BattlePathfinder = s.make_pathfinder()
	unit_views.setup(host_node, layer, grid, pf, s, views_dict, markers, Color.WHITE, Color.RED)
	unit_views.spawn_all(s)
	var port: StoryActionPort = StoryActionPort.new()
	port.setup(s, session, grid)
	port.bind_views(unit_views, null)
	# 优先落点全空 → 从 dest_area 按离 anchor 曼哈顿距离补空格，7 人仍应全部成功落位
	var area: Rect2i = Rect2i(50, 0, 25, 50)
	var dest_area: Rect2i = Rect2i(51, 1, 23, 48)
	var before_cells: Dictionary = {}
	for uid: int in range(2, 9):
		before_cells[uid] = grid.get_cell_of(uid)
	var result: Dictionary = port.psionic_teleport(area, dest_area, [], Vector2i(62, 38), UnitState.Side.PLAYER, "north")
	var moved: Array = result.get("moved", []) as Array
	var fallback_ok: bool = bool(result.get("ok", false)) and moved.size() == 7
	var fallback_inside: bool = fallback_ok
	for item_raw: Variant in moved:
		var to_cell: Vector2i = (item_raw as Dictionary).get("to", Vector2i(-1, -1)) as Vector2i
		if not dest_area.has_point(to_cell) or grid.get_cell_of(int((item_raw as Dictionary).get("unit_id", -1))) != to_cell:
			fallback_inside = false
	_check("落点回退：dest_cells 为空 → 自动选中央区域最近空格，7 人全部传送成功（ok=%s / moved=%d / inside=%s）" % [
		str(result.get("ok", false)), moved.size(), str(fallback_inside)], fallback_ok and fallback_inside)
	_check("落点回退：u2 落在离 anchor(62,38) 最近的可走空格 (62,38)（实际 %s）" % str(grid.get_cell_of(2)),
		grid.get_cell_of(2) == Vector2i(62, 38))
	# 失败路径：dest_area 只有 1 格（已被占/不足）→ 返回失败原因且不移动任何单位
	var world2: Dictionary = _make_real_world(level, 1)
	if world2.has("errors"):
		return
	var s2: BattleScenario = world2["scenario"]
	var session2: BattleSession = world2["session"]
	var grid2: GridState = world2["grid"]
	var port2: StoryActionPort = StoryActionPort.new()
	port2.setup(s2, session2, grid2)
	var before2: Dictionary = {}
	for uid2: int in range(2, 9):
		before2[uid2] = grid2.get_cell_of(uid2)
	var fail: Dictionary = port2.psionic_teleport(Rect2i(50, 0, 25, 50), Rect2i(51, 1, 1, 1), [], Vector2i(51, 1), UnitState.Side.PLAYER, "north")
	var unchanged: bool = true
	for uid3: int in range(2, 9):
		if grid2.get_cell_of(uid3) != before2[uid3]:
			unchanged = false
	_check("失败路径不静默：中央区域落点不足 → ok=false 且原因可读（reason=%s）/ 所有单位原格不动=%s" % [
		str(fail.get("reason", "")), str(unchanged)],
		not bool(fail.get("ok", true)) and not str(fail.get("reason", "")).is_empty() and unchanged)
	host_node.queue_free()
	await process_frame


# ---------------------------------------------------------------- ④ 真实 BattleScene 接线
## 守卫：真实场景里 story_port 已绑定生产 vortex_layer；传送后场景把「轮到玩家」的交互态刷新到新位置：
##   move_range.origin/selection/board/HUD/悔棋记录 —— 旧代码 move_range 仍是传送前旧格 →
##   全流程 bot 在 round41 报「移动落点不在 MoveRange 内 (57,24) | actor@(61,26) | mr.origin=(90,35)」红。
func _test_real_battle_scene_refresh() -> void:
	var frames := func(n: int) -> void:
		for _i: int in n:
			await process_frame
	var battle: Node = BattleScenePack.instantiate()
	battle.level_id = "winter_palace_01"
	battle.pacing_enabled = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	battle.enemy_aim_seconds = 0.0
	root.add_child(battle)
	await frames.call(2)
	battle.auto_advance = false
	await frames.call(10)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await frames.call(2)
	for _i: int in 20:
		await driver._advance_dialogue(200)
		await frames.call(8)
		if battle.input_unit_id >= 0:
			break
	_check("真实 BattleScene 进入 A2 战斗（chapter=%s / input=%d）" % [
		battle.story_runner.current_chapter() if battle.story_runner != null else "null", battle.input_unit_id],
		battle.input_unit_id >= 0 and battle.story_port != null)
	if battle.input_unit_id < 0 or battle.story_port == null:
		driver.running = false
		driver.queue_free()
		battle.queue_free()
		await frames.call(2)
		return
	var grid: GridState = battle.grid
	var session: BattleSession = battle.session
	var scenario: BattleScenario = battle.scenario
	var actor: UnitState = session.current_unit()
	var old_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var old_origin: Vector2i = battle.move_range.origin if battle.move_range != null else Vector2i(-9, -9)
	_check("传送前：当前 actor=u%d @%s，场景 move_range.origin=%s" % [actor.unit_id, str(old_cell), str(old_origin)],
		old_cell.x >= 0 and old_origin == old_cell)
	_check("真实 BattleScene 接线：story_port 绑定了生产 PsionicVortexLayer（parent=%s / z=%d < 单位层 z=%d）" % [
		str(battle.vortex_layer.get_parent().name) if battle.vortex_layer != null and battle.vortex_layer.get_parent() != null else "null",
		battle.vortex_layer.z_index if battle.vortex_layer != null else -1,
		battle.unit_layer.z_index if battle.unit_layer != null else -1],
		battle.vortex_layer != null and battle.vortex_layer.get_parent() == battle.get_node_or_null(^"MapRoot")
		and battle.vortex_layer.z_index < battle.unit_layer.z_index
		and battle.story_port.vortex_layer == battle.vortex_layer)
	# 真实场景里直接走剧本端口的灵能漩涡 → 传送（等价于 vol5_5_boss 的前两个动作）
	var area: Rect2i = Rect2i(50, 0, 25, 50)
	var dest_area: Rect2i = Rect2i(51, 1, 23, 48)
	var dest_cells: Array = [[59, 37], [61, 37], [63, 37], [65, 37], [59, 38], [61, 38], [63, 38], [65, 38]]
	var vr: Dictionary = battle.story_port.psionic_vortex(area, UnitState.Side.PLAYER, "psionic_vortex")
	_check("真实场景灵能漩涡：%d 人脚下出现（贴图 %d / 场景 vortex_layer.count=%d）" % [
		int(vr.get("count", 0)), int(vr.get("shown", 0)), battle.vortex_layer.vortex_count()],
		bool(vr.get("ok", false)) and int(vr.get("count", 0)) == 8 and int(vr.get("shown", 0)) == 8
		and battle.vortex_layer.vortex_count() == 8)
	var tr: Dictionary = battle.story_port.psionic_teleport(area, dest_area, dest_cells, Vector2i(62, 38),
		UnitState.Side.PLAYER, "north")
	var new_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	var new_origin: Vector2i = battle.move_range.origin if battle.move_range != null else Vector2i(-9, -9)
	_check("真实场景传送：8 人全部进入中央区域（ok=%s / count=%d / actor u%d → %s）" % [
		str(tr.get("ok", false)), int(tr.get("count", 0)), actor.unit_id, str(new_cell)],
		bool(tr.get("ok", false)) and int(tr.get("count", 0)) == 8 and new_cell != old_cell and dest_area.has_point(new_cell))
	_check("传送后场景交互态已刷新：move_range.origin=%s == 新格 %s（旧代码仍是传送前 %s）" % [
		str(new_origin), str(new_cell), str(old_origin)],
		battle.move_range != null and new_origin == new_cell and new_origin != old_origin)
	var view: UnitView = battle.unit_views.view_of(actor.unit_id)
	_check("传送后 actor 视图贴新格心且面向 north（%s / facing=%s）" % [
		str(view.position.distance_to(BoardInteraction.cell_center(new_cell))) if view != null else "null",
		view.facing() if view != null else "null"],
		view != null and view.position.distance_to(BoardInteraction.cell_center(new_cell)) <= 0.75
		and view.facing() == "north")
	var selected_ok: bool = battle.selection.selected_unit_id == actor.unit_id
	var range_ok: bool = battle.move_range != null and battle.move_range.count() > 0
	var board_ok: bool = false
	if range_ok:
		var any_cell: Vector2i = battle.move_range.cells()[0]
		board_ok = battle.board_view.has_range_cell(any_cell)
	_check("传送后选中/技能栏/棋盘范围同步：selected=%s / move_range=%d 格 / board.has_range_cell=%s / undo 记录已清=%s" % [
		str(selected_ok), battle.move_range.count() if battle.move_range != null else -1,
		str(board_ok), str(battle.undo.record.is_empty())],
		selected_ok and range_ok and board_ok and battle.undo.record.is_empty()
		and battle.vortex_layer.vortex_count() == 0 and scenario.unit_by_id(actor.unit_id) == actor)
	# 普通剧本 move_unit（尾声 squadExitSteps 同路径）改了 actor 格位：下一帧必须自愈 move_range.origin，
	# 否则全流程 bot 在尾声报「移动落点不在 MoveRange 内 (57,42) | actor u7@(61,46) | mr.origin=(57,24)」
	var move_dest: Vector2i = Vector2i(62, 30)
	if grid.get_occupant(move_dest) >= 0 or not grid.is_terrain_walkable(move_dest):
		for y2: int in range(28, 36):
			for x2: int in range(58, 67):
				var c2: Vector2i = Vector2i(x2, y2)
				if grid.get_occupant(c2) < 0 and grid.is_terrain_walkable(c2) and not grid.is_prop(c2):
					move_dest = c2
					break
			if grid.get_occupant(move_dest) < 0 and grid.is_terrain_walkable(move_dest):
				break
	var mv_res: Dictionary = battle.story_port.move_unit(actor.unit_id, move_dest)
	await frames.call(2)
	var healed_cell: Vector2i = grid.get_cell_of(actor.unit_id)
	_check("普通剧本 move_unit 后场景范围自愈：actor@%s / move_range.origin=%s（旧代码停在 %s）" % [
		str(healed_cell), str(battle.move_range.origin) if battle.move_range != null else "null", str(new_cell)],
		bool(mv_res.get("ok", false)) and healed_cell == move_dest and battle.move_range != null
		and battle.move_range.origin == move_dest)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await frames.call(2)


func _dest_rows(cells: Array) -> Array[int]:
	var rows: Array[int] = []
	for raw: Variant in cells:
		var c: Vector2i = _raw_cell(raw)
		if not rows.has(c.y):
			rows.append(c.y)
	rows.sort()
	return rows


func _focus_center(cells: Array) -> Vector2i:
	if cells.is_empty():
		return Vector2i(-1, -1)
	var total: Vector2i = Vector2i.ZERO
	for raw: Variant in cells:
		total += _raw_cell(raw)
	return Vector2i(total.x / cells.size(), total.y / cells.size())


func _is_nearest_open_cell(grid: GridState, cell: Vector2i, anchor: Vector2i) -> bool:
	var d: int = absi(cell.x - anchor.x) + absi(cell.y - anchor.y)
	for y: int in range(1, 49):
		for x: int in range(51, 74):
			var c: Vector2i = Vector2i(x, y)
			if not grid.is_inside(c) or not grid.is_terrain_walkable(c) or grid.is_prop(c):
				continue
			if grid.get_occupant(c) >= 0:
				continue
			if absi(c.x - anchor.x) + absi(c.y - anchor.y) < d:
				return false
	return d > 0
