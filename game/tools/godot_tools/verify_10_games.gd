extends SceneTree
## 长期回归工具（不进全量套件）：node 无关，直接
##   godot --headless --path game -s res://tools/verify_10_games.gd
## 用**真实动画时长**跑 10 局不同走位的对局，验证「不卡死 / 无并行推进 / 动画步骤确实发生」。
## T-222 真实验收：**带全部动画**（真实 pacing 时长）跑 10 局不同走位的对局。
## 走真实输入回调：`scene._on_click(cell)` / `scene._on_skill_pressed(...)`（与鼠标点击同一条链）。
## 动画步骤在过程中采样（presentation_log 是 32 条环形）。
const SCENE_PATH: String = "res://scenes/battle/battle.tscn"
const POLICIES: Array[String] = ["nearest", "farthest", "corner", "random", "flank"]
const ANIM_STEPS: Array[String] = [
	"move_sync", "enemy_shot_resolved", "enemy_aim_line", "player_aim_clear",
	"overwatch_fire", "overwatch_aim_line", "shot_resolved",
]

var _checks: int = 0
var _failures: int = 0
var _games_played: int = 0
var _total_seconds: float = 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T-222 真实验收：10 局带动画对局 ===")
	var started: int = Time.get_ticks_msec()
	for game: int in 10:
		await _play_one(game, POLICIES[game % POLICIES.size()])
	_total_seconds = (Time.get_ticks_msec() - started) / 1000.0
	print("")
	print("%d 局总耗时 %.1f 秒（平均 %.1f s/局，动画时长全部为真实值）" % [
		_games_played, _total_seconds, _total_seconds / maxf(1.0, float(_games_played))])
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _play_one(index: int, policy: String) -> void:
	var t_game: int = Time.get_ticks_msec()
	var scene = (load(SCENE_PATH) as PackedScene).instantiate()
	# **不关 pacing**：动画逻辑与时长都走真实路径
	scene.pacing_enabled = true
	get_root().add_child(scene)
	await process_frame
	await process_frame
	scene.session.rng = DeterministicRng.new(7000 + index)
	await _settle(scene)
	var moved_cells: Dictionary = {}
	var shots: int = 0
	var fire_rejected: int = 0
	var seen: Dictionary = {}
	var guard: int = 0
	_scan_steps(scene, seen)
	while not scene.session.is_over() and guard < 600:
		guard += 1
		var actor: UnitState = scene.session.current_unit()
		if actor == null or actor.side != UnitState.Side.PLAYER or scene.advance_busy:
			await process_frame
			continue
		var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
		var target: Vector2i = _pick_move(scene, actor, policy, 991 + index * 7 + guard)
		if target.x >= 0:
			scene._on_click(target)
			await _settle(scene)
			_scan_steps(scene, seen)
			if scene.grid.get_cell_of(actor.unit_id) != from_cell:
				moved_cells[scene.grid.get_cell_of(actor.unit_id)] = true
			continue
		var enemy: UnitState = _pick_enemy(scene, actor, policy)
		if enemy != null:
			scene._on_click(scene.grid.get_cell_of(enemy.unit_id))
			await _settle(scene)
			_scan_steps(scene, seen)
			if scene.selection.mode_name() == "ATTACK_TARGET":
				var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
				var ammo_before: int = weapon.ammo if weapon != null else -1
				scene._on_skill_pressed(SkillCatalog.MAIN_FIRE)
				await _settle(scene)
				_scan_steps(scene, seen)
				if weapon != null and weapon.ammo != ammo_before:
					shots += 1
					continue
				# 被拒（AP 不足/视线被挡等）：结束回合，别原地空点
				fire_rejected += 1
				scene._on_skill_pressed(SkillCatalog.END_TURN)
				await _settle(scene)
				_scan_steps(scene, seen)
				continue
		scene._on_skill_pressed(SkillCatalog.END_TURN)
		await _settle(scene)
		_scan_steps(scene, seen)
	await _settle(scene)
	_scan_steps(scene, seen)
	_games_played += 1
	var seconds: float = (Time.get_ticks_msec() - t_game) / 1000.0
	print("  第 %2d 局 %-8s 结束=%-9s 回合=%d 走位格=%d 真开火=%d 被拒=%d 动画=%s %.1fs" % [
		index + 1, policy, scene.session.over_text(), scene.session.round_number(),
		moved_cells.size(), shots, fire_rejected, _seen_names(seen), seconds])
	_check("第 %d 局（%s）：打到分出胜负（%s）" % [index + 1, policy, scene.session.over_text()],
		scene.session.is_over())
	_check("第 %d 局：走位格数 > 0（%d）" % [index + 1, moved_cells.size()], moved_cells.size() > 0)
	_check("第 %d 局：推进循环空闲（无并行）" % [index + 1], not scene.advance_busy)
	_check("第 %d 局：走位动画步骤发生过" % [index + 1], bool(seen.get("move_sync", false)))
	_check("第 %d 局：出现了开火类动画步骤（%s）" % [index + 1, _seen_names(seen)],
		bool(seen.get("enemy_shot_resolved", false)) or bool(seen.get("player_aim_clear", false)) or shots > 0)
	scene.queue_free()
	await process_frame


func _seen_names(seen: Dictionary) -> String:
	var names: Array[String] = []
	for key: String in seen.keys():
		names.append(key)
	return ",".join(names)


## 日志是 32 条环形，必须在过程中采样。
func _scan_steps(scene, seen: Dictionary) -> void:
	for step: String in scene.presentation_log:
		if ANIM_STEPS.has(step):
			seen[step] = true


func _settle(scene) -> void:
	var guard: int = 0
	while scene.advance_busy and guard < 1200:
		await process_frame
		guard += 1
	for i: int in 2:
		await process_frame


func _pick_move(scene, actor: UnitState, policy: String, salt: int) -> Vector2i:
	if scene.move_range == null:
		return BoardInteraction.OUT_OF_BOUNDS
	var cells: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y))
	var free_cells: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if scene.grid.get_occupant(cell) < 0:
			free_cells.append(cell)
	if free_cells.is_empty():
		return BoardInteraction.OUT_OF_BOUNDS
	var enemies: Array = scene.scenario.units_of_side(UnitState.Side.ENEMY)
	match policy:
		"nearest":
			var best: Vector2i = BoardInteraction.OUT_OF_BOUNDS
			var best_d: int = 1 << 30
			for cell: Vector2i in free_cells:
				for enemy: UnitState in enemies:
					if not enemy.is_active():
						continue
					var d: int = BoardMetrics.euclidean_tiles(cell, scene.grid.get_cell_of(enemy.unit_id))
					if d < best_d:
						best_d = d
						best = cell
			return best
		"farthest":
			return free_cells[free_cells.size() - 1]
		"corner":
			return free_cells[0]
		"flank":
			return free_cells[int(free_cells.size() / 2)]
		_:
			var rng: DeterministicRng = DeterministicRng.new(salt)
			return free_cells[rng.roll_int(0, free_cells.size() - 1)]


func _pick_enemy(scene, actor: UnitState, policy: String) -> UnitState:
	var enemies: Array = scene.scenario.units_of_side(UnitState.Side.ENEMY)
	var best: UnitState = null
	var best_d: int = 1 << 30
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	for enemy: UnitState in enemies:
		if not enemy.is_active():
			continue
		var d: int = BoardMetrics.euclidean_tiles(actor_cell, scene.grid.get_cell_of(enemy.unit_id))
		if policy == "farthest":
			d = -d
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
