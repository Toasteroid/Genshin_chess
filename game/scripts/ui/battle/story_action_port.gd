class_name StoryActionPort
extends RefCounted
## 剧本动作的**执行端口**：把「剧本想做的演出级操作」翻成 core/systems 的公开 API。
##
## 为什么要有这一层：剧本逻辑（systems/script）不能引用场景/单位视图，否则反向依赖；
## 场景也不该为每条剧本动作写一个 if。端口是二者之间的唯一桥：
##   StoryRunner（动作）→ BattleStoryHost（动作表）→ StoryActionPort（执行）→ core/systems 公开 API
##
## 本类只调用所有者提供的公开方法（scenario.spawn_unit / grid.place_unit / turn_manager.remove_unit…），
## 不改任何私有字段；表现刷新通过注入的 unit_views / camera_controller（可为空，测试友好）。

signal scene_change_requested(path: String)
## 剧情导航：目标格 + 是否显示（目标在画面外时由 StoryBeacon 画边缘箭头）
signal beacon_changed(cell: Vector2i, active: bool)
## 通用带领：leader 走向 target；follower 落后超过 max_gap 时停下等待
signal lead_requested(unit_id: int, target: Vector2i, follower_id: int, max_gap: int)
## 剧本补满弹药：场景刷新 HUD 弹药条
signal ammo_refilled(unit_id: int)
## 剧本换 BGM：只发信号，实际播放由场景的 BgmPlayer 做（表现层，端口不碰音频节点）。
## 具名参数（AGENTS §8.2）：跨系统事件不用「没有字段约定」的 Dictionary 打包 ——
## path 与 random_paths 二者必有其一（random_paths 非空时按清单随机）；
## loop 默认 true，剧本写 loop:false = 只播一遍不循环（仅 MV 段使用）。
signal bgm_requested(path: String, random_paths: Array, loop: bool)
## 灵能传送完成（世界格位/视图已改完）：场景据此刷新选中/可走范围/棋盘提示/HUD/悔棋记录。
## 具名 payload：moved = [{unit_id, from: Vector2i, to: Vector2i}]（不传无字段约定的 Dictionary，§8.2）。
signal units_teleported(moved: Array)

var scenario: BattleScenario = null
var session: BattleSession = null
var grid: GridState = null
var unit_views: BattleUnitViews = null
var camera: BattleCameraController = null
## 灵能漩涡表现层（决战开场传送前摇，用户 2026-12-31）：只做表现，可为空（测试/无表现环境）。
var vortex_layer: PsionicVortexLayer = null


func setup(p_scenario: BattleScenario, p_session: BattleSession, p_grid: GridState) -> bool:
	if p_scenario == null or p_grid == null:
		return false
	scenario = p_scenario
	session = p_session
	grid = p_grid
	return true


## 表现层引用在场景后半段才建好，允许后绑定（不绑定也能跑逻辑，只是不刷新视图）。
func bind_views(p_unit_views: BattleUnitViews, p_camera: BattleCameraController) -> void:
	unit_views = p_unit_views
	camera = p_camera


## 绑定剧本表现层（灵能漩涡贴图层；场景装配完 MapRoot 后调用）。
func bind_story_fx(p_vortex_layer: PsionicVortexLayer) -> void:
	vortex_layer = p_vortex_layer


## 清掉当前剧本演出表现（漩涡等）——章节重开/切章/传送完成时调用；幂等。
func clear_story_fx() -> void:
	if vortex_layer != null and is_instance_valid(vortex_layer):
		vortex_layer.clear_vortexes()


## 返回 {ok: bool, reason: String, unit_id: int}
func spawn_unit(entry: Dictionary, cell: Vector2i) -> Dictionary:
	if scenario == null or grid == null:
		return {"ok": false, "reason": "scenario/grid 为空", "unit_id": -1}
	# 失败重试会从本章开头重播；已入场的单位直接复用（避免重复 spawn）。
	# 指定了 unit_id 时只按 id 复用（同一 config 可以有多个训练假人）；旧剧本不写 id 时按 config 复用。
	var wanted_id: int = int(entry.get("unit_id", -1))
	if wanted_id > 0:
		var existing_by_id: UnitState = scenario.unit_by_id(wanted_id)
		if existing_by_id != null and not existing_by_id.is_gone():
			return {"ok": true, "reason": "already_spawned", "unit_id": existing_by_id.unit_id}
		if existing_by_id != null:
			# 已离场/阵亡的旧单位占着同一个固定 id：先彻底回收（装配记录 + 会话单位表/行动轴/反应 + 棋盘 + 视图），
			# 否则新单位装配会撞「unit_id 重复」或沿用旧单位的视图贴图（阿廖莎显示成线列军，用户 2026-12-31 bug 3）。
			var stale_id: int = existing_by_id.unit_id
			if session != null:
				if session.turn_manager != null:
					session.turn_manager.remove_unit(stale_id)
				session.units.erase(existing_by_id)
				if session.has_method("unregister_reactions_of"):
					session.unregister_reactions_of(stale_id)
				session.discard_corpse(stale_id)
			if unit_views != null:
				unit_views.despawn(stale_id)
			scenario.discard_unit(stale_id)
	elif not str(entry.get("config", "")).is_empty():
		var wanted_config: String = str(entry.get("config", ""))
		for existing: UnitState in scenario.units:
			if existing.config_id == wanted_config and not existing.is_gone():
				return {"ok": true, "reason": "already_spawned", "unit_id": existing.unit_id}
	var target_cell: Vector2i = cell
	if target_cell.x < 0 or not grid.is_inside(target_cell) or grid.get_occupant(target_cell) >= 0:
		target_cell = WaveSpawner.find_spawn_cell(grid, cell)
	if target_cell.x < 0:
		return {"ok": false, "reason": "找不到可站立格：%s" % str(cell), "unit_id": -1}
	var unit: UnitState = scenario.spawn_unit(entry, target_cell)
	if unit == null:
		return {"ok": false, "reason": "单位装配失败：%s" % ", ".join(scenario.errors), "unit_id": -1}
	if session != null:
		session.turn_manager.add_unit_late(unit)
		if not session.units.has(unit):
			session.units.append(unit)
		# 运行时入场的单位也要登记被动常驻反应（如 vol4 假人的训练反击）；初始装配走 make_session
		scenario.register_passive_reactions(session, unit)
	if unit_views != null:
		unit_views.spawn_unit(unit)
	return {"ok": true, "reason": "", "unit_id": unit.unit_id}


## 返回 {ok: bool, reason: String}
func move_unit(unit_id: int, cell: Vector2i) -> Dictionary:
	if grid == null or scenario == null:
		return {"ok": false, "reason": "scenario/grid 为空"}
	if scenario.unit_by_id(unit_id) == null:
		return {"ok": false, "reason": "单位不存在：u%d" % unit_id}
	if not grid.is_inside(cell) or grid.get_occupant(cell) >= 0:
		return {"ok": false, "reason": "目标格不可用：%s" % str(cell)}
	var from_cell: Vector2i = grid.get_cell_of(unit_id)
	var path: Array[Vector2i] = []
	if scenario != null:
		var finder: BattlePathfinder = BattlePathfinder.new()
		finder.setup(grid, scenario.occupant_blocks())
		path = finder.find_path(from_cell, cell)
	if not grid.place_unit(unit_id, cell):
		return {"ok": false, "reason": "移动失败：%s" % str(cell)}
	# 剧情走位：逻辑立即到终点，视图沿路径补间走一遍；不阻塞后续台词
	if unit_views != null:
		if path.is_empty():
			unit_views.sync_positions()
		else:
			_walk_view(unit_id, path)
	return {"ok": true, "reason": ""}


func _walk_view(unit_id: int, path: Array[Vector2i]) -> void:
	var view: UnitView = unit_views.view_of(unit_id) if unit_views != null else null
	if view == null:
		return
	for cell: Vector2i in path:
		await view.move_to(BoardInteraction.cell_center(cell), 0.10)


## 演出走位（用户 2026-12-30 第 2 轮 bug 9/10；通用表现能力，无地图/单位特判）：
## 与普通 move_unit 的差别：
##   · 目标格支持相对锚点：opts.relative_to = 锚点 unit_id + opts.offset = [dx, dy]（动态位置，如「薇斯纳正下方 2 格」）；
##   · 目标被占/越界时按确定性螺旋就近找空格（不静默卡住）；
##   · 有节奏时**视觉先行、逻辑后落**：视图按普通移动速度（host.move_seconds 每格）沿真实寻路路径走完，
##     走完才 grid.place_unit → 剧本用现有 wait cell_reached 等它（不再用固定 wait 秒数猜）；
##   · opts.face = south/north/east/west：指定朝向并锁定（走位不自动转向 → 正对镜头后退 / 背对镜头前进）；
##   · 阵亡单位（death_visual=stand）以站立小人外观走位（不显示尸体）；
##   · 无节奏（测试 pacing_enabled=false / 无视图）时立即落格并 snap，保持测试确定性。
func stage_walk(unit_id: int, cell: Vector2i, opts: Dictionary = {}) -> Dictionary:
	if grid == null or scenario == null:
		return {"ok": false, "reason": "scenario/grid 为空"}
	var unit: UnitState = scenario.unit_by_id(unit_id)
	if unit == null:
		return {"ok": false, "reason": "单位不存在：u%d" % unit_id}
	var target: Vector2i = _resolve_stage_cell(unit_id, cell, opts)
	if target.x < 0:
		return {"ok": false, "reason": "找不到可站立的目标格：u%d -> %s" % [unit_id, str(cell)]}
	var from_cell: Vector2i = grid.get_cell_of(unit_id)
	var path: Array[Vector2i] = []
	if from_cell.x >= 0 and from_cell != target:
		var finder: BattlePathfinder = scenario.make_pathfinder()
		path = finder.find_path_through_doors(from_cell, target, unit.side)
		if path.is_empty():
			return {"ok": false, "reason": "找不到路径：u%d %s -> %s" % [unit_id, str(from_cell), str(target)]}
	var view: UnitView = unit_views.view_of(unit_id) if unit_views != null else null
	if view != null and is_instance_valid(view):
		if unit.is_dead() or bool(opts.get("stage_pose", false)):
			view.set_stage_pose(true)
		var face: String = str(opts.get("face", ""))
		if not face.is_empty():
			view.set_stage_facing(face, bool(opts.get("keep_facing", true)))
		elif bool(opts.get("keep_facing", false)):
			view.set_stage_facing(view.facing(), true)
	var host: Node = unit_views.host if (unit_views != null and unit_views.host != null) else null
	var paced: bool = bool(opts.get("paced", true)) and host != null \
		and bool(host.get("pacing_enabled")) and float(host.get("move_seconds")) > 0.0
	if not paced or path.is_empty() or view == null or not is_instance_valid(view):
		if from_cell != target or from_cell.x < 0:
			if not grid.place_unit(unit_id, target):
				return {"ok": false, "reason": "移动失败：%s" % str(target)}
		if view != null and is_instance_valid(view):
			view.snap_to(BoardInteraction.cell_center(target))
			view.queue_redraw()
		return {"ok": true, "reason": ""}
	view.set_stage_walking(true)
	_run_stage_walk(unit_id, target, path, float(host.get("move_seconds")), view)
	return {"ok": true, "reason": ""}


## 相对锚点/被占回退解析（纯坐标逻辑）。
func _resolve_stage_cell(unit_id: int, cell: Vector2i, opts: Dictionary) -> Vector2i:
	var target: Vector2i = cell
	if opts.has("relative_to"):
		var anchor_id: int = int(opts.get("relative_to", -1))
		if scenario.unit_by_id(anchor_id) == null:
			return Vector2i(-1, -1)
		var anchor_cell: Vector2i = grid.get_cell_of(anchor_id)
		if anchor_cell.x < 0:
			return Vector2i(-1, -1)
		var off: Variant = opts.get("offset", [0, 0])
		var off_cell: Vector2i = Vector2i.ZERO
		if off is Array and (off as Array).size() == 2:
			off_cell = Vector2i(int((off as Array)[0]), int((off as Array)[1]))
		target = anchor_cell + off_cell
	var usable: Callable = func(c: Vector2i) -> bool:
		if not grid.is_inside(c) or not grid.is_terrain_walkable(c):
			return false
		var occ: int = grid.get_occupant(c)
		return occ == -1 or occ == unit_id
	if usable.call(target):
		return target
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var c2: Vector2i = target + Vector2i(dx, dy)
				if usable.call(c2):
					return c2
	return Vector2i(-1, -1)


## 演出走位协程：走完补间再落逻辑格（台词/等待中的 cell_reached 此刻才满足）。
func _run_stage_walk(unit_id: int, target: Vector2i, path: Array[Vector2i],
		seconds_per_tile: float, view: UnitView) -> void:
	# 连续模式：一次 Tween 走完整条路径（无逐格 await 断帧）→ 视角跟随全程平滑（bug 4）
	await view.move_along_path(path, seconds_per_tile, true)
	if is_instance_valid(view):
		view.set_stage_walking(false)
	var unit: UnitState = scenario.unit_by_id(unit_id) if scenario != null else null
	if unit == null:
		return
	if grid.get_cell_of(unit_id) != target:
		if not grid.place_unit(unit_id, target):
			push_error("StoryActionPort.stage_walk: u%d 落格失败 %s" % [unit_id, str(target)])
			return
	if is_instance_valid(view):
		var center: Vector2 = BoardInteraction.cell_center(target)
		if view.position.distance_to(center) > 0.01:
			view.snap_to(center)
		view.queue_redraw()


## 撤场（不是战死）：单位状态 + 行动轴 + 视图三处一起处理。
## leave_marker=false = 训练道具回收：移除视图/棋盘/会话，但不画「>>」离场标记。
func remove_unit(unit_id: int, leave_marker: bool = true) -> Dictionary:
	if scenario == null:
		return {"ok": false, "reason": "scenario 为空"}
	var unit: UnitState = scenario.unit_by_id(unit_id)
	if unit == null:
		return {"ok": false, "reason": "单位不存在：u%d" % unit_id}
	var was_gone: bool = unit.is_gone()
	unit.leave_battle()
	if session != null:
		session.turn_manager.remove_unit(unit_id)
		session.units.erase(unit)
		session.discard_corpse(unit_id)
	if unit_views != null:
		if leave_marker:
			unit_views.remove_gone(unit_id)
		else:
			unit_views.despawn(unit_id)
	if grid != null and grid.has_unit(unit_id):
		grid.remove_unit(unit_id)
	return {"ok": true, "reason": "already_gone" if was_gone else ""}


## 特训操作白名单：只允许操作列表里的我方单位；空列表 = 取消限制（全部可操作）。
signal controlled_units_changed(ids: Array)


func set_controlled_units(ids: Array) -> Dictionary:
	if scenario == null:
		return {"ok": false, "reason": "scenario 为空"}
	if ids.is_empty():
		return {"ok": false, "reason": "control_units 不能为空（要恢复全部请列出全部我方单位）"}
	var clean: Array[int] = []
	for raw: Variant in ids:
		var unit_id: int = int(raw)
		var unit: UnitState = scenario.unit_by_id(unit_id)
		if unit == null:
			return {"ok": false, "reason": "control_units 单位不存在：u%d" % unit_id}
		if unit.side != UnitState.Side.PLAYER:
			return {"ok": false, "reason": "control_units 只能指定我方单位：u%d" % unit_id}
		if not clean.has(unit_id):
			clean.append(unit_id)
	if session != null:
		session.set_controlled_units(clean)
	controlled_units_changed.emit(clean)
	return {"ok": true, "reason": ""}


## 剧本补给：把该单位主/副武器弹匣补满（第二阶段开场用）。
func refill_ammo(unit_id: int) -> Dictionary:
	if scenario == null:
		return {"ok": false, "reason": "scenario 为空"}
	var main_weapon: WeaponState = scenario.main_weapon_of(unit_id)
	var side_weapon: WeaponState = scenario.side_weapon_of(unit_id)
	if main_weapon == null:
		return {"ok": false, "reason": "单位没有主武器：u%d" % unit_id}
	main_weapon.reload()
	if side_weapon != null:
		side_weapon.reload()
	ammo_refilled.emit(unit_id)
	return {"ok": true, "reason": ""}


## 剧本换 BGM：spec = {"path": …} 或 {"random": […]}]；可选 "loop": false（只播一遍，不循环）。
## 端口只校验参数并转发信号；找不到文件这类失败由 BgmPlayer 报（控制台 + HUD）。
func play_bgm(spec: Dictionary) -> Dictionary:
	var path: String = str(spec.get("path", ""))
	var random_paths: Array = []
	var raw_pool: Variant = spec.get("random", [])
	if raw_pool is Array:
		for item: Variant in (raw_pool as Array):
			random_paths.append(str(item))
	if path.is_empty() and random_paths.is_empty():
		return {"ok": false, "reason": "bgm 缺少 path / random"}
	var loop: bool = bool(spec.get("loop", true))
	bgm_requested.emit(path, random_paths, loop)
	return {"ok": true, "reason": ""}


## 剧本跳过某波：只发信号，实际清空 + 撤场由场景做。
signal wave_force_clear_requested(wave_id: int)


func force_wave_clear(wave_id: int) -> Dictionary:
	if wave_id <= 0:
		return {"ok": false, "reason": "波次号非法：%d" % wave_id}
	wave_force_clear_requested.emit(wave_id)
	return {"ok": true, "reason": ""}


## 演出编排：只发信号，实际按顺序执行由场景的 CinematicRunner 做。
signal cinematic_requested(sequence_id: String, steps: Array)


func start_cinematic(sequence_id: String, steps: Array) -> Dictionary:
	if steps.is_empty():
		return {"ok": false, "reason": "演出步骤为空"}
	cinematic_requested.emit(sequence_id, steps)
	return {"ok": true, "reason": ""}


## 演出输入锁：只发信号，实际开关由场景（BattleScene.set_input_locked）执行。
signal input_lock_changed(locked: bool)


func set_input_lock(locked: bool) -> Dictionary:
	input_lock_changed.emit(locked)
	return {"ok": true, "reason": ""}


## 通用带领：只发请求，实际沿路径走位由场景的 StoryEscortController 执行。
func lead_unit(unit_id: int, target: Vector2i, follower_id: int, max_gap: int = 4) -> Dictionary:
	lead_requested.emit(unit_id, target, follower_id, maxi(1, max_gap))
	return {"ok": true, "reason": ""}


## 剧情导航箭头：只发信号，画面由场景的 StoryBeacon 画。
func show_beacon(cell: Vector2i, on: bool = true) -> Dictionary:
	beacon_changed.emit(cell, on)
	return {"ok": true, "reason": ""}


## 镜头：聚焦某格
func focus_cell(cell: Vector2i) -> Dictionary:
	if camera == null:
		return {"ok": false, "reason": "没有相机控制器"}
	camera.stop_follow()
	camera.focus_on(cell)
	return {"ok": true, "reason": ""}


## 镜头：跟随某个单位（演出用）。provider 每帧返回它的格子。
func follow_unit(unit_id: int) -> Dictionary:
	if camera == null:
		return {"ok": false, "reason": "没有相机控制器"}
	if grid == null or scenario == null:
		return {"ok": false, "reason": "scenario/grid 为空"}
	if scenario.unit_by_id(unit_id) == null:
		return {"ok": false, "reason": "单位不存在：u%d" % unit_id}
	# 跟随视图的**连续世界坐标**（bug 4：以前返回格子坐标，镜头目标每 32px 跳一格 → 一顿一顿）。
	# 演出走位进行中逻辑格还在起点，直接读 grid 会拍在原地等瞬移；视图不存在时回落到逻辑格心。
	camera.follow_unit(func() -> Vector2:
		if unit_views != null:
			var view: UnitView = unit_views.view_of(unit_id)
			if view != null and is_instance_valid(view):
				return view.position
		return BoardInteraction.cell_center(grid.get_cell_of(unit_id)))
	return {"ok": true, "reason": ""}


## 镜头：停止跟随（恢复静止镜头）
func stop_follow() -> void:
	if camera != null:
		camera.stop_follow()


## 镜头：锁定一组格（取包围盒中心）——第三波精英演出用
func focus_cells(cells: Array) -> Dictionary:
	if cells.is_empty():
		return {"ok": false, "reason": "camera 没有给 cells"}
	var total: Vector2i = Vector2i.ZERO
	for raw: Variant in cells:
		if raw is Array and (raw as Array).size() == 2:
			total += Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return focus_cell(Vector2i(total.x / cells.size(), total.y / cells.size()))


## 按章生成靶子（特训开始）：只加入本训练的靶子，其他训练的靶子不显示。
## 重试/跳过时同格已存在则跳过（幂等）。
func spawn_targets(entries: Array) -> Dictionary:
	if scenario == null or scenario.targets == null:
		return {"ok": false, "reason": "targets 为空"}
	var errors: Array[String] = []
	var added: int = 0
	var skipped: int = 0
	for raw: Variant in entries:
		if not (raw is Dictionary):
			errors.append("spawn_targets 条目不是对象")
			continue
		var entry: Dictionary = raw as Dictionary
		var cell_raw: Variant = entry.get("cell", [])
		if not (cell_raw is Array) or (cell_raw as Array).size() != 2:
			errors.append("spawn_targets 条目缺少 [x,y] cell")
			continue
		var cell: Vector2i = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
		if grid != null and not grid.is_inside(cell):
			errors.append("靶子越界：%s" % str(cell))
			continue
		if scenario.targets.has(cell):
			skipped += 1
			continue
		var err: String = scenario.targets.add(cell, int(entry.get("hp", 1)))
		if not err.is_empty():
			errors.append(err)
			continue
		added += 1
	if not errors.is_empty():
		return {"ok": false, "reason": "; ".join(errors)}
	return {"ok": true, "reason": "", "added": added, "skipped": skipped}


## 移除指定靶子（章节切换时清理教学用靶；已打掉的格子自动跳过）
func remove_targets(cells: Array) -> Dictionary:
	if scenario == null or scenario.targets == null:
		return {"ok": false, "reason": "targets 为空"}
	var removed: int = 0
	for raw: Variant in cells:
		if not (raw is Array) or (raw as Array).size() != 2:
			continue
		var cell: Vector2i = Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
		if scenario.targets.has(cell):
			scenario.targets.damage(cell, 999)
			removed += 1
	return {"ok": true, "reason": "", "removed": removed}


## 演出：让场上所有敌人撤场（不是战死，不计击杀）
func remove_enemies() -> Dictionary:
	if scenario == null:
		return {"ok": false, "reason": "scenario 为空"}
	var removed: int = 0
	for unit: UnitState in scenario.units.duplicate():
		if unit.side == UnitState.Side.ENEMY and not unit.is_gone():
			var result: Dictionary = remove_unit(unit.unit_id)
			if bool(result["ok"]):
				removed += 1
	if removed == 0:
		return {"ok": false, "reason": "场上没有可撤场的敌人"}
	return {"ok": true, "reason": ""}


## 剧本驱动的一次性射击（训练假人）：只发信号，实际由场景按统一开火链（AttackAction）执行。
signal scripted_shots_requested(shots: Array, flag: String)


func scripted_shots(shots: Array, flag: String = "") -> Dictionary:
	if shots.is_empty():
		return {"ok": false, "reason": "scripted_shot 缺少 shots"}
	for raw: Variant in shots:
		if not (raw is Dictionary):
			return {"ok": false, "reason": "scripted_shot 的 shots 条目不是对象"}
		var shot: Dictionary = raw as Dictionary
		if int(shot.get("unit", -1)) < 0 or int(shot.get("target", -1)) < 0:
			return {"ok": false, "reason": "scripted_shot 条目缺少 unit/target"}
	scripted_shots_requested.emit(shots, flag)
	return {"ok": true, "reason": ""}


## 剧本视频（结尾 MV）：只发信号，由场景的唯一视频播放层播放；播完/跳过写 flag。
## subtitles = [{from,to,cn,en}]（秒，距视频开始）：台词不烘进视频，由播放层同步叠加字幕条。
## ending = {start, fade_in, fade_out, cards:[{texture,in,out}]}：结尾报幕外挂层（不压进视频）。
signal video_requested(path: String, skippable: bool, flag: String, subtitles: Array, ending: Dictionary)


func play_video(path: String, skippable: bool = true, flag: String = "", subtitles: Array = [], ending: Dictionary = {}) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "reason": "video 缺少 path"}
	for raw: Variant in subtitles:
		if not (raw is Dictionary):
			return {"ok": false, "reason": "video 字幕条目不是对象"}
		var item: Dictionary = raw as Dictionary
		var from_t: float = float(item.get("from", -1.0))
		var to_t: float = float(item.get("to", -1.0))
		if from_t < 0.0 or to_t <= from_t:
			return {"ok": false, "reason": "video 字幕时间区间非法：%s" % str(item)}
		if str(item.get("cn", "")).is_empty() and str(item.get("en", "")).is_empty():
			return {"ok": false, "reason": "video 字幕没有文本：%s" % str(item)}
	if not ending.is_empty():
		if float(ending.get("start", -1.0)) < 0.0:
			return {"ok": false, "reason": "video ending 缺少合法 start"}
		var raw_cards: Variant = ending.get("cards", [])
		if not (raw_cards is Array) or (raw_cards as Array).is_empty():
			return {"ok": false, "reason": "video ending 缺少 cards"}
		for raw_card: Variant in (raw_cards as Array):
			if not (raw_card is Dictionary):
				return {"ok": false, "reason": "video ending 卡片不是对象"}
			var card: Dictionary = raw_card as Dictionary
			if str(card.get("texture", "")).is_empty() or float(card.get("out", 0.0)) <= float(card.get("in", 0.0)):
				return {"ok": false, "reason": "video ending 卡片字段非法：%s" % str(card)}
	video_requested.emit(path, skippable, flag, subtitles.duplicate(true), ending.duplicate(true))
	return {"ok": true, "reason": ""}


## 灵能传送前摇（用户 2026-12-31 决战开场）：所有「不在中央区域」的 side 方单位脚下出现灵能漩涡。
## area = 中央区域矩形（已在其中的单位不再显示漩涡/不被传送）；返回 {ok, count, shown, unit_ids}。
func psionic_vortex(area: Rect2i, side: int, effect_id: String = "psionic_vortex") -> Dictionary:
	if scenario == null or grid == null:
		return {"ok": false, "reason": "scenario/grid 为空"}
	var targets: Array[UnitState] = _units_outside_area(area, side)
	var ids: Array[int] = []
	var positions: Array[Vector2] = []
	for unit: UnitState in targets:
		ids.append(unit.unit_id)
		positions.append(_visual_pos_of(unit.unit_id))
	if vortex_layer == null or not is_instance_valid(vortex_layer):
		push_warning("StoryActionPort.psionic_vortex: 未绑定 PsionicVortexLayer（%d 人脚下漩涡无法显示）" % ids.size())
		return {"ok": true, "reason": "", "count": ids.size(), "shown": 0, "unit_ids": ids}
	var shown: int = vortex_layer.show_vortexes(effect_id, positions)
	if shown != ids.size():
		push_warning("StoryActionPort.psionic_vortex: 漩涡显示数量不匹配（显示 %d / 应显示 %d）" % [shown, ids.size()])
	return {"ok": true, "reason": "", "count": ids.size(), "shown": shown, "unit_ids": ids}


## 灵能传送（用户 2026-12-31）：把「不在中央区域」的 side 方存活单位传送到中央区域空地。
## dest_cells 是优先落点（按顺序），不够时从 dest_area 内按离 anchor 的曼哈顿距离取最近空格；落点必须可走且未被占/道具。
## 传送后视图立即贴到新格心（无走位动画）、清掉灵能漩涡；失败时回滚已传送单位并返回原因。
func psionic_teleport(area: Rect2i, dest_area: Rect2i, dest_cells: Array, anchor: Vector2i,
		side: int, face: String = "") -> Dictionary:
	if scenario == null or grid == null:
		return {"ok": false, "reason": "scenario/grid 为空"}
	var targets: Array[UnitState] = _units_outside_area(area, side)
	if targets.is_empty():
		clear_story_fx()
		return {"ok": true, "reason": "", "count": 0, "moved": []}
	var chosen: Array[Vector2i] = _pick_teleport_cells(targets.size(), dest_area, dest_cells, anchor)
	if chosen.size() < targets.size():
		return {"ok": false, "reason": "中央区域没有足够落点（需要 %d 个，可用 %d 个）" % [targets.size(), chosen.size()]}
	var moved: Array = []
	for i: int in targets.size():
		var unit: UnitState = targets[i]
		var from_cell: Vector2i = grid.get_cell_of(unit.unit_id)
		var to_cell: Vector2i = chosen[i]
		grid.remove_unit(unit.unit_id)
		if not unit.peek_move_path().is_empty():
			unit.clear_move_path()
		if not grid.place_unit(unit.unit_id, to_cell):
			_rollback_teleport(moved)
			return {"ok": false, "reason": "传送落格失败：u%d → %s" % [unit.unit_id, str(to_cell)]}
		if unit_views != null:
			unit_views.teleport_unit(unit.unit_id)
			if not face.is_empty():
				var view: UnitView = unit_views.view_of(unit.unit_id)
				if view != null and is_instance_valid(view):
					view.set_stage_facing(face, false)
		moved.append({"unit_id": unit.unit_id, "from": from_cell, "to": to_cell})
	clear_story_fx()
	units_teleported.emit(moved)
	return {"ok": true, "reason": "", "count": moved.size(), "moved": moved}


func _rollback_teleport(moved: Array) -> void:
	for i: int in range(moved.size() - 1, -1, -1):
		var item: Dictionary = moved[i] as Dictionary
		var uid: int = int(item.get("unit_id", -1))
		var from_cell: Vector2i = item.get("from", Vector2i(-1, -1)) as Vector2i
		if uid < 0 or not grid.has_unit(uid):
			continue
		grid.remove_unit(uid)
		if grid.place_unit(uid, from_cell) and unit_views != null:
			unit_views.teleport_unit(uid)


## 不在中央区域内的 side 方存活/在盘单位（按 unit_id 升序保证确定性）。
func _units_outside_area(area: Rect2i, side: int) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for unit: UnitState in scenario.units:
		if unit == null or unit.side != side or unit.is_gone():
			continue
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x < 0 or cell.y < 0:
			continue
		if area.has_point(cell):
			continue
		out.append(unit)
	out.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
	return out


func _visual_pos_of(unit_id: int) -> Vector2:
	if unit_views != null:
		return unit_views.visual_position(unit_id)
	return BoardInteraction.cell_center(grid.get_cell_of(unit_id))


func _pick_teleport_cells(need: int, dest_area: Rect2i, dest_cells: Array, anchor: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var used: Dictionary = {}
	for raw: Variant in dest_cells:
		if not (raw is Array) or (raw as Array).size() != 2:
			continue
		var raw_arr: Array = raw as Array
		var cell: Vector2i = Vector2i(int(raw_arr[0]), int(raw_arr[1]))
		if used.has(cell) or not _teleport_cell_free(cell, dest_area):
			continue
		used[cell] = true
		out.append(cell)
		if out.size() >= need:
			return out
	var candidates: Array[Vector2i] = []
	for y: int in range(dest_area.position.y, dest_area.end.y):
		for x: int in range(dest_area.position.x, dest_area.end.x):
			var c: Vector2i = Vector2i(x, y)
			if used.has(c) or not _teleport_cell_free(c, dest_area):
				continue
			candidates.append(c)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = absi(a.x - anchor.x) + absi(a.y - anchor.y)
		var db: int = absi(b.x - anchor.x) + absi(b.y - anchor.y)
		if da != db:
			return da < db
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	for c2: Vector2i in candidates:
		out.append(c2)
		if out.size() >= need:
			break
	return out


func _teleport_cell_free(cell: Vector2i, dest_area: Rect2i) -> bool:
	if not dest_area.has_point(cell) or not grid.is_inside(cell):
		return false
	if not grid.is_terrain_walkable(cell) or grid.is_prop(cell):
		return false
	return grid.get_occupant(cell) < 0


## 切场景：只发信号，由场景执行（端口不碰 SceneTree）
func request_scene(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "reason": "scene_change 缺 path"}
	scene_change_requested.emit(path)
	return {"ok": true, "reason": ""}
