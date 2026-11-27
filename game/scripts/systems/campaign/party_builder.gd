class_name PartyBuilder
extends RefCounted
## P2 编队契约：从关卡契约算出「本关必须出场的人 + 可替换的人」，再组装成存档里的 party。
## 只做数据；UI 在 scripts/ui/party_select_page.gd。

const LevelContractClass = preload("res://scripts/systems/campaign/level_contract.gd")

var errors: Array[String] = []
## 不标注 LevelContract 类型：headless 里新脚本的全局类缓存可能还没收录（见 A-76 踩坑）
var level = null
## 不经选人、系统自动放入（阿廖莎）
var auto_units: Array[String] = []
## 本关必须出战（含自动加入的）
var required_units: Array[String] = []
## 玩家可以自由挑的（本关为空：两人都已被必需单位锁住）
var selectable: Array[String] = []
## 当前选择（默认 = 必需单位）
var selected: Array[String] = []


func prepare_from_file(level_path: String) -> bool:
	errors.clear()
	level = LevelContractClass.new()
	if not level.load_from_file(level_path):
		errors.append_array(level.errors)
		return false
	return _prepare()


func prepare_from_contract(contract) -> bool:
	errors.clear()
	level = contract
	if level == null:
		errors.append("没有关卡契约")
		return false
	return _prepare()


func _prepare() -> bool:
	auto_units = level.auto_units.duplicate()
	required_units = level.required_units.duplicate()
	selected = required_units.duplicate()
	selectable.clear()
	for config: String in required_units:
		if auto_units.has(config):
			continue
		selectable.append(config)
	for auto: String in auto_units:
		if not required_units.has(auto):
			errors.append("自动加入单位 %s 不在必需单位里" % auto)
	return errors.is_empty()


func is_locked(config: String) -> bool:
	return auto_units.has(config) or required_units.has(config)


func is_selected(config: String) -> bool:
	return selected.has(config)


## 关卡固定在这一格（P2 先不做自由摆位）
func cell_of(config: String) -> Vector2i:
	for unit: Dictionary in level.units:
		if str(unit.get("config", "")) == config:
			return unit.get("cell", Vector2i.ZERO)
	return Vector2i.ZERO


func default_weapon_of(config: String) -> String:
	for unit: Dictionary in level.units:
		if str(unit.get("config", "")) == config:
			return str(unit.get("main_weapon", ""))
	var summary: Dictionary = unit_summary(config)
	return str(summary.get("weapon_hint", ""))


func unit_summary(config: String, extra: Dictionary = {}) -> Dictionary:
	var path: String = "res://data/units/%s.json" % config
	if not FileAccess.file_exists(path):
		errors.append("找不到单位配置：%s" % config)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("单位配置不是 JSON 对象：%s" % config)
		return {}
	var unit: Dictionary = parsed
	unit["weapon"] = str(extra.get("weapon", default_weapon_of(config)))
	unit["cell"] = cell_of(config)
	return unit


## 组装 party（存档用）。weapons: {config: weapon_id}；缺武器 → 用关卡默认。
func build_party(weapons: Dictionary = {}) -> Array[Dictionary]:
	errors.clear()
	var party: Array[Dictionary] = []
	for config: String in selected:
		if not FileAccess.file_exists("res://data/units/%s.json" % config):
			errors.append("队伍里有不存在的单位：%s" % config)
			continue
		var weapon: String = str(weapons.get(config, default_weapon_of(config)))
		if weapon.is_empty():
			errors.append("%s 没有主武器" % config)
			continue
		party.append({"config": config, "main_weapon": weapon, "cell": cell_of(config)})
	for required: String in required_units:
		if not selected.has(required):
			errors.append("必需单位 %s 没被选中" % required)
	for message: String in errors:
		push_error("PartyBuilder: " + message)
	return party


## 校验：本关是否可以出击
func can_launch(weapons: Dictionary = {}) -> bool:
	var party: Array[Dictionary] = build_party(weapons)
	if not errors.is_empty():
		return false
	return party.size() > 0
