extends SceneTree
## 守卫（用户 2026-12-30 报障）：选人页角色档案的技能行把被动技能判成「主动」（显示 CD 0 + AP 0）。
## 唯一真相 = 技能 JSON 的 kind（passive/active）；旧代码用 cd=="PASSIVE" 猜，16 个 kind=passive 的技能 cd=0/缺失 → 全错。
## oracle：逐条 data/skills/*.json 构建真实技能行，检查「被动/主动」胶囊与 CD/AP 胶囊。
const DetailClass = preload("res://scripts/ui/party_select_detail.gd")
const SKILLS_DIR: String = "res://data/skills/"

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
	print("=== 角色技能主/被动标签（kind 单一真相）===")
	var detail = DetailClass.new()
	root.add_child(detail)
	var dir: DirAccess = DirAccess.open(SKILLS_DIR)
	var passive_count: int = 0
	var active_count: int = 0
	var bad: Array[String] = []
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKILLS_DIR + file_name))
		if not (parsed is Dictionary):
			continue
		var skill: Dictionary = parsed as Dictionary
		var kind: String = str(skill.get("kind", "active"))
		if kind != "passive" and kind != "active":
			continue
		var want_passive: bool = kind == "passive"
		var row: Control = detail._make_skill_row(skill) as Control
		var texts: Array[String] = []
		_texts(row, texts)
		var has_passive_pill: bool = texts.has("被动")
		var has_active_pill: bool = texts.has("主动")
		var has_cd: bool = _any_prefix(texts, "CD ")
		var has_ap: bool = _any_prefix(texts, "AP ")
		var ok: bool = has_passive_pill == want_passive and has_active_pill != want_passive
		if want_passive:
			passive_count += 1
			ok = ok and not has_cd and not has_ap
		else:
			active_count += 1
			ok = ok and has_cd and has_ap
		if not ok:
			bad.append("%s(kind=%s, pills=%s)" % [str(skill.get("id", file_name)), kind, str(texts)])
		row.free()
	_check("全部技能行主/被动标签与 kind 一致（active=%d / passive=%d；异常 %s）" % [active_count, passive_count, str(bad.slice(0, 6))],
		bad.is_empty() and active_count > 0 and passive_count >= 20)
	# 点名几个之前被错判的被动技能（kind=passive 但 cd=0）
	var spot: Array[String] = ["anisya_chainsaw", "jeremia_slip", "maxim_opportunist", "prasatige_retaliate", "semion_vicissitude", "yevgeniya_evade"]
	var spot_bad: Array[String] = []
	for id: String in spot:
		var parsed2: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKILLS_DIR + id + ".json"))
		var skill2: Dictionary = parsed2 as Dictionary
		var row2: Control = detail._make_skill_row(skill2) as Control
		var texts2: Array[String] = []
		_texts(row2, texts2)
		if not (texts2.has("被动") and not texts2.has("主动") and not _any_prefix(texts2, "CD ") and not _any_prefix(texts2, "AP ")):
			spot_bad.append("%s:%s" % [id, str(texts2)])
		row2.free()
	_check("点名 6 个曾错判的被动技能（cd=0）都显示「被动」且无 CD/AP 胶囊（异常 %s）" % str(spot_bad), spot_bad.is_empty())
	detail.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
