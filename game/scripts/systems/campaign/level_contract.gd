class_name LevelContract
extends RefCounted
## 关卡 v2 契约（P1）：地图引用 / 编队来源 / 必需单位 / 敌人波次与位阶。
## 只负责"关卡数据长什么样、是否合法"；波次执行在战斗流程里（P4）。

const VALID_SOURCES: Array[String] = ["party", "fixed"]
const VALID_RANKS: Array[String] = ["Normal", "Elite", "Inscribed", "BOSS"]
const VALID_TRIGGERS: Array[String] = ["flow_start", "start", "wave_cleared", "turn", "region_entered"]
## 难度标记（关卡 JSON 顶层字段 difficulty；normal=普通、hard=高难度、epic=史诗级（金色））。
## 高难度驱动：选关红卡/发光、选人警告、敌情简报按钮（T12）；BGM 区分由高难度关卡自己的剧本 bgm 数据声明。
## epic 由用户 2026-12-31 确认新增：与 hard 同属「高难度」（is_high_difficulty 为真），另给金色样式 + 史诗标记。
const VALID_DIFFICULTIES: Array[String] = ["normal", "hard", "epic"]

var id: String = ""
var title: String = ""
var grid_size: Vector2i = Vector2i.ZERO
var seed: int = 0
var map_res: String = ""
var player_units_source: String = ""
var required_units: Array[String] = []
var auto_units: Array[String] = []
## [{unit_id, config, side, cell: Vector2i, main_weapon, rank}]
var units: Array[Dictionary] = []
## [{id, trigger, trigger_type, scripted, units: [{config, side, cell, rank}]}]
var waves: Array[Dictionary] = []
## 关卡级单位限制（config_id -> {actions: [...], skills: {only/except/extra}}）
## 只描述「本关禁用什么、只给什么」；执行在 BattleScenario 装配期（公用层）。
var restrictions: Dictionary = {}
## 关卡难度（normal / hard；缺省 normal，旧关卡数据零改动）。
var difficulty: String = "normal"
## 剧本待机单位 id（script.idle_units；战斗装配 BattleScenario 读同一字段打 scripted_idle）。
## 敌情简报必须同源排除这些单位（训练假人才不算敌军）。
var idle_unit_ids: Array[int] = []
var errors: Array[String] = []


func load_from_file(path: String) -> bool:
	errors.clear()
	if not FileAccess.file_exists(path):
		errors.append("关卡文件不存在：%s" % path)
		push_error("LevelContract: " + errors[0])
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("打开关卡文件失败：%s" % path)
		push_error("LevelContract: " + errors[0])
		return false
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		errors.append("关卡 JSON 解析失败：%s" % path)
		push_error("LevelContract: " + errors[0])
		return false
	return load_from_dict(parsed, path)


func load_from_dict(data: Dictionary, source_path: String = "") -> bool:
	errors.clear()
	units.clear()
	waves.clear()
	required_units.clear()
	auto_units.clear()
	idle_unit_ids.clear()
	id = str(data.get("id", ""))
	title = str(data.get("title", ""))
	map_res = str(data.get("map", ""))
	# 合并导出的单文件没有 map 字段：文件自身就是地图，Campaign 可直接引用
	if map_res.is_empty() and not source_path.is_empty() and (data.has("size") or data.has("layers")):
		map_res = source_path
	seed = int(data.get("seed", 0))
	player_units_source = str(data.get("player_units_source", "fixed"))
	difficulty = str(data.get("difficulty", "normal"))
	var script_raw: Variant = data.get("script", {})
	if script_raw is Dictionary:
		for raw_id: Variant in ((script_raw as Dictionary).get("idle_units", []) as Array):
			idle_unit_ids.append(int(raw_id))
	var size_raw: Variant = data.get("grid_size", [])
	if size_raw is Array and (size_raw as Array).size() == 2:
		grid_size = Vector2i(int((size_raw as Array)[0]), int((size_raw as Array)[1]))
	for entry: Variant in data.get("required_units", []):
		required_units.append(str(entry))
	for entry: Variant in data.get("auto_units", []):
		auto_units.append(str(entry))
	_parse_units(data.get("units", []))
	_parse_waves(data.get("waves", []))
	_parse_restrictions(data.get("restrictions", {}))
	_validate()
	for message: String in errors:
		push_error("LevelContract(%s): %s" % [id, message])
	return errors.is_empty()


func _parse_units(raw: Variant) -> void:
	for entry: Variant in raw if raw is Array else []:
		if not (entry is Dictionary):
			continue
		var cell_raw: Variant = entry.get("cell", [])
		var cell: Vector2i = Vector2i(-1, -1)
		if cell_raw is Array and (cell_raw as Array).size() == 2:
			cell = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
		units.append({
			"unit_id": int(entry.get("unit_id", 0)),
			"config": str(entry.get("config", "")),
			"side": str(entry.get("side", "")),
			"cell": cell,
			"main_weapon": str(entry.get("main_weapon", "")),
			"rank": str(entry.get("rank", "Normal")),
		})


## 关卡级单位限制：允许的键只有 actions / skills（skills 下只有 only/except/extra）。
## 多写的键一律报错 —— 数据写错时必须有人喊，不能静默忽略（AGENTS §11）。
func _parse_restrictions(raw: Variant) -> void:
	restrictions.clear()
	if raw == null:
		return
	if not (raw is Dictionary):
		errors.append("restrictions 必须是对象（config_id -> 限制）")
		return
	for key: Variant in (raw as Dictionary).keys():
		var config_id: String = str(key)
		var block: Variant = (raw as Dictionary)[key]
		if not (block is Dictionary):
			errors.append("restrictions[%s] 必须是对象" % config_id)
			continue
		var typed: Dictionary = (block as Dictionary).duplicate(true)
		restrictions[config_id] = typed
		for block_key: Variant in typed.keys():
			var name: String = str(block_key)
			if name != "actions" and name != "skills":
				errors.append("restrictions[%s] 有未知字段：%s（只允许 actions / skills）" % [config_id, name])
		var actions_raw: Variant = typed.get("actions", [])
		if not (actions_raw is Array):
			errors.append("restrictions[%s].actions 必须是数组" % config_id)
		var skills_raw: Variant = typed.get("skills", {})
		if not (skills_raw is Dictionary):
			errors.append("restrictions[%s].skills 必须是对象" % config_id)
			continue
		for skills_key: Variant in (skills_raw as Dictionary).keys():
			var mode: String = str(skills_key)
			if mode != "only" and mode != "except" and mode != "extra":
				errors.append("restrictions[%s].skills 有未知模式：%s（只允许 only / except / extra）" % [config_id, mode])
			elif not ((skills_raw as Dictionary)[skills_key] is Array):
				errors.append("restrictions[%s].skills.%s 必须是数组" % [config_id, mode])


func _parse_waves(raw: Variant) -> void:
	for entry: Variant in raw if raw is Array else []:
		if not (entry is Dictionary):
			continue
		var trigger: Dictionary = entry.get("trigger", {})
		var wave_units: Array[Dictionary] = []
		for unit_entry: Variant in entry.get("units", []):
			if not (unit_entry is Dictionary):
				continue
			var cell_raw: Variant = unit_entry.get("cell", [])
			var cell: Vector2i = Vector2i(-1, -1)
			if cell_raw is Array and (cell_raw as Array).size() == 2:
				cell = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
			wave_units.append({
				"config": str(unit_entry.get("config", "")),
				"side": str(unit_entry.get("side", "ENEMY")),
				"cell": cell,
				"rank": str(unit_entry.get("rank", "Normal")),
			})
		waves.append({
			"id": int(entry.get("id", 0)),
			"trigger": trigger,
			"trigger_type": str(trigger.get("type", "")),
			"scripted": str(entry.get("scripted", "")),
			"units": wave_units,
		})


func wave_by_id(wave_id: int) -> Dictionary:
	for wave: Dictionary in waves:
		if int(wave.get("id", -1)) == wave_id:
			return wave
	return {}


func config_list() -> Array[String]:
	var out: Array[String] = []
	for unit: Dictionary in units:
		out.append(str(unit.get("config", "")))
	return out


func enemy_count() -> int:
	var total: int = 0
	for wave: Dictionary in waves:
		total += (wave.get("units", []) as Array).size()
	return total


func unit_config_of(config: String) -> Dictionary:
	var path: String = "res://data/units/%s.json" % config
	if config.is_empty() or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func missing_unit_configs() -> Array[String]:
	var missing: Array[String] = []
	for unit: Dictionary in units:
		var config: String = str(unit.get("config", ""))
		if not FileAccess.file_exists("res://data/units/%s.json" % config):
			missing.append(config)
	for wave: Dictionary in waves:
		for unit: Dictionary in wave.get("units", []):
			var config: String = str(unit.get("config", ""))
			if not FileAccess.file_exists("res://data/units/%s.json" % config):
				missing.append(config)
	return missing


func is_valid() -> bool:
	return errors.is_empty()


func is_high_difficulty() -> bool:
	return difficulty == "hard" or difficulty == "epic"


## 史诗级（金色）：只有 epic 档位（用户 2026-12-31）。
func is_epic() -> bool:
	return difficulty == "epic"


## 只读文件难度（选关页用；走同一套契约解析/校验，不另立第二份 difficulty 口径）。
## 返回 "normal" / "hard" / "epic"（文件坏了按 normal，且 load_from_file 已经 push_error）。
static func difficulty_file(path: String) -> String:
	var contract: LevelContract = LevelContract.new()
	if not contract.load_from_file(path):
		return "normal"
	return contract.difficulty


static func is_high_difficulty_file(path: String) -> bool:
	var contract: LevelContract = LevelContract.new()
	if not contract.load_from_file(path):
		return false
	return contract.is_high_difficulty()


func _validate() -> void:
	if id.is_empty():
		errors.append("缺少 id")
	if grid_size.x <= 0 or grid_size.y <= 0:
		errors.append("grid_size 无效：%s" % grid_size)
	if map_res.is_empty() or not map_res.begins_with("res://"):
		errors.append("map 必须是 res:// 路径")
	elif not FileAccess.file_exists(map_res):
		errors.append("地图文件不存在：%s" % map_res)
	if not VALID_SOURCES.has(player_units_source):
		errors.append("玩家单位来源非法：%s（应为 party / fixed）" % player_units_source)
	if not VALID_DIFFICULTIES.has(difficulty):
		errors.append("难度标记非法：%s（应为 normal / hard / epic）" % difficulty)
	var seen_ids: Dictionary = {}
	for unit: Dictionary in units:
		var unit_id: int = int(unit.get("unit_id", 0))
		if unit_id <= 0:
			errors.append("初始单位 unit_id 必须 > 0")
		elif seen_ids.has(unit_id):
			errors.append("重复的单位 id：%d" % unit_id)
		seen_ids[unit_id] = true
		var side: String = str(unit.get("side", ""))
		if side != "PLAYER" and side != "ENEMY":
			errors.append("单位 %d 的 side 非法：%s" % [unit_id, side])
		if str(unit.get("main_weapon", "")).is_empty():
			# 单文件导出里敌人可能没有 roster 武器：BattleScenario 会回落到单位配置的装备
			push_warning("LevelContract(%s): 单位 %d 未写 main_weapon，将回落到单位配置" % [id, unit_id])
		if not _cell_inside(unit.get("cell", Vector2i(-1, -1))):
			errors.append("单位 %d 的格子越界：%s" % [unit_id, unit.get("cell", Vector2i(-1, -1))])
		if not VALID_RANKS.has(str(unit.get("rank", "Normal"))):
			errors.append("单位 %d 的位阶非法：%s" % [unit_id, unit.get("rank", "")])
	for required: String in required_units:
		if not config_list().has(required) and not auto_units.has(required):
			errors.append("必需单位 %s 既不在初始单位里，也不在自动加入名单里" % required)
	for auto: String in auto_units:
		if not config_list().has(auto):
			errors.append("自动加入单位 %s 不在初始单位里" % auto)
	var wave_ids: Dictionary = {}
	for wave: Dictionary in waves:
		var wave_id: int = int(wave.get("id", 0))
		if wave_id <= 0:
			errors.append("波次 id 必须 > 0")
		elif wave_ids.has(wave_id):
			errors.append("重复的波次 id：%d" % wave_id)
		wave_ids[wave_id] = true
		var trigger_type: String = str(wave.get("trigger_type", ""))
		if not VALID_TRIGGERS.has(trigger_type):
			errors.append("波次 %d 的触发方式非法：%s" % [wave_id, trigger_type])
		if trigger_type == "region_entered":
			var trigger: Dictionary = wave.get("trigger", {}) as Dictionary
			var cells_raw: Variant = trigger.get("cells", null)
			if not (cells_raw is Array) or (cells_raw as Array).is_empty():
				errors.append("波次 %d 的 region_entered 缺少 cells（非空的 [x,y] 列表）" % wave_id)
			elif cells_raw is Array:
				for raw_cell: Variant in (cells_raw as Array):
					if not (raw_cell is Array) or (raw_cell as Array).size() != 2:
						errors.append("波次 %d 的 region_entered.cells 有非法格：%s" % [wave_id, str(raw_cell)])
						break
					if not _cell_inside(Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1]))):
						errors.append("波次 %d 的 region_entered.cells 越界：%s" % [wave_id, str(raw_cell)])
						break
			var units_raw: Variant = trigger.get("units", [])
			if not (units_raw is Array):
				errors.append("波次 %d 的 region_entered.units 必须是数组（空 = 任意我方单位）" % wave_id)
			# after_wave（可选，用户 2026-12-30）：必须等该波清空后才允许本波触发（提前进带不刷）
			var after_raw: Variant = trigger.get("after_wave", 0)
			if int(after_raw) > 0 and (not wave_ids.has(int(after_raw)) or int(after_raw) == wave_id):
				errors.append("波次 %d 的 region_entered.after_wave 引用了不存在/自身的波次：%s" % [wave_id, str(after_raw)])
		var wave_units: Array = wave.get("units", [])
		if wave_units.is_empty():
			errors.append("波次 %d 没有单位" % wave_id)
		for unit: Dictionary in wave_units:
			if not VALID_RANKS.has(str(unit.get("rank", "Normal"))):
				errors.append("波次 %d 的位阶非法：%s" % [wave_id, unit.get("rank", "")])
			if not _cell_inside(unit.get("cell", Vector2i(-1, -1))):
				errors.append("波次 %d 的单位越界：%s" % [wave_id, unit.get("cell", Vector2i(-1, -1))])


func _cell_inside(cell_value: Variant) -> bool:
	if not (cell_value is Vector2i):
		return false
	var cell: Vector2i = cell_value
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y
