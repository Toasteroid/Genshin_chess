extends SceneTree
## 用户 2026-12-30 bug 9 守卫（真实 BattleScene 路径）：
## 薇斯纳 Alter【翔风剑】固定循环第 1 手施放 → 棋盘预警（红格 + 箭头，且只有一个 5040 格剑带区）
## → 下个自己回合开始落弹 → BattleFxDirector line_sweep 建出灵剑节点（横/纵若干条），不出现 lines_fail。
## 旧代码：AreaStrikeCastAction 同时走显式形状与 centers+radius 两段 → 多登记一个 aim 周围 5 格落弹区，
## 落弹多出一条推不出行列的 AREA_STRIKE（lines_fail 警告 + 二次伤害）。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const FIXTURE: String = "res://tests/fixtures/wind_sword_scene_level.json"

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


func _wait(ms: int) -> void:
	var t: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < ms:
		await process_frame


func _run() -> void:
	print("=== 翔风剑：真实场景预警 + 灵剑落弹（bug 9）===")
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = FIXTURE
	battle.map_path = FIXTURE
	battle.pacing_enabled = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	battle.enemy_aim_seconds = 0.0
	root.add_child(battle)
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and battle.scenario == null:
		await process_frame
	_check("真实场景装配干净（%s）" % str(battle.scenario.errors if battle.scenario != null else "null"),
		battle.scenario != null and battle.session != null and not battle.scenario.has_errors())
	if battle.scenario == null:
		_finish()
		return
	var boss: UnitState = battle.scenario.unit_by_id(101)
	_check("BOSS 薇斯纳 Alter（u101）带 4 项行动循环", boss != null and boss.action_cycle.size() == 4)
	var saw_pending: bool = false
	while Time.get_ticks_msec() - t0 < 8000:
		await process_frame
		if boss != null and boss.has_area_strike():
			saw_pending = true
			break
	_check("BOSS 第 1 手施放【翔风剑】登记落弹（pending=%s）" % str(saw_pending), saw_pending)
	if not saw_pending:
		_finish()
		return
	# 等 2 帧让 AreaWarningLayer._process 刷新
	for i: int in 2:
		await process_frame
	var zones: Array = boss.area_strikes()
	var zone_sizes: Array = zones.map(func(z): return ((z as Dictionary).get("cells", []) as Array).size())
	var aw = battle.area_warning
	var styles: Array = aw.zone_styles()
	_check("只登记 1 个落弹区（剑带，>1000 格；旧代码 2 个含 5 格 aim 区）：%s" % str(zone_sizes),
		zones.size() == 1 and zone_sizes.size() == 1 and int(zone_sizes[0]) > 1000)
	_check("预警层亮起且格数一致（showing=%s cells=%d）" % [
		str(aw.is_showing()), aw.warning_cells().size()],
		aw.is_showing() and aw.warning_cells().size() == int(zone_sizes[0]))
	_check("预警样式 = 红色 layer + 箭头（%s）" % str(styles),
		styles.size() == 1 and str((styles[0] as Dictionary).get("tint", "")) == "red"
		and bool((styles[0] as Dictionary).get("arrows", false)))
	# 推进回合让剑落弹（玩家回合结束 → BOSS 下个回合开始触发 AreaStrikeAction）
	var landed: bool = false
	while Time.get_ticks_msec() - t0 < 15000 and not landed:
		await process_frame
		if not boss.has_area_strike():
			landed = true
			break
		if battle.session.is_over():
			break
		if battle.session.state() == BattleSession.State.WAITING_INPUT:
			var cu: UnitState = battle.session.current_unit()
			if cu != null and cu.side == UnitState.Side.PLAYER:
				battle.session.end_turn()
				await battle._advance_until_player_turn()
	_check("下个自己回合开始落弹（pending 已清空，landed=%s）" % str(landed), landed)
	var layer = battle.effect_layer
	var line_nodes: int = 0
	if layer != null:
		for c in layer.get_children():
			if c.has_meta("fx_kind") and str(c.get_meta("fx_kind")) == "line_sweep":
				line_nodes += 1
	var fx_ok: bool = false
	var fx_fail_logged: bool = false
	for entry: String in battle.presentation_log:
		if entry.begins_with("fx_event:line_sweep:vesna_alter_wind_sword_area:"):
			fx_ok = true
	_check("落弹建出横/纵灵剑节点（line_sweep=%d 条；预期 > 0）" % line_nodes, line_nodes > 0)
	_check("表现日志记录 fx_event:line_sweep（fx_ok=%s）" % str(fx_ok), fx_ok)
	var warned: Dictionary = {}
	if battle.fx_director != null:
		var raw_warned: Variant = battle.fx_director.get("_warned")
		if raw_warned is Dictionary:
			warned = raw_warned as Dictionary
	for key: Variant in warned.keys():
		if str(key).contains("vesna_alter_wind_sword_area"):
			fx_fail_logged = true
	_check("没有针对翔风剑特效的 lines_fail / lines_empty 警告（旧代码多出的 5 格落弹触发 lines_fail）", not fx_fail_logged)
	battle.queue_free()
	for i: int in 2:
		await process_frame
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
