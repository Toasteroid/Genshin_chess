class_name SaveData
extends RefCounted
## P1 存档数据契约（唯一所有者：本类）。
## 只负责"一份存档里有什么"与"是否合法"；读写槽位在 SaveStore。

const VERSION: int = 1

var version: int = VERSION
var slot: int = 1
## 自定义存档名（空 = 界面回落到关卡名/章节）
var name: String = ""
var level_id: String = ""
var map_path: String = ""
var seed: int = 0
## [{config: String, main_weapon: String, cell: Vector2i}]
var party: Array[Dictionary] = []
## {cleared: [level_id], unlocked: [level_id]}
var progress: Dictionary = {"cleared": [], "unlocked": []}
## 战斗中快照（空字典 = 不在战斗中）
var battle: Dictionary = {}
var updated_at: String = ""
## 校验失败原因（from_dict 填充；is_valid() 为 false 时非空）
var errors: Array[String] = []

var _last_error: String = ""


## 用实例方法而不是 static（GDScript 在静态函数里引用自己的 class_name 需要全局类缓存；
## headless 跑测试时新脚本可能还没被收录 → 编译失败。与项目里其它 load_from_dict 的写法一致）。
func load_from_dict(data: Dictionary) -> bool:
	version = int(data.get("version", 0))
	slot = int(data.get("slot", 0))
	name = str(data.get("name", ""))
	level_id = str(data.get("level_id", ""))
	map_path = str(data.get("map_path", ""))
	seed = int(data.get("seed", 0))
	updated_at = str(data.get("updated_at", ""))
	battle = data.get("battle", {}) if data.get("battle", {}) is Dictionary else {}
	progress = data.get("progress", {"cleared": [], "unlocked": []})
	party.clear()
	for entry: Variant in data.get("party", []):
		if not (entry is Dictionary):
			continue
		var cell_raw: Variant = entry.get("cell", [])
		var cell: Vector2i = Vector2i.ZERO
		if cell_raw is Array and (cell_raw as Array).size() == 2:
			# JSON 里的数字会变成 float：统一转回 int，避免 Vector2i/数组比较踩坑
			cell = Vector2i(int((cell_raw as Array)[0]), int((cell_raw as Array)[1]))
		party.append({
			"config": str(entry.get("config", "")),
			"main_weapon": str(entry.get("main_weapon", "")),
			"side_weapon": str(entry.get("side_weapon", "")),
			"armor": str(entry.get("armor", "")),
			"gear": str(entry.get("gear", "")),
			"cell": cell,
		})
	_validate()
	return is_valid()


func to_dict() -> Dictionary:
	return {
		"version": version,
		"slot": slot,
		"name": name,
		"level_id": level_id,
		"map_path": map_path,
		"seed": seed,
		"party": _party_to_json(),
		"progress": progress.duplicate(true),
		"battle": battle.duplicate(true),
		"updated_at": updated_at,
	}


func _party_to_json() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in party:
		var cell: Vector2i = entry.get("cell", Vector2i.ZERO)
		out.append({
			"config": str(entry.get("config", "")),
			"main_weapon": str(entry.get("main_weapon", "")),
			"side_weapon": str(entry.get("side_weapon", "")),
			"armor": str(entry.get("armor", "")),
			"gear": str(entry.get("gear", "")),
			"cell": [cell.x, cell.y],
		})
	return out


func is_valid() -> bool:
	return errors.is_empty()


func last_error() -> String:
	return _last_error


## 加入一名出战成员；同一配置只能出现一次。
func add_party_member(config: String, main_weapon: String, cell: Vector2i,
		side_weapon: String = "", armor: String = "", gear: String = "") -> bool:
	if config.is_empty():
		return _fail("成员 config 不能为空")
	if main_weapon.is_empty():
		return _fail("%s 的主武器不能为空" % config)
	for entry: Dictionary in party:
		if str(entry.get("config", "")) == config:
			return _fail("%s 已经在队伍里了" % config)
	party.append({
		"config": config, "main_weapon": main_weapon,
		"side_weapon": side_weapon, "armor": armor, "gear": gear, "cell": cell,
	})
	_last_error = ""
	return true


func party_configs() -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in party:
		out.append(str(entry.get("config", "")))
	return out


func mark_cleared(cleared_level: String) -> void:
	var cleared: Array = progress.get("cleared", [])
	if not cleared.has(cleared_level):
		cleared.append(cleared_level)
	progress["cleared"] = cleared


func _fail(reason: String) -> bool:
	_last_error = reason
	push_warning("SaveData: " + reason)
	return false


func _validate() -> void:
	errors.clear()
	if version != VERSION:
		errors.append("存档版本不匹配：期望 %d，实际 %d" % [VERSION, version])
	if level_id.is_empty():
		errors.append("缺少 level_id")
	var seen: Dictionary = {}
	for index: int in party.size():
		var entry: Dictionary = party[index]
		var config: String = str(entry.get("config", ""))
		var weapon: String = str(entry.get("main_weapon", ""))
		var cell: Variant = entry.get("cell", Vector2i.ZERO)
		if config.is_empty():
			errors.append("队伍第 %d 项缺少 config" % index)
		elif seen.has(config):
			errors.append("队伍里 %s 重复" % config)
		seen[config] = true
		if weapon.is_empty():
			errors.append("队伍 %s 缺少 main_weapon" % config)
		if not (cell is Vector2i):
			errors.append("队伍 %s 的 cell 不是 Vector2i" % config)
	if not (progress.get("cleared", []) is Array):
		errors.append("progress.cleared 不是数组")
	if not (progress.get("unlocked", []) is Array):
		errors.append("progress.unlocked 不是数组")
