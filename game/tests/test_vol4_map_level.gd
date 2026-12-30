extends SceneTree
## vol4《第一次军事演习·下》：内容登记 / 地图与剧本结构 / 资产引用 / 装配与按章假人生成。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const ScriptDefinition = preload("res://scripts/systems/script/script_definition.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistry = preload("res://scripts/systems/combat/hediff_registry.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const ContentRegistry = preload("res://scripts/systems/assembly/content_registry.gd")

const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"
const LEVEL_ID: String = "fairy_village_trainground_2"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== vol4 关卡 / 剧本 / 装配 ===")
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	_check("manifest 登记 vol4（title/levels/checklist/unlocks_from）",
		volumes.has("vol4") and str((volumes["vol4"] as Dictionary).get("title", "")) == "第一次军事演习·下"
		and ((volumes["vol4"] as Dictionary).get("levels", []) as Array).has(LEVEL_ID)
		and str((volumes["vol4"] as Dictionary).get("checklist", "")).ends_with("第一次军事演习-下/手测清单.md")
		and ((volumes["vol4"] as Dictionary).get("unlocks_from", []) as Array) == ["vol3"])
	var campaign: Dictionary = ConfigLoader.read_json("res://data/campaign/campaign.json")
	var node: Dictionary = {}
	for raw: Variant in (campaign.get("nodes", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == LEVEL_ID:
			node = raw as Dictionary
	_check("campaign 节点 vol4（requires=fairy_village_trainground / volume=vol4 / level_path）",
		not node.is_empty() and str(node.get("volume", "")) == "vol4"
		and (node.get("requires", []) as Array) == ["fairy_village_trainground"]
		and str(node.get("level_path", "")) == "res://data/maps/fairy_village_trainground_2.json")
	_check("vol3 节点后继自动读图得到 vol4（不再手写 next）",
		not (node as Dictionary).has("next"))
	_test_map_data()
	_test_script()
	_test_assets()
	_test_assembly()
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


func _test_map_data() -> void:
	var map: Dictionary = ConfigLoader.read_json(MAP_PATH)
	_check("vol4 地图存在且 volume/id/level_id/title 正确",
		not map.is_empty() and str(map.get("volume", "")) == "vol4"
		and str(map.get("id", "")) == LEVEL_ID and str(map.get("level_id", "")) == LEVEL_ID
		and str(map.get("title", "")) == "第一次军事演习·下")
	_check("高难度：difficulty=hard / clear=annihilation + story_end",
		str(map.get("difficulty", "")) == "hard"
		and str((map.get("clear", {}) as Dictionary).get("type", "")) == "annihilation"
		and str((map.get("clear", {}) as Dictionary).get("gate", "")) == "story_end")
	var units: Array = map.get("units", []) as Array
	var configs: Array = []
	for raw: Variant in units:
		configs.append(str((raw as Dictionary).get("config", "")))
	_check("初始我方 5 人 = A5 特勤队（jeremia/semion/visage/yevgeniya/vesna）",
		units.size() == 5 and configs == ["jeremia", "semion", "visage", "yevgeniya", "vesna"])
	_check("required_units = 五人锁定 / auto_units 为空 / targets 空（按章生成）",
		(map.get("required_units", []) as Array) == ["jeremia", "semion", "visage", "yevgeniya", "vesna"]
		and (map.get("auto_units", []) as Array).is_empty() and (map.get("targets", []) as Array).is_empty())
	# 三波：7 / 5 / 4 共 16 敌，全员 start_hediffs 军事演习
	var waves: Array = map.get("waves", []) as Array
	var counts: Array = []
	var all_buffed: bool = true
	var enemy_configs: Dictionary = {}
	for wraw: Variant in waves:
		var wave: Dictionary = wraw as Dictionary
		var wunits: Array = wave.get("units", []) as Array
		counts.append(wunits.size())
		for uraw: Variant in wunits:
			var u: Dictionary = uraw as Dictionary
			enemy_configs[str(u.get("config", ""))] = true
			if not (u.get("start_hediffs", []) as Array).has("military_exercise"):
				all_buffed = false
	_check("三波 7/5/4 共 16 敌，全员【军事演习】", counts == [7, 5, 4] and all_buffed)
	_check("8 类敌人覆盖（线列军/游击兵/队长/纵火者/异变者/塔卫/幽灵/炮手）",
		enemy_configs.size() == 8 and enemy_configs.has("fatui_line_infantry")
		and enemy_configs.has("fatui_guerrilla") and enemy_configs.has("fatui_7thguard_captain")
		and enemy_configs.has("fatui_7thguard_arsonist") and enemy_configs.has("fatui_mutant")
		and enemy_configs.has("fatui_towerguard") and enemy_configs.has("fatui_ghost")
		and enemy_configs.has("fatui_blizzard_artillery"))
	_check("地形派生自 vol3（_derived_from=fairy_village_trainground，持 terrain 层）",
		str(map.get("_derived_from", "")) == "fairy_village_trainground" and map.has("layers"))


func _test_script() -> void:
	var map: Dictionary = ConfigLoader.read_json(MAP_PATH)
	var script: Dictionary = map.get("script", {}) as Dictionary
	var def: ScriptDefinition = ScriptDefinition.from_dict(script)
	_check("剧本 ScriptDefinition 合法（%s）" % str(def.errors), def.is_valid())
	var chapters: Array = script.get("chapters", []) as Array
	var ids: Array = []
	for craw: Variant in chapters:
		ids.append(str((craw as Dictionary).get("id", "")))
	_check("8 章：prelude/jeremia/semion/visage/yevgeniya/prebattle/battle/epilogue",
		ids == ["vol4_1_prelude", "vol4_2_jeremia", "vol4_3_semion", "vol4_4_visage",
			"vol4_5_yevgeniya", "vol4_6_prebattle", "vol4_7_battle", "vol4_8_epilogue"])
	var idle_ids: Array = []
	for raw_idle: Variant in (script.get("idle_units", []) as Array):
		idle_ids.append(int(raw_idle))
	_check("idle_units = [101..105]（按章假人全部待机：不占轴/不计胜负/不计简报）",
		idle_ids == [101, 102, 103, 104, 105])
	var by_id: Dictionary = {}
	for craw2: Variant in chapters:
		by_id[str((craw2 as Dictionary).get("id", ""))] = (craw2 as Dictionary).get("steps", [])
	# 特训章：control_units 白名单 + 按章 spawn/回收
	var expect_control: Dictionary = {"vol4_2_jeremia": [1], "vol4_3_semion": [2], "vol4_4_visage": [3], "vol4_5_yevgeniya": [4]}
	for cid: String in expect_control.keys():
		var steps: Array = by_id.get(cid, []) as Array
		var has_control: bool = false
		var has_spawn: bool = false
		var has_remove: bool = false
		for sraw: Variant in steps:
			var s: Dictionary = sraw as Dictionary
			if str(s.get("op", "")) == "control_units":
				var seen_ids: Array = []
				for raw_control: Variant in (s.get("units", []) as Array):
					seen_ids.append(int(raw_control))
				if seen_ids == (expect_control[cid] as Array):
					has_control = true
			if str(s.get("op", "")) == "spawn_unit":
				has_spawn = true
			if str(s.get("op", "")) == "remove_unit":
				has_remove = true
		_check("%s：control_units=%s + spawn_unit + remove_unit（回收）" % [cid, str(expect_control[cid])],
			has_control and has_spawn and has_remove)
	# 要求等待链（逐条）
	var wait_cases: Array = [
		["vol4_2_jeremia", "SKILL", 1, "", "jeremia_net"],
		["vol4_3_semion", "SKILL", 2, "", "semion_blink"],
		["vol4_4_visage", "SKILL", 3, "", "visage_splitter"],
		["vol4_4_visage", "SKILL", 3, "", "visage_headhunt"],
		["vol4_4_visage", "SKILL", 3, "", "visage_flail"],
		["vol4_5_yevgeniya", "SKILL", 4, "", "yevgeniya_rob"],
		["vol4_5_yevgeniya", "SKILL", 4, "", "yevgeniya_vanishing"],
	]
	for case: Array in wait_cases:
		var steps2: Array = by_id.get(str(case[0]), []) as Array
		var found: bool = false
		for sraw2: Variant in steps2:
			var s2: Dictionary = sraw2 as Dictionary
			var w: Dictionary = s2.get("wait", {}) as Dictionary
			if w.is_empty():
				continue
			if str(w.get("type", "")) == "event_count" and str(w.get("kind", "")) == str(case[1]) \
					and int(w.get("unit", -1)) == int(case[2]) and str(w.get("text", "")) == str(case[4]):
				found = true
		_check("%s 要求等待：%s unit=%d text=%s" % [case[0], case[1], case[2], case[4]], found)
	# 西蒙：要求「击杀假人 102」的等待必须用事件词表里的真实名字 "DIED"（旧值 UNIT_DIED 永不命中 → 击杀后要求不通过）
	var semion_died_wait: bool = false
	var bad_died_wait: bool = false
	for sraw_d: Variant in chapters:
		for sraw_s: Variant in ((sraw_d as Dictionary).get("steps", []) as Array):
			var wd: Dictionary = (sraw_s as Dictionary).get("wait", {}) as Dictionary
			if wd.is_empty():
				continue
			if str(wd.get("kind", "")) == "UNIT_DIED":
				bad_died_wait = true
			if str((sraw_d as Dictionary).get("id", "")) == "vol4_3_semion" \
					and str(wd.get("kind", "")) == "DIED" and int(wd.get("unit", -1)) == 102 \
					and int(wd.get("count", 0)) == 1:
				semion_died_wait = true
	_check("西蒙要求：击杀假人 102 用 DIED unit=102 count=1 等待（且全剧本无 UNIT_DIED 错词）",
		semion_died_wait and not bad_died_wait)
	# 假人/靶子配置：按章生成的假人全部落在训练场左半侧（x ≤ 20；训练场 x0=6..x1=34）且在我方右侧站位（x≈30）之外
	var dummy_cells: Array = []
	var left_half_ok: bool = true
	for craw_p: Variant in chapters:
		for sraw_p: Variant in ((craw_p as Dictionary).get("steps", []) as Array):
			var sp: Dictionary = sraw_p as Dictionary
			if str(sp.get("op", "")) != "spawn_unit":
				continue
			var e2: Dictionary = sp.get("entry", {}) as Dictionary
			var cell_raw: Variant = e2.get("cell", [])
			if not (cell_raw is Array) or (cell_raw as Array).size() != 2:
				left_half_ok = false
				continue
			var cx: int = int((cell_raw as Array)[0])
			var cy: int = int((cell_raw as Array)[1])
			dummy_cells.append([cx, cy])
			if cx > 20 or cx < 6 or cy < 61 or cy > 85:
				left_half_ok = false
	_check("按章假人 5 个全部位于训练场左半侧（%s）" % str(dummy_cells),
		left_half_ok and dummy_cells.size() == 5)
	# 萨拉：劫越成功 + 假人开火被闪避（scripted_shot force_miss + flag 等待）
	var sara_steps: Array = by_id.get("vol4_5_yevgeniya", []) as Array
	var has_rob_ok: bool = false
	var has_force_miss: bool = false
	var has_miss_flag_wait: bool = false
	for sraw3: Variant in sara_steps:
		var s3: Dictionary = sraw3 as Dictionary
		if str(s3.get("op", "")) == "scripted_shot":
			var shots: Array = s3.get("shots", []) as Array
			if shots.size() == 1 and bool((shots[0] as Dictionary).get("force_miss", false)) \
					and int((shots[0] as Dictionary).get("unit", -1)) == 105 \
					and int((shots[0] as Dictionary).get("target", -1)) == 4:
				has_force_miss = true
				var flag: String = str(s3.get("flag", ""))
				for sraw4: Variant in sara_steps:
					var w2: Dictionary = (sraw4 as Dictionary).get("wait", {}) as Dictionary
					if not w2.is_empty() and str(w2.get("type", "")) == "flag" and str(w2.get("name", "")) == flag:
						has_miss_flag_wait = true
		var w3: Dictionary = s3.get("wait", {}) as Dictionary
		if not w3.is_empty() and str(w3.get("kind", "")) == "ACTION" and str(w3.get("text", "")) == "rob_ok":
			has_rob_ok = true
	# 尾声：MV 段 BGM 不循环（仅此一条 bgm 写 loop:false） + video 动作存在
	var epi_steps: Array = by_id.get("vol4_8_epilogue", []) as Array
	var loop_false_bgm: int = 0
	var video_steps: int = 0
	for sraw_e: Variant in epi_steps:
		var se: Dictionary = sraw_e as Dictionary
		if str(se.get("op", "")) == "bgm" and se.has("loop") and not bool(se.get("loop", true)):
			loop_false_bgm += 1
		if str(se.get("op", "")) == "video":
			video_steps += 1
	_check("尾声 MV 段：仅 metal_and_steel 一条 bgm 写 loop:false（%d 条），video 动作 1 条" % loop_false_bgm,
		loop_false_bgm == 1 and video_steps == 1)
	_check("萨拉：劫越要求成功（ACTION rob_ok）", has_rob_ok)
	_check("萨拉：剧本动作「假人向萨拉开火，萨拉闪避」= scripted_shot force_miss + wait flag",
		has_force_miss and has_miss_flag_wait)
	# 战斗章：三波清空等待 + battle_start 在开战前
	var pre_steps: Array = by_id.get("vol4_6_prebattle", []) as Array
	var has_battle_start: bool = false
	var pre_control: Array = []
	var control_index: int = -1
	var battle_start_index: int = -1
	for i5: int in pre_steps.size():
		var sraw5: Dictionary = pre_steps[i5] as Dictionary
		var op5: String = str(sraw5.get("op", ""))
		if op5 == "battle_start":
			has_battle_start = true
			battle_start_index = i5
		elif op5 == "control_units":
			pre_control = sraw5.get("units", []) as Array
			control_index = i5
	_check("开战前章：battle_start 放行战斗", has_battle_start)
	var pre_control_ok: bool = pre_control.size() == 5
	for ci: int in range(mini(5, pre_control.size())):
		if int(pre_control[ci]) != ci + 1:
			pre_control_ok = false
	_check("开战前章：先交还全员操作权 control_units=[1..5]（实际 %s @%d）再 battle_start@%d（旧版漏这步 → 开战后只有萨拉能动）" % [str(pre_control), control_index, battle_start_index],
		pre_control_ok and control_index >= 0 and battle_start_index > control_index)
	var battle_waits: Array = []
	for sraw6: Variant in (by_id.get("vol4_7_battle", []) as Array):
		var w4: Dictionary = (sraw6 as Dictionary).get("wait", {}) as Dictionary
		if not w4.is_empty() and str(w4.get("type", "")) == "wave_cleared":
			battle_waits.append(int(w4.get("wave", 0)))
	_check("战斗章：等 wave_cleared 1/2/3", battle_waits == [1, 2, 3])
	# 尾声：视频 + flag 等待 + level_clear（顺序）
	var ep: Array = by_id.get("vol4_8_epilogue", []) as Array
	var video_index: int = -1
	var wait_flag_index: int = -1
	var level_clear_index: int = -1
	var video_path: String = ""
	var video_flag: String = ""
	for i: int in ep.size():
		var s4: Dictionary = ep[i] as Dictionary
		var op: String = str(s4.get("op", ""))
		if op == "video":
			video_index = i
			video_path = str(s4.get("path", ""))
			video_flag = str(s4.get("flag", ""))
		elif op == "level_clear":
			level_clear_index = i
		var w5: Dictionary = s4.get("wait", {}) as Dictionary
		if not w5.is_empty() and str(w5.get("type", "")) == "flag" and str(w5.get("name", "")) == video_flag:
			wait_flag_index = i
	_check("尾声：video(path=res://assets/video/vol4_mv.ogv) → wait flag → level_clear",
		video_path == "res://assets/video/vol4_mv.ogv" and video_flag == "vol4_mv_done"
		and video_index >= 0 and wait_flag_index == video_index + 1 and level_clear_index == wait_flag_index + 1)
	_check("尾声 BGM 顺序：ceta → metal_and_steel（MV 用）",
		_has_bgm(ep, "ceta") and _has_bgm(ep, "metal_and_steel"))
	_check("序章开场：jovian_cycle → dont_freeze_up（进地图）",
		_has_bgm(by_id.get("vol4_1_prelude", []) as Array, "jovian_cycle")
		and _has_bgm(by_id.get("vol4_1_prelude", []) as Array, "dont_freeze_up"))
	var all_steps: int = 0
	for craw3: Variant in chapters:
		all_steps += ((craw3 as Dictionary).get("steps", []) as Array).size()
	_check("剧本总步数 > 150（含全部对白/旁白/等待）", all_steps > 150)


func _has_bgm(steps: Array, name: String) -> bool:
	for raw: Variant in steps:
		var s: Dictionary = raw as Dictionary
		if str(s.get("op", "")) == "bgm" and str(s.get("path", "")).ends_with(name + ".ogg"):
			return true
	return false


func _test_assets() -> void:
	for path: String in [
		"res://assets/ui/story/settle_3.jpg",
		"res://assets/ui/story/settle_4.jpg",
		"res://assets/audio/dont_freeze_up.ogg",
		"res://assets/audio/metal_and_steel.ogg",
		"res://assets/audio/jovian_cycle.ogg",
		"res://assets/audio/close_the_gates.ogg",
		"res://assets/audio/ceta.ogg",
		"res://assets/video/vol4_mv.ogv",
	]:
		_check("资源存在：%s" % path.get_file(), ResourceLoader.exists(path))
	var ao: Dictionary = ConfigLoader.read_json("res://data/content/asset_ownership.json")
	var vol4_assets: Array = (ao.get("volumes", {}) as Dictionary).get("vol4", []) as Array
	# 2026-12-30：metal_and_steel.ogg 被 vol5 剧本引用 → 迁 shared（vol4 不再独占）
	_check("资产归属：vol4 声明（BGM/背景/MV）+ ceta/jovian/close/metal_and_steel 为 shared",
		vol4_assets.has("res://assets/audio/dont_freeze_up.ogg")
		and (ao.get("shared", []) as Array).has("res://assets/audio/metal_and_steel.ogg")
		and not vol4_assets.has("res://assets/audio/metal_and_steel.ogg")
		and vol4_assets.has("res://assets/ui/story/settle_3.jpg")
		and vol4_assets.has("res://assets/ui/story/settle_4.jpg")
		and vol4_assets.has("res://assets/video/")
		and (ao.get("shared", []) as Array).has("res://assets/audio/ceta.ogg"))


func _test_assembly() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistry.new()
	hediffs.load_all()
	var map: Dictionary = ConfigLoader.read_json(MAP_PATH)
	var s: BattleScenario = BattleScenario.from_dict(map, balance, weapons)
	if s != null:
		s.hediff_lookup = Callable(hediffs, "get_definition")
	_check("vol4 关卡装配干净（%s）" % str(s.errors if s != null else "null"), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	_check("装配后 5 名我方单位", s.units.size() == 5)
	# 按章假人：spawn_unit 后自动 scripted_idle（script.idle_units 101..105）
	var jeremia_ch: Array = ((map.get("script", {}) as Dictionary).get("chapters", []) as Array)[1].get("steps", []) as Array
	var entry: Dictionary = {}
	for raw: Variant in jeremia_ch:
		var st: Dictionary = raw as Dictionary
		if str(st.get("op", "")) == "spawn_unit" and st.get("entry", {}) is Dictionary:
			entry = st.get("entry", {}) as Dictionary
			break
	var dummy: UnitState = s.spawn_unit(entry, Vector2i(19, 76))
	_check("按章生成假人 101：落位 (19,76)（训练场左半侧）且 scripted_idle（不占行动轴）",
		dummy != null and s.grid.get_cell_of(101) == Vector2i(19, 76) and dummy.is_scripted_idle())
	# 会攻击假人 102：配置带 counter 反应 + 武器训练步枪
	var attack_entry: Dictionary = {
		"unit_id": 102, "avatar": "Alyosha", "role": "support", "side": "ENEMY", "faction": "enemy",
		"config": "vol4_training_dummy_attack", "cell": [19, 80], "rank": "Normal",
	}
	var attacker_dummy: UnitState = s.spawn_unit(attack_entry, Vector2i(19, 80))
	_check("会攻击假人 102 入场：HP20 / 主武器 training_rifle / 反应 training_counter / scripted_idle",
		attacker_dummy != null and attacker_dummy.get_max_hp() == 20
		and s.main_weapon_of(102) != null and str(s.main_weapon_of(102).definition.id) == "training_rifle"
		and attacker_dummy.reaction_ids().has(&"training_counter") and attacker_dummy.is_scripted_idle())
	# 2026-12-27：三套假人配置独立（西蒙 100% 反击 / 维萨戈 1% 不反击 / 萨拉 1% 持枪不反击）
	# 维萨戈的 6 血假人 103 与 20 血假人 104 必须横向分开（同排、不竖着紧邻）
	var chapters: Array = (map.get("script", {}) as Dictionary).get("chapters", []) as Array
	var visage_spawns: Array = []
	var sara_spawns: Array = []
	for ch_raw: Variant in chapters:
		var ch: Dictionary = ch_raw as Dictionary
		var cid: String = str(ch.get("id", ""))
		if cid != "vol4_4_visage" and cid != "vol4_5_yevgeniya":
			continue
		for st_raw: Variant in (ch.get("steps", []) as Array):
			var st: Dictionary = st_raw as Dictionary
			if str(st.get("op", "")) != "spawn_unit" or not (st.get("entry", {}) is Dictionary):
				continue
			if cid == "vol4_4_visage":
				visage_spawns.append(st.get("entry", {}) as Dictionary)
			else:
				sara_spawns.append(st.get("entry", {}) as Dictionary)
	var visage_ok: bool = visage_spawns.size() == 2
	var e103: Dictionary = visage_spawns[0] as Dictionary if visage_spawns.size() > 0 else {}
	var e104: Dictionary = visage_spawns[1] as Dictionary if visage_spawns.size() > 1 else {}
	var c103: Array = e103.get("cell", []) as Array
	var c104: Array = e104.get("cell", []) as Array
	if visage_ok:
		visage_ok = int(e103.get("unit_id", -1)) == 103 and str(e103.get("config", "")) == "vol4_training_dummy" \
			and c103.size() == 2 and int(c103[0]) == 20 and int(c103[1]) == 74 \
			and int(e104.get("unit_id", -1)) == 104 and str(e104.get("config", "")) == "vol4_training_dummy_visage" \
			and c104.size() == 2 and int(c104[0]) == 17 and int(c104[1]) == 74
	_check("维萨戈章：6血被动假人103(20,74)在右靠近维萨戈(30,74)、20血专属假人104(17,74)在左，同排横向分开3格（先分裂人打103，后颅具链枷打104）",
		visage_ok and absi(int(c103[0]) - int(c104[0])) >= 2 and int(c103[1]) == int(c104[1])
		and int(c103[0]) > int(c104[0]) and int(c103[0]) <= 20 and int(c104[0]) <= 20
		and absi(30 - int(c103[0])) < absi(30 - int(c104[0])))
	var dummy103: UnitState = s.spawn_unit(e103, Vector2i(20, 74)) if visage_ok else null
	var dummy104: UnitState = s.spawn_unit(e104, Vector2i(17, 74)) if visage_ok else null
	_check("103 保持通用被动假人：HP6 / 无主武器 / 无反击反应；104 维萨戈专属：HP20 / 不反击（只作颅具链枷目标）",
		dummy103 != null and dummy103.get_max_hp() == 6 and s.main_weapon_of(103) == null
		and dummy103.reaction_ids().is_empty()
		and dummy104 != null and dummy104.get_max_hp() == 20
		and not dummy104.reaction_ids().has(&"training_counter") and dummy104.reaction_ids().is_empty())
	var sara_entry: Dictionary = sara_spawns[0] as Dictionary if sara_spawns.size() > 0 else {}
	var dummy105: UnitState = s.spawn_unit(sara_entry, Vector2i(19, 82)) if not sara_entry.is_empty() else null
	_check("萨拉章 105：专属配置 vol4_training_dummy_sara / HP20 / 主武器 burst_rifle / 副武器 standard_pistol / 不反击",
		str(sara_entry.get("config", "")) == "vol4_training_dummy_sara"
		and not sara_entry.has("main_weapon") and not sara_entry.has("side_weapon") and not sara_entry.has("level1_override")
		and dummy105 != null and dummy105.get_max_hp() == 20
		and s.main_weapon_of(105) != null and str(s.main_weapon_of(105).definition.id) == "burst_rifle"
		and s.side_weapon_of(105) != null and str(s.side_weapon_of(105).definition.id) == "standard_pistol"
		and dummy105.reaction_ids().is_empty())
	var cfg_attack: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_attack.json")
	var cfg_visage: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_visage.json")
	var cfg_sara: Dictionary = ConfigLoader.read_json("res://data/units/vol4_training_dummy_sara.json")
	_check("三套假人配置为三个独立 id，SHOOT 分别是 100% / 1% / 1%，且仅西蒙假人带 training_counter",
		str(cfg_attack.get("id", "")) == "vol4_training_dummy_attack"
		and str(cfg_visage.get("id", "")) == "vol4_training_dummy_visage"
		and str(cfg_sara.get("id", "")) == "vol4_training_dummy_sara"
		and absf(float((cfg_attack.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 1.0) < 0.0001
		and absf(float((cfg_visage.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and absf(float((cfg_sara.get("level1", {}) as Dictionary).get("SHOOT", -1.0)) - 0.01) < 0.0001
		and cfg_attack.get("reactions", []) == ["training_counter"]
		and (cfg_visage.get("reactions", []) as Array).is_empty() and (cfg_sara.get("reactions", []) as Array).is_empty())
