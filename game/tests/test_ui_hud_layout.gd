extends SceneTree
## 波次指示器与剧情目标指示器：右边缘对齐、上下分开、不重叠。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 波次/目标指示器布局 ===")
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	get_root().add_child(scene)
	await _frames(5)
	scene.story_view.show_objective("跟随沃雅妮莎，来到训练场地")
	scene.hud.set_wave_info(1, 3, 6, 8)
	await _frames(3)
	var wave: Rect2 = scene.hud.wave_bar.get_global_rect()
	var objective: Rect2 = scene.story_view._objective_panel.get_global_rect()
	print("WAVE=", wave, " OBJECTIVE=", objective)
	_check("两个指示器不重叠", not wave.intersects(objective))
	_check("上下分开（wave.bottom %.1f <= objective.top %.1f）" % [wave.end.y, objective.position.y],
		wave.end.y <= objective.position.y)
	_check("右边缘对齐（%.1f vs %.1f）" % [wave.end.x, objective.end.x],
		is_equal_approx(wave.end.x, objective.end.x))
	_check("都在右上角", wave.position.x > 900.0 and objective.position.x > 900.0)
	# ---- 换人后技能栏必须跟着「当前单位」（用户 2026-12-06 报障：
	# 操控维萨戈后切到阿廖莎，底部还是维萨戈的近战技能栏，点一下移动才对）。
	await scene._advance_until_player_turn()
	await _frames(4)
	var current_actor: UnitState = scene.session.current_unit()
	var stale_unit: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active() \
				and (current_actor == null or unit.unit_id != current_actor.unit_id):
			stale_unit = unit
			break
	_check("场景里有第二个我方单位可用来模拟换人（%s）" % str(stale_unit.config_id if stale_unit != null else "无"),
		stale_unit != null)
	if current_actor != null and stale_unit != null:
		scene._refresh_skill_bar(current_actor)
		await _frames(3)
		var before_slots: Array[String] = _visible_skill_slots(scene)
		# 模拟「技能施放结束后用陈旧 actor 刷新」这条真实路径
		scene._refresh_skill_bar(stale_unit)
		await _frames(3)
		var after_slots: Array[String] = _visible_skill_slots(scene)
		var identity: String = str(current_actor.config_id)
		var stale: String = str(stale_unit.config_id)
		_check("陈旧单位（%s）不会把技能栏改回上一个单位（before=%s after=%s）" % [
			stale, str(before_slots), str(after_slots)], before_slots == after_slots)
		_check("技能栏仍是当前单位 %s 的（不含另一个人的专属技能）" % identity,
			not after_slots.has("bandage_aid") if identity == "alyosha" else true)

	# ---- 角色技能面板：默认收起、展开按钮有效、对话收起技能栏时不重置展开状态。
	# 这条来自真机事故（2026-12-05）：面板默认收起，点击驱动没先展开，
	# alyosha_aim 点不到 → 整个战斗点击测试直接失败。守卫住这个结构契约。
	var host = scene.hud.character_skill_host
	# 用关卡里的 u1（阿廖莎，3 个角色技能）做夹具，不依赖当前是谁的回合
	var actor = scene.scenario.unit_by_id(1)
	scene.hud.refresh_skill_bar(actor)
	_check("角色技能面板默认收起（_character_skill_open=false）",
		host != null and not scene.hud._character_skill_open)
	var entries: Array = scene.hud.character_skill_panel.visible_entries() \
		if scene.hud.character_skill_panel != null else []
	_check("当前单位有角色技能条目（%d 个）" % entries.size(), entries.size() > 0)
	var skill_id: StringName = &""
	if entries.size() > 0:
		skill_id = entries[0].id
	scene.hud.set_skill_bar_visible(true)
	if skill_id != &"":
		var button_early: Button = scene.hud.character_skill_panel.button_of(skill_id)
		_check("技能栏可见但面板未展开时，技能按钮不在可见树里",
			button_early == null or not button_early.is_visible_in_tree())
	var toggle: Button = scene.hud.character_skill_toggle
	_check("存在「技能 ▶」展开按钮", toggle != null)
	if toggle != null:
		toggle.emit_signal("pressed")
	_check("点「技能 ▶」后面板立即可见（open=%s host=%s）" % [
		str(scene.hud._character_skill_open), str(host.visible)], host.visible)
	if skill_id != &"":
		var button: Button = scene.hud.character_skill_panel.button_of(skill_id)
		_check("展开后技能按钮在可见树里", button != null and button.is_visible_in_tree())
		if button != null:
			_check("技能按钮有正的点击区域（%s）" % str(button.get_global_rect()),
				button.get_global_rect().size.x > 4.0 and button.get_global_rect().size.y > 4.0)
	# 对话时技能栏整体收起：面板跟着隐藏，但「展开状态」不能被重置
	scene.hud.set_skill_bar_visible(false)
	_check("对话（收起技能栏）时面板跟着隐藏", not host.visible)
	scene.hud.set_skill_bar_visible(true)
	_check("对话结束后面板恢复展开（不丢展开状态）", host.visible)
	if toggle != null:
		toggle.emit_signal("pressed")
	_check("再点一次「技能 ◀」面板收起", not host.visible)

	# ---- HUD 纯展示面板必须让点击穿透：顶栏/行动轴盖住棋盘边缘时，
	# 相机被夹在棋盘内滚不出来，玩家会**点不到最上面几行格子**（真机事故）。
	_check("顶栏（TopBar）点击穿透", scene.hud.top_bar.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_check("顶栏血条点击穿透", scene.hud.vitals_bars.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_check("顶栏头像点击穿透", scene.hud.hero_portrait.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var turn_bar_panel: Control = scene.hud.host.get_node_or_null(^"BattleHUD/TurnOrderBar") as Control
	_check("行动轴容器点击穿透", turn_bar_panel != null and turn_bar_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_check("行动轴内容点击穿透", scene.hud.turn_order_bar.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	# 反向守卫：技能栏那一条仍然要挡住棋盘点击（不能被误设成穿透），
	# 否则点技能按钮时会把点击漏给下面的棋盘。
	var skill_slot: Control = scene.hud.skill_bar.slot_of(&"end_turn")
	_check("技能栏底板保持 STOP（%d）" % int(scene.hud.skill_panel.mouse_filter),
		scene.hud.skill_panel.mouse_filter == Control.MOUSE_FILTER_STOP)
	_check("技能按钮自身可点（%s）" % ("-" if skill_slot == null else str(int(skill_slot.mouse_filter))),
		skill_slot != null and skill_slot.mouse_filter != Control.MOUSE_FILTER_IGNORE)

	# ---- 开门按钮：贴着闭门时必须可见，且**刷波次之后不能消失**。
	# 真机事故（2026-12-05）：_on_wave_units_changed 里直接调 hud.refresh_skill_bar(actor)，
	# door_adjacent 默认 false → 波次入场后开门按钮被刷没了，AI/玩家都开不了门。
	var door_cell: Vector2i = Vector2i(48, 44)
	var door_side: Vector2i = Vector2i(48, 45)
	_check("夹具：目标格确实是闭合门",
		scene.grid.is_door(door_cell) and not scene.grid.is_door_open(door_cell))
	scene.grid.place_unit(1, door_side)
	scene._refresh_skill_bar(actor)
	var door_slot: Control = scene.hud.skill_bar.slot_of(&"door")
	_check("贴着闭门时开门按钮可见", door_slot != null and door_slot.visible)
	# 刷波次后是否仍可见由「禁止裸调 hud.refresh_skill_bar」的源码守卫保证
	# （test_architecture_boundaries）：这里跑不到「当前单位=贴着门的那个单位」的前置条件，
	# 用源码级断言更可靠。

	scene.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 技能栏上此刻可见的技能 id（按子节点顺序）
func _visible_skill_slots(scene) -> Array[String]:
	var out: Array[String] = []
	if scene.hud == null or scene.hud.skill_bar == null:
		return out
	for child: Node in scene.hud.skill_bar.get_children():
		if child is SkillSlot and child.visible:
			out.append(str(child.entry.id))
	return out


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
