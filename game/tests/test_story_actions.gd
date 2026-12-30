extends SceneTree
## 剧本动作端口 + 宿主动作表守卫：
## spawn_unit / move_unit / remove_unit / camera / scene_change 真的走 core/systems 公开 API；
## bgm 走端口发信号（缺参数时明确拒绝，不静默）；未知动作走 Reject。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 剧本动作端口 ===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "port_test", "grid_size": [12, 10], "seed": 3,
		"units": [{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sniper_01"}],
		"targets": [{"cell": [6, 2], "hp": 1}],
	}, balance, registry)
	_check("战场装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session: BattleSession = scenario.make_session()
	var port: StoryActionPort = StoryActionPort.new()
	_check("端口装配", port.setup(scenario, session, scenario.grid))

	# spawn_unit：新单位进 scenario/session/网格
	var before: int = scenario.units.size()
	var spawned: Dictionary = port.spawn_unit({
		"unit_id": 9, "config": "vodyanitsa", "side": "PLAYER", "cell": [4, 4], "main_weapon": "burst_rifle",
	}, Vector2i(4, 4))
	_check("spawn_unit 成功（%s）" % str(spawned), bool(spawned["ok"]))
	_check("单位数 +1（%d → %d）" % [before, scenario.units.size()], scenario.units.size() == before + 1)
	var new_id: int = int(spawned["unit_id"])
	_check("新单位在会话里", session.units.any(func(u: UnitState) -> bool: return u.unit_id == new_id))
	_check("新单位在格子上", scenario.grid.get_cell_of(new_id) == Vector2i(4, 4))

	# move_unit：占格与视图同步（视图为空也不崩）
	var moved: Dictionary = port.move_unit(new_id, Vector2i(5, 4))
	_check("move_unit 成功（%s）" % str(moved), bool(moved["ok"]))
	_check("格子已更新", scenario.grid.get_cell_of(new_id) == Vector2i(5, 4))
	var moved_bad: Dictionary = port.move_unit(new_id, Vector2i(2, 2))   # u1 占着这格
	_check("move_unit 到被占格被拒（%s）" % str(moved_bad["reason"]), not bool(moved_bad["ok"]) and not str(moved_bad["reason"]).is_empty())

	# remove_unit：撤场，不算战死（击杀统计不受影响）
	var unit: UnitState = scenario.unit_by_id(new_id)
	var removed: Dictionary = port.remove_unit(new_id)
	_check("remove_unit 成功（%s）" % str(removed), bool(removed["ok"]))
	_check("撤场后 is_gone 且不是战死", unit.is_gone() and not unit.is_dead())
	_check("撤场后不在会话里", not session.units.any(func(u: UnitState) -> bool: return u.unit_id == new_id))
	_check("撤场后棋盘占用也释放（不再占格）", not scenario.grid.has_unit(new_id))

	# spawn_targets：按训练/章节生成靶子（重复格幂等跳过；越界拒绝）
	var spawned_t: Dictionary = port.spawn_targets([{"cell": [7, 5], "hp": 2}])
	_check("spawn_targets 生成成功（%s）" % str(spawned_t), bool(spawned_t.get("ok", false))
		and int(spawned_t.get("added", 0)) == 1 and scenario.targets.has(Vector2i(7, 5))
		and scenario.targets.hp(Vector2i(7, 5)) == 2)
	var dup_t: Dictionary = port.spawn_targets([{"cell": [7, 5], "hp": 1}])
	_check("spawn_targets 重复格跳过（幂等重试）", bool(dup_t.get("ok", false)) and int(dup_t.get("skipped", 0)) == 1)
	var bad_t: Dictionary = port.spawn_targets([{"cell": [99, 99], "hp": 1}])
	_check("spawn_targets 越界被拒", not bool(bad_t.get("ok", true)))

	# control_units：特训期只允许操作被特训者（白名单由 session 持有；空/不存在/敌方被拒）
	var ctrl_ok: Dictionary = port.set_controlled_units([1])
	_check("control_units 合法（u1）且只放行白名单", bool(ctrl_ok.get("ok", false))
		and session.is_player_controlled(1) and not session.is_player_controlled(new_id))
	_check("control_units 空列表/不存在/非我方被拒",
		not bool(port.set_controlled_units([]).get("ok", true))
		and not bool(port.set_controlled_units([999]).get("ok", true)))
	session.set_controlled_units([])

	# camera：没有相机控制器 → 明确拒绝（不是静默）
	var focus: Dictionary = port.focus_cell(Vector2i(3, 3))
	_check("没有相机时 focus 被拒（%s）" % str(focus["reason"]), not bool(focus["ok"]) and not str(focus["reason"]).is_empty())

	# scene_change：只发信号，不碰 SceneTree
	var requested: Array = []
	port.scene_change_requested.connect(func(path: String) -> void: requested.append(path))
	var scene_ok: Dictionary = port.request_scene("res://scenes/tests/battle_3v3.tscn")
	_check("scene_change 发信号（%s）" % str(requested), bool(scene_ok["ok"]) and requested == ["res://scenes/tests/battle_3v3.tscn"])
	_check("空 path 被拒", not bool(port.request_scene("")["ok"]))

	# 宿主动作表：bgm 走端口信号；缺参数 / 未知动作都要拒绝并留下 Reject 证据
	Reject.clear()
	var bgm_specs: Array = []
	port.bgm_requested.connect(func(path: String, random_paths: Array, loop: bool) -> void:
		bgm_specs.append({"path": path, "random": random_paths, "loop": loop}))
	var parent: Node2D = Node2D.new()
	get_root().add_child(parent)
	var host: BattleStoryHost = BattleStoryHost.new()
	var level: Dictionary = {
		"units": [{"unit_id": 1, "config": "alyosha"}],
		"script": {"version": 1, "chapters": [{"id": "c", "steps": [
			{"op": "spawn_unit", "entry": {"unit_id": 7, "config": "vodyanitsa", "side": "PLAYER", "cell": [7, 7]}, "cell": [7, 7]},
			{"op": "move_unit", "unit": 7, "cell": [8, 7]},
			{"op": "remove_unit", "unit": 7},
			{"op": "bgm", "path": "res://assets/bgm/x.ogg"},
			{"op": "bgm", "path": "res://assets/bgm/y.ogg", "loop": false},
			{"op": "bgm"},
			{"op": "chapter_done"},
		]}]},
	}
	_check("宿主启动", host.start(level, session, scenario, scenario.grid, null, parent, func(_t: String) -> void: pass, port))
	var spawned_ok: bool = scenario.units.any(func(u: UnitState) -> bool: return u.unit_id == 7)
	_check("剧本 spawn_unit 生效", spawned_ok)
	_check("剧本 move_unit + remove_unit 生效（u7 已撤场且不占格）",
		scenario.unit_by_id(7).is_gone() and not scenario.grid.has_unit(7))
	_check("bgm 走端口发信号（%s）" % str(bgm_specs),
		bgm_specs.size() >= 1 and str((bgm_specs[0] as Dictionary).get("path", "")) == "res://assets/bgm/x.ogg")
	_check("bgm 默认 loop=true；数据写 loop:false 时信号带 loop=false（%s）" % str(bgm_specs),
		bgm_specs.size() >= 2 and bool((bgm_specs[0] as Dictionary).get("loop", false))
		and not bool((bgm_specs[1] as Dictionary).get("loop", true)))
	# AGENTS §8.2：跨系统事件用具名参数，不用「没有字段约定」的 Dictionary 打包
	var bgm_signals: Array = port.get_signal_list().filter(
		func(item: Dictionary) -> bool: return str(item.get("name", "")) == "bgm_requested")
	_check("bgm_requested 是具名参数（path, random_paths, loop）",
		bgm_signals.size() == 1 and (bgm_signals[0].get("args", []) as Array).size() == 3)
	_check("bgm 缺 path/random 被拒并留痕（Reject 有记录）", Reject.contains("bgm"))
	host.tick(0.1)
	host.tick(0.1)
	parent.queue_free()
	await process_frame

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
