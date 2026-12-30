extends SceneTree
## 用户 2026-12-31 bug 3 守卫：阿廖莎（固定 unit_id=103）入场时不能用错贴图（愚人众线列军的素材）。
## 根因（与 bug 1 同源）：悔棋/快照回滚只删 scenario.units 数组里的新单位，留下 _by_id / 视图等陈旧记录；
## 后续固定 id 的剧本单位入场时可能被旧单位记录/旧视图冒名（或直接「unit_id 重复」失败）→ 显示成线列军。
## 守卫：即使同 id 存在已阵亡的旧线列军记录+视图，阿廖莎入场必须彻底回收旧记录/旧视图，并用阿廖莎自己的配置与小人素材。

class TestHost extends Node2D:
	var pacing_enabled: bool = false
	var move_seconds: float = 0.05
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


func _run() -> void:
	print("=== 阿廖莎入场素材/身份不被陈旧同 id 线列军冒名（bug 3）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var s: BattleScenario = BattleScenario.from_dict({"id": "alyosha_identity", "grid_size": [12, 10], "seed": 5, "units": [
		{"unit_id": 1, "config": "vodyanitsa", "side": "PLAYER", "cell": [1, 1]},
		{"unit_id": 103, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [4, 5]},
	]}, balance, weapons)
	s.hediff_lookup = Callable(hediffs, "get_definition")
	_check("场景装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	var stale_unit: UnitState = s.unit_by_id(103)
	stale_unit.force_death()   # 已阵亡的旧线列军（留在棋盘格；_by_id/视图仍在）
	var session: BattleSession = s.make_session()
	var host: TestHost = TestHost.new()
	root.add_child(host)
	var layer: Node2D = Node2D.new()
	host.add_child(layer)
	var views_dict: Dictionary = {}
	var markers: Array[Node2D] = []
	var uviews: BattleUnitViews = BattleUnitViews.new()
	uviews.setup(host, layer, s.grid, s.make_pathfinder(), s, views_dict, markers, Color(0.35, 0.62, 0.95), Color(0.92, 0.42, 0.35))
	uviews.spawn_all(s)
	var old_view: UnitView = uviews.view_of(103)
	_check("前置：旧 u103 是线列军视图（pawn=%s）" % [
		"line_infantry" if old_view != null and old_view.pawn_layer_path("body").contains("fatui_line_infantry") else "other"],
		old_view != null and old_view.pawn_layer_path("body").contains("fatui_line_infantry"))
	var port: StoryActionPort = StoryActionPort.new()
	port.setup(s, session, s.grid)
	port.bind_views(uviews, null)
	var result: Dictionary = port.spawn_unit({"config": "alyosha", "side": "PLAYER", "unit_id": 103}, Vector2i(5, 5))
	_check("阿廖莎入场成功（%s）" % str(result), bool(result.get("ok", false)) and int(result.get("unit_id", -1)) == 103)
	await process_frame
	var alyosha: UnitState = s.unit_by_id(103)
	var id_count: int = 0
	for u: UnitState in s.units:
		if u.unit_id == 103:
			id_count += 1
	_check("装配记录只剩 1 个 u103 且是阿廖莎（count=%d / config=%s；旧记录已回收）" % [
		id_count, alyosha.config_id if alyosha != null else "null"],
		id_count == 1 and alyosha != null and alyosha.config_id == "alyosha")
	_check("棋盘位置 = (5,5)（%s）/ 主武器 = 阿廖莎的狙击枪（%s）" % [
		str(s.grid.get_cell_of(103)), str((s.main_weapon_of(103).definition.id if s.main_weapon_of(103) != null and s.main_weapon_of(103).definition != null else "null"))],
		s.grid.get_cell_of(103) == Vector2i(5, 5)
		and s.main_weapon_of(103) != null and s.main_weapon_of(103).definition != null
		and s.main_weapon_of(103).definition.id == "sniper_01")
	var view: UnitView = uviews.view_of(103)
	var body_path: String = view.pawn_layer_path("body") if view != null else ""
	_check("阿廖莎视图用阿廖莎配置的小人素材（body=%s；不是 fatui_line_infantry）" % body_path,
		view != null and view.unit == alyosha
		and body_path.contains("preset/bodies/naked_male")
		and not body_path.contains("fatui_line_infantry"))
	_check("旧线列军视图已释放（not is_instance_valid=%s）" % str(not is_instance_valid(old_view)),
		not is_instance_valid(old_view))
	var session_103: Array[UnitState] = []
	for su: UnitState in session.units:
		if su.unit_id == 103:
			session_103.append(su)
	_check("会话单位表里 u103 只有阿廖莎（%d 个 / config=%s）" % [
		session_103.size(), session_103[0].config_id if not session_103.is_empty() else "null"],
		session_103.size() == 1 and session_103[0] == alyosha)
	_check("TurnManager 的 u103 也是阿廖莎（%s）" % [
		session.turn_manager.get_unit(103).config_id if session.turn_manager.get_unit(103) != null else "null"],
		session.turn_manager.get_unit(103) == alyosha)

	# ② 视图层自身防御：views[id] 是另一单位的陈旧视图时，spawn_unit 必须换掉而不是 return
	var cfg_a: Dictionary = ConfigLoader.read_json("res://data/units/alyosha.json")
	var fresh: UnitState = UnitState.new()
	fresh.setup(1, UnitState.Side.PLAYER, cfg_a)
	var s_grid: GridState = GridState.new()
	s_grid.set_grid_size(Vector2i(8, 8))
	s_grid.place_unit(1, Vector2i(3, 3))
	var v2: Dictionary = {}
	var m2: Array[Node2D] = []
	var uv2: BattleUnitViews = BattleUnitViews.new()
	uv2.setup(host, layer, s_grid, null, s, v2, m2, Color.WHITE, Color.RED)
	var stale_cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_line_infantry.json")
	var stale_state: UnitState = UnitState.new()
	stale_state.setup(999, UnitState.Side.ENEMY, stale_cfg)
	var stale_view: UnitView = UnitView.new()
	stale_view.configure(stale_state, Color.RED)
	layer.add_child(stale_view)
	v2[1] = stale_view
	uv2.spawn_unit(fresh)
	var v_now: UnitView = v2.get(1, null) as UnitView
	_check("视图层防御：同 id 陈旧视图被替换为阿廖莎（body=%s）" % (v_now.pawn_layer_path("body") if v_now != null else "null"),
		v_now != null and v_now.unit == fresh
		and v_now.pawn_layer_path("body").contains("preset/bodies/naked_male")
		and not v_now.pawn_layer_path("body").contains("fatui_line_infantry"))
	host.queue_free()
	await process_frame
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
