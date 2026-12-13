extends SceneTree
## S2 结构护栏：**关卡模型**边界（见 doc/.../SCENE_MODEL.md）。
##
## 钉三件事：
##   ① 战斗场景只有**一份**（禁止按关卡 fork 第二份场景）；
##   ② 每个 data/battles/*.json 都能被公用装配器读通（errors 为空）；
##   ③ 关卡数据里**不许**出现平衡 / AI 规则数值（那属于 data/combat、data/ai）。

const BATTTLE_DIR: String = "res://scenes/battle/"
const LEVEL_DIR: String = "res://data/maps/"
const BALANCE_KEYS: Array = [
	"hp_damage", "shield_damage", "lethal", "low_hp", "move_fire_bonus",
	"cover_scale", "safe_from_enemy", "approach_scale", "travel_penalty",
	"reposition_margin", "heal", "cover_full", "cover_half", "defense_softness",
	"evasion_min", "evasion_max", "damage_floor", "free_range",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 关卡模型边界 ===")
	_test_single_battle_scene()
	_test_every_level_loads()
	await _test_level_id_entry()
	await _test_fairy_village_flow_start()
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 只有一份战斗场景
func _test_single_battle_scene() -> void:
	var scenes: Array[String] = []
	for name: String in DirAccess.get_files_at(BATTTLE_DIR):
		# 生产战斗场景 = scenes/battle/battle.tscn；tilemap_lab 是开发工具，不算战斗场景
		if name == "battle.tscn":
			scenes.append(name)
	_check("scenes/battle/battle.tscn 存在且是唯一生产战斗场景（实际 %s）" % str(scenes), scenes.size() == 1)
	_check("除了生产场景，没有第二个 battle_*.tscn（防关卡 fork）",
		_looks_like_fork() == false)


# ---------------------------------------------------------------- ② / ③ 关卡数据契约
func _test_every_level_loads() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var weapons: WeaponRegistry = WeaponRegistry.new()
	weapons.load_all()
	var levels: Array[String] = []
	for name: String in DirAccess.get_files_at(LEVEL_DIR):
		if name.ends_with(".json"):
			levels.append(name)
	_check("找到关卡数据（%d 份）" % levels.size(), levels.size() > 0)
	for name: String in levels:
		var path: String = LEVEL_DIR + name
		var scenario: BattleScenario = BattleScenario.from_json(path, balance, weapons)
		_check("[%s] 公用装配器读通（errors=%s）" % [name, str(scenario.errors)],
			scenario.errors.is_empty())
		_check("[%s] 有参战部队" % name, scenario.units.size() > 0)
		var data: Dictionary = ConfigLoader.read_json(path)
		_check("[%s] 声明了 id" % name, str(data.get("id", "")).length() > 0)
		var rule_keys: Array = []
		for key: String in BALANCE_KEYS:
			if data.has(key):
				rule_keys.append(key)
		_check("[%s] 不含规则/AI 数值（发现 %s）" % [name, str(rule_keys)], rule_keys.is_empty())


## 有没有人又按关卡 fork 了一份战斗场景。
## 判定按**脚本**：真正的 fork = 另一个 .tscn 也挂了战斗场景脚本（battle_scene.gd）。
## 编辑器从标签页复活出来的幽灵文件（脚本已被删）不算 fork，但必须记录一条警告（AGENTS §11）。
func _looks_like_fork() -> bool:
	for name: String in DirAccess.get_files_at(BATTTLE_DIR):
		if not (name.begins_with("battle_") and name.ends_with(".tscn")):
			continue
		var text: String = FileAccess.get_file_as_string(BATTTLE_DIR + name)
		if text.contains("battle_scene.gd"):
			Reject.warn("关卡模型", "发现按关卡 fork 的战斗场景", name)
			return true
		Reject.warn("关卡模型", "忽略幽灵场景（脚本已删，疑似编辑器复活）", name)
	return false


# ---------------------------------------------------------------- ④ 只给 level_id 就能开战
func _test_level_id_entry() -> void:
	var packed: PackedScene = load(BATTTLE_DIR + "battle.tscn")
	_check("生产战斗场景可加载", packed != null)
	if packed == null:
		return
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "skirmish_3v3"   # 生产入口：剧情/选关只给一个 id
	get_root().add_child(scene)
	await process_frame
	await process_frame
	await scene._advance_until_player_turn()
	_check("按 level_id 装配出了关卡（id=%s）" % scene.scenario.id,
		scene.scenario != null and scene.scenario.id == "skirmish_3v3")
	_check("按 level_id 装配后没有错误（%s）" % str(scene.scenario.errors),
		scene.scenario.errors.is_empty())
	_check("装配后停在我方回合",
		scene.session.current_unit() != null and scene.session.current_unit().side == UnitState.Side.PLAYER)
	scene.queue_free()


# ---------------------------------------------------------------- ⑤ 妖精村：第 1 波在「进入战斗流程」后才刷
## 用户 2026-11-28：敌人从地图左上角出发、第 1 波不是开局就刷，而是进入战斗流程（第一个我方回合）才入场。
func _test_fairy_village_flow_start() -> void:
	var packed: PackedScene = load(BATTTLE_DIR + "battle.tscn")
	if packed == null:
		_check("妖精村关卡场景可加载", false)
		return
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	scene.auto_advance = false   # 手动驱动，才能看清「开局 → 进入战斗流程」两个阶段
	get_root().add_child(scene)
	await process_frame
	await process_frame
	_check("妖精村按 level_id 装配成功（%s）" % str(scene.scenario.errors if scene.scenario != null else "null"),
		scene.scenario != null and not scene.scenario.has_errors())
	var before: int = scene.session.units.size() if scene.session != null else -1
	_check("开局只有我方 2 人、第 1 波还没刷（实际 %d）" % before, before == 2)
	_check("战斗流程标记未开始", scene._flow_started == false)

	# 剧本走到 battle_start（等价真实流程）：放行战斗流程闸门，第一波才会刷
	scene._story_battle_start()
	# 这个套件测「三波清空 → 判胜」，不是测剧本；妖精村是 gate=story_end 的歼灭关，
	# 所以这里显式放行结束判定（会话此时已存在）。
	scene.session.set_victory_enabled(true)
	await scene._advance_until_player_turn()
	var after: int = scene.session.units.size() if scene.session != null else -1
	_check("进入战斗流程后第 1 波入场（2 → %d，应为 8）" % after, after == 8)
	_check("battle_flow_started 已触发", scene._flow_started == true)
	var enemies: int = 0
	for unit: UnitState in scene.session.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			enemies += 1
	_check("场上敌人 6 个（实际 %d）" % enemies, enemies == 6)
	var corner_ok: bool = true
	for unit: UnitState in scene.session.units:
		if unit.side != UnitState.Side.ENEMY:
			continue
		var cell: Vector2i = scene.grid.get_cell_of(unit.unit_id)
		if cell.x > 22 or cell.y > 16:
			corner_ok = false
	_check("敌人都在左上角集结地附近出生", corner_ok)

	# ---- 波次 HUD ----
	var wave_counts: Dictionary = _wave_unit_counts(scene.scenario_path)
	var w1: int = int(wave_counts.get(1, 0))
	var bar: BattleWaveBar = scene.hud.wave_bar if scene.hud != null else null
	_check("场景里有波次 HUD", bar != null)
	if bar != null:
		_check("HUD 显示第 1 波（实际「%s」）" % bar.text(), bar.text() == "第 1 波，共 3 波")
		_check("HUD 显示本波 %d 人 / 全场 %d 人（实际「%s」）" % [w1, w1, bar.sub_text()],
			("本波 %d 人" % w1) in bar.sub_text() and ("全场 %d 人" % w1) in bar.sub_text())

	# ---- 三波闭环：全灭 → 下一波 → 全灭 → 第三波 → 全灭 → 胜利 ----
	var wave_expect: Array = [
		[2, int(wave_counts.get(2, 0)), "第 2 波，共 3 波"],
		[3, int(wave_counts.get(3, 0)), "第 3 波，共 3 波"],
	]
	for step: Array in wave_expect:
		_kill_enemies(scene)
		for _i: int in 4:
			await process_frame
		var wave_id: int = int(step[0])
		var expect_count: int = int(step[1])
		var label: String = str(step[2])
		var spawned_ids: Array = scene.wave_director.spawned
		_check("第 %d 波自动入场（spawned=%s）" % [wave_id, str(spawned_ids)], spawned_ids.has(wave_id))
		if bar != null:
			_check("HUD 切到「%s」（实际「%s」）" % [label, bar.text()], bar.text() == label)
			_check("第 %d 波本波 %d 人（实际「%s」）" % [wave_id, expect_count, bar.sub_text()],
				("本波 %d 人" % expect_count) in bar.sub_text())

	_kill_enemies(scene)
	for _i: int in 4:
		await process_frame
	await scene._advance_until_player_turn()
	_check("三波全清后判胜（%s，pending=%d）" % [scene.session.over_text(), scene.session.get_pending_spawns()],
		scene.session.is_over() and scene.session.over_text() == "victory")
	_check("胜利时没有待刷波次（%d）" % scene.session.get_pending_spawns(),
		scene.session.get_pending_spawns() == 0)
	var banner_visible: bool = scene.hud.turn_banner != null and scene.hud.turn_banner.visible
	_check("胜利横幅可见（玩家看得见结果）", banner_visible)

	# ---- 刷怪失败：控制台（Reject）+ HUD 双通道，不许静默 ----
	Reject.clear()
	scene._on_wave_failed("测试：波次 9 生成失败")
	_check("刷怪失败写进 Reject 日志（%s）" % str(Reject.recent()), Reject.contains("波次"))
	_check("刷怪失败同时写 HUD（%s）" % str(scene.hud_label.text if scene.hud_label != null else ""),
		scene.hud_label != null and "[波次]" in str(scene.hud_label.text))

	scene.queue_free()
	await process_frame


## 把当前场上所有敌方单位打死（不经过战斗事件，测试用最小操作）
## 每波单位数（含友军）：从关卡数据推导，避免把人数写死在断言里
func _wave_unit_counts(path: String) -> Dictionary:
	var raw: Dictionary = ConfigLoader.read_json(path)
	var out: Dictionary = {}
	for wave: Dictionary in (raw.get("waves", []) as Array):
		out[int(wave.get("id", 0))] = (wave.get("units", []) as Array).size()
	return out


func _kill_enemies(scene) -> void:
	for unit: UnitState in scene.session.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			unit.apply_damage(99999.0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
