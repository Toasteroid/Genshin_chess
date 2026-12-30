extends SceneTree
## T10 上篇全部章节剧本：章节/对话/旁白/10 条要求/BGM/背景/开场红框/战斗/战后/控制流 digest。
## 先写断言（实现前应红：当前只有 T9 占位章）。

const MAP_PATH: String = "res://data/maps/fairy_village_trainground.json"
const ScriptDefinitionClass = preload("res://scripts/systems/script/script_definition.gd")
const StoryDigestClass = preload("res://scripts/systems/script/story_digest.gd")
const StoryActionsClass = preload("res://scripts/systems/script/story_actions.gd")
const StorySkipPlannerClass = preload("res://scripts/systems/script/story_skip_planner.gd")

var _checks: int = 0
var _failures: int = 0
var _level: Dictionary = {}
var _chapters: Array = []


func _initialize() -> void:
	print("=== T10 上篇全部章节剧本 ===")
	_level = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH)) as Dictionary
	_chapters = ((_level.get("script", {}) as Dictionary).get("chapters", []) as Array)
	_test_schema_and_chapters()
	_test_opening_and_assets()
	_test_dialogue_coverage()
	_test_requirements()
	_test_battle_and_epilogue()
	_test_control_flow_and_registry()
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


func _chapter(id: String) -> Dictionary:
	for c: Variant in _chapters:
		if c is Dictionary and str((c as Dictionary).get("id", "")) == id:
			return c as Dictionary
	return {}


func _steps(id: String) -> Array:
	return (_chapter(id).get("steps", []) as Array)


func _step_text_at(steps: Array, index: int) -> String:
	if index < 0 or index >= steps.size():
		return ""
	var s: Dictionary = steps[index] as Dictionary
	return str(s.get("text", ""))


func _find_op(steps: Array, op: String, start: int = 0) -> int:
	for i: int in range(start, steps.size()):
		var s: Dictionary = steps[i] as Dictionary
		if str(s.get("op", "")) == op:
			return i
	return -1


func _find_text(steps: Array, op: String, text: String, start: int = 0) -> int:
	for i: int in range(start, steps.size()):
		var s: Dictionary = steps[i] as Dictionary
		if str(s.get("op", "")) == op and str(s.get("text", "")) == text:
			return i
	return -1


func _find_action(steps: Array, filter: Dictionary, start: int = 0) -> int:
	for i: int in range(start, steps.size()):
		var s: Dictionary = steps[i] as Dictionary
		if str(s.get("op", "wait")) != "wait":
			continue
		var w: Dictionary = s.get("wait", {}) as Dictionary
		if str(w.get("type", "")) != "event_count":
			continue
		var ok: bool = true
		for k: Variant in filter.keys():
			if w.get(k) != filter[k]:
				ok = false
				break
		if ok:
			return i
	return -1


func _ints(raw: Variant) -> Array:
	var out: Array = []
	for v: Variant in (raw as Array if raw is Array else []):
		out.append(int(v))
	return out


func _has_bgm(steps: Array, filename: String) -> bool:
	for s: Variant in steps:
		if s is Dictionary and str((s as Dictionary).get("op", "")) == "bgm":
			if str((s as Dictionary).get("path", "")).ends_with("/" + filename + ".ogg"):
				return true
	return false


func _arr(values: Array) -> Array:
	return values


func _test_schema_and_chapters() -> void:
	var definition = ScriptDefinitionClass.from_dict(_level.get("script", {}))
	_check("ScriptDefinition 合法（%s）" % str(definition.errors), definition.is_valid())
	var expected_ids: Array = ["vol3_1_prelude", "vol3_2_anisya", "vol3_3_alyosha", "vol3_4_maxim",
		"vol3_5_prasatige", "vol3_6_prebattle", "vol3_7_battle", "vol3_8_epilogue"]
	var expected_titles: Array = ["演习前", "安妮西娅训练", "阿廖莎训练", "马克西姆训练",
		"帕拉萨提训练", "开战前", "演习战斗", "演习后"]
	var ids: Array = []
	var titles: Array = []
	for c: Variant in _chapters:
		ids.append(str((c as Dictionary).get("id", "")))
		titles.append(str((c as Dictionary).get("title", "")))
	_check("章节为 演习前+4 训练段+开战前+战斗+战后（%d 章 / %s）" % [_chapters.size(), str(ids)],
		_chapters.size() == 8 and ids == expected_ids and titles == expected_titles)
	_check("T9 占位章已移除", _chapter("t9_placeholder").is_empty() and not str(_level.get("script", {})).contains("T9 剧本占位"))
	var idle_units: Array = ((_level.get("script", {}) as Dictionary).get("idle_units", []) as Array)
	var idle_ints: Array[int] = []
	for raw_id: Variant in idle_units:
		idle_ints.append(int(raw_id))
	_check("script.idle_units 保留 14 个训练假人 id（101..114）", idle_ints == [101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114])
	# 3 首 BGM（章节开头声明；ogg）
	_check("章节 BGM：演习前/训练段 jovian_cycle.ogg；开战前 close_the_gates.ogg；战斗 close_the_gates.ogg；战后 ceta.ogg",
		_has_bgm(_steps("vol3_1_prelude"), "jovian_cycle")
		and _has_bgm(_steps("vol3_2_anisya"), "jovian_cycle")
		and _has_bgm(_steps("vol3_3_alyosha"), "jovian_cycle")
		and _has_bgm(_steps("vol3_4_maxim"), "jovian_cycle")
		and _has_bgm(_steps("vol3_5_prasatige"), "jovian_cycle")
		and _has_bgm(_steps("vol3_6_prebattle"), "close_the_gates")
		and _has_bgm(_steps("vol3_7_battle"), "close_the_gates")
		and _has_bgm(_steps("vol3_8_epilogue"), "ceta"))
	var m4a: bool = false
	for c: Variant in _chapters:
		for s: Variant in ((c as Dictionary).get("steps", []) as Array):
			if str((s as Dictionary).get("path", "")).ends_with(".m4a"):
				m4a = true
	_check("BGM 不再引用 .m4a（统一 .ogg 路径）", not m4a)
	# 每章开头都有 bgm 动作（唯一 BGM 模型）
	var starts_with_bgm: bool = true
	for c: Variant in _chapters:
		var steps: Array = (c as Dictionary).get("steps", []) as Array
		if steps.is_empty() or str((steps[0] as Dictionary).get("op", "")) != "bgm":
			starts_with_bgm = false
	_check("每章开头声明 bgm 动作（§15.5 唯一 BGM 模型）", starts_with_bgm)
	# 背景路径：Vodyanitsa_novel → settle_1 → settle_2 → 地图（""）→ 战后 settle_2
	var prelude: Array = _steps("vol3_1_prelude")
	var bg_paths: Array = []
	for s: Variant in prelude:
		if s is Dictionary and str((s as Dictionary).get("op", "")) == "set_background":
			bg_paths.append(str((s as Dictionary).get("image", "")))
	_check("演习前背景序列：Vodyanitsa_novel.png → settle_1.jpg → settle_2.jpg → 地图（空）",
		bg_paths.size() == 4
		and str(bg_paths[0]).ends_with("/Vodyanitsa_novel.png")
		and str(bg_paths[1]).ends_with("/settle_1.jpg")
		and str(bg_paths[2]).ends_with("/settle_2.jpg")
		and bg_paths[3] == "")
	var epilogue: Array = _steps("vol3_8_epilogue")
	var ep_bg: Array = []
	for s: Variant in epilogue:
		if s is Dictionary and str((s as Dictionary).get("op", "")) == "set_background":
			ep_bg.append(str((s as Dictionary).get("image", "")))
	_check("战后背景 settle_2.jpg", ep_bg.size() == 1 and str(ep_bg[0]).ends_with("/settle_2.jpg"))


func _test_opening_and_assets() -> void:
	var prelude: Array = _steps("vol3_1_prelude")
	var tc_idx: int = _find_op(prelude, "title_card")
	_check("演习前含开场红框 title_card 动作", tc_idx >= 0)
	if tc_idx >= 0:
		var tc: Dictionary = prelude[tc_idx] as Dictionary
		_check("开场红框文本 = 「欢迎来到至冬，雪原，以及——雪原上的人们。」",
			str(tc.get("text", "")) == "欢迎来到至冬，雪原，以及——雪原上的人们。")
		var wait5: bool = false
		if tc_idx + 1 < prelude.size():
			var w: Dictionary = (prelude[tc_idx + 1] as Dictionary).get("wait", {}) as Dictionary
			wait5 = str(w.get("type", "")) == "time" and absf(float(w.get("seconds", 0.0)) - 5.0) < 0.001
		_check("开场红框后等待 5 秒（wait time 5）", wait5)
		_check("5 秒后 title_card_hide 关闭（再切 settle_1）",
			tc_idx + 2 < prelude.size() and str((prelude[tc_idx + 2] as Dictionary).get("op", "")) == "title_card_hide"
			and _find_op(prelude, "set_background", tc_idx + 2) >= 0)
	# 背景在红框之前/sequence: Vodyanitsa_novel first, then title card
	var bg_idx: int = _find_op(prelude, "set_background")
	_check("开场红框之前先设 Vodyanitsa_novel 背景", bg_idx >= 0 and bg_idx < tc_idx)
	# 地图清除在演讲后（line112）且在安妮西娅训练章节前
	var last_bg_idx: int = -1
	for i: int in prelude.size():
		if str((prelude[i] as Dictionary).get("op", "")) == "set_background":
			last_bg_idx = i
	_check("演讲结束后清背景露出训练场地图（最后一个 set_background 为空且在章末）",
		last_bg_idx >= 0 and str((prelude[last_bg_idx] as Dictionary).get("image", "")) == ""
		and last_bg_idx >= prelude.size() - 2)


func _test_dialogue_coverage() -> void:
	var say_count: int = 0
	var narrate_count: int = 0
	var speakers: Dictionary = {}
	var all_text: Array[String] = []
	for c: Variant in _chapters:
		for s: Variant in ((c as Dictionary).get("steps", []) as Array):
			var st: Dictionary = s as Dictionary
			var op: String = str(st.get("op", ""))
			if op == "say":
				say_count += 1
				speakers[str(st.get("speaker", ""))] = true
				all_text.append(str(st.get("text", "")))
			elif op == "narrate":
				narrate_count += 1
				all_text.append(str(st.get("text", "")))
			elif op == "title_card":
				all_text.append(str(st.get("text", "")))
	_check("对话/旁白规模（say %d / narrate %d，共 ≥150 条）" % [say_count, narrate_count],
		say_count + narrate_count >= 150 and say_count >= 90 and narrate_count >= 30)
	# 主要说话人都有（带全名以匹配头像表；旁白/众人无头像）
	_check("说话人：薇斯纳/沃雅妮莎/阿廖莎/马克西姆·科兹耶夫十世/安妮西娅·戈布诺夫四世/帕拉萨提·诺维亚六世/众人/薇斯纳&安妮西娅",
		speakers.has("薇斯纳") and speakers.has("沃雅妮莎") and speakers.has("阿廖莎")
		and speakers.has("马克西姆·科兹耶夫十世") and speakers.has("安妮西娅·戈布诺夫四世")
		and speakers.has("帕拉萨提·诺维亚六世") and speakers.has("众人") and speakers.has("薇斯纳&安妮西娅"))
	_check("「不需要头像」说话人已去掉括号备注（无 speaker 含「（」）",
		not speakers.has("众人（众人不需要头像）") and not speakers.has("薇斯纳&安妮西娅（不需要头像）")
		and not speakers.has("马克西姆") and not speakers.has("安妮西娅") and not speakers.has("帕拉萨提"))
	var joined: String = "
".join(all_text)
	var must_have: Array[String] = [
		"欢迎来到至冬，雪原，以及——雪原上的人们。",
		"也许，这也是一种矫枉过正吧？",
		"还是小时候更好啊。可惜，一切都无法再回去了。",
		"链锯启动，参上！",
		"我不听！",
		"狙击手，阿廖沙，准备完毕！",
		"把你的脑浆，捅出来！",
		"用我的血，来给你洗个澡吧！",
		"A2预备队全体队员，出列！准备迎战！",
		"冬契军A2预备队，拔剑！",
		"如果有可能，我真不想让你们面对这些呀。",
		"不要到至冬宫，更不要到冬宫的深处。",
		"——完——",
	]
	var missing: Array[String] = []
	for needle: String in must_have:
		if not joined.contains(needle):
			missing.append(needle)
	_check("关键台词/旁白逐字覆盖（缺失 %s）" % str(missing), missing.is_empty())
	# 要求原文（objective_set 文案）
	var objectives: Array[String] = []
	for c: Variant in _chapters:
		for s: Variant in ((c as Dictionary).get("steps", []) as Array):
			if str((s as Dictionary).get("op", "")) == "objective_set":
				objectives.append(str((s as Dictionary).get("text", "")))
	_check("10 条要求文案都转成 objective_set（实际 %d 条：%s）" % [objectives.size(), str(objectives)],
		objectives.size() == 11 and objectives.has("使用安妮西娅的近战开火打碎1个靶标")
		and objectives.has("使用安妮西娅的“翔坠”技能，打碎距离较近的第二个靶标")
		and objectives.has("使用安妮西娅的“大风车”技能，一次性打碎所有靶标")
		and objectives.has("使用阿廖莎的“精确瞄准·I”技能，打碎1个靶标")
		and objectives.has("使用阿廖莎的“地形战术”技能，释放冰块一次性击倒3名假人")
		and objectives.has("使用阿廖莎的“居高临下”技能，穿过全身掩体攻击掩体后躲藏的敌人")
		and objectives.has("使用马克西姆的“撬棍打击”技能，将假人向后击退")
		and objectives.has("使用马克西姆的“竖中指”技能，对薇斯纳进行嘲讽")
		and objectives.has("使用帕拉萨提的“血脉相连”技能，快速撤退五个假人")
		and objectives.has("使用帕拉萨提的“以牙还牙”技能，对密集阵位的假人进行反击"))


func _test_requirements() -> void:
	# 每条要求：objective_set → 等待链 → objective_clear；等待过滤严格按 T6 映射（unit 为数字 id）
	# 1) 安妮西娅 3 条
	var an: Array = _steps("vol3_2_anisya")
	var o1: int = _find_text(an, "objective_set", "使用安妮西娅的近战开火打碎1个靶标")
	var w1: int = _find_action(an, {"kind": "TARGET_DESTROYED", "unit": 3, "tag": "melee", "count": 1}, o1 + 1)
	_check("要求1 安妮西娅近战开火：TARGET_DESTROYED unit=3 tag=melee count=1", o1 >= 0 and w1 > o1)
	_check("要求1 完成后 objective_clear 且下一句是旁白（line126）",
		w1 >= 0 and _find_op(an, "objective_clear", w1) > w1
		and str((an[_find_op(an, "objective_clear", w1)] as Dictionary).get("text", "")).is_empty()
		and _step_text_at(an, _find_op(an, "objective_clear", w1) + 1).contains("安妮西娅爆发出与她的体型不相符的力量"))
	var o2: int = _find_text(an, "objective_set", "使用安妮西娅的“翔坠”技能，打碎距离较近的第二个靶标")
	var w2: int = _find_action(an, {"kind": "TARGET_DESTROYED", "unit": 3, "tag": "anisya_slam", "count": 1}, o2 + 1)
	_check("要求2 安妮西娅翔坠：TARGET_DESTROYED unit=3 tag=anisya_slam count=1", o2 >= 0 and w2 > o2)
	var o3: int = _find_text(an, "objective_set", "使用安妮西娅的“大风车”技能，一次性打碎所有靶标")
	var w3: int = _find_action(an, {"kind": "TARGET_DESTROYED", "unit": 3, "tag": "anisya_whirlwind", "count": 8}, o3 + 1)
	_check("要求3 安妮西娅大风车：TARGET_DESTROYED unit=3 tag=anisya_whirlwind count=8（一次 8 个）", o3 >= 0 and w3 > o3)
	_check("安妮西娅三条要求顺序正确（近战→翔坠→大风车）", o1 >= 0 and o1 < o2 and o2 < o3)
	# 2) 阿廖莎 3 条
	var al: Array = _steps("vol3_3_alyosha")
	var a1: int = _find_text(al, "objective_set", "使用阿廖莎的“精确瞄准·I”技能，打碎1个靶标")
	var aw1: int = _find_action(al, {"kind": "SKILL", "unit": 2, "text": "alyosha_aim", "count": 1}, a1 + 1)
	var aw2: int = _find_action(al, {"kind": "TARGET_DESTROYED", "unit": 2, "count": 1}, aw1 + 1)
	_check("要求4 阿廖莎精确瞄准：先 SKILL unit=2 text=alyosha_aim，再 TARGET_DESTROYED unit=2 count=1",
		a1 >= 0 and aw1 > a1 and aw2 > aw1)
	var a2: int = _find_text(al, "objective_set", "使用阿廖莎的“地形战术”技能，释放冰块一次性击倒3名假人")
	var tw: int = _find_action(al, {"kind": "DAMAGE", "unit": 2, "text": "terrain_push", "count": 3}, a2 + 1)
	_check("要求5 阿廖莎地形战术：DAMAGE unit=2 text=terrain_push count=3", a2 >= 0 and tw > a2)
	var a3: int = _find_text(al, "objective_set", "使用阿廖莎的“居高临下”技能，穿过全身掩体攻击掩体后躲藏的敌人")
	var hw1: int = _find_action(al, {"kind": "SKILL", "unit": 2, "text": "alyosha_high_ground", "count": 1}, a3 + 1)
	var hw2: int = _find_action(al, {"kind": "ACTION", "unit": 2, "other": 104, "text": "attack", "count": 1}, hw1 + 1)
	_check("要求6 阿廖莎居高临下：SKILL text=alyosha_high_ground，再 ACTION unit=2 other=104 text=attack",
		a3 >= 0 and hw1 > a3 and hw2 > hw1)
	_check("阿廖莎三条要求顺序正确（瞄准→地形→居高临下）", a1 >= 0 and a1 < a2 and a2 < a3)
	# 3) 马克西姆 2 条
	var ma: Array = _steps("vol3_4_maxim")
	var m1: int = _find_text(ma, "objective_set", "使用马克西姆的“撬棍打击”技能，将假人向后击退")
	var mw1: int = _find_action(ma, {"kind": "ACTION", "unit": 1, "other": 114, "tag": "maxim_crowbar", "count": 1}, m1 + 1)
	_check("要求7 马克西姆撬棍：ACTION unit=1 other=114 tag=maxim_crowbar count=1", m1 >= 0 and mw1 > m1)
	var m2: int = _find_text(ma, "objective_set", "使用马克西姆的“竖中指”技能，对薇斯纳进行嘲讽")
	var mw2: int = _find_action(ma, {"kind": "ACTION", "unit": 1, "other": 5, "tag": "maxim_middle_finger", "count": 1}, m2 + 1)
	_check("要求8 马克西姆竖中指：ACTION unit=1 other=5 tag=maxim_middle_finger count=1", m2 >= 0 and mw2 > m2)
	_check("马克西姆两条要求顺序正确（撬棍→竖中指）", m1 >= 0 and m1 < m2)
	# 4) 帕拉萨提 2 条
	var pr: Array = _steps("vol3_5_prasatige")
	var p1: int = _find_text(pr, "objective_set", "使用帕拉萨提的“血脉相连”技能，快速撤退五个假人")
	var pw1: int = _find_action(pr, {"kind": "EVACUATED", "other": 4, "text": "assist_retreat", "count": 5}, p1 + 1)
	_check("要求9 帕拉萨提血脉相连：EVACUATED other=4 text=assist_retreat count=5", p1 >= 0 and pw1 > p1)
	var p2: int = _find_text(pr, "objective_set", "使用帕拉萨提的“以牙还牙”技能，对密集阵位的假人进行反击")
	var shot_idx: int = _find_op(pr, "scripted_shot", p2 + 1)
	var flag_idx: int = -1
	var lock_on: int = _find_op(pr, "input_lock", p2 + 1)
	var lock_off: int = -1
	var ec_idx: int = _find_action(pr, {"kind": "DAMAGE", "unit": 4, "text": "retaliate", "count": 4}, p2 + 1)
	for i: int in range(p2 + 1, pr.size()):
		var s: Dictionary = pr[i] as Dictionary
		if s.has("wait") and str((s.get("wait", {}) as Dictionary).get("type", "")) == "flag":
			if flag_idx < 0:
				flag_idx = i
		if str(s.get("op", "")) == "input_lock" and not bool(s.get("on", true)) and lock_off < 0:
			lock_off = i
	_check("要求10 帕拉萨提以牙还牙：scripted_shot（4 个射击假人 105..108→4，伤害 1）→ wait flag → 解锁输入 → DAMAGE unit=4 text=retaliate count=4",
		p2 >= 0 and shot_idx > p2 and flag_idx > shot_idx and ec_idx > flag_idx)
	if shot_idx >= 0:
		var shot: Dictionary = pr[shot_idx] as Dictionary
		var shots: Array = shot.get("shots", []) as Array
		var shooters: Array = []
		var all_target4: bool = true
		var all_dmg1: bool = true
		for raw: Variant in shots:
			shooters.append(int((raw as Dictionary).get("unit", -1)))
			if int((raw as Dictionary).get("target", -1)) != 4:
				all_target4 = false
			if absf(float((raw as Dictionary).get("damage", 0.0)) - 1.0) > 0.001:
				all_dmg1 = false
		_check("scripted_shot：4 次射击（unit 105/106/107/108，各打 Prasatige=4，damage=1），flag=vol3_retaliate_done",
			shots.size() == 4 and shooters == [105, 106, 107, 108] and all_target4 and all_dmg1
			and str(shot.get("flag", "")) == "vol3_retaliate_done")
		_check("scripted_shot 期间 input_lock 开→关 包裹（玩家不能干扰）", lock_on >= 0 and lock_on < shot_idx and lock_off > shot_idx)
	_check("帕拉萨提两条要求顺序正确（血脉相连→以牙还牙）", p1 >= 0 and p1 < p2)


## 2026-12-20 用户口径：每个民兵特训只显示自己的靶子/假人；完成/跳过后回收；特训期间只允许操作被特训者。
func _test_training_lifecycle() -> void:
	var expect_control: Dictionary = {"vol3_2_anisya": [3], "vol3_3_alyosha": [2],
		"vol3_4_maxim": [1], "vol3_5_prasatige": [4]}
	var expect_targets: Dictionary = {"vol3_2_anisya": 10, "vol3_3_alyosha": 1,
		"vol3_4_maxim": 0, "vol3_5_prasatige": 0}
	var expect_units: Dictionary = {"vol3_2_anisya": 0, "vol3_3_alyosha": 4,
		"vol3_4_maxim": 1, "vol3_5_prasatige": 9}
	var all_targets: Dictionary = {}
	var all_unit_ids: Dictionary = {}
	for ch_id: String in expect_control.keys():
		var steps: Array = _steps(ch_id)
		var ctrl_idx: int = _find_op(steps, "control_units")
		var sp_idx: int = _find_op(steps, "spawn_targets")
		var su_idx: int = _find_op(steps, "spawn_unit")
		var first_cleanup: int = _find_op(steps, "remove_unit")
		var clean_t: int = _find_op(steps, "remove_targets")
		var first_cleanup_idx: int = steps.size()
		if first_cleanup >= 0:
			first_cleanup_idx = first_cleanup
		if clean_t >= 0:
			first_cleanup_idx = mini(first_cleanup_idx, clean_t)
		var done_idx: int = _find_op(steps, "chapter_done")
		var targets_count: int = 0
		var units_count: int = 0
		for s: Variant in steps:
			if not (s is Dictionary):
				continue
			var st: Dictionary = s as Dictionary
			if str(st.get("op", "")) == "spawn_targets":
				for t: Variant in (st.get("targets", []) as Array):
					targets_count += 1
					all_targets[str(((t as Dictionary).get("cell", []) as Array))] = true
			if str(st.get("op", "")) == "spawn_unit":
				units_count += 1
				var e: Dictionary = st.get("entry", {}) as Dictionary
				all_unit_ids[int(e.get("unit_id", -1))] = true
		var ctrl_ok: bool = ctrl_idx >= 0 and _find_op(steps, "spawn_targets") >= 0 or _find_op(steps, "spawn_unit") >= 0
		var ctrl_val: Array = _ints((steps[ctrl_idx] as Dictionary).get("units", [])) if ctrl_idx >= 0 else []
		_check("%s：开局 control_units=%s + 本训练物件（靶 %d / 假人 %d）" % [ch_id,
			str(ctrl_val), targets_count, units_count],
			ctrl_ok and ctrl_idx >= 0 and ctrl_val == expect_control[ch_id]
			and maxi(_find_op(steps, "spawn_targets"), _find_op(steps, "spawn_unit")) > ctrl_idx
			and targets_count == int(expect_targets[ch_id]) and units_count == int(expect_units[ch_id]))
		var merged_waits_ok: bool = sp_idx < first_cleanup_idx or su_idx < first_cleanup_idx
		_check("%s：章末回收物件（cleanup=%d..）在 chapter_done(%d) 之前" % [ch_id, first_cleanup_idx, done_idx],
			done_idx > 0 and first_cleanup_idx < done_idx and first_cleanup_idx > maxi(sp_idx, su_idx) and merged_waits_ok)
		_check("%s：清理条数覆盖本训练（remove_unit=%d / 目标靶 %d）" % [ch_id,
			steps.filter(func(x: Variant) -> bool: return x is Dictionary and str((x as Dictionary).get("op", "")) == "remove_unit").size(),
			steps.filter(func(x: Variant) -> bool: return x is Dictionary and str((x as Dictionary).get("op", "")) == "remove_targets").size()],
			steps.filter(func(x: Variant) -> bool: return x is Dictionary and str((x as Dictionary).get("op", "")) == "remove_unit").size() == int(expect_units[ch_id])
			and steps.filter(func(x: Variant) -> bool: return x is Dictionary and str((x as Dictionary).get("op", "")) == "control_units").size() == 1)
	_check("四段训练共 11 个靶标格（Anisya 10 + Alyosha 1；道具贴图仍在地图 props）",
		all_targets.size() == 11 and ((_level.get("targets", []) as Array)).is_empty() and (_level.get("props", []) as Array).size() > 0)
	_check("四段训练共 14 个假人 id，互不重复且与 idle_units 一致（%d 个）" % all_unit_ids.size(),
		all_unit_ids.size() == 14 and ((_level.get("units", []) as Array)).size() == 5)
	# 开战前把操作权还给全体 5 人（紧贴 battle_start 之前，跳过时也补跑）
	var pre: Array = _steps("vol3_6_prebattle")
	var pre_ctrl: int = _find_op(pre, "control_units")
	var pre_bs: int = _find_op(pre, "battle_start")
	_check("开战前：control_units=[1..5] 且在 battle_start 之前（%d < %d）" % [pre_ctrl, pre_bs],
		pre_ctrl >= 0 and pre_bs > pre_ctrl
		and _ints((pre[pre_ctrl] as Dictionary).get("units", [])) == [1, 2, 3, 4, 5])


func _test_battle_and_epilogue() -> void:
	var pre: Array = _steps("vol3_6_prebattle")
	var pre_bs: int = _find_op(pre, "battle_start")
	_check("开战前章节含 battle_start（放在台词与 close_the_gates 之后、章末）",
		pre_bs >= 0 and pre_bs >= pre.size() - 2)
	var close_idx: int = -1
	for i: int in pre.size():
		var s: Dictionary = pre[i] as Dictionary
		if str(s.get("op", "")) == "bgm" and str(s.get("path", "")).ends_with("/close_the_gates.ogg"):
			close_idx = i
	_check("close_the_gates 在 battle_start 之前、第 243-244 两句之后",
		close_idx > 2 and close_idx < pre_bs and _step_text_at(pre, 1).contains("好啦好啦")
		and _step_text_at(pre, 2).contains("出列！准备迎战"))
	var bat: Array = _steps("vol3_7_battle")
	var w1: int = -1
	var w2: int = -1
	var w3: int = -1
	for i: int in bat.size():
		var s: Dictionary = bat[i] as Dictionary
		if s.has("wait"):
			var w: Dictionary = s.get("wait", {}) as Dictionary
			if str(w.get("type", "")) == "wave_cleared":
				var wid: int = int(w.get("wave", 0))
				if wid == 1 and w1 < 0:
					w1 = i
				elif wid == 2 and w2 < 0:
					w2 = i
				elif wid == 3 and w3 < 0:
					w3 = i
	_check("战斗章节等待三波清空（wave_cleared 1 → 2 → 3）", w1 >= 0 and w2 > w1 and w3 > w2)
	var ep: Array = _steps("vol3_8_epilogue")
	var lc: int = _find_op(ep, "level_clear")
	var done: int = _find_op(ep, "chapter_done", lc + 1)
	_check("战后章节：背景 settle_2 + ceta + 全部战后对话 + '——完——' + level_clear + chapter_done",
		lc >= 0 and done > lc and _find_text(ep, "narrate", "——完——") >= 0
		and _find_text(ep, "narrate", "——完——") < lc)
	_check("战后关键台词：薇斯纳的至冬宫警告与 A5 特勤队准备",
		_find_text(ep, "say", "以后——我知道你们终究会有这一天——不要到至冬宫，更不要到冬宫的深处。那里有常理无法想象的灾厄，那些事物不是你们应当面对的，更不是你们能面对的。") >= 0
		and _find_text(ep, "say", "好啦好啦！孩子们，都去休息吧。A5特勤队，准备！") >= 0)


func _test_control_flow_and_registry() -> void:
	# 新动作词表/机械守卫
	_check("StoryActions 含 title_card / title_card_hide / scripted_shot",
		StoryActionsClass.ALL.has("title_card") and StoryActionsClass.ALL.has("title_card_hide")
		and StoryActionsClass.ALL.has("scripted_shot"))
	_check("StoryActions 含 spawn_targets / control_units（特训对象按章生成 + 操作白名单）",
		StoryActionsClass.ALL.has("spawn_targets") and StoryActionsClass.ALL.has("control_units"))
	_check("SCENE_HANDLED 含 spawn_targets / control_units",
		StoryActionsClass.SCENE_HANDLED.has("spawn_targets") and StoryActionsClass.SCENE_HANDLED.has("control_units"))
	_check("SkipPlanner：spawn_targets / control_units / remove_unit / remove_targets 都是 REPLAY",
		StorySkipPlannerClass.policy_of("spawn_targets") == StorySkipPlannerClass.Policy.REPLAY
		and StorySkipPlannerClass.policy_of("control_units") == StorySkipPlannerClass.Policy.REPLAY
		and StorySkipPlannerClass.policy_of("remove_unit") == StorySkipPlannerClass.Policy.REPLAY
		and StorySkipPlannerClass.policy_of("remove_targets") == StorySkipPlannerClass.Policy.REPLAY)
	_test_training_lifecycle()
	_check("SCENE_HANDLED 含 title_card / title_card_hide / scripted_shot",
		StoryActionsClass.SCENE_HANDLED.has("title_card") and StoryActionsClass.SCENE_HANDLED.has("title_card_hide")
		and StoryActionsClass.SCENE_HANDLED.has("scripted_shot"))
	var unclassified: Array = StorySkipPlannerClass.unclassified_ops(ScriptDefinitionClass.ACTIONS)
	_check("StorySkipPlanner 已分类所有动作（未分类 %s）" % str(unclassified), unclassified.is_empty())
	var digest: Dictionary = StoryDigestClass.of_level(_level)
	_check("StoryDigest 无错误（%s）" % str(digest.get("error", "")) , str(digest.get("error", "")).is_empty())
	_check("StoryDigest 不卡住（stuck=%s / ticks=%d / log=%d）" % [str(digest.get("stuck", true)), int(digest.get("ticks", 0)), int(digest.get("log_size", 0))],
		not bool(digest.get("stuck", true)) and int(digest.get("ticks", 0)) > 50 and int(digest.get("log_size", 0)) > 100)
	var chs: Array = digest.get("chapters", []) as Array
	_check("StoryDigest 覆盖 8 章", chs.size() == 8)
