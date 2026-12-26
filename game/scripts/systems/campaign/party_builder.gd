class_name PartyBuilder
extends RefCounted

const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")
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
			return _clean_equipment_value(unit.get("main_weapon", ""))
	var summary: Dictionary = unit_summary(config)
	return _clean_equipment_value(summary.get("weapon_hint", ""))


## 单位默认四件套（主武器/副武器/护甲/小道具）。关卡可覆盖主武器。
func default_loadout_of(config: String) -> Dictionary:
	# 主武器优先级：关卡覆盖（units[].main_weapon）→ **单位配置里的 equipment.main** → 摘要的 weapon_hint。
	# 单位配置才是预设的唯一真相：关卡只写 main_weapon 用于「刻意换一把」，
	# 写空字符串等于把预设抹掉（第二关就是这么写出「阿廖莎没有主武器」的，用户 2026-12-13 报障）。
	var equipment: Dictionary = {}
	var path: String = "res://data/units/%s.json" % config
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			equipment = (parsed as Dictionary).get("equipment", {}) as Dictionary
	var main: String = default_weapon_of(config)
	if main.is_empty():
		main = _clean_equipment_value(equipment.get("main", ""))
	if main.is_empty():
		main = _clean_equipment_value(unit_summary(config).get("weapon_hint", ""))
	return {
		"main": main,
		"side": _clean_equipment_value(equipment.get("side", "")),
		"armor": _clean_equipment_value(equipment.get("armor", "")),
		"gear": _clean_equipment_value(equipment.get("gear", "")),
	}


## JSON 的 equipment 允许 null（例：阿廖莎 armor/gear 为 null）；统一成空串，避免 str(null) 写出 "<null>"。
static func _clean_equipment_value(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" else text


func unit_summary(config: String, extra: Dictionary = {}) -> Dictionary:
	var path: String = "res://data/units/%s.json" % config
	if not FileAccess.file_exists(path):
		errors.append("找不到单位配置：%s" % config)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("单位配置不是 JSON 对象：%s" % config)
		return {}
	var unit: Dictionary = ContentRegistryClass.expand_skills(parsed)
	var loadout: Dictionary = default_loadout_of(config)
	unit["weapon"] = str(extra.get("weapon", loadout["main"]))
	unit["loadout"] = loadout
	unit["cell"] = cell_of(config)
	return unit


## 组装 party（存档用）。loadouts: {config: {main, side, armor, gear}}；
## 兼容旧调用 {config: weapon_id}；缺省用单位/关卡默认。
func build_party(loadouts: Dictionary = {}, allow_dev_only: bool = false) -> Array[Dictionary]:
	errors.clear()
	var party: Array[Dictionary] = []
	for config: String in selected:
		if not FileAccess.file_exists("res://data/units/%s.json" % config):
			errors.append("队伍里有不存在的单位：%s" % config)
			continue
		var defaults: Dictionary = default_loadout_of(config)
		var raw: Variant = loadouts.get(config, null)
		var picked: Dictionary = defaults.duplicate()
		if raw is String:
			picked["main"] = str(raw)
		elif raw is Dictionary:
			for key: String in ["main", "side", "armor", "gear"]:
				if (raw as Dictionary).has(key):
					picked[key] = str((raw as Dictionary).get(key, ""))
		var weapon: String = str(picked.get("main", ""))
		if weapon.is_empty():
			errors.append("%s 没有主武器" % config)
			continue
		# 开发者模式专属装备：非开发者模式拒绝装配（UI 列表隐藏 + 出击校验拒绝）
		var dev_reject: bool = false
		for pair: Array in [["main", "武器"], ["side", "武器"], ["armor", "护具"], ["gear", "小道具"]]:
			var slot: String = str(pair[0])
			var item_id: String = str(picked.get(slot, ""))
			if item_id.is_empty() or allow_dev_only:
				continue
			var folder: String = "weapons" if slot in ["main", "side"] else "equipments"
			var path: String = "res://data/%s/%s.json" % [folder, item_id]
			if not FileAccess.file_exists(path):
				continue
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary and bool((parsed as Dictionary).get("dev_only", false)):
				errors.append("%s 使用了开发者模式专属%s %s（需在主页开启开发者模式）" % [config, str(pair[1]), item_id])
				dev_reject = true
		if dev_reject:
			continue
		party.append({
			"config": config,
			"main_weapon": weapon,
			"side_weapon": str(picked.get("side", "")),
			"armor": str(picked.get("armor", "")),
			"gear": str(picked.get("gear", "")),
			"cell": cell_of(config),
		})
	for required: String in required_units:
		if not selected.has(required):
			errors.append("必需单位 %s 没被选中" % required)
	for message: String in errors:
		push_error("PartyBuilder: " + message)
	return party


## 校验：本关是否可以出击
func can_launch(loadouts: Dictionary = {}, allow_dev_only: bool = false) -> bool:
	var party: Array[Dictionary] = build_party(loadouts, allow_dev_only)
	if not errors.is_empty():
		return false
	return party.size() > 0
