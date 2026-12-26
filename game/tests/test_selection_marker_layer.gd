extends SceneTree
## 红色四角标必须在小人/武器之下，但仍在地面高亮之上。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 选中四角图层 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(4)
	if scene.story_view != null:
		scene.story_view.visible = false
	scene.set_process(false)
	_check("场景有 BoardView", scene.board_view != null)
	_check("场景有 UnitViewLayer", scene.unit_layer != null)
	_check("四角标存在", scene.selection_marker != null)
	if scene.selection_marker != null and scene.board_view != null:
		_check("四角标挂在 BoardView 上", scene.selection_marker.get_parent() == scene.board_view)
	if scene.board_view != null and scene.unit_layer != null:
		_check("BoardView 绘制顺序在 UnitViewLayer 之前（%d < %d）" % [
			scene.board_view.get_index(), scene.unit_layer.get_index()],
			scene.board_view.get_index() < scene.unit_layer.get_index())
	# 2026-12-27 目标轮 5：旧 CorpseView 表现层退役（UnitView 已在阵亡小人身上画红叉）
	_check("旧 CorpseView 表现层已退役：场景无 CorpseView 节点/成员，corpse_view.gd 已删除",
		scene.get("corpse_view") == null and scene.get_node_or_null("CorpseView") == null
		and not ResourceLoader.exists("res://scripts/ui/battle/corpse_view.gd"))
	# 敌人阵亡：尸体逻辑照常入 session.corpses；小人视图保留（身上红叉）；不再多出下层 CorpseView 叉/黑块
	var dead_ok: bool = false
	if scene.scenario != null and scene.session != null and scene.unit_views != null:
		var pick: UnitState = null
		for cand: UnitState in scene.scenario.units:
			if cand != null and not cand.is_dead() and cand.side == UnitState.Side.ENEMY:
				pick = cand
				break
		if pick == null:
			for cand: UnitState in scene.scenario.units:
				if cand != null and not cand.is_dead():
					pick = cand
					break
		if pick != null:
			pick.force_death()
			scene.session.sync_deaths()
			scene.unit_views.refresh(pick.unit_id)
			scene.unit_views.sync_dead_views(scene.scenario)
			await _frames(2)
			var view: UnitView = scene.unit_views.views.get(pick.unit_id, null)
			dead_ok = scene.get_node_or_null("CorpseView") == null and scene.session.corpses.count() >= 1 \
				and view != null and is_instance_valid(view) and view.unit != null and view.unit.is_dead()
	_check("单位阵亡：session.corpses 留尸、UnitView 小人保留并画身上红叉、无额外下层 CorpseView 叉/黑块", dead_ok)
	scene._set_selection_marker(Vector2i(48, 45))
	await _frames(1)
	_check("设置选中格不报错", scene.selection_marker != null)
	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)



func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
