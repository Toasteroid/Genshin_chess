extends SceneTree
## T12：高难度关卡 UI（level difficulty 字段驱动选关危险按钮/高难度标记/选人警告/敌情简报/开场弹窗数据）与敌情简报自动统计。
## 运行：godot --headless --path game -s res://tests/test_vol3_difficulty_ui.gd

const LevelContractClass = preload("res://scripts/systems/campaign/level_contract.gd")
const EnemyBriefingClass = preload("res://scripts/systems/campaign/enemy_briefing.gd")
const BattleScenarioClass = preload("res://scripts/core/battle_scenario.gd")
const CombatBalanceClass = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistryClass = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const LevelSelectScene = preload("res://scenes/ui/level_select.tscn")
const PartyScene = preload("res://scenes/ui/party_select.tscn")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")

const MAP_VOL1: String = "res://data/maps/fairy_village_01.json"
const MAP_VOL2: String = "res://data/maps/betegale_lake_01.json"
const MAP_VOL3: String = "res://data/maps/fairy_village_trainground.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T12 高难度 UI（危险按钮与标记/警告/敌情简报/开场弹窗） ===")
	_test_difficulty_contract()
	_test_briefing_pure()
	await _test_battle_idle_exclusion()
	_test_bgm_distinction()
	_test_opening_popup_data()
	await _test_level_select_red_card()
	await _test_party_select_ui()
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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _contract(path: String) -> LevelContract:
	var c: LevelContract = LevelContractClass.new()
	c.load_from_file(path)
	return c


func _labels_text(page: Node) -> String:
	var parts: Array[String] = []
	for node: Node in page.find_children("*", "Label", true, false):
		parts.append((node as Label).text)
	return "\n".join(parts)


func _bgm_set(path: String) -> Array[String]:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Array[String] = []
	if not (raw is Dictionary):
		return out
	var script: Dictionary = (raw as Dictionary).get("script", {}) as Dictionary
	for chapter: Dictionary in (script.get("chapters", []) as Array):
		for step: Dictionary in (chapter.get("steps", []) as Array):
			if str(step.get("op", "")) == "bgm":
				for key: String in ["path", "file", "track"]:
					if step.has(key):
						var p: String = str(step[key])
						if not p.is_empty() and not out.has(p):
							out.append(p)
				for p: Variant in (step.get("random", []) as Array):
					if not out.has(str(p)):
						out.append(str(p))
	return out


func _test_difficulty_contract() -> void:
	print("-- 关卡 difficulty 字段契约 --")
	var c1: LevelContract = _contract(MAP_VOL1)
	var c2: LevelContract = _contract(MAP_VOL2)
	var c3: LevelContract = _contract(MAP_VOL3)
	_check("vol1 缺省 normal（%s）" % c1.difficulty, c1.is_valid() and c1.difficulty == "normal" and not c1.is_high_difficulty())
	_check("vol2 缺省 normal（%s）" % c2.difficulty, c2.is_valid() and c2.difficulty == "normal" and not c2.is_high_difficulty())
	_check("vol3 difficulty=hard 且高难度判定为真（%s）" % c3.difficulty, c3.is_valid() and c3.difficulty == "hard" and c3.is_high_difficulty())
	_check("is_high_difficulty_file：vol3 真 / vol1 假",
		LevelContractClass.is_high_difficulty_file(MAP_VOL3) and not LevelContractClass.is_high_difficulty_file(MAP_VOL1))
	# 非法难度必须报错（不静默放过）
	var bad: LevelContract = LevelContractClass.new()
	var ok: bool = bad.load_from_dict({
		"id": "bad_difficulty", "grid_size": [10, 10], "map": MAP_VOL1,
		"player_units_source": "fixed", "difficulty": "nightmare",
		"units": [{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [1, 1], "main_weapon": "sniper_01"}],
		"waves": [],
	}, MAP_VOL1)
	_check("非法 difficulty 被契约拒绝（%s）" % str(bad.errors),
		not ok and bad.errors.any(func(e: String) -> bool: return e.contains("难度标记非法")))
	# vol3 idle_units 解析与地图同源
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_VOL3)) as Dictionary
	var raw_ids: Array = ((raw.get("script", {}) as Dictionary).get("idle_units", []) as Array)
	_check("LevelContract.idle_unit_ids 与地图 script.idle_units 一致（%d 个）" % c3.idle_unit_ids.size(),
		c3.idle_unit_ids.size() == raw_ids.size() and c3.idle_unit_ids.size() == 14
		and c3.idle_unit_ids.has(101) and c3.idle_unit_ids.has(114))


func _test_briefing_pure() -> void:
	print("-- 敌情简报自动统计（纯数据） --")
	var expected: Array = [[1, "极少"], [2, "极少"], [3, "一些"], [5, "一些"], [6, "一群"], [8, "一群"],
		[9, "成建制"], [12, "成建制"], [13, "不计其数"], [50, "不计其数"]]
	for item: Array in expected:
		_check("量词 %d 人 → %s" % [int(item[0]), str(item[1])],
			EnemyBriefingClass.quantifier_for(int(item[0])) == str(item[1]))
	var none: Dictionary = EnemyBriefingClass.build(null)
	_check("空契约不静默：ok=false 且 error 非空", not bool(none.get("ok", true)) and not str(none.get("error", "")).is_empty())
	var contract: LevelContract = _contract(MAP_VOL3)
	var brief: Dictionary = EnemyBriefingClass.build(contract)
	_check("vol3 简报生成 ok（%s）" % str(brief.get("error", "")), bool(brief.get("ok", false)))
	_check("vol3 简报总数 16（训练假人按章生成，不在初始 units 里；excluded=%d）" % [
		int(brief.get("excluded_idle", -1))],
		int(brief.get("total", -1)) == 16 and int(brief.get("excluded_idle", -1)) == 0)
	var entries: Array = brief.get("entries", []) as Array
	var by_cfg: Dictionary = {}
	for e: Dictionary in entries:
		by_cfg[str(e.get("config", ""))] = e
	_check("简报按类型 8 行且无 training_dummy（%d）" % entries.size(),
		entries.size() == 8 and not by_cfg.has("training_dummy"))
	_check("线列军 = 一些 3 人（不是 6：假人同源排除）",
		int((by_cfg.get("fatui_line_infantry", {}) as Dictionary).get("count", -1)) == 3
		and str((by_cfg.get("fatui_line_infantry", {}) as Dictionary).get("quantifier", "")) == "一些")
	_check("队长 1 人 = 极少 / 纵火者 3 人 = 一些 / 幽灵 2 人 = 极少",
		int((by_cfg.get("fatui_7thguard_captain", {}) as Dictionary).get("count", -1)) == 1
		and str((by_cfg.get("fatui_7thguard_captain", {}) as Dictionary).get("quantifier", "")) == "极少"
		and int((by_cfg.get("fatui_7thguard_arsonist", {}) as Dictionary).get("count", -1)) == 3
		and str((by_cfg.get("fatui_7thguard_arsonist", {}) as Dictionary).get("quantifier", "")) == "一些"
		and int((by_cfg.get("fatui_ghost", {}) as Dictionary).get("count", -1)) == 2
		and str((by_cfg.get("fatui_ghost", {}) as Dictionary).get("quantifier", "")) == "极少")
	var text: String = str(brief.get("text", ""))
	var lines: Array = brief.get("lines", []) as Array
	_check("简报 text = 10 行（抬头 1 + 8 类 + 威胁 1）", lines.size() == 10 and text.split("\n").size() == 10)
	_check("抬头格式 = 你的侦察兵报告如是说：目标地址出现", str(lines[0]) == "你的侦察兵报告如是说：目标地址出现")
	_check("类型行正确（一些的愚人众线列军；/ 极少的第七近卫军队长；/ 极少的愚人众暴风雪炮手。）",
		text.contains("一些的愚人众线列军；") and text.contains("一些的愚人众游击兵；")
		and text.contains("极少的第七近卫军队长；") and text.contains("一些的第七近卫军纵火者；")
		and text.contains("极少的异变者；") and text.contains("极少的愚人众第七近卫军塔卫；")
		and text.contains("极少的幽灵；") and text.contains("极少的愚人众暴风雪炮手。"))
	_check("最后类型行以句号结尾、其余为分号",
		str(lines[8]).ends_with("。") and str(lines[1]).ends_with("；") and not str(lines[7]).ends_with("。"))
	_check("威胁行：无 Inscribed / 无 BOSS（%s）" % str(lines[9]),
		str(lines[9]) == "顺便一提：你的侦察兵报告了其中无令人难以忽视的威胁，无巨大的威胁。"
		and not bool(brief.get("has_inscribed", true)) and not bool(brief.get("has_boss", true)))
	# 威胁位阶：Inscribed / BOSS 对应 有/无 两段
	var c_ins: LevelContract = _contract(MAP_VOL3)
	((((c_ins.waves[0] as Dictionary).get("units", []) as Array)[0] as Dictionary))["rank"] = "Inscribed"
	var b_ins: Dictionary = EnemyBriefingClass.build(c_ins)
	_check("Inscribed 位阶 → 有令人难以忽视的威胁，无巨大的威胁",
		bool(b_ins.get("has_inscribed", false)) and not bool(b_ins.get("has_boss", true))
		and str(b_ins.get("text", "")).contains("有令人难以忽视的威胁，无巨大的威胁。"))
	var c_boss: LevelContract = _contract(MAP_VOL3)
	((((c_boss.waves[1] as Dictionary).get("units", []) as Array)[1] as Dictionary))["rank"] = "BOSS"
	var b_boss: Dictionary = EnemyBriefingClass.build(c_boss)
	_check("BOSS 位阶 → 无令人难以忽视的威胁，有巨大的威胁",
		not bool(b_boss.get("has_inscribed", true)) and bool(b_boss.get("has_boss", false))
		and str(b_boss.get("text", "")).contains("无令人难以忽视的威胁，有巨大的威胁。"))
	# 初始非待机敌军也计入；待机 id 仍排除
	var c_extra: LevelContract = _contract(MAP_VOL3)
	(c_extra.units as Array).append({"unit_id": 99, "config": "fatui_ghost", "side": "ENEMY", "cell": Vector2i(1, 1),
		"main_weapon": "fatui_rifle", "rank": "Elite"})
	var b_extra: Dictionary = EnemyBriefingClass.build(c_extra)
	var ghost_count: int = 0
	for e: Dictionary in (b_extra.get("entries", []) as Array):
		if str(e.get("config", "")) == "fatui_ghost":
			ghost_count = int(e.get("count", -1))
	_check("初始真实敌军计入（幽灵 2→3），待机 id 仍排除（total 17 / excluded 0）",
		ghost_count == 3 and int(b_extra.get("total", -1)) == 17 and int(b_extra.get("excluded_idle", -1)) == 0)


func _test_battle_idle_exclusion() -> void:
	print("-- 战斗装配同源 tick（假人=scripted_idle，简报排除） --")
	var balance: CombatBalance = CombatBalanceClass.load_from()
	var weapons: WeaponRegistry = WeaponRegistryClass.new()
	weapons.load_all()
	var hediffs: HediffRegistry = HediffRegistryClass.new()
	hediffs.load_all()
	var s: BattleScenario = BattleScenarioClass.from_json(MAP_VOL3, balance, weapons)
	s.hediff_lookup = Callable(hediffs, "get_definition")
	_check("vol3 场景装配无错（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var initial_idle: int = 0
	for u0: UnitState in s.units:
		if u0.is_scripted_idle():
			initial_idle += 1
	_check("初始不预置训练假人（scripted_idle=%d；按章生成）" % initial_idle, initial_idle == 0)
	# 按剧本把训练假人生成出来：101..114 必须全部 scripted_idle（不占回合、不计清场）
	var raw_level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_VOL3)) as Dictionary
	for ch: Variant in ((raw_level.get("script", {}) as Dictionary).get("chapters", []) as Array):
		if not (ch is Dictionary):
			continue
		for step: Variant in ((ch as Dictionary).get("steps", []) as Array):
			if step is Dictionary and str((step as Dictionary).get("op", "")) == "spawn_unit":
				var entry: Dictionary = ((step as Dictionary).get("entry", {}) as Dictionary).duplicate(true)
				var c: Array = entry.get("cell", [0, 0]) as Array
				s.spawn_unit(entry, Vector2i(int(c[0]), int(c[1])))
	var idle_ok: bool = true
	for uid: int in range(101, 115):
		var u: UnitState = s.unit_by_id(uid)
		if u == null or not u.is_scripted_idle():
			idle_ok = false
	_check("101..114 生成后全部标 scripted_idle（14 个），简报排除与战斗同源", idle_ok)
	var brief: Dictionary = EnemyBriefingClass.build(_contract(MAP_VOL3))
	_check("简报 excluded_idle == 战斗装配初始 scripted_idle 数（%d）" % initial_idle,
		int(brief.get("excluded_idle", -1)) == initial_idle)


func _test_bgm_distinction() -> void:
	print("-- BGM 区分（高难度关卡剧本独立曲目） --")
	var hard_bgm: Array[String] = _bgm_set(MAP_VOL3)
	var vol1_bgm: Array[String] = _bgm_set(MAP_VOL1)
	var vol2_bgm: Array[String] = _bgm_set(MAP_VOL2)
	_check("vol3 高难度 BGM 三首（jovian_cycle / close_the_gates / ceta）",
		hard_bgm.has("res://assets/audio/jovian_cycle.ogg")
		and hard_bgm.has("res://assets/audio/close_the_gates.ogg")
		and hard_bgm.has("res://assets/audio/ceta.ogg"))
	var overlap: Array[String] = []
	for p: String in hard_bgm:
		if vol1_bgm.has(p) or vol2_bgm.has(p):
			overlap.append(p)
	_check("vol3 曲目与普通关（vol1/vol2）不同（重叠 %s）" % str(overlap), overlap.is_empty())


func _test_opening_popup_data() -> void:
	print("-- 开场弹窗（T10 实现复核：红框+停留 5s） --")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_VOL3)) as Dictionary
	var steps: Array = (((((raw.get("script", {}) as Dictionary).get("chapters", []) as Array)[0] as Dictionary).get("steps", []) as Array))
	var card_text: String = ""
	var wait_seconds: float = -1.0
	var hide_index: int = -1
	for i: int in steps.size():
		var st: Dictionary = steps[i] as Dictionary
		if str(st.get("op", "")) == "title_card":
			card_text = str(st.get("text", ""))
		elif st.has("wait") and str((st["wait"] as Dictionary).get("type", "")) == "time":
			wait_seconds = float((st["wait"] as Dictionary).get("seconds", -1.0))
		elif str(st.get("op", "")) == "title_card_hide":
			hide_index = i
	_check("开场弹窗文本 = 欢迎来到至冬，雪原，以及——雪原上的人们。",
		card_text == "欢迎来到至冬，雪原，以及——雪原上的人们。")
	_check("开场红框停留 5 秒后 title_card_hide（wait=%.1f hide_idx=%d）" % [wait_seconds, hide_index],
		is_equal_approx(wait_seconds, 5.0) and hide_index > 0)


func _test_level_select_red_card() -> void:
	print("-- 选关页：高难度行（危险按钮 + 高难度标记） --")
	LevelPickClass.set_pick("", "")
	# 进度只有一份：直接用 /root/Save 的 progress（boot 到 headless 测试目录）
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在（选关红卡）", save != null)
	if save != null:
		save.ensure()
		save.progress.load_from_dict({"cleared": ["fairy_village_01", "betegale_lake_01"], "unlocked": []})
	var page = LevelSelectScene.instantiate()
	root.add_child(page)
	await _frames(4)
	var cards: Array = []
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id"):
			cards.append(node)
	_check("关卡卡数量 = 本线关卡数（%d；数据驱动，vol5 加入沃雅妮莎线）" % page._levels.size(),
		cards.size() == page._levels.size() and cards.size() >= 4)
	var hard_card: Control = null
	var normal_card: Control = null
	for card: Control in cards:
		if str(card.get_meta("level_id")) == "fairy_village_trainground":
			hard_card = card
		elif str(card.get_meta("level_id")) == "fairy_village_01":
			normal_card = card
	_check("找到高难度卡（vol3）与普通卡（vol1）", hard_card != null and normal_card != null)
	if hard_card != null and normal_card != null:
		_check("高难度卡 meta high_difficulty=true / difficulty=hard",
			bool(hard_card.get_meta("high_difficulty", false)) and str(hard_card.get_meta("difficulty", "")) == "hard")
		_check("普通卡 meta high_difficulty=false / difficulty=normal",
			not bool(normal_card.get_meta("high_difficulty", true)) and str(normal_card.get_meta("difficulty", "")) == "normal")
		# 2026-12-25：选关页改成「星序索引」后，行本身不再有整图卡片皮（StyleBoxEmpty）；
		# 高难度 / 普通行的视觉差异改由按钮几何皮 + 高难度标记承担（不再用暗红大卡）。
		var hard_button: Button = _first_button(hard_card)
		var normal_button: Button = _first_button(normal_card)
		var hard_style: StyleBoxTexture = hard_button.get_theme_stylebox("normal") as StyleBoxTexture if hard_button != null else null
		var normal_style: StyleBoxTexture = normal_button.get_theme_stylebox("normal") as StyleBoxTexture if normal_button != null else null
		_check("高难度行按钮使用 button_danger_normal.png 几何皮",
			hard_style != null and hard_style.texture != null
			and hard_style.texture.resource_path.ends_with("/button_danger_normal.png"))
		_check("已通关普通行按钮使用 button_secondary_normal.png 几何皮",
			normal_style != null and normal_style.texture != null
			and normal_style.texture.resource_path.ends_with("/button_secondary_normal.png"))
		_check("高难度行与普通行的按钮皮不同",
			hard_style != null and normal_style != null and hard_style.texture != normal_style.texture)
		_check("高难度卡有「高难度」标记且普通卡没有",
			_has_text(hard_card, "高难度") and not _has_text(normal_card, "高难度"))
		# 通关 vol1+vol2 后 vol3 解锁（requires 链）
		var btn: Button = _first_button(hard_card)
		_check("通关 vol1/vol2 后高难度卡按钮解锁（%s）" % (btn.text if btn != null else "<无>"),
			btn != null and not btn.disabled and btn.text == "进入关卡")
		# 等高（含第 3 张卡）
		var heights: Array[float] = []
		for card: Control in cards:
			heights.append(card.size.y)
		var equal: bool = true
		for h: float in heights:
			if absf(h - heights[0]) > 1.0:
				equal = false
		_check("三张卡等高（%s）" % str(heights), equal)
	page.queue_free()
	await _frames(2)
	if save != null:
		save.progress.load_from_dict({})


func _has_text(card: Node, needle: String) -> bool:
	for node: Node in card.find_children("*", "Label", true, false):
		if (node as Label).text.contains(needle):
			return true
	for node: Node in card.find_children("*", "Button", true, false):
		if (node as Button).text.contains(needle):
			return true
	return false


func _first_button(card: Node) -> Button:
	for node: Node in card.find_children("*", "Button", true, false):
		return node as Button
	return null


func _test_party_select_ui() -> void:
	print("-- 选人页：普通关（数据化文案）/ 高难度（警告 + 敌情简报） --")
	# 普通关 vol1：不出现高难度警告/简报按钮，文案来自数据
	var page1 = PartyScene.instantiate()
	page1.level_path_override = MAP_VOL1
	root.add_child(page1)
	await _frames(3)
	_check("vol1 无高难度警告", not page1.has_difficulty_warning() and page1.difficulty_warning_text().is_empty())
	_check("vol1 无敌情简报按钮/弹层", not page1.has_briefing_button() and page1._briefing_overlay == null and not page1.is_briefing_open())
	var text1: String = _labels_text(page1)
	_check("vol1 新标题栏：出击准备 + 关卡名/地形来自数据",
		text1.contains("出击准备") and text1.contains("妖精村") and text1.contains("地形 115 × 90"))
	_check("vol1 旧提示胶囊已退役（无「人均已锁定」「点小人右上角旋转」）",
		not text1.contains("人已锁定") and not text1.contains("点小人右上角旋转"))
	_check("vol1 底栏状态为统一样式且不含旧队伍人数",
		text1.contains("装备已就绪  可以出击") and not text1.contains("队伍 2 人")
		and not text1.contains("贝特佳勒湖战役 出击准备"))
	page1.queue_free()
	await _frames(2)

	# 高难度 vol3：警告 + 简报按钮 + 弹层
	var page = PartyScene.instantiate()
	page.level_path_override = MAP_VOL3
	root.add_child(page)
	await _frames(4)
	_check("vol3 选人页成功装配 5 名必需单位（%d，errors=%s）" % [page._builder.required_units.size(), str(page._builder.errors)],
		page._builder.required_units.size() == 5 and page._builder.errors.is_empty())
	_check("vol3 有高难度警告且文案精确",
		page.has_difficulty_warning()
		and page.difficulty_warning_text() == "在高难度关卡中，请务必根据敌情简报选择合适的人员，并为人员配齐装备。")
	if page._warning_label != null:
		var warn_color: Color = page._warning_label.get_theme_color("font_color")
		_check("高难度警告是警示深红（#6e1b24，浅底可读）", warn_color.is_equal_approx(Color("6e1b24"))
			and warn_color.r > warn_color.g and warn_color.r > warn_color.b)
	var text3: String = _labels_text(page)
	_check("vol3 新标题栏：出击准备 + 关卡名/地形来自数据；旧提示胶囊已退役",
		text3.contains("出击准备") and text3.contains("第一次军事演习·上")
		and text3.contains("地形 115 × 90") and not text3.contains("人已锁定")
		and not text3.contains("队伍 5 人"))
	_check("vol3 3 列补空槽：5 人 → 1 个空槽", _count_empty_slots(page) == 1)
	_check("vol3 有敌情简报按钮（可见、文字=敌情简报）",
		page.has_briefing_button() and page._briefing_button.text == "敌情简报" and page._briefing_button.visible)
	# 排布：底栏右侧按钮组最左（敌情简报 < 切换立绘 < 出击）；选中可看立绘的薇斯纳以显示切换立绘
	var launch: Button = null
	for node: Node in page.find_children("*", "Button", true, false):
		if (node as Button).text == "出击":
			launch = node as Button
			break
	page._select_unit("vesna")
	await _frames(2)
	var order_ok: bool = false
	if page._briefing_button != null and page._art_button != null and launch != null:
		var brief_rect: Rect2 = page._briefing_button.get_global_rect()
		var art_rect: Rect2 = page._art_button.get_global_rect()
		var launch_rect: Rect2 = launch.get_global_rect()
		order_ok = page._art_button.visible and brief_rect.end.x <= art_rect.position.x + 1.0 \
			and art_rect.end.x <= launch_rect.position.x + 1.0
	_check("敌情简报按钮排在底栏右侧按钮组最左（敌情简报 < 切换立绘 < 出击）", order_ok)
	_check("敌情简报初始关闭", not page.is_briefing_open())
	# 点击按钮（真实 pressed 信号）→ 弹层打开 + 文本=自动统计
	page._briefing_button.pressed.emit()
	await _frames(1)
	var expected: Dictionary = EnemyBriefingClass.build(_contract(MAP_VOL3))
	_check("点击敌情简报 → 弹层打开", page.is_briefing_open())
	_check("弹层文本 = EnemyBriefing 自动统计文本（含抬头/线列军/威胁行）",
		page.briefing_text() == str(expected.get("text", ""))
		and page.briefing_text().contains("你的侦察兵报告如是说：目标地址出现")
		and page.briefing_text().contains("一些的愚人众线列军；")
		and page.briefing_text().contains("无令人难以忽视的威胁，无巨大的威胁。"))
	_check("弹层文本不含假人（training_dummy/假人）",
		not page.briefing_text().contains("training_dummy") and not page.briefing_text().contains("假人"))
	_check("弹层数据 total=16 / excluded_idle=0（训练假人按章生成）",
		int(page.briefing_data().get("total", -1)) == 16 and int(page.briefing_data().get("excluded_idle", -1)) == 0)
	var close_btn: Button = page.find_child("BriefingClose", true, false) as Button
	_check("弹层有关闭按钮", close_btn != null)
	if close_btn != null:
		close_btn.pressed.emit()
		await _frames(1)
		_check("点击关闭 → 弹层收起", not page.is_briefing_open())
	# 底栏没有溢出：出击按钮完整落在页内
	if launch != null:
		await _frames(2)
		var page_rect: Rect2 = page.get_global_rect()
		var btn_rect: Rect2 = launch.get_global_rect()
		_check("vol3 底栏未溢出（按钮底 %.0f / 页底 %.0f）" % [btn_rect.end.y, page_rect.end.y],
			btn_rect.end.y <= page_rect.end.y + 1.0 and btn_rect.position.y >= page_rect.position.y)
	page.queue_free()
	await _frames(2)


func _count_empty_slots(page: Node) -> int:
	var count: int = 0
	for node: Node in page.find_children("*", "Control", true, false):
		if node.has_meta("empty_slot"):
			count += 1
	return count
