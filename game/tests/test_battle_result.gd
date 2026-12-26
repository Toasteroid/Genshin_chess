extends SceneTree
## 战斗结算页（第二关 B3）：公用、数据驱动。
##   ① MissionObjectives：档位解析 / 达到哪一档 / 是否通关 / 任务栏文字；
##   ② 结算页：成绩与评价文案、未达 required 时「继续」不可见；
##   ③ 真实入口：救满最高档 -> 自动结算 + 出结算页；点「继续」-> 剧本 flag；点「重玩」-> 选人请求。

const Scene = preload("res://scenes/tests/battle_3v3.tscn")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 战斗结算页（救援成绩 / 重玩 / 继续）===")
	_test_objectives()
	await _test_layer()
	await _test_scene_entry()
	_quit()


func _objectives() -> Dictionary:
	return MissionObjectives.from_level({
		"clear": {
			"type": "rescue",
			"required": 3,
			"tiers": [
				{"rescued": 3, "label": "通关"},
				{"rescued": 6, "label": "优秀"},
				{"rescued": 9, "label": "完美"},
			],
		},
	})


## ① 目标档位：解析 / 达到档 / 通关线
func _test_objectives() -> void:
	var objectives: Dictionary = _objectives()
	_check("目标档位解析出来（%d 档）" % MissionObjectives.tiers_of(objectives).size(),
		MissionObjectives.tiers_of(objectives).size() == 3)
	_check("required = 3", MissionObjectives.required_of(objectives) == 3)
	_check("最高档 = 9", MissionObjectives.max_tier(objectives) == 9)
	_check("救 2 名：没到任何档", MissionObjectives.tier_of(objectives, 2).is_empty())
	_check("救 2 名：未通关", not MissionObjectives.passed(objectives, 2))
	_check("救 4 名：达到「通关」档（%s）" % str(MissionObjectives.tier_of(objectives, 4)),
		str(MissionObjectives.tier_of(objectives, 4).get("label", "")) == "通关")
	_check("救 7 名：达到「优秀」档", str(MissionObjectives.tier_of(objectives, 7).get("label", "")) == "优秀")
	_check("救 9 名：达到「完美」档", str(MissionObjectives.tier_of(objectives, 9).get("label", "")) == "完美")
	_check("救 9 名：通关", MissionObjectives.passed(objectives, 9))
	var text: String = MissionObjectives.progress_text(objectives, 4)
	_check("任务栏文字带档次与勾（%s）" % text.replace("\n", " / "),
		text.contains("已救出 4") and text.contains("✓通关 3") and text.contains("·完美 9"))
	_check("非救援关不给目标块", MissionObjectives.from_level({"id": "x"}).is_empty())


## ② 结算页文案与按钮可见性
func _test_layer() -> void:
	var objectives: Dictionary = _objectives()
	var host: Node = Node.new()
	get_root().add_child(host)
	var layer: BattleResultLayer = BattleResultLayer.new()
	layer.setup(host)
	layer.build_ui()
	_check("结算页标题/成绩/评价字号来自 BattleStyle 皮肤入口",
		layer.title_label.get_theme_font_size("font_size") == BattleStyleClass.RESULT_TITLE_FONT_SIZE
		and layer.score_label.get_theme_font_size("font_size") == BattleStyleClass.RESULT_SCORE_FONT_SIZE
		and layer.tier_label.get_theme_font_size("font_size") == BattleStyleClass.RESULT_TIER_FONT_SIZE)
	layer.show_result(2, objectives)
	var texts: Dictionary = layer.texts()
	# 2026-12-27 第 19 批：结算卡必须真正居中（旧 PRESET_CENTER 在 CanvasLayer 下从中心向右下长出）
	await _frames(2)
	var panel: PanelContainer = layer.layer.get_node_or_null("ResultPanel") as PanelContainer
	var viewport_rect: Rect2 = get_root().get_visible_rect()
	var panel_rect: Rect2 = panel.get_global_rect() if panel != null else Rect2()
	var panel_center: Vector2 = panel_rect.position + panel_rect.size * 0.5
	var viewport_center: Vector2 = viewport_rect.size * 0.5
	_check("结算卡居中屏幕且卡面 560×315（center=%s viewport_center=%s size=%s）" % [str(panel_center), str(viewport_center), str(panel_rect.size)],
		panel != null and panel.get_theme_stylebox("panel") is StyleBoxTexture
		and absf(panel_center.x - viewport_center.x) <= 1.0
		and absf(panel_center.y - viewport_center.y) <= 1.0
		and panel_rect.size.is_equal_approx(BattleStyleClass.result_card_size()))
	_check("未通关标题（%s）" % str(texts["title"]), str(texts["title"]) == "营救结束")
	_check("成绩文案写明要求（%s）" % str(texts["score"]),
		str(texts["score"]).contains("救出 2") and str(texts["score"]).contains("3"))
	_check("未通关时没有「继续」", not bool(texts["continue_visible"]))
	_check("结算页可见", bool(texts["visible"]))

	layer.show_result(6, objectives)
	texts = layer.texts()
	_check("通关标题（%s）" % str(texts["title"]), str(texts["title"]) == "营救成功")
	_check("评价 = 优秀（%s）" % str(texts["tier"]), str(texts["tier"]).contains("优秀"))
	_check("通关后给「继续」", bool(texts["continue_visible"]))
	layer.hide()
	_check("hide 之后不可见", not bool(layer.texts()["visible"]))
	host.queue_free()


## ③ 真实入口：救满最高档 -> 自动结算；继续/重玩各走通
func _test_scene_entry() -> void:
	var scene = Scene.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.result_navigation_enabled = false
	scene.level_id = "fairy_village_01"
	root.add_child(scene)
	await _frames(8)
	for i: int in 3:
		scene.story_runner.skip_chapter()
		await _frames(2)
	scene._story_battle_start()
	await _frames(6)
	# 本套件把妖精村当救援关用：注入一份 rescue 结束条件（生产里由关卡 JSON 的 clear 段给）
	scene._clear_rule = LevelClearRule.from_data({
		"type": "rescue", "gate": "story_start", "required": 3,
		"tiers": [{"rescued": 3, "label": "通关"}, {"rescued": 6, "label": "优秀"},
			{"rescued": 9, "label": "完美"}],
	})
	scene.session.set_clear(scene._clear_rule)
	# 装配期闸门是按「妖精村真身（歼灭/story_end）」算的；本套件把注入规则的闸门当作已放行
	scene.session.set_victory_enabled(true)

	var carrier: UnitState = null
	var survivors: Array[UnitState] = []
	for unit: UnitState in scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER or unit.is_scripted_idle():
			continue
		if scene.grid.get_cell_of(unit.unit_id).x < 0:
			continue
		if carrier == null:
			carrier = unit
		else:
			survivors.append(unit)
	_check("找到抱起者（前置）", carrier != null)
	if carrier == null:
		scene.queue_free()
		return
	# 场上玩家单位不够：用真实装配入口补两名幸存者（等价于关卡 units 里配了 dying_in 的条目）
	while survivors.size() < 2:
		var spawn_cell: Vector2i = _free_cell(scene)
		if spawn_cell.x < 0:
			break
		var spawned: UnitState = scene.scenario.spawn_unit(
			{"config": "alyosha", "side": "PLAYER"}, spawn_cell)
		if spawned == null:
			break
		# 装配入口只加到 scenario.units；session 在 make_session 时复制过单位表，
		# 运行时补的单位要同时进 session（真实关卡里幸存者都是初始单位，不需要这一步）。
		scene.session.units.append(spawned)
		survivors.append(spawned)
	_check("凑够两名幸存者（%d）" % survivors.size(), survivors.size() >= 2)
	if survivors.size() < 2:
		scene.queue_free()
		return
	# 等价于关卡 JSON 的 objectives 段（真实数据由 B4/B5 落盘）
	scene.objectives = _objectives()
	for survivor: UnitState in survivors:
		survivor.set_survivor_turns_left(9)
	var here: Vector2i = scene.grid.get_cell_of(carrier.unit_id)
	var exit_cells: Array[Vector2i] = [here]
	scene.extraction_cells = exit_cells

	# 救 1 名：不结算（还没到最高档、也没全解决）
	scene.grid.remove_unit(survivors[0].unit_id)
	carrier.set_carrying(survivors[0].unit_id)
	survivors[0].set_carried_by(carrier.unit_id)
	scene._on_moved(carrier.unit_id, 1)
	await _frames(3)
	_check("救 1 名时不出结算页（shown=%s over=%s rescued=%d）" % [
		str(scene.result_layer != null and scene.result_layer.shown),
		scene.session.over_text(), SurvivorTimer.rescued(scene.session.units)],
		scene.result_layer == null or not scene.result_layer.shown)

	# 把剩下的人全部撤离（等于救满最高档 9）
	for index: int in range(1, survivors.size()):
		var survivor: UnitState = survivors[index]
		survivor.set_carried_by(carrier.unit_id)
		carrier.set_carrying(survivor.unit_id)
		scene.grid.remove_unit(survivor.unit_id)
		scene._on_moved(carrier.unit_id, 0)
		await _frames(2)
	# 结束判定由会话按 clear 规则做（场景只呈现）：先推进一步再看结算页
	scene.session.advance()
	scene._evaluate_rescue_result()
	await _frames(3)
	_check("全部解决后战斗结束（over=%s）" % scene.session.over_text(), scene.session.is_over())
	# 本套件只凑了 2 名幸存者：全部解决 ⇒ 关卡结束，但没到通关线 3 人 ⇒ 结果必须是失败。
	# （通关路径的集成断言在 test_betegale_click / test_level_clear_rule 里）
	_check("全部解决但未到通关线 → 失败（%s）" % scene.session.over_text(), scene.session.over_text() == "defeat")
	_check("结算页弹出来了", scene.result_layer != null and scene.result_layer.shown)
	var texts: Dictionary = scene.result_layer.texts()
	_check("结算页写了成绩（%s）" % str(texts["score"]), str(texts["score"]).contains("救出"))

	# 继续 -> 剧本 flag
	scene._on_result_continue()
	var flag_on: bool = scene.story_host != null and scene.story_host.adapter != null \
		and scene.story_host.adapter.flag("battle_result_continue")
	_check("「继续」把剧本 flag 打开了", flag_on)

	# 重玩：测试里关了真换场景（避免在 headless 测试里 reload 整个场景），
	# 所以断言的是「它真的走了重玩分支并给出可见反馈」。
	BattleRequest.set_pending("", "", [], {})
	scene._on_result_retry()
	_check("「重玩」走了重玩分支（HUD=%s）" % scene.hud.hud_label.text,
		scene.hud.hud_label.text.contains("重玩"))

	scene.queue_free()
	await _frames(1)


func _free_cell(scene) -> Vector2i:
	var size: Vector2i = scene.scenario.grid.grid_size() if scene.scenario.grid.has_method("grid_size") else Vector2i(115, 90)
	for y: int in range(2, mini(size.y, 60)):
		for x: int in range(2, mini(size.x, 60)):
			var cell: Vector2i = Vector2i(x, y)
			if scene.grid.get_occupant(cell) == -1 and scene.grid.is_terrain_walkable(cell) \
					and not scene.grid.is_door(cell):
				return cell
	return Vector2i(-1, -1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
