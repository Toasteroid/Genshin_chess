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
## path 与 random_paths 二者必有其一（random_paths 非空时按清单随机）。
signal bgm_requested(path: String, random_paths: Array)

var scenario: BattleScenario = null
var session: BattleSession = null
var grid: GridState = null
var unit_views: BattleUnitViews = null
var camera: BattleCameraController = null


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


## 剧本换 BGM：spec = {"path": …} 或 {"random": […]}]。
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
	bgm_requested.emit(path, random_paths)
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
	camera.follow_unit(func() -> Vector2i: return grid.get_cell_of(unit_id))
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


## 切场景：只发信号，由场景执行（端口不碰 SceneTree）
func request_scene(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "reason": "scene_change 缺 path"}
	scene_change_requested.emit(path)
	return {"ok": true, "reason": ""}
