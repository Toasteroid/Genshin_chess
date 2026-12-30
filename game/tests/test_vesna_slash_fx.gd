extends SceneTree
## 用户 2026-12-31 bug 2 守卫：
##  · 薇斯纳 Alter【偏差打击】两条 45° 刀光 = **贯穿全屏、向前无限延伸**（旧代码 radius=3 → 各 3 格）；
##  · 落弹剑气特效以一定速度从 Boss 沿射线飞出（ray_sweep primitive，不再原地同时播图）；
##  · 【翔风剑】/【偏差打击】特效放慢到肉眼能看清（cells_per_second 按格数算速度）。

const SkillEffectLayerClass = preload("res://scripts/ui/battle/skill_effect_layer.gd")
const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")
const BattleFxDirectorClass = preload("res://scripts/ui/battle/battle_fx_director.gd")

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


func _fx_nodes(layer: SkillEffectLayer, kind: String) -> Array:
	var out: Array = []
	for child: Node in layer.get_children():
		if child is Sprite2D and child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == kind:
			out.append(child)
	return out


func _run() -> void:
	print("=== 偏差打击全屏射线 + 翔风剑/偏差打击特效速度（bug 2）===")
	# ---- ① 几何：全屏贯穿射线 ----
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(150, 50))
	var slash_skill: CharacterSkill = CharacterSkill.from_dict(ConfigLoader.read_json("res://data/skills/vesna_alter_slash.json"))
	var origin: Vector2i = Vector2i(62, 28)
	var target: Vector2i = Vector2i(30, 20)
	var rays: Array = StrikeShapePolicy.zones_for(slash_skill, origin, target, grid, 1)
	_check("偏差打击 → 2 条射线（zone 数=%d）" % rays.size(), rays.size() == 2)
	var sizes: Array = []
	var edge_ok: bool = true
	var ordered_ok: bool = true
	for raw_ray: Variant in rays:
		var ray: Array = raw_ray as Array
		sizes.append(ray.size())
		if ray.is_empty():
			edge_ok = false
			continue
		var first: Vector2i = ray[0] as Vector2i
		var last: Vector2i = ray[ray.size() - 1] as Vector2i
		if maxi(absi(first.x - origin.x), absi(first.y - origin.y)) != 1:
			ordered_ok = false
		# 末端必须在图边界（贯穿到屏幕边缘）
		if not (last.x == 0 or last.x == 149 or last.y == 0 or last.y == 49):
			edge_ok = false
		var prev: Vector2i = origin
		for raw_c: Variant in ray:
			var c: Vector2i = raw_c as Vector2i
			if BoardMetrics.chebyshev(prev, c) != 1:
				ordered_ok = false
			prev = c
	_check("两条刀光贯穿全屏（old=3+3 → 实际 %s 格；旧代码各 3 格）" % str(sizes),
		(rays[0] as Array).size() > 20 and (rays[1] as Array).size() > 20)
	_check("射线末格到达地图边界（edge=%s）/ 从 Boss 相邻格起按顺序连续（ordered=%s）" % [str(edge_ok), str(ordered_ok)],
		edge_ok and ordered_ok)
	# ---- ② 事件规则 & 配置 ----
	var layer: SkillEffectLayer = SkillEffectLayerClass.new()
	root.add_child(layer)
	await process_frame
	var rule_ok: bool = false
	for raw_rule: Variant in layer.event_rules():
		var r: Dictionary = raw_rule as Dictionary
		if str(r.get("kind", "")) == "AREA_STRIKE" and str(r.get("text", "")) == "vesna_alter_slash":
			rule_ok = str(r.get("primitive", "")) == "ray_sweep" and str(r.get("effect", "")) == "vesna_alter_slash_area"
	_check("事件规则：AREA_STRIKE vesna_alter_slash → ray_sweep → vesna_alter_slash_area", rule_ok)
	var slash_conf: Dictionary = layer.effect_of("vesna_alter_slash_area")
	var ray_conf: Dictionary = slash_conf.get("ray", {}) as Dictionary
	var ray_cps: float = float(ray_conf.get("cells_per_second", 0.0))
	_check("偏差打击剑气配置：ray.image + cells_per_second=%.1f / min_duration=%.1f（不再原地同时播图 max_cells）" % [
		ray_cps, float(ray_conf.get("min_duration", 0.0))],
		not ray_conf.get("image", {}).is_empty() and ray_cps > 0.0
		and float(ray_conf.get("min_duration", 0.0)) >= 1.0 and not slash_conf.has("max_cells"))
	# ---- ③ 剑气飞行：以一定速度从 Boss 沿射线飞出（线性推进、最小可见时长） ----
	var short_ray: Array[Vector2i] = []
	for i: int in 8:
		short_ray.append(origin + Vector2i(1, -1) * (i + 1))
	var made: int = layer.play_rays("vesna_alter_slash_area", short_ray, origin)
	var ray_nodes: Array = _fx_nodes(layer, "ray_sweep")
	_check("play_rays 创建 1 枚 ray_sweep 剑气节点（实际 %d）" % ray_nodes.size(), made == 1 and ray_nodes.size() == 1)
	if ray_nodes.is_empty():
		_finish()
		return
	var node: Sprite2D = ray_nodes[0] as Sprite2D
	var start_pos: Vector2 = BoardInteraction.cell_center(origin)
	var end_pos: Vector2 = BoardInteraction.cell_center(short_ray[short_ray.size() - 1])
	var dir: Vector2 = end_pos - start_pos
	var start_ok: bool = node.position.distance_to(start_pos) <= 0.75
	var rot_ok: bool = absf(angle_difference(node.rotation, dir.angle())) <= 0.02
	_check("剑起飞点 = Boss 格心（%s）/ 朝向 = 射线方向（rot=%.2f）" % [str(start_ok), node.rotation],
		start_ok and rot_ok)
	var expected_dur: float = maxf(float(ray_conf.get("min_duration", 1.2)),
		float(short_ray.size() + 1) / maxf(ray_cps, 0.1))
	_check("剑气飞行时长按速度算 = %.2fs（>=1.0s，肉眼可看清；旧代码 0.8s 原地闪一下）" % expected_dur,
		expected_dur >= 1.0)
	await create_timer(0.35).timeout
	var progressed: float = node.position.distance_to(start_pos)
	var total: float = start_pos.distance_to(end_pos)
	_check("0.35s 后剑气已沿射线飞出但未到终点（进度 %.1f%% / 仍可见）" % (100.0 * progressed / maxf(total, 1.0)),
		progressed > 2.0 and progressed < total * 0.7 and is_instance_valid(node) and node.modulate.a > 0.05)
	await create_timer(expected_dur + 0.15).timeout
	_check("飞行结束后自动清理（剩余 %d）" % _fx_nodes(layer, "ray_sweep").size(), _fx_nodes(layer, "ray_sweep").is_empty())
	# ---- ④ 翔风剑飞行速度：按格数（150 格横剑约 5s，不再 0.55s 一闪而过） ----
	var wind_conf: Dictionary = layer.effect_of("vesna_alter_wind_sword_area").get("line", {}) as Dictionary
	var wind_cps: float = float(wind_conf.get("cells_per_second", 0.0))
	_check("翔风剑配置：cells_per_second=%.1f / min_duration=%.1f（旧 0.55s 固定）" % [
		wind_cps, float(wind_conf.get("min_duration", 0.0))],
		wind_cps > 0.0 and wind_cps <= 40.0 and not wind_conf.has("duration"))
	var row_dur: float = SkillEffectLayerClass._sweep_duration(wind_conf, 150)
	var col_dur: float = SkillEffectLayerClass._sweep_duration(wind_conf, 50)
	_check("150 格横剑约 %.2fs / 50 格纵剑约 %.2fs（都明显慢于旧 0.55s）" % [row_dur, col_dur],
		row_dur >= 3.0 and col_dur >= 1.2)
	var big_cells: Array = AreaStrikeFormulaClass.band_cells(100, 20, [5], [10])
	var lines_made: int = layer.play_lines("vesna_alter_wind_sword_area", big_cells)
	await create_timer(0.5).timeout
	var line_nodes: Array = _fx_nodes(layer, "line_sweep")
	var row_progress: float = -1.0
	for raw_n: Variant in line_nodes:
		var n2: Sprite2D = raw_n as Sprite2D
		if absf(n2.rotation) < 0.001:
			row_progress = (n2.position.x - BoardInteraction.cell_center(Vector2i(0, 5)).x) 				/ maxf(1.0, BoardInteraction.cell_center(Vector2i(99, 5)).x - BoardInteraction.cell_center(Vector2i(0, 5)).x)
	_check("100 格横剑 0.5s 时只飞到约 %.0f%%（旧 0.55s 已走完 90%+）：line_sweep 节点 %d 个" % [
		100.0 * maxf(row_progress, 0.0), line_nodes.size()],
		lines_made == 2 and line_nodes.size() == 2 and row_progress > 0.0 and row_progress < 0.3)
	# ---- ⑤ 真实事件入口：BattleFxDirector 收到 AREA_STRIKE → ray_sweep 节点 + 日志 ----
	for n3: Node in layer.get_children():
		n3.queue_free()
	await process_frame
	grid.place_unit(102, origin)
	var logs: Array = []
	var director: BattleFxDirector = BattleFxDirectorClass.new()
	director.setup(layer, null, grid, null, func(line: String) -> void: logs.append(line))
	var event: BattleEvent = BattleEvent.make(BattleEvent.Kind.AREA_STRIKE, 102, -1, 12.0,
		"vesna_alter_slash", short_ray)
	director.present_event(event)
	var rayd: Array = _fx_nodes(layer, "ray_sweep")
	var log_ok: bool = false
	for l: Variant in logs:
		if str(l).begins_with("fx_event:ray_sweep:vesna_alter_slash_area:"):
			log_ok = true
	_check("AREA_STRIKE 事件 → BattleFxDirector 建出 ray_sweep 剑气 + 日志（nodes=%d / logs=%s）" % [rayd.size(), str(logs)],
		rayd.size() == 1 and log_ok)
	layer.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
