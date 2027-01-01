extends SceneTree
## 第六章《天国与地狱》真实入口点击流程（vol6）：
##   ① 选关页真实点击第六章卡（vol5 通关后解锁）→ 选人页 7 民兵（无沃雅妮莎）→ 真实点击出击 → 战斗场景装配
##   ② 序章对白真实点击推进到开战（battle_start / 等 continue flag）；顶部时钟槽 12/12 可见
##   ③ 真实点击技能：狂野打击（一拳碎 A，忽略 10 HP）→ 弹窗 tier=A → 分数 +13 / 槽下文字刷新
##      范围扫击（周围 E 群清空）→ 弹窗入队 → 分数按表累加
##      破坏打击（砖墙变 OPEN + MapView 擦除 + 相邻目标 -1）
##   ④ 作乱结算：达标 → 作乱成功结算页 → 真实点击「继续」→ battle_result_continue → 余烬章对白 → level_clear → 通关落盘
##   ⑤ 真实失败边界：结算页通用文字/继续隐藏已由 test_vol6_clock_ui 守卫；此套件走真场景胜利闭环。

const LevelSelectScene = preload("res://scenes/ui/level_select.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const LevelPickClass = preload("res://scripts/systems/session/level_pick.gd")
const LEVEL_ID: String = "winter_palace_plaza"
const VOL5_CLEARED: Array = [
	"fairy_village_01", "betegale_lake_01",
	"fairy_village_trainground", "fairy_village_trainground_2",
	"winter_palace_01",
]
const REQUIRED: Array[String] = ["yevgeniya", "anisya", "maxim", "prasatige", "jeremia", "semion", "visage"]

var _checks: int = 0
var _failures: int = 0
var _battle: Node = null
var _driver = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol6 真实入口点击流程（选关 → 选人 7 人 → 剧情开战 → 作乱技能点击 → 结算 → 余烬章通关） ===")
	await _test()
	if _driver != null and is_instance_valid(_driver):
		_driver.running = false
		_driver.queue_free()
	_driver = null
	if _battle != null and is_instance_valid(_battle):
		_battle.queue_free()
	_battle = null
	LevelPickClass.set_pick("", "")
	var save: Node = root.get_node_or_null("Save")
	if save != null:
		save.progress.load_from_dict({})
	await _frames(3)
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


func _wheel(position: Vector2, button_index: int) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.position = position
	ev.global_position = position
	ev.button_index = button_index
	ev.pressed = true
	ev.factor = 1.0
	root.push_input(ev, true)
	await _frames(2)


func _in_view(scroller: Control, target: Control) -> bool:
	return scroller.get_global_rect().has_point(target.get_global_rect().get_center())


func _click_widget(control: Control) -> void:
	if control == null:
		return
	var pos: Vector2 = control.get_global_rect().get_center()
	await _click_at(pos)


func _click_at(pos: Vector2) -> void:
	var viewport: Viewport = root
	for pressed: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		viewport.push_input(ev, true)
		await process_frame
	await _frames(2)


func _wait_player_input(limit_frames: int = 900) -> bool:
	for i: int in limit_frames:
		await process_frame
		if _battle == null or _battle.session == null:
			return false
		if _battle.session.is_over():
			return false
		var cur: UnitState = _battle.session.current_unit()
		if cur != null and cur.side == UnitState.Side.PLAYER and int(_battle.input_unit_id) == cur.unit_id \
				and (_battle.driver == null or not _battle.driver.is_running()):
			return true
	return false


func _target_set(scene: Node) -> Dictionary:
	var out: Dictionary = {}
	for raw: Variant in scene.scenario.targets.cells():
		var c: Vector2i = raw as Vector2i
		out[c] = true
	return out


func _free_stand_cell(scene: Node, cell: Vector2i, targets: Dictionary) -> bool:
	if not scene.grid.is_inside(cell) or targets.has(cell):
		return false
	if not scene.grid.is_terrain_walkable(cell) or scene.grid.get_occupant(cell) >= 0:
		return false
	if scene.grid.is_prop(cell):
		return false
	if scene.grid.is_door(cell) and not scene.grid.is_door_open(cell):
		return false
	return true


func _teleport_actor(scene: Node, actor: UnitState, cell: Vector2i) -> bool:
	if actor == null or cell.x < 0:
		return false
	if not scene.grid.place_unit(actor.unit_id, cell):
		return false
	await scene._on_story_units_teleported([])
	await _frames(4)
	scene.hud.riot_clock.refresh()
	return true


func _open_skill_panel(scene: Node) -> void:
	if scene.hud.character_skill_host != null and scene.hud.character_skill_host.visible:
		return
	if scene.hud.character_skill_toggle != null:
		await _driver._click_control(scene.hud.character_skill_toggle)
		await _frames(4)


func _click_skill(scene: Node, skill_id: String) -> bool:
	await _open_skill_panel(scene)
	var panel = scene.hud.character_skill_panel
	if panel == null:
		return false
	var btn: Button = panel.button_of(StringName(skill_id))
	if btn == null or not btn.is_visible_in_tree() or btn.disabled:
		return false
	await _driver._click_control(btn)
	await _frames(4)
	return true


func _dismiss_popup_by_click(scene: Node) -> void:
	if scene.riot_popup == null or not scene.riot_popup.is_visible():
		return
	var center: Vector2 = scene.get_viewport().get_visible_rect().size * 0.5
	await _driver._click_at(center)
	await _frames(4)


func _test() -> void:
	var save: Node = root.get_node_or_null("Save")
	_check("Save 服务在", save != null)
	if save != null:
		save.ensure()
		save.progress.load_from_dict({"cleared": VOL5_CLEARED.duplicate(), "unlocked": [LEVEL_ID]})

	# ① 选关页真实点击第六章卡（winter_palace_plaza）
	var page = LevelSelectScene.instantiate()
	root.add_child(page)
	await _frames(4)
	var card: Control = null
	for node: Node in page.find_children("*", "PanelContainer", true, false):
		if node.has_meta("level_id") and str(node.get_meta("level_id")) == LEVEL_ID:
			card = node as Control
	_check("选关页出现第六章关卡卡（winter_palace_plaza）", card != null)
	if card == null:
		page.queue_free()
		return
	var button: Button = null
	for node2: Node in card.find_children("*", "Button", true, false):
		button = node2 as Button
		break
	_check("vol5 通关后第六章卡解锁（按钮可用：%s；disabled=%s）" % [button.text if button != null else "<无>", str(button.disabled if button != null else true)],
		button != null and not button.disabled)
	if button == null:
		page.queue_free()
		return
	var scroller: Control = page.scroll_area
	var wheel_pos: Vector2 = scroller.get_global_rect().get_center()
	var steps: int = 0
	while steps < 140 and not _in_view(scroller, button):
		await _wheel(wheel_pos, MOUSE_BUTTON_WHEEL_DOWN)
		steps += 1
	_check("真实滚轮把第六章卡滚进可视区（%d 步，offset=%.0f）" % [steps, scroller.scroll_offset],
		steps < 140 and _in_view(scroller, button))
	if not _in_view(scroller, button):
		page.queue_free()
		return
	await _click_widget(button)
	await _frames(10)
	var scene_after_pick: Node = current_scene
	_check("真实点击第六章卡 → 切到选人页（%s）" % (scene_after_pick.scene_file_path if scene_after_pick != null else "null"),
		scene_after_pick != null and scene_after_pick.scene_file_path.ends_with("party_select.tscn"))
	_check("LevelPick 记住第六章（%s）" % str(LevelPickClass.id), LevelPickClass.id == LEVEL_ID)
	page.queue_free()
	await _frames(2)
	if scene_after_pick == null or not scene_after_pick.scene_file_path.ends_with("party_select.tscn"):
		return

	# ② 选人页：7 名必需民兵（无沃雅妮莎）→ 真实点击出击
	var party_page: Node = scene_after_pick
	var level_id: String = str(party_page._builder.level.id) if party_page._builder != null else ""
	_check("选人页加载的关卡 = winter_palace_plaza（%s）" % level_id, level_id == LEVEL_ID)
	var selected: Array = party_page._builder.selected if party_page._builder != null else []
	var missing: Array[String] = []
	var has_vody: bool = false
	for cfg: String in REQUIRED:
		if not selected.has(cfg):
			missing.append(cfg)
	if selected.has("vodyanitsa"):
		has_vody = true
	_check("选人页默认队伍 = 7 名民兵且不含沃雅妮莎（缺 %s；has_vody=%s）" % [str(missing), str(has_vody)],
		missing.is_empty() and not has_vody and selected.size() == 7)
	_check("选人页有出击按钮", party_page._launch_button != null)
	if party_page._launch_button == null or not missing.is_empty():
		return
	await _click_widget(party_page._launch_button)
	await _frames(16)
	_battle = current_scene
	_check("真实点击出击 → 切到战斗场景（%s）" % (_battle.scene_file_path if _battle != null else "null"),
		_battle != null and _battle.scene_file_path.ends_with("battle.tscn"))
	if _battle == null or not _battle.scene_file_path.ends_with("battle.tscn"):
		return
	_battle.pacing_enabled = false
	_battle.auto_advance = false
	_battle.result_navigation_enabled = false
	_battle.level_exit_enabled = false
	_battle.enemy_aim_seconds = 0.0
	await _frames(8)
	_check("战斗场景装配无错（%s）" % str(_battle.scenario.errors if _battle.scenario != null else "null"),
		_battle.session != null and _battle.scenario != null and not _battle.scenario.has_errors()
		and _battle._clear_rule != null and _battle._clear_rule.type == LevelClearRule.RIOT)
	if _battle.session == null or _battle.scenario == null:
		return
	_check("开场章节 = vol6_1_prelude（%s）" % _battle.story_runner.current_chapter(),
		_battle.story_runner.current_chapter() == "vol6_1_prelude")
	_check("顶部时钟槽可见且初始 12/12（tick=%s）" % _battle.hud.riot_clock.tick_text(),
		_battle.hud.riot_clock != null and _battle.hud.riot_clock.visible and _battle.hud.riot_clock.tick_text() == "12/12")
	var units_ok: bool = true
	var pcount: int = 0
	var ecount: int = 0
	for u: UnitState in _battle.session.units:
		if u.side == UnitState.Side.PLAYER: pcount += 1
		else: ecount += 1
	_check("场上 7 民兵 / 10 敌人（%d / %d）" % [pcount, ecount], pcount == 7 and ecount == 10)

	# ③ 真实点击剧情推进：序章对白 → battle_start → 停在 battle_result_continue 等待标记
	_driver = Driver.new()
	root.add_child(_driver)
	_driver.setup(_battle, {"actor_id": 1})
	_driver.running = true
	await _frames(2)
	var advanced: bool = await _driver._advance_dialogue(400)
	await _frames(8)
	_check("真实点击推进序章对白到开战闸门（advanced=%s enabled=%s）" % [
		str(advanced), str(_battle.session.victory_enabled)],
		advanced and _battle.session.victory_enabled)
	var wait_info: Dictionary = _battle.story_runner.current_wait()
	_check("序章停在 wait flag battle_result_continue（%s）" % str(wait_info),
		str(wait_info.get("type", "")) == "flag" and str(wait_info.get("name", "")) == "battle_result_continue")
	if not _battle.session.victory_enabled:
		return
	if _battle.input_unit_id < 0:
		await _battle._advance_until_player_turn()
		await _frames(6)
	if _battle.story_view != null:
		_battle.story_view.visible = false
	var player_ready: bool = await _wait_player_input(600)
	if not player_ready:
		await _battle._advance_until_player_turn()
		await _frames(6)
		player_ready = await _wait_player_input(120)
	_check("开战后轮到玩家操作（input=u%d current=u%d）" % [
		int(_battle.input_unit_id), _battle.session.current_unit().unit_id if _battle.session.current_unit() != null else -1],
		player_ready)
	if not player_ready:
		return

	# ④ 狂野打击：真实点击技能 + 真实点击相邻 A 级物品 → 无视 HP 摧毁 → 弹窗 tier=A → 分数 +13
	var targets_map: Dictionary = _target_set(_battle)
	var actor: UnitState = _battle.session.current_unit()
	_check("当前玩家单位有 3 个作乱主动技能（%s）" % str(_battle.scenario.character_skills_of(actor.unit_id).map(func(s: CharacterSkill) -> String: return str(s.id))),
		_battle.scenario.character_skills_of(actor.unit_id).size() == 3)
	var a_target: Vector2i = Vector2i(-1, -1)
	var a_stand: Vector2i = Vector2i(-1, -1)
	for raw_t: Variant in _battle.scenario.targets.cells():
		var tc: Vector2i = raw_t as Vector2i
		if _battle.scenario.targets.tier(tc) != "A":
			continue
		for off: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
				Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var cand: Vector2i = tc + off
			if _free_stand_cell(_battle, cand, targets_map):
				a_target = tc
				a_stand = cand
				break
		if a_stand.x >= 0:
			break
	_check("找到 A 级物品邻格可站位（target=%s stand=%s）" % [str(a_target), str(a_stand)], a_stand.x >= 0)
	if a_stand.x < 0:
		return
	var a_hp_before: int = _battle.scenario.targets.hp(a_target)
	_battle.grid.remove_unit(actor.unit_id)
	var tp_ok: bool = await _teleport_actor(_battle, actor, a_stand)
	_check("试站位到 A 级物品旁（成功=%s；A HP=%d）" % [str(tp_ok), a_hp_before], tp_ok and a_hp_before == 10)
	if not tp_ok:
		return
	var clicked_wild: bool = await _click_skill(_battle, "riot_wild_strike")
	await _frames(3)
	var in_skill_target: bool = _battle.selection.mode == SelectionState.Mode.SKILL_TARGET
	_check("真实点击『狂野打击』按钮进入选格（clicked=%s mode=%s）" % [str(clicked_wild), _battle.selection.mode_name()],
		clicked_wild and in_skill_target)
	await _driver._click_world(a_target)
	await _frames(6)
	var popup_after_wild: Dictionary = _battle.riot_popup.current_item() if _battle.riot_popup != null else {}
	_check("真实点击 A 级物品：无视 10 HP 被摧毁（remaining=%s）" % str(not _battle.scenario.targets.has(a_target)),
		not _battle.scenario.targets.has(a_target))
	_check("弹窗『你砸了什么』弹出且为 A 级（tier=%s name=%s visible=%s）" % [
		str(popup_after_wild.get("tier", "")), str(popup_after_wild.get("name", "")), str(_battle.riot_popup.is_visible())],
		_battle.riot_popup.is_visible() and str(popup_after_wild.get("tier", "")) == "A"
		and not str(popup_after_wild.get("name", "")).is_empty() and not str(popup_after_wild.get("text", "")).is_empty())
	_check("分数 +13 且槽下文字刷新（score=%d %s）" % [_battle.session.score(), _battle.hud.riot_clock.score_text()],
		_battle.session.score() == 13 and _battle.hud.riot_clock.score_text() == "已砸价值 13 / 150"
		and _battle.hud.riot_clock.tick_text() == "12/12")
	await _dismiss_popup_by_click(_battle)
	_check("真实点击关闭弹窗后隐藏", _battle.riot_popup != null and not _battle.riot_popup.is_visible())
	# 推进到下一名玩家回合
	await _battle._advance_until_player_turn()
	await _frames(6)
	var ready2: bool = await _wait_player_input(600)
	_check("狂野打击后自动结束回合并轮到下一名玩家（ready=%s current=u%d）" % [
		str(ready2), _battle.session.current_unit().unit_id if _battle.session.current_unit() != null else -1], ready2)
	if not ready2:
		return

	# ⑤ 范围扫击：找 E 级相邻簇旁站位；真实点击技能 → 周围高价值物品受 5 伤害、E 全碎 → 弹窗 → 分数累加
	actor = _battle.session.current_unit()
	targets_map = _target_set(_battle)
	var e_stand: Vector2i = Vector2i(-1, -1)
	var e_best: int = -1
	for raw_e: Variant in _battle.scenario.targets.cells():
		var ec: Vector2i = raw_e as Vector2i
		if _battle.scenario.targets.tier(ec) != "E":
			continue
		for off2: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
				Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var cand2: Vector2i = ec + off2
			if not _free_stand_cell(_battle, cand2, targets_map):
				continue
			var adj_e: int = 0
			for off3: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
					Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var nc: Vector2i = cand2 + off3
				if targets_map.has(nc):
					adj_e += 1
			if adj_e > e_best:
				e_best = adj_e
				e_stand = cand2
	_check("找到 E 级簇旁最佳站位（stand=%s 相邻目标数=%d）" % [str(e_stand), e_best], e_stand.x >= 0 and e_best >= 1)
	if e_stand.x < 0:
		return
	var adj_targets_before: Dictionary = {}
	for off4: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
			Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var atc: Vector2i = e_stand + off4
		if _battle.scenario.targets.has(atc):
			adj_targets_before[atc] = {"hp": _battle.scenario.targets.hp(atc), "tier": _battle.scenario.targets.tier(atc)}
	_battle.grid.remove_unit(actor.unit_id)
	var tp2_ok: bool = await _teleport_actor(_battle, actor, e_stand)
	_check("试站位到 E 级簇旁（成功=%s；相邻目标=%d）" % [str(tp2_ok), adj_targets_before.size()], tp2_ok)
	if not tp2_ok:
		return
	var score_before_sweep: int = _battle.session.score()
	var clicked_sweep: bool = await _click_skill(_battle, "riot_sweep")
	await _frames(8)
	var want_gain: int = 0
	var sweep_ok: bool = clicked_sweep
	for tc2: Vector2i in adj_targets_before.keys():
		var before: Dictionary = adj_targets_before[tc2] as Dictionary
		var hp0: int = int(before.get("hp", 0))
		var tier0: String = str(before.get("tier", ""))
		if hp0 <= 5:
			if _battle.scenario.targets.has(tc2):
				sweep_ok = false
			want_gain += _battle.scenario.targets.score_of(tc2) if _battle.scenario.targets.has(tc2) else int({"A": 13, "B": 9, "C": 5, "D": 3, "E": 2}.get(tier0, 0))
		else:
			if not _battle.scenario.targets.has(tc2) or _battle.scenario.targets.hp(tc2) != hp0 - 5:
				sweep_ok = false
	_check("真实点击『范围扫击』：相邻目标 E/C/D 全碎、B/A 扣 5 HP（%d 个目标，得分 +%d）" % [
		adj_targets_before.size(), want_gain],
		sweep_ok and _battle.session.score() == score_before_sweep + want_gain
		and _battle.hud.riot_clock.score_text() == "已砸价值 %d / 150" % _battle.session.score())
	# 范围扫击一次可能打碎多个 → 弹窗排队逐个点击关闭
	var dismiss_guard: int = 0
	while _battle.riot_popup != null and _battle.riot_popup.is_visible() and dismiss_guard < 8:
		await _dismiss_popup_by_click(_battle)
		dismiss_guard += 1
	_check("范围扫击弹窗队列可逐个真实点击关闭干净（%d 次点击）" % dismiss_guard,
		_battle.riot_popup != null and not _battle.riot_popup.is_visible() and _battle.riot_popup.pending_count() == 0)
	await _battle._advance_until_player_turn()
	await _frames(6)
	var ready3: bool = await _wait_player_input(600)
	_check("范围扫击后轮到下一名玩家（ready=%s）" % str(ready3), ready3)
	if not ready3:
		return

	# ⑥ 破坏打击：找贴墙且邻目标的站位 → 墙 IMPASSABLE_COVER → OPEN + 目标 -1 + MapView 贴图擦除
	actor = _battle.session.current_unit()
	targets_map = _target_set(_battle)
	var wall_cell: Vector2i = Vector2i(-1, -1)
	var wall_stand: Vector2i = Vector2i(-1, -1)
	var wall_target: Vector2i = Vector2i(-1, -1)
	for raw_w: Variant in _battle.scenario.targets.cells():
		var wtc: Vector2i = raw_w as Vector2i
		for off5: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
				Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var pc: Vector2i = wtc + off5
			if not _free_stand_cell(_battle, pc, targets_map):
				continue
			for off6: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var wc: Vector2i = pc + off6
				if _battle.grid.is_door(wc):
					continue
				if _battle.grid.get_cell_kind(wc) == CellKind.Type.IMPASSABLE_COVER:
					wall_cell = wc
					wall_stand = pc
					wall_target = wtc
					break
			if wall_stand.x >= 0:
				break
		if wall_stand.x >= 0:
			break
	if wall_stand.x < 0:
		# 回退：只要贴墙的站位（不要求同时邻目标）
		for wc2: Vector2i in _battle.grid.door_cells():
			pass
		for x: int in range(1, 74):
			for y: int in range(1, 59):
				var wc3: Vector2i = Vector2i(x, y)
				if _battle.grid.is_door(wc3) or _battle.grid.get_cell_kind(wc3) != CellKind.Type.IMPASSABLE_COVER:
					continue
				for off7: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
					var pc2: Vector2i = wc3 + off7
					if _free_stand_cell(_battle, pc2, targets_map):
						wall_cell = wc3
						wall_stand = pc2
						break
				if wall_stand.x >= 0:
					break
			if wall_stand.x >= 0:
				break
	_check("找到可破坏砖墙旁站位（wall=%s stand=%s target=%s）" % [str(wall_cell), str(wall_stand), str(wall_target)],
		wall_stand.x >= 0 and wall_cell.x >= 0)
	if wall_stand.x < 0:
		return
	_battle.grid.remove_unit(actor.unit_id)
	var tp3_ok: bool = await _teleport_actor(_battle, actor, wall_stand)
	_check("试站位到砖墙旁（成功=%s；墙类型=%d）" % [str(tp3_ok), _battle.grid.get_cell_kind(wall_cell)],
		tp3_ok and _battle.grid.get_cell_kind(wall_cell) == CellKind.Type.IMPASSABLE_COVER)
	if not tp3_ok:
		return
	var wall_target_hp: int = _battle.scenario.targets.hp(wall_target) if _battle.scenario.targets.has(wall_target) else 0
	var clicked_sab: bool = await _click_skill(_battle, "riot_sabotage")
	await _frames(8)
	var wall_broken: bool = _battle.grid.get_cell_kind(wall_cell) == CellKind.Type.OPEN and not _battle.grid.is_door(wall_cell)
	_check("真实点击『破坏打击』：砖墙变 OPEN（原本 IMPASSABLE_COVER）", clicked_sab and wall_broken)
	if wall_target.x >= 0 and wall_target_hp > 0:
		if wall_target_hp <= 1:
			_check("破坏打击同时把相邻残血目标打碎（cell=%s）" % str(wall_target),
				not _battle.scenario.targets.has(wall_target))
		else:
			_check("破坏打击对相邻目标造成 1 点伤害（%d → %d）" % [wall_target_hp, _battle.scenario.targets.hp(wall_target)],
				_battle.scenario.targets.has(wall_target) and _battle.scenario.targets.hp(wall_target) == wall_target_hp - 1)
	dismiss_guard = 0
	while _battle.riot_popup != null and _battle.riot_popup.is_visible() and dismiss_guard < 8:
		await _dismiss_popup_by_click(_battle)
		dismiss_guard += 1
	await _frames(3)

	# ⑦ 作乱结算胜利：补齐分数到 150 → 触发结算页 → 真实点击「继续」→ 余烬章 → level_clear
	var targets_left: Array = _battle.scenario.targets.cells().duplicate()
	for raw_l: Variant in targets_left:
		if _battle.session.score() >= 150:
			break
		var lc: Vector2i = raw_l as Vector2i
		if _battle.scenario.targets.has(lc):
			_battle.scenario.targets.destroy(lc)
	await _frames(3)
	_check("分数达到通关线（score=%d）" % _battle.session.score(), _battle.session.score() >= 150)
	if _battle.session.is_over():
		await _frames(3)
	else:
		await _battle._advance_until_player_turn()
		await _frames(6)
		if not _battle.session.is_over():
			_battle.session._check_battle_over()
			await _battle._play_events()
			await _frames(6)
	var over_ok: bool = _battle.session.is_over() and _battle.session.over_text() == "victory" \
		and _battle._clear_rule.outcome(_battle.session.clear_context()) == "victory"
	_check("作乱达标 → session 以 victory 结束、clear_rule 判胜（over=%s outcome=%s）" % [
		_battle.session.over_text(), _battle._clear_rule.outcome(_battle.session.clear_context())], over_ok)
	await _frames(6)
	var result_layer: BattleResultLayer = _battle.result_layer
	_check("真实场景弹出作乱结算页：作乱成功 / 已砸价值 X / 用时 / 继续可见（%s | %s | %s）" % [
		result_layer.title_label.text if result_layer != null and result_layer.title_label != null else "",
		result_layer.score_label.text if result_layer != null and result_layer.score_label != null else "",
		result_layer.tier_label.text if result_layer != null and result_layer.tier_label != null else ""],
		result_layer != null and result_layer.shown and result_layer.layer != null and result_layer.layer.visible
		and result_layer.title_label != null and result_layer.title_label.text == "作乱成功"
		and result_layer.score_label != null and result_layer.score_label.text.contains("150")
		and result_layer.tier_label != null and result_layer.tier_label.text.contains("回合")
		and result_layer.continue_button != null and result_layer.continue_button.visible)
	if result_layer == null or result_layer.continue_button == null:
		return
	await _driver._click_control(result_layer.continue_button)
	await _frames(8)
	_check("真实点击『继续』：结算页隐藏、flag 放行序章等待并进入余烬章（chapter=%s）" % _battle.story_runner.current_chapter(),
		_battle.story_runner.current_chapter() == "vol6_2_epilogue"
		and result_layer.layer != null and not result_layer.layer.visible)
	# 真实点击推进余烬章对白 → level_clear
	_driver.running = true
	await _frames(4)
	for _round: int in 12:
		if _battle.story_runner.level_cleared:
			break
		await _driver._advance_dialogue(400)
		await _frames(6)
	_check("真实点击推进余烬章对白到 level_clear（chapter=%s level_cleared=%s）" % [
		_battle.story_runner.current_chapter(), str(_battle.story_runner.level_cleared)],
		_battle.story_runner.level_cleared)
	await _frames(12)
	_check("通关落盘：winter_palace_plaza 已记入 cleared 且回选关（exit=%s）" % str(_battle.last_level_exit),
		save != null and bool(save.progress.is_cleared(LEVEL_ID)) and _battle.last_level_exit == _battle.LEVEL_SELECT_SCENE)
