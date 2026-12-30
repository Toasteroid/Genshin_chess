extends SceneTree
## 守卫（用户 2026-12-30）：
##   (1) 图鉴里愚人众工程兵少了一个技能【百折不挠的至冬人】——它实现为常驻被动反应
##       data/reactions/fatui_tenacious_winter.json（CounterFireModule，已有 test_vol5_tenacious_winter 覆盖），
##       但图鉴只读 data/skills → 显示缺一条；且反应 label 误写「冬人」（规范为「至冬人」）。
##       修法：CodexCatalog 把单位 reactions 里 passive=true 的常驻被动反应 + 反应 JSON 的 label/description
##       合成一条被动技能行（同名去重；「监视」这类需开启的反应不算被动技能，不进列表）。
##   (2) Vesna Alter 的「两道 45° 刀光」技能正式名应为【偏差打击】。
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")
const CodexSkillRowClass = preload("res://scripts/ui/codex_skill_row.gd")
const UNITS_DIR: String = "res://data/units/"
const REACTIONS_DIR: String = "res://data/reactions/"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		_texts(child, out)


func _any_prefix(texts: Array[String], prefix: String) -> bool:
	for t: String in texts:
		if t.begins_with(prefix):
			return true
	return false


func _run() -> void:
	print("=== 图鉴：常驻被动反应并成技能行（工程兵【百折不挠的至冬人】）+ 偏差打击改名 ===")
	# ① 全部反应 JSON 都有规范 label + 玩家可读 description
	var reaction_count: int = 0
	var reaction_data: Dictionary = {}
	var bad_reactions: Array[String] = []
	var dir: DirAccess = DirAccess.open(REACTIONS_DIR)
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json") or file_name.begins_with("_"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REACTIONS_DIR + file_name))
		if not (parsed is Dictionary):
			bad_reactions.append(file_name + ":非对象")
			continue
		var j: Dictionary = parsed as Dictionary
		var rid: String = str(j.get("id", ""))
		reaction_count += 1
		reaction_data[rid] = j
		if str(j.get("label", "")).strip_edges().is_empty():
			bad_reactions.append(rid + ":缺 label")
		if str(j.get("description", "")).strip_edges().is_empty():
			bad_reactions.append(rid + ":缺 description")
	_check("data/reactions 全部 %d 条反应都有 label + description（异常 %s）" % [reaction_count, str(bad_reactions)],
		reaction_count >= 4 and bad_reactions.is_empty())
	_check("工程兵反应名已更正为【百折不挠的至冬人】（旧误写「百折不挠的至冬人」）",
		str((reaction_data.get("fatui_tenacious_winter", {}) as Dictionary).get("label", "")) == "百折不挠的至冬人")

	# ② 规则：passive 反应并入技能列表（同名不重复）；非 passive 反应（监视）不并入
	var tabs: Dictionary = CodexCatalogClass.load_tabs()
	var summaries: Dictionary = {}
	for tab_id: String in ["characters", "npcs", "enemies"]:
		for raw_entry: Variant in (tabs.get(tab_id, []) as Array):
			var entry: Dictionary = raw_entry as Dictionary
			summaries[str(entry.get("id", ""))] = entry
	var merged_pairs: int = 0
	var skipped_pairs: int = 0
	var rule_bad: Array[String] = []
	for unit_id: String in summaries.keys():
		var summary: Dictionary = summaries[unit_id] as Dictionary
		var skill_ids: Array[String] = []
		var skill_names: Array[String] = []
		for sk_raw: Variant in (summary.get("skills", []) as Array):
			skill_ids.append(str((sk_raw as Dictionary).get("id", "")))
			skill_names.append(str((sk_raw as Dictionary).get("name", "")).strip_edges())
		# 图鉴条目内技能名不允许重复
		for ni: int in skill_names.size():
			if skill_names.find(skill_names[ni]) != ni:
				rule_bad.append("%s:技能名重复 %s" % [unit_id, skill_names[ni]])
		var u_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS_DIR + unit_id + ".json"))
		if not (u_raw is Dictionary):
			continue
		var reactions_raw: Variant = (u_raw as Dictionary).get("reactions", [])
		if not (reactions_raw is Array):
			continue
		for r_raw: Variant in (reactions_raw as Array):
			var rid: String = str(r_raw)
			if rid.is_empty():
				continue
			var rj: Dictionary = reaction_data.get(rid, {}) as Dictionary
			var label: String = str(rj.get("label", "")).strip_edges()
			var desc: String = str(rj.get("description", ""))
			var present: bool = skill_ids.has(rid)
			if bool(rj.get("passive", false)):
				if present:
					merged_pairs += 1
					var row: Dictionary = {}
					for sk_raw2: Variant in (summary.get("skills", []) as Array):
						if str((sk_raw2 as Dictionary).get("id", "")) == rid:
							row = sk_raw2 as Dictionary
					if str(row.get("kind", "")) != "passive" or str(row.get("name", "")) != label \
							or str(row.get("description", "")) != desc:
						rule_bad.append("%s:%s 字段不对 (%s)" % [unit_id, rid, str(row)])
				else:
					skipped_pairs += 1
					# 未并入：必须是单位已有同名技能（如马克西姆【借机攻击】= maxim_opportunist）
					if not skill_names.has(label):
						rule_bad.append("%s:%s 被动反应未并入且无同名技能" % [unit_id, rid])
			elif present:
				rule_bad.append("%s:%s 非被动反应（监视类）不应并入技能列表" % [unit_id, rid])
	_check("规则：被动反应并入（%d 条）/ 同名已有技能跳过（%d 条）/ 非被动反应不并入（异常 %s）" % [merged_pairs, skipped_pairs, str(rule_bad)],
		merged_pairs >= 1 and skipped_pairs >= 1 and rule_bad.is_empty())
	_check("沃雅妮莎图鉴仍 3 条技能（不因「监视」反应多出一行）",
		(summaries.get("vodyanitsa", {}) as Dictionary).get("skills", []).size() == 3)

	# ③ 点名：愚人众工程兵 3 条技能（信息支援 / 火力支援 / 百折不挠的至冬人）
	var eng: Dictionary = summaries.get("fatui_meteorology", {}) as Dictionary
	var eng_names: Array[String] = []
	for sk_raw3: Variant in (eng.get("skills", []) as Array):
		eng_names.append(str((sk_raw3 as Dictionary).get("name", "")))
	_check("愚人众工程兵图鉴 3 条技能 = [信息支援, 火力支援, 百折不挠的至冬人]（实际 %s）" % str(eng_names),
		eng_names == ["信息支援", "火力支援", "百折不挠的至冬人"])
	var reaction_row: Dictionary = {}
	for sk_raw4: Variant in (eng.get("skills", []) as Array):
		if str((sk_raw4 as Dictionary).get("id", "")) == "fatui_tenacious_winter":
			reaction_row = sk_raw4 as Dictionary
	_check("工程兵反应行 description 非空且提到近战反击",
		str(reaction_row.get("description", "")).contains("近战") and str(reaction_row.get("description", "")).contains("立刻"))

	# ④ 被动技能行（含反应行）在技能条 UI 上不显示 CD/AP 胶囊；主动技能行仍显示
	var row_ui: Control = CodexSkillRowClass.new() as Control
	root.add_child(row_ui)
	row_ui.setup(reaction_row, false, true)
	var texts: Array[String] = []
	_texts(row_ui, texts)
	_check("反应技能条 UI：显示「被动」、不显示「主动」、无 CD/AP 胶囊（%s）" % str(texts),
		texts.has("被动") and not texts.has("主动") and not _any_prefix(texts, "CD ") and not _any_prefix(texts, "AP ")
		and texts.has("百折不挠的至冬人"))
	row_ui.queue_free()
	var slash_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/vesna_alter_slash.json")) as Dictionary
	var active_row: Control = CodexSkillRowClass.new() as Control
	root.add_child(active_row)
	active_row.setup(slash_raw, false, true)
	var atexts: Array[String] = []
	_texts(active_row, atexts)
	_check("主动技能条 UI（偏差打击）：显示「主动」+ CD/AP 胶囊 + 新名字（%s）" % str(atexts),
		atexts.has("主动") and _any_prefix(atexts, "CD ") and _any_prefix(atexts, "AP ") and atexts.has("偏差打击"))
	active_row.queue_free()

	# ⑤ Vesna Alter【偏差打击】改名 + 图鉴技能列表
	var vesna: Dictionary = summaries.get("Vesna_alter", {}) as Dictionary
	var slash_in_codex: String = ""
	var old_name_left: bool = false
	for sk_raw5: Variant in (vesna.get("skills", []) as Array):
		var skd: Dictionary = sk_raw5 as Dictionary
		if str(skd.get("id", "")) == "vesna_alter_slash":
			slash_in_codex = str(skd.get("name", ""))
		if str(skd.get("name", "")).contains("刀光"):
			old_name_left = true
	_check("薇斯纳 Alter 技能 vesna_alter_slash 名字 = 偏差打击（图鉴里 %s / 技能 JSON %s）" % [slash_in_codex, str(slash_raw.get("name", ""))],
		str(slash_raw.get("name", "")) == "偏差打击" and slash_in_codex == "偏差打击" and not old_name_left)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
