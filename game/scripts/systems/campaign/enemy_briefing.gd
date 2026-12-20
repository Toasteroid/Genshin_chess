class_name EnemyBriefing
extends RefCounted
## 敌情简报（纯数据，T12）：从关卡契约自动统计敌军类型与数量、量词、Inscribed/BOSS 威胁。
## 数据来源 = LevelContract（units + waves）；排除 script.idle_units（与 BattleScenario 的 scripted_idle 同一字段）。
## 格式口径 = 剧本 md 的第 1 部分（量词对应人数）+ 第 2 部分（大型单位威胁）。
## 不写死任何关卡/敌人名字；不读 UI/战斗状态。

const QUANTIFIER_RULES: Array = [
	{"max": 2, "label": "极少"},
	{"max": 5, "label": "一些"},
	{"max": 8, "label": "一群"},
	{"max": 12, "label": "成建制"},
	{"max": 999999, "label": "不计其数"},
]
const HEADER: String = "你的侦察兵报告如是说：目标地址出现"
const THREAT_TEMPLATE: String = "顺便一提：你的侦察兵报告了其中%s令人难以忽视的威胁，%s巨大的威胁。"
const RANK_MAJOR: String = "Inscribed"
const RANK_BOSS: String = "BOSS"


static func quantifier_for(count: int) -> String:
	for rule: Dictionary in QUANTIFIER_RULES:
		if count <= int(rule["max"]):
			return str(rule["label"])
	return "不计其数"


## 返回 {ok, error, entries:[{config,name,count,quantifier}], lines, text, total,
##        excluded_idle, has_inscribed, has_boss}。
## 失败（空契约/无契约）返回 ok=false + error，由 UI 双通道显示，不静默。
static func build(contract: LevelContract) -> Dictionary:
	if contract == null:
		return {"ok": false, "error": "没有关卡契约（LevelContract 为空）"}
	var idle: Dictionary = {}
	for uid: int in contract.idle_unit_ids:
		idle[uid] = true
	var order: Array[String] = []
	var counts: Dictionary = {}
	var names: Dictionary = {}
	var threats: Dictionary = {"inscribed": false, "boss": false}
	var excluded_idle: int = 0
	var total: int = 0
	# 初始单位：只算 ENEMY 且不在 script.idle_units 的（训练假人同源排除）
	for unit: Dictionary in contract.units:
		if idle.has(int(unit.get("unit_id", -1))):
			excluded_idle += 1
			continue
		if str(unit.get("side", "")) != "ENEMY":
			continue
		var cfg: String = str(unit.get("config", ""))
		if cfg.is_empty():
			continue
		_add(_add_entry_data(order, counts, names, contract, cfg), str(unit.get("rank", "Normal")), threats)
		total += 1
	# 波次：全部 ENEMY（波次不参与 idle 排除）
	for wave: Dictionary in contract.waves:
		for unit: Dictionary in wave.get("units", []):
			if str(unit.get("side", "ENEMY")) != "ENEMY":
				continue
			var cfg: String = str(unit.get("config", ""))
			if cfg.is_empty():
				continue
			_add(_add_entry_data(order, counts, names, contract, cfg), str(unit.get("rank", "Normal")), threats)
			total += 1
	if order.is_empty():
		return {"ok": false, "error": "本关没有可统计的敌军（或全部被排除）"}
	var entries: Array = []
	var lines: Array[String] = [HEADER]
	for cfg: String in order:
		var count: int = int(counts[cfg])
		var quant: String = quantifier_for(count)
		entries.append({"config": cfg, "name": str(names[cfg]), "count": count, "quantifier": quant})
		lines.append("%s的%s%s" % [quant, str(names[cfg]), "；"])
	# 最后一行用句号
	lines[lines.size() - 1] = lines[lines.size() - 1].trim_suffix("；") + "。"
	lines.append(THREAT_TEMPLATE % [
		"有" if bool(threats["inscribed"]) else "无",
		"有" if bool(threats["boss"]) else "无"])
	return {
		"ok": true,
		"error": "",
		"entries": entries,
		"lines": lines,
		"text": "\n".join(lines),
		"total": total,
		"excluded_idle": excluded_idle,
		"has_inscribed": bool(threats["inscribed"]),
		"has_boss": bool(threats["boss"]),
	}


static func build_from_file(path: String) -> Dictionary:
	var contract: LevelContract = LevelContract.new()
	if not contract.load_from_file(path):
		return {"ok": false, "error": "关卡契约读取失败：" + "; ".join(contract.errors)}
	return build(contract)


static func _add_entry_data(order: Array[String], counts: Dictionary, names: Dictionary,
		contract: LevelContract, cfg: String) -> String:
	if not counts.has(cfg):
		order.append(cfg)
		counts[cfg] = 0
		var raw: Dictionary = contract.unit_config_of(cfg)
		names[cfg] = str(raw.get("name", cfg))
	counts[cfg] = int(counts[cfg]) + 1
	return cfg


static func _add(_cfg: String, rank: String, threats: Dictionary) -> void:
	if rank == RANK_MAJOR:
		threats["inscribed"] = true
	elif rank == RANK_BOSS:
		threats["boss"] = true
