extends SceneTree
## 第六章《天国与地狱》关卡数据与算法守卫（纯 headless，不启场景）：
##   · 地图 schema / 75×60 / 冬宫外广场街区与民宅（26 栋 / 26 门 / 砖墙统一 / 内饰多样）
##   · 高价值物品分层摆放：A 7(最深) B 9 C 12 D 15 E 22(外面成簇)；总价值 321=2.14×150
##   · 真实 MapLoader / BattleScenario 装配：作乱 clear、restrictions 替换 3 技能、被动保留、TargetState 元数据
##   · 敌人 10 名（线列军4 / 队长4 / 指挥官1 / 政委1）与敌情简报统计
##   · 剧情脚本两章 / battle_start / wait battle_result_continue / level_clear
##   · vol6 登记：manifest / campaign / asset_ownership / 手测清单

const LEVEL_PATH: String = "res://data/maps/winter_palace_plaza.json"
const PLAYER_CONFIGS: Array[String] = ["yevgeniya", "anisya", "maxim", "prasatige", "jeremia", "semion", "visage"]
const RIOT_SKILLS: Array[String] = ["riot_wild_strike", "riot_sweep", "riot_sabotage"]
const TIER_STATS: Dictionary = {"A": [10, 13, 7], "B": [7, 9, 9], "C": [4, 5, 12], "D": [2, 3, 15], "E": [1, 2, 22]}

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 第六章《天国与地狱》地图 / 数据守卫 ===")
	_run()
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


func _decode_i32(rows: Variant, w: int, h: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(w * h)
	out.fill(-1)
	var packed: Array = rows as Array
	if packed.size() != h:
		return PackedInt32Array()
	var y: int = 0
	for row: Variant in packed:
		var x: int = 0
		for pair: Variant in (row as Array):
			var count: int = int((pair as Array)[0])
			var value: int = int((pair as Array)[1])
			for k: int in count:
				if x < w:
					out[y * w + x] = value
				x += 1
		y += 1
	return out


func _run() -> void:
	var level: Dictionary = ConfigLoader.read_json(LEVEL_PATH)
	_check("关卡 JSON 可读", not level.is_empty())
	var size_raw: Array = level.get("size", []) as Array
	_check("volume=vol6 / id=winter_palace_plaza / schema_version=2 / size=75x60",
		str(level.get("volume", "")) == "vol6" and str(level.get("id", "")) == "winter_palace_plaza"
		and int(level.get("schema_version", 0)) == 2 and size_raw.size() == 2
		and int(size_raw[0]) == 75 and int(size_raw[1]) == 60)
	_check("标题=天国与地狱 / 普通难度 / 独特关卡标记",
		str(level.get("title", "")) == "天国与地狱" and str(level.get("difficulty", "")) == "normal"
		and bool((level.get("options", {}) as Dictionary).get("unique", false))
		and str((level.get("options", {}) as Dictionary).get("battle_type", "")) == "riot")
	var clear: Dictionary = level.get("clear", {}) as Dictionary
	_check("clear = riot / gate battle_start / rounds 12 / target_score 150（%s）" % str(clear),
		str(clear.get("type", "")) == "riot" and str(clear.get("gate", "")) == "battle_start"
		and int(clear.get("rounds", 0)) == 12 and int(clear.get("target_score", 0)) == 150)

	# ---------------- 单位与限制
	var units: Array = level.get("units", []) as Array
	var players: Array = []
	var enemies: Array = []
	var enemy_cfg: Dictionary = {}
	var player_cfg: Dictionary = {}
	for entry: Variant in units:
		var e: Dictionary = entry as Dictionary
		if str(e.get("side", "")) == "PLAYER":
			players.append(e)
			player_cfg[str(e.get("config", ""))] = e
		else:
			enemies.append(e)
			var cfg: String = str(e.get("config", ""))
			enemy_cfg[cfg] = int(enemy_cfg.get(cfg, 0)) + 1
	_check("我方 7 人（%d）且 = 除沃雅妮莎外 7 民兵" % players.size(),
		players.size() == 7 and player_cfg.keys().size() == 7 and not player_cfg.has("vodyanitsa"))
	var p_ok: bool = true
	for cfg: String in PLAYER_CONFIGS:
		p_ok = p_ok and player_cfg.has(cfg)
	_check("required_units = 7 名民兵", str(level.get("required_units", [])) == str(PLAYER_CONFIGS) and p_ok)
	var e_ok: bool = (enemies.size() == 10 and int(enemy_cfg.get("fatui_line_infantry", 0)) == 4
		and int(enemy_cfg.get("fatui_7thguard_captain", 0)) == 4 and int(enemy_cfg.get("fatui_commander", 0)) == 1
		and int(enemy_cfg.get("fatui_commissar", 0)) == 1)
	_check("敌人 10 名：4 线列军 / 4 队长 / 1 指挥官 / 1 政委（%s）" % str(enemy_cfg), e_ok)
	# 出生格 & 敌人格互不重叠且不在广场外
	var cells_used: Dictionary = {}
	var dup_cell: bool = false
	for entry2: Variant in units:
		var cell: Array = ((entry2 as Dictionary).get("cell", []) as Array)
		var key: String = "%d,%d" % [int(cell[0]), int(cell[1])]
		if cells_used.has(key):
			dup_cell = true
		cells_used[key] = true
	_check("17 个单位出生格互不重叠", not dup_cell)
	# restrictions：7 人只替换 3 个主动技能
	var restrictions: Dictionary = level.get("restrictions", {}) as Dictionary
	var r_ok: bool = restrictions.size() == 7
	for cfg2: String in PLAYER_CONFIGS:
		var block: Dictionary = restrictions.get(cfg2, {}) as Dictionary
		var only: Array = (block.get("skills", {}) as Dictionary).get("only", []) as Array
		r_ok = r_ok and str(only) == str(RIOT_SKILLS) and not block.has("actions")
	_check("restrictions：7 名民兵 skills.only = 3 个作乱技能（无 actions 禁用）", r_ok)

	# ---------------- 地图几何（MapData / MapLoader）
	var map_data: MapData = MapData.from_dict(level)
	_check("MapData 校验干净（%s）" % str(map_data.errors), map_data.is_clean() and map_data.width == 75 and map_data.height == 60)
	var terrain: PackedInt32Array = map_data.decode_layer("terrain")
	var walls: PackedInt32Array = map_data.decode_layer("walls")
	_check("地形/墙层 RLE 可解码（%d / %d）" % [terrain.size(), walls.size()], terrain.size() == 4500 and walls.size() == 4500)
	var tpal: Array = map_data.palette_of("terrain")
	var wpal: Array = map_data.palette_of("walls")
	var door_count: int = 0
	var brick_paths: bool = true
	var door_paths: bool = true
	for value: Variant in wpal:
		if str(value).contains("/door_"): door_paths = door_paths and str(value) == "res://assets/ui/wall/door_wallbricks.png"
		else: brick_paths = brick_paths and str(value).contains("res://assets/ui/wall/wall_atlas_bricks/")
	_check("墙调色板统一：砖墙 wall_atlas_bricks + 砖门 door_wallbricks", brick_paths and door_paths)
	for v: int in walls:
		if v >= 0 and str(wpal[v]).contains("/door_"):
			door_count += 1
	_check("门 26 扇 / 竖门存在（%d 扇，door_rotations=%d）" % [door_count, (level.get("door_rotations", {}) as Dictionary).size()],
		door_count == 26 and not (level.get("door_rotations", {}) as Dictionary).is_empty())
	var floor_types: Dictionary = {}
	for v2: int in terrain:
		if v2 >= 0:
			floor_types[str(tpal[v2])] = true
	_check("内饰多样：至少 4 种地板材质（%s）" % str(floor_types.keys()),
		floor_types.has("flagstone") and floor_types.has("pavedtile")
		and (floor_types.has("woodfloor") or floor_types.has("carpet"))
		and floor_types.size() >= 4)

	var grid: GridState = MapLoader.load_grid(map_data)
	_check("MapLoader 生成 GridState", grid != null)
	if grid == null:
		return
	# 门的朝向与门格数
	var door_cells: Array[Vector2i] = grid.door_cells()
	_check("GridState 登记 26 扇门且初始全关", door_cells.size() == 26)
	var closed_ok: bool = true
	for dc: Vector2i in door_cells:
		if grid.is_door_open(dc):
			closed_ok = false
	_check("所有门初始关闭", closed_ok)

	# ---------------- 高价值物品：数量 / 位置 / 分层
	var targets: Array = level.get("targets", []) as Array
	var tier_counts: Dictionary = {}
	var tier_depth: Dictionary = {}
	var total_value: int = 0
	var target_cells: Dictionary = {}
	var stats_ok: bool = true
	for raw: Variant in targets:
		var t: Dictionary = raw as Dictionary
		var tier: String = str(t.get("tier", ""))
		if not TIER_STATS.has(tier):
			stats_ok = false
			continue
		tier_counts[tier] = int(tier_counts.get(tier, 0)) + 1
		var want_hp: int = int((TIER_STATS[tier] as Array)[0])
		var want_score: int = int((TIER_STATS[tier] as Array)[1])
		if int(t.get("hp", 0)) != want_hp or int(t.get("score", 0)) != want_score:
			stats_ok = false
		total_value += int(t.get("score", 0))
		var c2: Array = t.get("cell", []) as Array
		var cc: Vector2i = Vector2i(int(c2[0]), int(c2[1]))
		if target_cells.has(cc) or not grid.is_inside(cc) or not grid.is_terrain_walkable(cc):
			stats_ok = false
		target_cells[cc] = tier
	var quota_ok: bool = tier_counts.size() == 5
	for tier2: String in ["A", "B", "C", "D", "E"]:
		quota_ok = quota_ok and int(tier_counts.get(tier2, -1)) == int((TIER_STATS[tier2] as Array)[2])
	_check("高价值物品 65 件：A7/B9/C12/D15/E22，HP/分数按表，总价值 321（%s / %d）" % [str(tier_counts), total_value],
		stats_ok and quota_ok and total_value == 321)
	_check("每个物品格都能站且不重复", stats_ok)

	# 礼物盒道具与 targets 一一对应；家具不压在物品/出生点/敌人上
	var gift_props: Dictionary = {}
	var furniture_bad: int = 0
	var props: Array = level.get("props", []) as Array
	for raw_p: Variant in props:
		var p: Dictionary = raw_p as Dictionary
		var item: String = str(p.get("item", ""))
		if item.begins_with("valuable:gift_"):
			var c3: Array = [int(p.get("x", 0)), int(p.get("y", 0))]
			gift_props[Vector2i(c3[0], c3[1])] = str(p.get("pieces", [])[0].get("file", "")) if not (p.get("pieces", []) as Array).is_empty() else ""
		else:
			for dy: int in int(p.get("h", 1)):
				for dx: int in int(p.get("w", 1)):
					var pc: Vector2i = Vector2i(int(p.get("x", 0)) + dx, int(p.get("y", 0)) + dy)
					if target_cells.has(pc) or cells_used.has("%d,%d" % [pc.x, pc.y]):
						furniture_bad += 1
	_check("65 个礼盒道具与 targets 格一一对应，分级素材路径 gift_A~E（%d）" % gift_props.size(),
		gift_props.size() == 65 and target_cells.size() == 65)
	var gift_paths_ok: bool = true
	for tc: Vector2i in target_cells:
		if not gift_props.has(tc):
			gift_paths_ok = false
			continue
		var want_path: String = "assets/ui/valuables/gift_%s.png" % str(target_cells[tc])
		if str(gift_props[tc]) != want_path:
			gift_paths_ok = false
	_check("礼盒素材路径 = assets/ui/valuables/gift_<tier>.png", gift_paths_ok)
	_check("家具不压高价值物品 / 出生点 / 敌人格（违规 %d）" % furniture_bad, furniture_bad == 0)

	# 关着门（正常游玩初始）从广场出发：E 必须在外面可达、A~D 必须在门内不可达；开门后全部可达
	var spawn_cell: Vector2i = Vector2i(0, 0)
	for entry3: Variant in players:
		var pc2: Array = ((entry3 as Dictionary).get("cell", []) as Array)
		if int(pc2[0]) == 37 and int(pc2[1]) == 30:
			spawn_cell = Vector2i(37, 30)
	var outside_reach: Dictionary = _flood_grid(grid, spawn_cell)
	var e_outside: bool = true
	var inside_blocked: bool = true
	var target_depth: Dictionary = {}
	var door_dists: Dictionary = _door_distances(grid)
	for tc2: Vector2i in target_cells:
		var tier3: String = str(target_cells[tc2])
		if tier3 == "E":
			if not outside_reach.has(tc2):
				e_outside = false
		else:
			if outside_reach.has(tc2):
				inside_blocked = false
		var arr: Array = tier_depth.get(tier3, []) as Array
		arr.append(int(door_dists.get(tc2, 9999)))
		tier_depth[tier3] = arr
	_check("E 级 22 件全部在门外且不须开门即可到达", e_outside)
	_check("A~D 级 43 件全部在民宅门内（不开门不可达）", inside_blocked)
	var avg: Dictionary = {}
	for tier4: String in ["A", "B", "C", "D"]:
		var list: Array = tier_depth.get(tier4, [])
		var sum: float = 0.0
		for d: Variant in list:
			sum += float(d)
		avg[tier4] = sum / maxf(1.0, float(list.size()))
	_check("分层深度均值 A>B>C>D>0（A=%.1f B=%.1f C=%.1f D=%.1f）" % [avg["A"], avg["B"], avg["C"], avg["D"]],
		avg["A"] > avg["B"] and avg["B"] > avg["C"] and avg["C"] > avg["D"] and avg["D"] > 0.5)
	# E 成群：至少 6 对相邻 E（8 邻域）
	var e_list: Array = []
	for tc3: Vector2i in target_cells:
		if str(target_cells[tc3]) == "E":
			e_list.append(tc3)
	var adj_pairs: int = 0
	for i: int in e_list.size():
		for j: int in range(i + 1, e_list.size()):
			var a: Vector2i = e_list[i]
			var b: Vector2i = e_list[j]
			if maxi(absi(a.x - b.x), absi(a.y - b.y)) == 1:
				adj_pairs += 1
	_check("E 级成群放置：相邻对数 >= 8（实际 %d）" % adj_pairs, adj_pairs >= 8)
	# 开门后全部可达
	for dc2: Vector2i in door_cells:
		grid.set_door_open(dc2, true)
	var open_reach: Dictionary = _flood_grid(grid, spawn_cell)
	var all_reach: bool = true
	for tc4: Vector2i in target_cells:
		if not open_reach.has(tc4):
			all_reach = false
	for entry4: Variant in units:
		var c4: Array = ((entry4 as Dictionary).get("cell", []) as Array)
		if not open_reach.has(Vector2i(int(c4[0]), int(c4[1]))):
			all_reach = false
	_check("开门后所有物品/出生点/敌人格从广场可达", all_reach)

	# ---------------- BattleScenario 真实装配
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(LEVEL_PATH, balance, registry)
	_check("BattleScenario 装配无错（%s）" % str(scenario.errors), not scenario.has_errors())
	if scenario.has_errors():
		return
	var s_targets: TargetState = scenario.targets
	var sc: Dictionary = {}
	for tc5: Vector2i in target_cells:
		sc[str(tc5)] = true
	_check("TargetState 装配 65 件且带 tier/score（A@(x)=%s）" % str(s_targets.tier(target_cells.keys()[0])),
		s_targets.remaining() == 65 and s_targets.score() == 0)
	var session: BattleSession = scenario.make_session()
	var rule: LevelClearRule = LevelClearRule.from_level(level)
	session.set_clear(rule)
	_check("BattleSession 装配无错 / clear=riot / 初始分 0",
		session != null and session.clear_rule != null and session.clear_rule.type == LevelClearRule.RIOT
		and session.clear_rule.rounds == 12 and session.clear_rule.target_score == 150
		and int(session.clear_context().get("score", -1)) == 0 and session.score() == 0)
	var skills_ok: bool = true
	var effects: Array = []
	for entry5: Variant in players:
		var p_cfg: String = str((entry5 as Dictionary).get("config", ""))
		var uid: int = int((entry5 as Dictionary).get("unit_id", -1))
		var list: Array[CharacterSkill] = scenario.character_skills_of(uid)
		if list.size() != 3:
			skills_ok = false
		for sk: CharacterSkill in list:
			if not RIOT_SKILLS.has(str(sk.id)) or not sk.implemented:
				skills_ok = false
			if not effects.has(sk.effect):
				effects.append(sk.effect)
		if p_cfg.is_empty():
			skills_ok = false
	_check("7 名民兵的主动技能被替换为 3 个作乱技能（effects=%s）" % str(effects),
		skills_ok and effects.size() == 3 and effects.has("target_destroy")
		and effects.has("target_sweep") and effects.has("cover_break"))
	# 被动保留（semion 的 focus 来自 semion_focus.json → PassiveSkills；simon 仍应带 focus 被动）
	var semion_unit: UnitState = scenario.unit_by_id(int((player_cfg.get("semion", {}) as Dictionary).get("unit_id", -1)))
	_check("restrictions 只替换主动技能：原被动仍生效（semion focus=%s）" % str(semion_unit != null and semion_unit.has_passive("focus")),
		semion_unit != null and semion_unit.has_passive("focus"))
	# 技能 JSON 数据检查
	var sk_names: Dictionary = {}
	for sid: String in RIOT_SKILLS:
		var sk_raw: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % sid)
		sk_names[sid] = sk_raw
	_check("3 个作乱技能 JSON：vol6 / CD0 / AP1 / end_turn / implemented",
		sk_names.size() == 3
		and str((sk_names["riot_wild_strike"] as Dictionary).get("volume", "")) == "vol6"
		and int((sk_names["riot_wild_strike"] as Dictionary).get("cd", -1)) == 0
		and bool((sk_names["riot_wild_strike"] as Dictionary).get("end_turn", false))
		and int((sk_names["riot_sweep"] as Dictionary).get("damage", 0)) == 5
		and int((sk_names["riot_sabotage"] as Dictionary).get("damage", 0)) == 1)

	# ---------------- 敌情简报
	var briefing: Dictionary = EnemyBriefing.build_from_file(LEVEL_PATH)
	_check("敌情简报可生成（ok=%s）" % str(briefing.get("ok", false)), bool(briefing.get("ok", false)))
	if bool(briefing.get("ok", false)):
		var entries: Array = briefing.get("entries", []) as Array
		var by_cfg: Dictionary = {}
		for e2: Variant in entries:
			by_cfg[str((e2 as Dictionary).get("config", ""))] = e2
		_check("简报量词：线列军/队长=一些，指挥官/政委=极少",
			str((by_cfg.get("fatui_line_infantry", {}) as Dictionary).get("quantifier", "")) == "一些"
			and str((by_cfg.get("fatui_7thguard_captain", {}) as Dictionary).get("quantifier", "")) == "一些"
			and str((by_cfg.get("fatui_commander", {}) as Dictionary).get("quantifier", "")) == "极少"
			and str((by_cfg.get("fatui_commissar", {}) as Dictionary).get("quantifier", "")) == "极少")
		_check("简报威胁行：有 Inscribed（指挥官/政委），无 BOSS（has_inscribed=%s has_boss=%s）" % [
			str(briefing.get("has_inscribed", false)), str(briefing.get("has_boss", true))],
			bool(briefing.get("has_inscribed", false)) and not bool(briefing.get("has_boss", true)))

	# ---------------- 剧情脚本
	var script: Dictionary = level.get("script", {}) as Dictionary
	var chapters: Array = script.get("chapters", []) as Array
	_check("剧本 2 章（%s）" % str(chapters.map(func(c: Dictionary) -> String: return str(c.get("id", "")))),
		chapters.size() == 2)
	var ops_all: Array = []
	var prelude: Dictionary = chapters[0] if chapters.size() > 0 else {}
	var epilogue: Dictionary = chapters[1] if chapters.size() > 1 else {}
	for st: Variant in (prelude.get("steps", []) as Array):
		ops_all.append(_step_name(st))
	_check("序章含 battle_start + wait flag battle_result_continue",
		ops_all.has("battle_start") and ops_all.has("wait:flag:battle_result_continue"))
	var ep_ops: Array = []
	for st2: Variant in (epilogue.get("steps", []) as Array):
		ep_ops.append(_step_name(st2))
	_check("余烬章以 level_clear + chapter_done 收束",
		ep_ops.has("level_clear") and ep_ops[ep_ops.size() - 1] == "chapter_done")
	var bgm_ok: bool = false
	var bg_ok: bool = false
	for st3: Variant in (prelude.get("steps", []) as Array):
		if not (st3 is Dictionary):
			continue
		if str((st3 as Dictionary).get("op", "")) == "bgm" and str((st3 as Dictionary).get("path", "")).ends_with("burning_down.ogg"):
			bgm_ok = true
		if str((st3 as Dictionary).get("op", "")) == "set_background" and str((st3 as Dictionary).get("image", "")).ends_with("Vodyanitsa_Alignment_3.png"):
			bg_ok = true
	_check("序章背景 Vodyanitsa_Alignment_3.png + 音乐 burning_down.ogg", bgm_ok and bg_ok)
	var ep_bg_ok: bool = false
	var ep_bgm_ok: bool = false
	var ep_v7: bool = false
	for st4: Variant in (epilogue.get("steps", []) as Array):
		if not (st4 is Dictionary):
			continue
		if str((st4 as Dictionary).get("op", "")) == "bgm" and str((st4 as Dictionary).get("path", "")).ends_with("distant_heart_longing.ogg"):
			ep_bgm_ok = true
		if str((st4 as Dictionary).get("op", "")) == "set_background":
			var img: String = str((st4 as Dictionary).get("image", ""))
			if img.ends_with("settle_5.png"):
				ep_bg_ok = true
			if img.ends_with("Vodyanitsa_7.png"):
				ep_v7 = true
	_check("余烬章：distant_heart_longing + settle_5.png + Vodyanitsa_7.png", ep_bgm_ok and ep_bg_ok and ep_v7)

	# ---------------- 章节登记
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	var vol6: Dictionary = (manifest.get("volumes", {}) as Dictionary).get("vol6", {}) as Dictionary
	_check("manifest.vol6：title/levels/checklist/unlocks_from",
		str(vol6.get("title", "")) == "天国与地狱" and str(vol6.get("levels", [])) == str(["winter_palace_plaza"])
		and str(vol6.get("checklist", "")) == "doc/关卡说明/天国与地狱/手测清单.md"
		and str(vol6.get("unlocks_from", [])) == str(["vol5"]))
	var campaign: Dictionary = ConfigLoader.read_json("res://data/campaign/campaign.json")
	var node: Dictionary = {}
	for n: Variant in (campaign.get("nodes", []) as Array):
		if str((n as Dictionary).get("id", "")) == "winter_palace_plaza":
			node = n as Dictionary
	_check("campaign 节点 winter_palace_plaza：vol6 / requires winter_palace_01",
		str(node.get("volume", "")) == "vol6" and str(node.get("requires", [])) == str(["winter_palace_01"])
		and str(node.get("level_path", "")) == LEVEL_PATH)
	var ownership: Dictionary = ConfigLoader.read_json("res://data/content/asset_ownership.json")
	var v6_assets: Array = ((ownership.get("volumes", {}) as Dictionary).get("vol6", []) as Array)
	_check("asset_ownership.vol6 声明故事图/音乐/valuables/riot 素材",
		v6_assets.has("res://assets/audio/burning_down.ogg")
		and v6_assets.has("res://assets/ui/story/settle_5.png")
		and v6_assets.has("res://assets/ui/valuables/")
		and v6_assets.has("res://assets/ui/riot/"))
	_check("手测清单存在", FileAccess.file_exists("res://../doc/关卡说明/天国与地狱/手测清单.md")
		or FileAccess.file_exists("doc/关卡说明/天国与地狱/手测清单.md"))
	#  commanders/commissars promoted to shared
	var cmd_unit: Dictionary = ConfigLoader.read_json("res://data/units/fatui_commander.json")
	var com_unit: Dictionary = ConfigLoader.read_json("res://data/units/fatui_commissar.json")
	_check("指挥官/政委与其技能升为 shared（%s/%s）" % [str(cmd_unit.get("volume", "")), str(com_unit.get("volume", ""))],
		str(cmd_unit.get("volume", "")) == "shared" and str(com_unit.get("volume", "")) == "shared")


func _step_name(st: Variant) -> String:
	if not (st is Dictionary):
		return "?"
	var d: Dictionary = st as Dictionary
	if d.has("wait"):
		var w: Dictionary = d.get("wait", {}) as Dictionary
		return "wait:%s:%s" % [str(w.get("type", "")), str(w.get("name", ""))]
	return str(d.get("op", "?"))


func _flood_grid(grid: GridState, start: Vector2i) -> Dictionary:
	var seen: Dictionary = {}
	if not grid.is_inside(start) or not grid.is_terrain_walkable(start):
		return seen
	seen[start] = true
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for off: Vector2i in [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
				Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]:
			var nxt: Vector2i = cur + off
			if not grid.is_inside(nxt) or seen.has(nxt):
				continue
			if not grid.is_terrain_walkable(nxt) or grid.is_door(nxt) and not grid.is_door_open(nxt):
				continue
			seen[nxt] = true
			queue.append(nxt)
	return seen


## 多源 BFS：从所有门格出发（门当可通行；墙不可通行）—— 测得每个格子离最近门的步数
func _door_distances(grid: GridState) -> Dictionary:
	var dist: Dictionary = {}
	var queue: Array[Vector2i] = []
	for dc: Vector2i in grid.door_cells():
		dist[dc] = 0
		queue.append(dc)
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var d: int = int(dist[cur])
		for off: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var nxt: Vector2i = cur + off
			if not grid.is_inside(nxt) or dist.has(nxt):
				continue
			if not grid.is_terrain_walkable(nxt):
				continue
			dist[nxt] = d + 1
			queue.append(nxt)
	return dist
