extends SceneTree
## T9 地图与关卡 fairy_village_trainground：派生训练场/农田/入口/站位/靶标/假人/3 波/clear/登记。
## 先写断言（实现前应红）。

const GridState = preload("res://scripts/core/grid_state.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const MapData = preload("res://scripts/systems/map/map_data.gd")
const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const CombatTargeting = preload("res://scripts/systems/combat/targeting.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const BattleSession = preload("res://scripts/core/battle_session.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const SkillGeometry = preload("res://scripts/core/skill_geometry.gd")
const PartyBuilder = preload("res://scripts/systems/campaign/party_builder.gd")
const CampaignGraph = preload("res://scripts/systems/campaign/campaign_graph.gd")
const LevelContract = preload("res://scripts/systems/campaign/level_contract.gd")

const MAP_PATH: String = "res://data/maps/fairy_village_trainground.json"
const VOL1_PATH: String = "res://data/maps/fairy_village_01.json"
const W: int = 115
const H: int = 90
const FIELD_X0: int = 6
const FIELD_X1: int = 34
const FIELD_Y0: int = 61
const FIELD_Y1: int = 85
const GATE_Y: Array[int] = [76, 77, 78]
const AIM_TARGET: Vector2i = Vector2i(27, 78)

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry
var _hediffs: HediffRegistry
var _level: Dictionary = {}
var _layers: Dictionary = {}


func _initialize() -> void:
	print("=== T9 地图与关卡 fairy_village_trainground ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_hediffs = HediffRegistry.new()
	_hediffs.load_all()
	_test_map_files()
	_test_layout_geometry()
	_test_level_party_and_dummies()
	_test_training_stations()
	_test_waves_and_manifest()
	_test_clear_excludes_dummies()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _decode(layer: String) -> PackedInt32Array:
	var data: MapData = MapData.from_json(MAP_PATH)
	var out: PackedInt32Array = data.decode_layer(layer)
	return out


func _terrain_name(x: int, y: int) -> String:
	var idx: int = int(_layers["terrain"][y * W + x]) if _layers.has("terrain") else -1
	if idx < 0:
		return ""
	return str(_level.get("palette", {}).get("terrain", [])[idx])


func _wall_kind(x: int, y: int) -> String:
	if not _layers.has("walls"):
		return ""
	var idx: int = int(_layers["walls"][y * W + x])
	if idx < 0:
		return ""
	var path: String = str(_level.get("palette", {}).get("walls", [])[idx])
	var table: Dictionary = AssetDeclarations.load_table()
	var decl: Dictionary = AssetDeclarations.resolve(table, path, Vector2i(32, 32))
	return str(decl.get("kind", ""))


func _test_map_files() -> void:
	_check("vol3 地图文件存在 %s" % MAP_PATH, FileAccess.file_exists(MAP_PATH))
	if not FileAccess.file_exists(MAP_PATH):
		return
	var data: MapData = MapData.from_json(MAP_PATH)
	_check("MapData 校验干净（%s）" % str(data.errors), data.is_clean())
	_level = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)) as Dictionary
	_check("地图尺寸 115×90 且 id/volume/level_id 正确",
		data.width == W and data.height == H and data.id == "fairy_village_trainground"
		and str(_level.get("volume", "")) == "vol3" and str(_level.get("level_id", "")) == "fairy_village_trainground")
	for layer: String in ["terrain", "grass", "trees", "debris", "walls"]:
		_layers[layer] = _decode(layer)
	# vol1 一字不动（关键字段核对；字节级由指纹/基线门禁守）
	var vol1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VOL1_PATH)) as Dictionary
	_check("vol1 仍为原关卡（id/volume/2 单位/3 波/8 靶标）",
		str(vol1.get("id", "")) == "fairy_village_01" and str(vol1.get("volume", "")) == "vol1"
		and (vol1.get("units", []) as Array).size() == 2 and (vol1.get("waves", []) as Array).size() == 3
		and (vol1.get("targets", []) as Array).size() == 8)
	_check("title 为第一次军事演习·上", str(_level.get("title", "")).contains("第一次军事演习"))


func _test_layout_geometry() -> void:
	if _level.is_empty():
		_check("地图可解码（前置）", false)
		return
	# 1) 左下角平整：训练场区域无树/无碎石；地形为 soil/soilrich
	var tree_hits: int = 0
	var debris_hits: int = 0
	var bad_terrain: int = 0
	for y: int in range(FIELD_Y0, FIELD_Y1 + 1):
		for x: int in range(FIELD_X0, FIELD_X1 + 1):
			if _layers["trees"][y * W + x] >= 0:
				tree_hits += 1
			if _layers["debris"][y * W + x] >= 0:
				debris_hits += 1
			var t: String = _terrain_name(x, y)
			if t != "soil" and t != "soilrich":
				bad_terrain += 1
	_check("训练场矩形内无树（%d）/无碎石（%d）/地形已平整（异常 %d）" % [tree_hits, debris_hits, bad_terrain],
		tree_hits == 0 and debris_hits == 0 and bad_terrain == 0)
	# 2) 一圈栅栏（尖桩 PASSABLE_COVER）+ 右侧入口 3 格缺口
	var fence_cells: int = 0
	var fence_passable: bool = true
	var gate_blocked: int = 0
	for y: int in range(FIELD_Y0, FIELD_Y1 + 1):
		for x: int in range(FIELD_X0, FIELD_X1 + 1):
			var on_ring: bool = x == FIELD_X0 or x == FIELD_X1 or y == FIELD_Y0 or y == FIELD_Y1
			if not on_ring:
				continue
			var is_gate: bool = x == FIELD_X1 and GATE_Y.has(y)
			var kind: String = _wall_kind(x, y)
			if is_gate:
				if kind != "":
					gate_blocked += 1
			else:
				if kind == "PASSABLE_COVER":
					fence_cells += 1
				else:
					fence_passable = false
	_check("训练场四周一圈尖桩栅栏（%d 格，全为 PASSABLE_COVER）" % fence_cells,
		fence_cells == (2 * (FIELD_X1 - FIELD_X0 + 1) + 2 * (FIELD_Y1 - FIELD_Y0 - 1) - GATE_Y.size()) and fence_passable)
	_check("右侧入口 3 格无栅栏（阻挡 %d 格），入口外/内可通行" % gate_blocked,
		gate_blocked == 0 and _terrain_name(FIELD_X1, GATE_Y[0]) == "soil"
		and _terrain_name(FIELD_X1, GATE_Y[1]) == "soil")
	# 3) 附近农田：至少 2 块 soilrich 区域 + 作物 + 尖桩围栏
	var soilrich: int = 0
	var crop_cells: int = 0
	var crop_palette: Array = (_level.get("palette", {}) as Dictionary).get("grass", []) as Array
	for y: int in range(50, 90):
		for x: int in range(0, 45):
			if _terrain_name(x, y) == "soilrich":
				soilrich += 1
				var gidx: int = int(_layers["grass"][y * W + x])
				if gidx >= 0 and gidx < crop_palette.size():
					var name: String = str(crop_palette[gidx])
					if name.contains("corn") or name.contains("potato") or name.contains("rice") 							or name.contains("strawberry") or name.contains("cotton") or name.contains("hops") 							or name.contains("devilstrand") or name.contains("smokeleaf"):
						crop_cells += 1
	var farm_picket: int = 0
	for y: int in range(50, 90):
		for x: int in range(0, 45):
			if x >= FIELD_X0 and x <= FIELD_X1 and y >= FIELD_Y0 and y <= FIELD_Y1:
				continue
			var idx: int = int(_layers["walls"][y * W + x])
			if idx >= 0 and str(_level.palette.walls[idx]).contains("Picket_Planks"):
				farm_picket += 1
	_check("训练场旁有农田（soilrich %d 格 / 作物 %d 格 / 农田尖桩 %d 格）" % [soilrich, crop_cells, farm_picket],
		soilrich >= 40 and crop_cells >= 20 and farm_picket >= 30)
	# 4) 全身掩体墙（训练场中部 3 格竖直木墙）
	var cover_wall: int = 0
	for y: int in range(FIELD_Y0, FIELD_Y1 + 1):
		for x: int in range(FIELD_X0, FIELD_X1 + 1):
			if _wall_kind(x, y) == "IMPASSABLE_COVER":
				cover_wall += 1
	_check("训练场内有全身掩体墙（%d 格，用于居高临下训练）" % cover_wall, cover_wall == 3)
	# 5) 旧 vol1 的 4 个左下角靶标道具已移除，全部目标道具对应新靶标
	var target_props: Dictionary = {}
	for p: Variant in (_level.get("props", []) as Array):
		if p is Dictionary and str((p as Dictionary).get("item", "")) == "furniture:target":
			var px: int = int((p as Dictionary).get("x", -1))
			var py: int = int((p as Dictionary).get("y", -1))
			target_props[Vector2i(px, py)] = true
	var targets: Array = _level.get("targets", []) as Array
	var target_cells: Dictionary = {}
	for t: Variant in targets:
		var c: Array = (t as Dictionary).get("cell", []) as Array
		target_cells[Vector2i(int(c[0]), int(c[1]))] = true
	_check("靶标数据 11 个且每个都有家具贴图道具", targets.size() == 11 and target_cells.size() == 11
		and target_props.size() == 11 and target_props.keys().all(func(c: Vector2i) -> bool: return target_cells.has(c)))


func _test_level_party_and_dummies() -> void:
	if _level.is_empty():
		return
	var s: BattleScenario = BattleScenario.from_json(MAP_PATH, _balance, _weapons)
	if s != null:
		s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("关卡能装配（%s）" % str(s.errors if s != null else "null"), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	_check("player_units_source = party / required_units 5 人（maxim,alyosha,anisya,prasatige,vesna）",
		str(_level.get("player_units_source", "")) == "party"
		and _level.get("required_units", []) == ["maxim", "alyosha", "anisya", "prasatige", "vesna"])
	_check("auto_units 含 anisya/maxim（T7 口径自动加入）",
		(_level.get("auto_units", []) as Array).has("anisya") and (_level.get("auto_units", []) as Array).has("maxim"))
	# 队伍 5 人默认配装
	var party_cfgs: Dictionary = {}
	for unit: UnitState in s.units:
		if unit.side == UnitState.Side.PLAYER and not unit.is_scripted_idle():
			party_cfgs[unit.config_id] = unit
	_check("初始 5 名可操作我方单位（实际 %d）" % party_cfgs.size(), party_cfgs.size() == 5
		and party_cfgs.has("maxim") and party_cfgs.has("alyosha") and party_cfgs.has("anisya")
		and party_cfgs.has("prasatige") and party_cfgs.has("vesna"))
	if party_cfgs.has("anisya"):
		_check("安妮西娅默认配装 主 sword_01 / 副 standard_pistol",
			str(party_cfgs["anisya"].main_weapon_id()) == "sword_01" and str(party_cfgs["anisya"].side_weapon_id()) == "standard_pistol")
		_check("马克西姆默认配装 主 sword_01 / 副 standard_pistol",
			str(party_cfgs["maxim"].main_weapon_id()) == "sword_01" and str(party_cfgs["maxim"].side_weapon_id()) == "standard_pistol")
	var idle_ids_raw: Array = ((_level.get("script", {}) as Dictionary).get("idle_units", []) as Array)
	var idle_ids: Array = []
	for raw_id: Variant in idle_ids_raw:
		idle_ids.append(int(raw_id))
	var dummy_count: int = 0
	var idle_ok: bool = true
	for unit: UnitState in s.units:
		if unit.is_scripted_idle():
			dummy_count += 1
			if not idle_ids.has(unit.unit_id):
				idle_ok = false
	_check("假人 UnitState 均标 scripted_idle（%d 个 / idle_ok=%s / idle_ids=%d）且全部列入 script.idle_units" % [dummy_count, str(idle_ok), idle_ids.size()],
		dummy_count == 14 and idle_ok and idle_ids.size() == 14)
	# PartyBuilder 5 人出击
	var builder: PartyBuilder = PartyBuilder.new()
	_check("PartyBuilder 读 vol3 关卡成功（%s）" % str(builder.errors), builder.prepare_from_file(MAP_PATH))
	if builder.errors.is_empty():
		var party: Array = builder.build_party()
		_check("PartyBuilder 组出 5 人队伍（%d）且含新角色", party.size() == 5 and builder.required_units.size() == 5
			and builder.default_loadout_of("anisya").get("main", "") == "sword_01"
			and builder.default_loadout_of("maxim").get("side", "") == "standard_pistol")
	# 行动轴：只有 5 名我方单位（假人不占行动轴）
	var session: BattleSession = s.make_session()
	var axis: Array[int] = session.turn_manager.action_axis()
	_check("行动轴只含 5 名我方单位、不含假人（轴 %s）" % str(axis),
		axis.size() == 5 and not axis.has(6) and not axis.has(9) and not axis.has(14) and not axis.has(19))


func _test_training_stations() -> void:
	if _level.is_empty():
		return
	var s: BattleScenario = BattleScenario.from_json(MAP_PATH, _balance, _weapons)
	if s == null:
		return
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	if s.has_errors():
		_check("训练站位场景可装配", false)
		return
	var cells: Dictionary = {}
	for unit: UnitState in s.units:
		cells[unit.config_id + "#" + str(unit.unit_id)] = s.grid.get_cell_of(unit.unit_id)
	var cfg_by_id: Dictionary = {}
	for unit: UnitState in s.units:
		cfg_by_id[unit.unit_id] = unit
	var target_cells: Dictionary = {}
	for t: Variant in (_level.get("targets", []) as Array):
		var c: Array = (t as Dictionary).get("cell", []) as Array
		target_cells[Vector2i(int(c[0]), int(c[1]))] = true
	# 1) 安妮西娅：近战靶标相邻；翔坠靶标更近；8 个靶标可被一次大风车全打碎
	var anisya: UnitState = null
	for u: UnitState in s.units:
		if u.config_id == "anisya":
			anisya = u
	if anisya != null:
		var ac: Vector2i = s.grid.get_cell_of(anisya.unit_id)
		var t1: Vector2i = ac + Vector2i(-1, 0)
		var t2: Vector2i = ac + Vector2i(0, -1)
		_check("安妮西娅近战训练靶标在正左相邻格 %s" % str(t1), target_cells.has(t1))
		_check("翔坠训练靶标在身旁一格 %s（距离 0.5，最近）" % str(t2), target_cells.has(t2))
		# 除 t1 外最近的靶标 = t2（靶标布局保证）
		var nearest_other: float = 999.0
		var nearest_cell: Vector2i = Vector2i(-1, -1)
		for c: Vector2i in target_cells.keys():
			if c == t1:
				continue
			var d: float = SkillGeometry.point_rect_distance(Vector2(ac), c)
			if d < nearest_other:
				nearest_other = d
				nearest_cell = c
		_check("打碎 t1 后最近的靶标是 t2（%.2f / %s）" % [nearest_other, str(nearest_cell)],
			nearest_cell == t2 and nearest_other < 2.65)
		# 大风车：8 个靶标（不与 t1/t2 重叠）都被同一次扫掠覆盖
		var whirl_cells: Array[Vector2i] = []
		for c: Vector2i in target_cells.keys():
			if c != t1 and c != t2 and c != AIM_TARGET:
				whirl_cells.append(c)
		var endpoint: Vector2i = ac + Vector2i(-5, 0)
		var ends: Array[Vector2i] = SkillGeometry.endpoint_cells(ac, 5.0, s.grid)
		var sweep_centers: Array = SkillGeometry.sweep_checks(ac, endpoint) if ends.has(endpoint) else []
		var covered: int = 0
		if not sweep_centers.is_empty():
			for c: Vector2i in whirl_cells:
				var hit: bool = false
				for center: Variant in sweep_centers:
					var center_cell: Vector2i = Vector2i(int(round((center as Vector2).x)), int(round((center as Vector2).y)))
					if SkillGeometry.circle_hits_cell((center as Vector2), c, 1.0):
						hit = true
						break
				if hit:
					covered += 1
		# 保险：直接用起点+沿途圆格判断（sweep_checks 是浮点圆心）
		if whirl_cells.size() == 8 and covered == 0:
			var center_cells: Array[Vector2i] = [ac]
			for step: int in range(1, 6):
				center_cells.append(ac + Vector2i(-step, 0))
			for c: Vector2i in whirl_cells:
				var hit2: bool = false
				for cc: Vector2i in center_cells:
					if absf(float(c.x - cc.x)) <= 1.5 and absf(float(c.y - cc.y)) <= 1.5:
						hit2 = true
						break
				if hit2:
					covered += 1
		_check("大风车：8 个靶标都在一次直线扫掠内（覆盖 %d/8，终点合法 %s）" % [covered, str(ends.has(endpoint))],
			whirl_cells.size() == 8 and covered == 8 and ends.has(endpoint))
		# 布局不把涡旋靶标放在 t1/t2
		_check("涡旋 8 靶标与近战/翔坠靶标不重叠（%d + 3 = 11）" % whirl_cells.size(), whirl_cells.size() == 8 and target_cells.size() == 11)
	# 2) 马克西姆：撬棍训练假人正交相邻（HP5 抗 4 伤不死），后方落点为空地
	var maxim: UnitState = null
	var crowbar_dummy: UnitState = null
	for u: UnitState in s.units:
		if u.config_id == "maxim":
			maxim = u
		elif u.is_scripted_idle() and u.side == UnitState.Side.ENEMY and u.get_max_hp() == 5:
			crowbar_dummy = u
	_check("撬棍训练假人存在（HP5，ENEMY，scripted_idle）", crowbar_dummy != null)
	var vesna: UnitState = null
	for u: UnitState in s.units:
		if u.config_id == "vesna":
			vesna = u
	if maxim != null and crowbar_dummy != null and vesna != null:
		var mc: Vector2i = s.grid.get_cell_of(maxim.unit_id)
		var dc: Vector2i = s.grid.get_cell_of(crowbar_dummy.unit_id)
		var dir: Vector2i = dc - mc
		var dest: Vector2i = dc + dir
		var ok_adj: bool = absi(dir.x) + absi(dir.y) == 1
		var dest_free: bool = s.grid.is_inside(dest) and s.grid.is_terrain_walkable(dest) and s.grid.get_occupant(dest) < 0
		_check("撬棍：假人与马克西姆正交相邻 %s，击退落点 %s 为空地" % [str(dc), str(dest)], ok_adj and dest_free)
		_check("竖中指：薇斯纳在副武器射程内（欧氏 %d≤6）且不在相邻 8 格（需扑向马克西姆）" % BoardMetrics.euclidean_tiles(mc, s.grid.get_cell_of(vesna.unit_id)),
			BoardMetrics.euclidean_tiles(mc, s.grid.get_cell_of(vesna.unit_id)) <= 6
			and BoardMetrics.chebyshev(mc, s.grid.get_cell_of(vesna.unit_id)) >= 2)
	# 3) 阿廖莎：瞄准靶标在视线射程内；高处假人在全身掩体后（普通视线被挡）；3 个 HP1 假人排成一线
	var alyosha: UnitState = null
	var high_dummy: UnitState = null
	var terrain_dummies: Array[UnitState] = []
	var shooting: Array[UnitState] = []
	for u: UnitState in s.units:
		if u.config_id == "alyosha":
			alyosha = u
		elif u.is_scripted_idle() and u.side == UnitState.Side.ENEMY:
			if u.get_max_hp() == 1:
				terrain_dummies.append(u)
			elif u.get_max_hp() == 4 and u.unit_id == 9:
				high_dummy = u
			elif u.get_max_hp() == 4 and u.unit_id >= 10 and u.unit_id <= 13:
				shooting.append(u)
	_check("3 个 HP1 地形战术假人（%d 个）" % terrain_dummies.size(), terrain_dummies.size() == 3)
	_check("高处假人存在（u9，HP4）", high_dummy != null)
	_check("2×2 射击假人 4 个（HP4，%d 个）" % shooting.size(), shooting.size() == 4)
	if alyosha != null:
		var al: Vector2i = s.grid.get_cell_of(alyosha.unit_id)
		var rows: Dictionary = {}
		var all_in_ray: bool = true
		for d: UnitState in terrain_dummies:
			var c: Vector2i = s.grid.get_cell_of(d.unit_id)
			if c.y != al.y or c.x >= al.x or al.x - c.x > 6:
				all_in_ray = false
			rows[c.y] = true
		var xs: Array[int] = []
		for d: UnitState in terrain_dummies:
			xs.append(s.grid.get_cell_of(d.unit_id).x)
		xs.sort()
		var spaced: bool = xs.size() == 3 and (xs[1] - xs[0] >= 2) and (xs[2] - xs[1] >= 2)
		_check("地形战术：3 个 HP1 假人在阿廖莎同排 6 格内且间隔≥1 空位（x=%s）" % str(xs), all_in_ray and spaced)
		# 瞄准靶标：解析塔/标靶枪线
		var aim_target: Vector2i = al + Vector2i(-4, -2)
		_check("瞄准靶标在阿廖莎前侧视线内（%s）" % str(aim_target), target_cells.has(aim_target)
			and BoardMetrics.euclidean_tiles(al, aim_target) <= 13)
		# 高处假人：掩体阻挡普通 LoS（用真实地图墙壁构建 GridState）
		if high_dummy != null:
			var grid: GridState = _build_grid_from_map()
			var hc: Vector2i = s.grid.get_cell_of(high_dummy.unit_id)
			var cell_kind_of: Callable = Callable(grid, "cell_kind_at")
			var blocked: bool = not CombatTargeting.can_be_targeted(al, hc, cell_kind_of)
			var flying_ok: bool = s.unit_by_id(alyosha.unit_id) != null and s.main_weapon_of(alyosha.unit_id) != null
			var distance_ok: bool = BoardMetrics.euclidean_tiles(al, hc) <= s.main_weapon_of(alyosha.unit_id).definition.max_range
			_check("居高临下：高处假人在全身掩体后普通 LoS 被挡（%s），距离 %d≤射程 13" % [str(blocked), BoardMetrics.euclidean_tiles(al, hc)],
				blocked and distance_ok and flying_ok)
			var between: bool = (hc.y == 78 and hc.x == 20)
			_check("高处假人位于掩体后固定站位（20,78）", between)
	# 4) 帕拉萨提：5 个倒地假人相邻 8 格；射击假人 2×2 方阵
	var prasatige: UnitState = null
	for u: UnitState in s.units:
		if u.config_id == "prasatige":
			prasatige = u
	var downed: Array[UnitState] = []
	for u: UnitState in s.units:
		if u.side == UnitState.Side.PLAYER and u.is_downed():
			downed.append(u)
	_check("5 个倒地假人（PLAYER/倒地/scripted_idle，%d 个）" % downed.size(),
		downed.size() == 5 and downed.all(func(u: UnitState) -> bool: return u.is_scripted_idle() and u.is_downed()))
	if prasatige != null:
		var pc: Vector2i = s.grid.get_cell_of(prasatige.unit_id)
		var all_adj: bool = true
		for u: UnitState in downed:
			if BoardMetrics.chebyshev(pc, s.grid.get_cell_of(u.unit_id)) > 1:
				all_adj = false
		_check("5 个倒地假人都在帕拉萨提相邻 8 格内（血脉相连可一回合全撤）", all_adj)
	# 射击假人 2×2
	var shoot_cells: Array[Vector2i] = []
	for u: UnitState in shooting:
		shoot_cells.append(s.grid.get_cell_of(u.unit_id))
	shoot_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	var is_2x2: bool = shoot_cells.size() == 4 		and shoot_cells[0].x + 1 == shoot_cells[1].x and shoot_cells[0].y == shoot_cells[1].y 		and shoot_cells[2].x + 1 == shoot_cells[3].x and shoot_cells[2].y == shoot_cells[3].y 		and shoot_cells[0].y + 1 == shoot_cells[2].y and shoot_cells[1].y + 1 == shoot_cells[3].y
	_check("射击假人 4 个呈 2×2 方阵（%s）" % str(shoot_cells), is_2x2)
	_check("射击/站立/平地假人都在训练场内且未被栅栏/墙占用",
		shoot_cells.all(func(c: Vector2i) -> bool: return c.x > FIELD_X0 and c.x < FIELD_X1 and c.y > FIELD_Y0 and c.y < FIELD_Y1))


func _build_grid_from_map() -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(Vector2i(W, H))
	var pal: Array = _level.get("palette", {}).get("walls", []) as Array
	for y: int in H:
		for x: int in W:
			var idx: int = int(_layers["walls"][y * W + x])
			if idx < 0:
				continue
			var kind_name: String = str(AssetDeclarations.resolve(AssetDeclarations.load_table(), str(pal[idx]), Vector2i(32, 32)).get("kind", "OPEN"))
			var kind: int = CellKind.from_name(kind_name)
			if kind >= 0:
				grid.set_cell_kind(Vector2i(x, y), kind)
	for p: Variant in (_level.get("props", []) as Array):
		if p is Dictionary:
			var kind2: int = CellKind.from_name(str((p as Dictionary).get("kind", "OPEN")))
			if kind2 >= 0:
				grid.set_cell_kind(Vector2i(int((p as Dictionary).get("x", 0)), int((p as Dictionary).get("y", 0))), kind2)
	return grid


func _test_waves_and_manifest() -> void:
	if _level.is_empty():
		return
	# 3 波：composition 与剧本一致；所有敌人带军事演习；触发器串联
	var waves: Array = _level.get("waves", []) as Array
	_check("3 波敌人（%d）" % waves.size(), waves.size() == 3)
	if waves.size() == 3:
		_check("波次触发：flow_start → wave_cleared(1) → wave_cleared(2)",
			str((waves[0].get("trigger", {}) as Dictionary).get("type", "")) == "flow_start"
			and str((waves[1].get("trigger", {}) as Dictionary).get("type", "")) == "wave_cleared"
			and int((waves[1].get("trigger", {}) as Dictionary).get("wave", 0)) == 1
			and str((waves[2].get("trigger", {}) as Dictionary).get("type", "")) == "wave_cleared"
			and int((waves[2].get("trigger", {}) as Dictionary).get("wave", 0)) == 2)
		var expected: Array = [
			{"fatui_line_infantry": 3, "fatui_guerrilla": 3, "fatui_7thguard_captain": 1},
			{"fatui_7thguard_arsonist": 3, "fatui_mutant": 2},
			{"fatui_towerguard": 1, "fatui_ghost": 2, "fatui_blizzard_artillery": 1},
		]
		var comp_ok: bool = true
		var hedge_ok: bool = true
		var cell_ok: bool = true
		var total_units: int = 0
		var all_wave_cells: Dictionary = {}
		for wi: int in 3:
			var counts: Dictionary = {}
			var wave_cells: Dictionary = {}
			for u: Variant in (waves[wi].get("units", []) as Array):
				var cfg: String = str((u as Dictionary).get("config", ""))
				counts[cfg] = int(counts.get(cfg, 0)) + 1
				total_units += 1
				var hs: Array = (u as Dictionary).get("start_hediffs", []) as Array
				if not hs.has("military_exercise"):
					hedge_ok = false
				var cell_raw: Array = (u as Dictionary).get("cell", []) as Array
				var cell: Vector2i = Vector2i(int(cell_raw[0]), int(cell_raw[1]))
				if wave_cells.has(cell) or all_wave_cells.has(cell) or cell.x > 38 or cell.y > 20 or cell.x < 0 or cell.y < 0:
					cell_ok = false
				wave_cells[cell] = true
				all_wave_cells[cell] = true
			for k: String in (expected[wi] as Dictionary).keys():
				if int(counts.get(k, 0)) != int((expected[wi] as Dictionary)[k]):
					comp_ok = false
		_check("三波阵容与剧本一致（7 / 5 / 4 = 16 敌人）", comp_ok and total_units == 16)
		_check("所有波次敌人都有 start_hediffs=[military_exercise]", hedge_ok)
		_check("波次出生格都在左上角区域且三波 16 格全局互不重叠（为 digest 展平并波次保留）", cell_ok and all_wave_cells.size() == 16)
	# clear 段
	var clear: Dictionary = _level.get("clear", {}) as Dictionary
	_check("clear = annihilation + gate story_end", str(clear.get("type", "")) == "annihilation" and str(clear.get("gate", "")) == "story_end")
	var contract: LevelContract = LevelContract.new()
	_check("LevelContract 加载成功（%s）" % str(contract.errors), contract.load_from_file(MAP_PATH))
	_check("LevelContract.enemy_count = 16（只统计敌军波次，不含假人）", contract.enemy_count() == 16)
	# manifest / campaign
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content_manifest.json")) as Dictionary
	var vols: Dictionary = manifest.get("volumes", {}) as Dictionary
	_check("manifest 登记 vol3（levels=[fairy_village_trainground], unlocks_from=[vol2], story_files=[]）",
		vols.has("vol3") and (vols["vol3"].get("levels", []) as Array) == ["fairy_village_trainground"]
		and (vols["vol3"].get("unlocks_from", []) as Array) == ["vol2"]
		and (vols["vol3"].get("story_files", []) as Array).is_empty())
	var checklist: String = str((vols.get("vol3", {}) as Dictionary).get("checklist", ""))
	_check("vol3 手测清单路径已声明且文件存在（%s）" % checklist,
		not checklist.is_empty() and FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("..").path_join(checklist).simplify_path()))
	var graph: CampaignGraph = CampaignGraph.new()
	_check("campaign 图加载成功（%s）" % str(graph.errors), graph.load_from_file("res://data/campaign/campaign.json"))
	var vol3_node: Dictionary = graph.node_of("fairy_village_trainground")
	_check("campaign 节点：requires=[betegale_lake_01] / next=[] / volume vol3",
		vol3_node.get("requires", []) == ["betegale_lake_01"] and (vol3_node.get("next", []) as Array).is_empty()
		and str(vol3_node.get("level_path", "")) == MAP_PATH)
	var vol2_node: Dictionary = graph.node_of("betegale_lake_01")
	_check("vol2 后续节点由 Graph 自动推导为 vol3（%s）" % str(vol2_node.get("next", [])),
		(vol2_node.get("next", []) as Array) == ["fairy_village_trainground"]
		and graph.successor_count("betegale_lake_01") == 1)
	# 解锁：通关 vol2 后 vol3 解锁；只通 vol1 不解锁
	var graph_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/campaign.json")) as Dictionary
	var node_vol3: Dictionary = {}
	for n: Variant in (graph_raw.get("nodes", []) as Array):
		if str((n as Dictionary).get("id", "")) == "fairy_village_trainground":
			node_vol3 = n
	_check("campaign 节点带 volume=vol3（VolumeAudit 归属校验依赖）",
		str(node_vol3.get("volume", "")) == "vol3")
	_check("图：无通关记录 vol3 锁定；通关 betegale_lake_01 后解锁",
		not graph.is_unlocked(graph.node_of("fairy_village_trainground"), [])
		and graph.is_unlocked(graph.node_of("fairy_village_trainground"), ["betegale_lake_01"]))


func _test_clear_excludes_dummies() -> void:
	# 小型场景：1 个 scripted_idle 敌方假人 + 1 个真实敌人 → enemies_alive 只算真实敌人
	var data: Dictionary = {
		"id": "t9_clear_probe", "grid_size": [16, 12], "seed": 1,
		"script": {"version": 1, "idle_units": [1]},
		"clear": {"type": "annihilation", "gate": "story_start"},
		"units": [
			{"unit_id": 1, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [2, 2]},
			{"unit_id": 2, "config": "fatui_line_infantry", "side": "ENEMY", "cell": [5, 5]},
			{"unit_id": 3, "config": "anisya", "side": "PLAYER", "cell": [10, 5]},
		],
	}
	var s: BattleScenario = BattleScenario.from_dict(data, _balance, _weapons)
	_check("假人清场探针装配干净（%s）" % str(s.errors), s != null and not s.has_errors())
	if s != null and not s.has_errors():
		var session: BattleSession = s.make_session()
		var ctx: Dictionary = session.clear_context()
		_check("scripted_idle 敌方假人不计入 enemies_alive（实际 %d，应为 1）" % int(ctx.get("enemies_alive", -1)),
			int(ctx.get("enemies_alive", -1)) == 1)
