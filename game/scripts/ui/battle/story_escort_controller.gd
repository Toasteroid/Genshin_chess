class_name StoryEscortController
extends RefCounted
## 通用「带领者」：单位沿路径一段段走，队友离得太远就停下来等。
## 只改 GridState 的摆位与 UnitView 补间；不参与战斗规则、不 await 剧本。

var grid: GridState = null
var scenario: BattleScenario = null
var unit_views: BattleUnitViews = null
var tree: SceneTree = null
var _generation: int = 0


func setup(p_tree: SceneTree, p_grid: GridState, p_scenario: BattleScenario, p_views: BattleUnitViews) -> void:
	tree = p_tree
	grid = p_grid
	scenario = p_scenario
	unit_views = p_views


func stop() -> void:
	_generation += 1


## 让 leader 走向 target；只有 follower 与 leader 的切比雪夫距离 <= max_gap 才继续走。
## 每次最多走 step 格，然后重新判断，避免 leader 把玩家甩掉。
func lead(leader_id: int, target: Vector2i, follower_id: int, max_gap: int = 4, step: int = 2) -> void:
	_generation += 1
	var token: int = _generation
	_run(leader_id, target, follower_id, max_gap, step, token)


func _run(leader_id: int, target: Vector2i, follower_id: int, max_gap: int, step: int, token: int) -> void:
	while token == _generation and grid != null and tree != null:
		if not grid.has_unit(leader_id) or not grid.has_unit(follower_id):
			return
		var leader: Vector2i = grid.get_cell_of(leader_id)
		if leader == target:
			return
		var follower: Vector2i = grid.get_cell_of(follower_id)
		if BoardMetrics.chebyshev(leader, follower) > max_gap:
			await tree.process_frame
			continue
		var path: Array[Vector2i] = _path(leader, target)
		if path.is_empty():
			return
		var moved: int = 0
		while moved < step and token == _generation and not path.is_empty():
			var current: Vector2i = grid.get_cell_of(leader_id)
			if BoardMetrics.chebyshev(current, grid.get_cell_of(follower_id)) > max_gap:
				break
			var next: Vector2i = path.pop_front()
			if grid.get_occupant(next) != -1 or not grid.is_terrain_walkable(next):
				break
			if not grid.place_unit(leader_id, next):
				break
			if unit_views != null:
				await unit_views.move_view(leader_id)
			moved += 1
		await tree.process_frame


func _path(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	if scenario == null:
		return []
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, scenario.occupant_blocks())
	return finder.find_path(from_cell, to_cell)
