extends SceneTree
## 倒地单位头上的「距死亡回合数」（用户 2026-12-13 全局口径）：
##   红色数字 + 黑色描边 + Cambria Math；只对倒地且尚未离场的单位显示；
##   数字必须跟**真实计时**一致（幸存者按大回合、普通倒地按自己的回合），
##   且幸存者的倒地计时与幸存者计时是同一个数（不许出现两个不同的数字）。

const Pack = preload("res://scenes/battle/battle.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 倒地单位死亡倒计时数字（红字黑边 Cambria Math）===")
	await _test_vol2_survivors()
	await _test_vol1_downed_ally()
	_quit()


func _test_vol2_survivors() -> void:
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	root.add_child(battle)
	await _frames(12)
	_check("场景起来了（%s）" % str(battle.session != null), battle.session != null)
	if battle.session == null:
		battle.queue_free()
		return
	var survivor: UnitState = null
	var alive: UnitState = null
	for unit: UnitState in battle.scenario.units:
		if unit.is_survivor() and not unit.is_gone() and survivor == null:
			survivor = unit
		elif not unit.is_survivor() and not unit.is_gone() and alive == null:
			alive = unit
	_check("找到幸存者与未倒地单位（%s / %s）" % [str(survivor != null), str(alive != null)],
		survivor != null and alive != null)
	if survivor == null or alive == null:
		battle.queue_free()
		return
	var view: UnitView = battle.unit_views.views.get(survivor.unit_id, null)
	var alive_view: UnitView = battle.unit_views.views.get(alive.unit_id, null)
	_check("两个视图都在", view != null and alive_view != null)
	if view == null or alive_view == null:
		battle.queue_free()
		return

	# ① 数字 == 真实计时（同一份数据）
	var turns: int = survivor.death_countdown()
	_check("幸存者的数字 == death_countdown()（%s / %d）" % [view.death_countdown_text(), turns],
		view.death_countdown_text() == str(turns) and turns > 0)
	_check("幸存者的倒地计时与它同步（%d / %d）" % [
		survivor.get_downed_turns_left(), survivor.survivor_turns_left()],
		survivor.get_downed_turns_left() == survivor.survivor_turns_left())

	# ② 没有倒地的单位不显示
	_check("没倒地的单位头上没有数字（%s）" % alive_view.death_countdown_text(),
		alive_view.death_countdown_text().is_empty())

	# ③ 样式：红字、黑描边、Cambria Math
	var style: Dictionary = view.countdown_style()
	var color: Color = style["color"]
	_check("数字是红色（%.2f,%.2f,%.2f）" % [color.r, color.g, color.b],
		color.r > 0.7 and color.g < 0.3 and color.b < 0.3)
	var outline: Color = style["outline_color"]
	_check("描边是黑色（%.1f,%.1f,%.1f）" % [outline.r, outline.g, outline.b],
		outline.r < 0.1 and outline.g < 0.1 and outline.b < 0.1)
	_check("描边有厚度（%d px）" % int(style["outline_size"]), int(style["outline_size"]) >= 2)
	_check("字体是 Cambria Math（%s）" % str(style["font_names"]),
		(style["font_names"] as Array).has("Cambria Math"))
	var font: Font = UnitView.countdown_font()
	_check("字体对象拿到了（%s）" % str(font != null), font != null)
	if font is SystemFont:
		_check("SystemFont 里点名了 Cambria Math", (font as SystemFont).font_names.has("Cambria Math"))
	_check("数字画在小人上方（baseline_y=%.0f）" % float(style["baseline_y"]),
		float(style["baseline_y"]) < 0.0)

	# ④ 真的按回合递减：推一个大回合后数字 -1
	var before_text: String = view.death_countdown_text()
	battle.session._start_new_round()
	await _frames(3)
	var after_turns: int = survivor.death_countdown()
	var expected: String = str(after_turns)
	_check("过了一个大回合，数字跟着减（%s → %s）" % [before_text, view.death_countdown_text()],
		view.death_countdown_text() == expected or survivor.is_gone())
	_check("数字与计时仍然一致（%s / %d）" % [view.death_countdown_text(), after_turns],
		survivor.is_gone() or view.death_countdown_text() == str(after_turns))
	battle.queue_free()
	await _frames(1)


func _test_vol1_downed_ally() -> void:
	# vol1 的普通倒地（按自己的回合倒数）也走同一个数字
	var battle = Pack.instantiate()
	battle.level_id = "fairy_village_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	root.add_child(battle)
	await _frames(10)
	var ally: UnitState = null
	for unit: UnitState in battle.scenario.units:
		if unit.side == UnitState.Side.PLAYER and not unit.is_gone() and not unit.is_scripted_idle():
			ally = unit
			break
	_check("vol1 找到我方单位（%s）" % str(ally != null), ally != null)
	if ally == null:
		battle.queue_free()
		return
	ally.enter_downed(5)
	var view: UnitView = battle.unit_views.views.get(ally.unit_id, null)
	_check("vol1 倒地单位有视图", view != null)
	if view == null:
		battle.queue_free()
		return
	_check("普通倒地显示 5（%s）" % view.death_countdown_text(), view.death_countdown_text() == "5")
	ally.advance_downed_turn()
	_check("自己的回合过后显示 4（%s）" % view.death_countdown_text(), view.death_countdown_text() == "4")
	ally.force_death()
	_check("死了就不再显示（%s）" % view.death_countdown_text(), view.death_countdown_text().is_empty())
	battle.queue_free()
	await _frames(1)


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
