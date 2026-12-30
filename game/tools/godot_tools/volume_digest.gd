extends SceneTree
## 每章战斗 digest（DEVELOPMENT.md §8）：用**该章真实关卡**做固定 seed 的自动对局，
## 记录事件序列/AI 决策/终态/SHA256，逐章存基线。
##   godot --headless --path game -s res://tools/godot_tools/volume_digest.gd -- save    res://tests/fixtures/volume_digest.json
##   godot --headless --path game -s res://tools/godot_tools/volume_digest.gd -- compare res://tests/fixtures/volume_digest.json
##   godot --headless --path game -s res://tools/godot_tools/volume_digest.gd -- compare res://tests/fixtures/volume_digest.json vol5
##   godot --headless --path game -s res://tools/godot_tools/volume_digest.gd -- compare res://tests/fixtures/volume_digest.json vol5@1
##     ↑ 第三个参数起是**卷过滤**（AGENTS §10：改哪卷验哪卷，不要每次跑满 5 卷）；
##       `卷@seed序号` 再细到单个 seed（大卷单 seed ≈ 85s，三个 seed 可并行 —— 见 tools/run_digest.ps1）。
##       全量（不写卷名）= 全卷门禁，提交前跑；单卷 / 单 seed = 开发期快检。
##
## 覆盖边界（写清，不许假装覆盖）：本工具**不跑剧本演出**（对话/镜头/运镜），
## 演出与观感由每章手测清单兜底（DEVELOPMENT.md §8）。
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const ContentRegistry = preload("res://scripts/systems/assembly/content_registry.gd")
const StoryDigestClass = preload("res://scripts/systems/script/story_digest.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const DEFAULT_PATH: String = "res://tests/fixtures/volume_digest.json"
const SEEDS: int = 3
const MAX_STEPS: int = 4000

var _checks: int = 0
var _failures: int = 0
## 卷过滤表：volume -> Array[int]（该卷只跑哪些 seed 序号；没有条目 = 该卷全跑）
var _seed_filter: Dictionary = {}
## 关卡过滤表：volume -> Array[String]（该卷只跑哪些关卡；没有条目 = 全跑）
var _level_filter: Dictionary = {}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "compare"
	var path: String = args[1] if args.size() > 1 else DEFAULT_PATH
	var only: PackedStringArray = PackedStringArray()
	for index: int in range(2, args.size()):
		var token: String = args[index]
		var parts: PackedStringArray = token.split("@")
		# token 形式：卷@seed / 卷/关卡@seed（越拆越细 → 更多进程并行，墙钟更短，AGENTS §10.2-7）
		var head: String = parts[0]
		var volume_name: String = head.split("/")[0]
		if not only.has(volume_name):
			only.append(volume_name)
		if head.contains("/"):
			var picked_levels: Array = _level_filter.get(volume_name, []) as Array
			var level_token: String = head.split("/")[1]
			if not picked_levels.has(level_token):
				picked_levels.append(level_token)
			_level_filter[volume_name] = picked_levels
		if parts.size() > 1:
			var picked: Array = _seed_filter.get(volume_name, []) as Array
			picked.append(int(parts[1]))
			_seed_filter[volume_name] = picked
	if only.size() > 0:
		print("digest 卷过滤：只跑 %s" % ", ".join(only))
	var current: Dictionary = _record_all(only)
	if mode == "save":
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(current, "  "))
		file.close()
		print("digest 基线已保存：%s（%d 卷）" % [path, (current.get("volumes", {}) as Dictionary).size()])
	elif mode == "compare":
		_compare(current, path, only)
	else:
		_fail("未知模式：" + mode)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _record_all(only: PackedStringArray = PackedStringArray()) -> Dictionary:
	var manifest: Dictionary = ConfigLoader.read_json("res://data/content_manifest.json")
	var volumes: Dictionary = manifest.get("volumes", {}) as Dictionary
	var out: Dictionary = {}
	for volume: String in volumes:
		if volume == "shared":
			continue
		if only.size() > 0 and not only.has(volume):
			continue
		var entry: Dictionary = volumes[volume] as Dictionary
		var levels: Dictionary = {}
		var seeds: Array = _seed_filter.get(volume, []) as Array
		var wanted_levels: Array = _level_filter.get(volume, []) as Array
		for level_id: Variant in (entry.get("levels", []) as Array):
			if wanted_levels.size() > 0 and not wanted_levels.has(str(level_id)):
				continue
			levels[str(level_id)] = _record_level(str(level_id), seeds)
		out[volume] = levels
	return {"schema_version": 1, "volumes": out}


func _record_level(level_id: String, seed_indexes: Array = []) -> Dictionary:
	var path: String = "res://data/maps/%s.json" % level_id
	var level_data: Dictionary = ContentRegistry.load_level_json(path)
	var base: Dictionary = _roster_data(level_data)
	var games: Array = []
	for index: int in SEEDS:
		if seed_indexes.size() > 0 and not seed_indexes.has(index):
			continue
		var data: Dictionary = base.duplicate(true)
		var seed_value: int = 20261206 + index * 131
		data["seed"] = seed_value
		games.append(_record_one(data, seed_value, level_id))
	# 剧本控制流（边界③）：战斗 digest 把 script 整段删掉了，剧本回归在自己的门禁里看不见。
	return {"scenario": path, "seeds": SEEDS, "games": games,
		"story": StoryDigestClass.of_level(level_data)}


## 把「本关出场名单」（units + 各波次 units）压成一份可直接对局的数据：
## 章节 digest 要覆盖的是**本章的兵种/武器/地形**，不是剧本演出，所以：
##   · 波次单位并入 units（否则开局无敌人会立刻判胜，digest 变成空壳）
##   · 去掉 targets 与 script（靶场型胜利条件/剧本触发不参与本 digest）
## 覆盖边界见文件头：演出与观感由手测清单兜底。
func _roster_data(level: Dictionary) -> Dictionary:
	var data: Dictionary = level.duplicate(true)
	var flat: Array = (data.get("units", []) as Array).duplicate(true)
	for wave: Variant in (data.get("waves", []) as Array):
		if wave is Dictionary:
			for unit: Variant in ((wave as Dictionary).get("units", []) as Array):
				flat.append(unit)
	data["units"] = flat
	data["waves"] = []
	data.erase("targets")
	data["script"] = {}
	return data


## 只有名单里出现 start_hediffs 时才绑定 HediffRegistry：
## 保持 vol1/vol2 既有 digest 行为与基线一个字节不变（无条件绑定会让旧卷 AI 用出 Hediff 技能，基线漂移）。
func _needs_hediff_lookup(data: Dictionary) -> bool:
	for unit_raw: Variant in (data.get("units", []) as Array):
		if not (unit_raw is Dictionary):
			continue
		var start_ids: Variant = (unit_raw as Dictionary).get("start_hediffs", [])
		if start_ids is Array and (start_ids as Array).size() > 0:
			return true
	return false


func _record_one(data: Dictionary, seed_value: int, level_id: String) -> Dictionary:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var needs_hediff_lookup: bool = _needs_hediff_lookup(data)
	var scenario: BattleScenario = BattleScenario.from_dict(data, balance, registry)
	var hediffs: HediffRegistryClass = null
	if scenario != null and needs_hediff_lookup:
		hediffs = HediffRegistryClass.new()
		if not hediffs.load_all():
			_check("%s seed %d HediffRegistry 加载" % [level_id, seed_value], false)
			return {"seed": seed_value, "error": "Hediff 注册失败"}
		scenario.hediff_lookup = Callable(hediffs, "get_definition")
	_check("%s seed %d 装配无错（%s）" % [level_id, seed_value,
		str(scenario.errors if scenario != null else "null")], scenario != null and not scenario.has_errors())
	if scenario == null or scenario.has_errors():
		return {"seed": seed_value, "error": "装配失败"}
	var session: BattleSession = scenario.make_session()
	_check("%s seed %d 初始状态无错（%s）" % [level_id, seed_value, str(scenario.errors)],
		not scenario.has_errors())
	if scenario.has_errors():
		return {"seed": seed_value, "error": "装配失败"}
	var finder: BattlePathfinder = scenario.make_pathfinder()
	var driver: AiDriver = AiDriver.new(balance, AiWeights.load_from())
	var flow: Array[String] = []
	var decisions: Array[String] = []
	var steps: int = 0
	while not session.is_over() and steps < MAX_STEPS:
		steps += 1
		var state: int = session.advance()
		_drain(session, flow)
		if state == BattleSession.State.BATTLE_OVER:
			break
		if state != BattleSession.State.WAITING_INPUT:
			break
		var actor: UnitState = session.current_unit()
		var decision: AiDecision = driver.submit_one(session, scenario, finder)
		decisions.append("%d:%s" % [actor.unit_id if actor != null else -1, AiDecision.kind_name(decision.kind)])
		# AI 没真正提交动作（例如只想瞄准）时必须结束该单位的回合，否则会原地打转（flow_snapshot 同款保护）
		if decision.kind == AiDecision.Kind.END_TURN or not driver.last_submitted:
			session.end_turn()
	var final: Array[String] = []
	for unit: UnitState in scenario.units:
		final.append("%d:%d:%d:%d:%d:%s" % [unit.unit_id, unit.side, unit.get_hp(), unit.get_ap(),
			unit.get_max_hp(), str(scenario.grid.get_cell_of(unit.unit_id))])
	var digest: String = _sha(["flow:" + ";".join(flow), "decisions:" + ";".join(decisions),
		"final:" + ";".join(final), "over:" + str(session.is_over()), "steps:" + str(steps)])
	_check("%s seed %d 对局在 MAX_STEPS 内结束（steps=%d over=%s）" % [level_id, seed_value, steps, str(session.is_over())],
		session.is_over() and steps < MAX_STEPS)
	return {"seed": seed_value, "steps": steps, "over": session.is_over(),
		"flow_count": flow.size(), "rounds": session.round_number(), "digest": digest}


func _drain(session: BattleSession, flow: Array[String]) -> void:
	for event: BattleEvent in session.drain_events():
		flow.append("%d:%s:%d:%d:%.4f:%s" % [event.kind, BattleEvent.kind_name(event.kind),
			event.unit_id, event.other_id, event.amount, event.text])


func _sha(parts: Array[String]) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for part: String in parts:
		ctx.update((part + "\n").to_utf8_buffer())
	return ctx.finish().hex_encode()


func _compare(current: Dictionary, path: String, only: PackedStringArray = PackedStringArray()) -> void:
	if not FileAccess.file_exists(path):
		_fail("基线不存在：%s（先跑 save）" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		_fail("基线损坏：%s" % path)
		return
	var expected: Dictionary = (parsed as Dictionary).get("volumes", {}) as Dictionary
	var current_volumes: Dictionary = current.get("volumes", {}) as Dictionary
	for volume: String in current_volumes:
		if not expected.has(volume):
			_fail("基线缺卷：%s（新增章节要更新基线）" % volume)
			continue
		var want: Dictionary = expected[volume] as Dictionary
		var got: Dictionary = current_volumes[volume] as Dictionary
		for level_id: String in got:
			if not want.has(level_id):
				_fail("%s/%s 不在基线里" % [volume, level_id])
				continue
			_compare_level(volume, level_id, got[level_id] as Dictionary, want[level_id] as Dictionary,
				_seed_filter.has(volume) or _level_filter.has(volume))
	for volume: String in expected:
		if not current_volumes.has(volume):
			if only.size() > 0 and not only.has(volume):
				continue
			_fail("基线多出卷：%s" % volume)


func _compare_level(volume: String, level_id: String, got: Dictionary, want: Dictionary, subset: bool = false) -> void:
	var current_games: Array = got.get("games", []) as Array
	var expected_games: Array = want.get("games", []) as Array
	if not subset and current_games.size() != expected_games.size():
		_fail("%s/%s 对局数变化（%d vs %d）" % [volume, level_id, current_games.size(), expected_games.size()])
		return
	for index: int in current_games.size():
		var a: Dictionary = current_games[index] as Dictionary
		# 按 seed 值配对（不是按数组下标）：卷/seed 过滤跑出来的子集也能正确对拍。
		var b: Dictionary = {}
		for candidate: Variant in expected_games:
			if int((candidate as Dictionary).get("seed", 0)) == int(a.get("seed", 0)):
				b = candidate as Dictionary
				break
		if b.is_empty():
			_fail("%s/%s seed %d 不在基线里" % [volume, level_id, int(a.get("seed", 0))])
			continue
		var same: bool = str(a.get("digest", "")) == str(b.get("digest", ""))
		_checks += 1
		if same:
			print("  OK   %s/%s seed %d digest 一致" % [volume, level_id, int(a.get("seed", 0))])
		else:
			_failures += 1
			print("  FAIL %s/%s seed %d digest 变了（steps %s→%s）" % [
				volume, level_id, int(a.get("seed", 0)), str(b.get("steps", "?")), str(a.get("steps", "?"))])
	_compare_story(volume, level_id, got.get("story", {}) as Dictionary, want.get("story", {}) as Dictionary)


## 剧本控制流对照（边界③ 2026-12-07）：动作序列 / 章节边界 / 等待条件 / SKIP 补跑摘要。
## 覆盖边界：**不渲染**（镜头/CG/台词时长/音效观感）；观感由每章手测清单兜底。
func _compare_story(volume: String, level_id: String, got: Dictionary, want: Dictionary) -> void:
	if want.is_empty():
		_fail("%s/%s 基线缺 story 段（剧本控制流没被记录：重新跑 save 生成基线）" % [volume, level_id])
		return
	_checks += 1
	if str(got.get("digest", "")) == str(want.get("digest", "")):
		print("  OK   %s/%s 剧本控制流 digest 一致" % [volume, level_id])
	else:
		_failures += 1
		print("  FAIL %s/%s 剧本控制流变了（动作 %s→%s 条，ticks %s→%s，stuck %s→%s）" % [
			volume, level_id, str(want.get("log_size", "?")), str(got.get("log_size", "?")),
			str(want.get("ticks", "?")), str(got.get("ticks", "?")),
			str(want.get("stuck", "?")), str(got.get("stuck", "?"))])
	_checks += 1
	if bool(got.get("stuck", false)):
		_failures += 1
		print("  FAIL %s/%s 剧本走不完（卡在 %s %s）" % [volume, level_id,
			str(got.get("stuck_at", {}).get("chapter", "?")), str(got.get("stuck_at", {}).get("wait", "?"))])
	else:
		print("  OK   %s/%s 剧本能走完（%d 章 / %d 条动作/等待）" % [volume, level_id,
			(got.get("chapters", []) as Array).size(), int(got.get("log_size", 0))])


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _fail(message: String) -> void:
	_checks += 1
	_failures += 1
	print("  FAIL " + message)
