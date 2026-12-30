extends SceneTree
## 沃雅妮莎【伴尔共沦】真实入口：
## 点技能→选择模式；无目标再点技能→HUD/Reject「无效技能：未选择目标」且保持模式；
## 点敌人依次在头顶显示蓝白渐变 Cambria Math 艺术字 1/2/3；满 3 人再点第 4 个→拒绝；
## 点已选敌人取消，后面数字回退（A=1,B=2,C=3 点 B → A=1,C=2）；再次点技能→应用心控并清空数字。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 沃雅妮莎【伴尔共沦】：选择顺序艺术字与真实施放 ===")
	await _test_charm_ui()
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


func _click_charm_skill(battle: Node, driver: Node) -> bool:
	var ok: bool = await driver._click_skill_button("vodyanitsa_charm")
	await _frames(3)
	if battle.hud.character_skill_host != null and battle.hud.character_skill_host.visible:
		await driver._click_control(battle.hud.character_skill_toggle)
		await _frames(3)
	return ok


func _numbers(battle: Node, ids: Array) -> Array[String]:
	var out: Array[String] = []
	for uid: int in ids:
		var view: UnitView = battle.unit_views.view_of(uid)
		out.append(view.selection_number_text() if view != null else "?")
	return out


func _visible_all(battle: Node, ids: Array) -> Array[bool]:
	var out: Array[bool] = []
	for uid: int in ids:
		var view: UnitView = battle.unit_views.view_of(uid)
		var lbl: Label = view.selection_number_label() if view != null else null
		out.append(lbl != null and lbl.visible)
	return out


func _check_style(battle: Node) -> void:
	var view: UnitView = battle.unit_views.view_of(11)
	var label: Label = view.selection_number_label()
	var style: Dictionary = view.selection_number_style()
	var shader_mat: ShaderMaterial = label.material as ShaderMaterial
	var font: Font = label.get_theme_font("font")
	var font_names: PackedStringArray = (font as SystemFont).font_names if font is SystemFont else PackedStringArray()
	var top: Color = shader_mat.get_shader_parameter("color_top") if shader_mat != null else Color.BLACK
	var bottom: Color = shader_mat.get_shader_parameter("color_bottom") if shader_mat != null else Color.BLACK
	var line_h: float = float(shader_mat.get_shader_parameter("line_height")) if shader_mat != null else 0.0
	_check("数字样式：Cambria Math / 字号 22（血条 10）/ 蓝#4FA8FF→白渐变 / 无描边（font=%s,%d；top=%s bottom=%s；outline=%d）" % [
		str(font_names), label.get_theme_font_size("font_size"), str(top), str(bottom),
		label.get_theme_constant("outline_size")],
		font_names.has("Cambria Math") and label.get_theme_font_size("font_size") == 22
		and top.is_equal_approx(Color(0.31, 0.66, 1.0, 1.0)) and bottom.is_equal_approx(Color.WHITE)
		and shader_mat != null and shader_mat.shader != null
		and shader_mat.shader.resource_path == "res://shaders/text_gradient.gdshader"
		and is_equal_approx(line_h, label.size.y) and label.get_theme_constant("outline_size") == 0
		and int(style["outline_size"]) == 0 and int(style["font_size"]) == 22)
	_check("数字位于敌人头顶/血条上方：label 底边高于血条顶边（label=(%.0f,%.0f) %.0fx%.0f，血条顶=%.0f）" % [
		label.position.x, label.position.y, label.size.x, label.size.y, -UnitView.BAR_OFFSET],
		label.position.y + label.size.y < -UnitView.BAR_OFFSET
		and absf(label.position.x + label.size.x * 0.5) < 1.0)
	_check("数字直接显示、无弹出动画：新选中敌人时 label 立即可见且文本为 1、无 Tween 绑定",
		label.visible and label.text == "1" and view.get_tree().get_processed_tweens().is_empty())


func _test_charm_ui() -> void:
	var battle = BattleScenePack.instantiate()
	battle.scenario_path = "res://tests/fixtures/charm_ui_click.json"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(14)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	for _i: int in 240:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == 1:
			break
	_check("真实场景装配后轮到 u1 沃雅妮莎（input=%d，errors=%s）" % [battle.input_unit_id, str(battle.scenario.errors)],
		battle.input_unit_id == 1 and battle.scenario.errors.is_empty()
		and battle.session.current_unit() != null and battle.session.current_unit().unit_id == 1)
	var u1: UnitState = battle.scenario.unit_by_id(1)
	var enemies: Array[int] = [11, 12, 13, 14]
	var cells: Dictionary = {11: Vector2i(6, 3), 12: Vector2i(7, 3), 13: Vector2i(8, 3), 14: Vector2i(9, 3)}
	_check("开局所有敌人头上没有数字", _numbers(battle, enemies) == ["", "", "", ""])

	# ① 点技能图标 → 进入敌人选择模式
	var opened: bool = await _click_charm_skill(battle, driver)
	_check("真实点击【伴尔共沦】：进入 SKILL_TARGET 选择模式，尚未选人（mode=%s）" % battle.selection.mode_name(),
		opened and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_skill_id == &"vodyanitsa_charm"
		and battle.selection.pending_targets.is_empty()
		and str(battle.hud_label.text).contains("选择 1~3 名敌人"))
	# ② 未选任何敌人再点一次技能 → 无效提示 + 留在选择模式
	var rejects_before: int = Reject.recent().size()
	var clicked_again: bool = await _click_charm_skill(battle, driver)
	await _frames(4)
	var recent_text: String = str(Reject.recent().back()) if Reject.recent().size() > rejects_before else ""
	_check("无目标再点技能：HUD=「%s」，Reject +%d，仍保持选择模式、未选人、无数字" % [
		str(battle.hud_label.text), Reject.recent().size() - rejects_before],
		clicked_again and str(battle.hud_label.text) == "无效技能：未选择目标"
		and Reject.recent().size() > rejects_before and recent_text.contains("无效技能：未选择目标")
		and battle.selection.mode == SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_targets.is_empty()
		and _numbers(battle, enemies) == ["", "", "", ""])

	# ③ 依次点 A / B / C → 数字 1 / 2 / 3
	for i: int in 3:
		var uid: int = enemies[i]
		await driver._click_world(cells[uid] as Vector2i)
		await _frames(4)
		if i == 0:
			_check("点第 1 个敌人 A(6,3)：pending=[11]，A 头顶显示艺术字 1，其余无数字",
				battle.selection.pending_targets == [11]
				and _numbers(battle, enemies) == ["1", "", "", ""]
				and _visible_all(battle, enemies) == [true, false, false, false])
			_check_style(battle)
		elif i == 1:
			_check("点第 2 个敌人 B(7,3)：pending=[11,12]，数字 1、2（%s）" % str(_numbers(battle, enemies)),
				battle.selection.pending_targets == [11, 12]
				and _numbers(battle, enemies) == ["1", "2", "", ""])
		else:
			_check("点第 3 个敌人 C(8,3)：pending=[11,12,13]，数字 1、2、3（%s）" % str(_numbers(battle, enemies)),
				battle.selection.pending_targets == [11, 12, 13]
				and _numbers(battle, enemies) == ["1", "2", "3", ""])

	# ④ 已满 3 人再点第 4 个 D → 拒绝并提示，不改变已选
	var rejects_full: int = Reject.recent().size()
	await driver._click_world(cells[14] as Vector2i)
	await _frames(4)
	_check("已满 3 人点第 4 个 D(9,3)：HUD=「%s」，Reject +%d，已选仍 [11,12,13]，数字仍 1/2/3" % [
		str(battle.hud_label.text), Reject.recent().size() - rejects_full],
		str(battle.hud_label.text) == "最多选择 3 名敌人" and Reject.recent().size() > rejects_full
		and battle.selection.pending_targets == [11, 12, 13]
		and _numbers(battle, enemies) == ["1", "2", "3", ""])

	# ⑤ 点已选中的 B 取消 → 后面的 C 数字从 3 回退到 2
	await driver._click_world(cells[12] as Vector2i)
	await _frames(4)
	var b_label: Label = battle.unit_views.view_of(12).selection_number_label()
	_check("点已选中的 B(7,3) 取消：pending=[11,13]，B 数字隐藏，C 由 3 回退为 2（%s）" % str(_numbers(battle, enemies)),
		battle.selection.pending_targets == [11, 13]
		and _numbers(battle, enemies) == ["1", "", "2", ""]
		and b_label != null and not b_label.visible)
	# ⑥ 再点 B 重新选中 → 追加为 3；点 A 取消 → C=1、B=2（数字比被取消者大的都回退）
	await driver._click_world(cells[12] as Vector2i)
	await _frames(4)
	_check("再点 B 重新选中：pending=[11,13,12]，数字 A=1/C=2/B=3（%s）" % str(_numbers(battle, enemies)),
		battle.selection.pending_targets == [11, 13, 12]
		and _numbers(battle, enemies) == ["1", "3", "2", ""])
	await driver._click_world(cells[11] as Vector2i)
	await _frames(4)
	_check("再点 A 取消 1：pending=[13,12]，C 回退为 1、B 回退为 2（%s）" % str(_numbers(battle, enemies)),
		battle.selection.pending_targets == [13, 12]
		and _numbers(battle, enemies) == ["", "2", "1", ""])

	# ⑦ 再次点击技能 → 应用心控：u13/u12 受控、数字清空
	var cast_clicked: bool = await _click_charm_skill(battle, driver)
	for _i: int in 160:
		await process_frame
		if battle.selection.mode != SelectionState.Mode.SKILL_TARGET and battle.session.current_unit() != null and (battle.driver == null or not battle.driver.is_running()):
			break
	await _frames(8)
	var e12: UnitState = battle.scenario.unit_by_id(12)
	var e13: UnitState = battle.scenario.unit_by_id(13)
	var e11: UnitState = battle.scenario.unit_by_id(11)
	var e14: UnitState = battle.scenario.unit_by_id(14)
	_check("再次点技能应用心控：u13/u12 成为受控单位（u13=%s u12=%s），未选 u11/u14 不受控，选择模式结束" % [
		str(e13.is_controlled()), str(e12.is_controlled())],
		cast_clicked and e13.is_controlled() and e12.is_controlled()
		and e13.controller_id() == 1 and e12.controller_id() == 1
		and not e11.is_controlled() and not e14.is_controlled()
		and battle.selection.mode != SelectionState.Mode.SKILL_TARGET
		and battle.selection.pending_targets.is_empty())
	_check("施放后所有敌人头上的数字清空并隐藏（%s）" % str(_numbers(battle, enemies)),
		_numbers(battle, enemies) == ["", "", "", ""]
		and not _visible_all(battle, enemies).has(true))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(3)
