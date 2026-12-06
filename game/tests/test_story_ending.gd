extends SceneTree
## 第三波演出 + 尾声守卫：
## ① wave_3 章节数据（相机锁精英 / 敌人撤场 / 走到门口 / 切场景）；
## ② 真场景：进入第三波 → 对话推完 → 敌人撤场 → 走到门口 → 请求切场景；
## ③ 尾声场景（house.tscn）能播完并置 finished。

const LEVEL: String = "fairy_village_01"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 第三波演出 + 尾声 ===")
	var raw: Dictionary = ConfigLoader.read_json("res://data/maps/%s.json" % LEVEL)
	var chapters: Array = raw["script"]["chapters"] as Array
	var ids: Array = chapters.map(func(c: Dictionary) -> String: return str(c.get("id", "")))
	_check("章节顺序含 wave_3（%s）" % str(ids), ids == ["tutorial_1", "tutorial_2", "tutorial_3", "wave_1", "wave_2", "wave_3"])
	var wave3: Dictionary = chapters[5]
	_check("第三波演出期间锁输入", _has_op(wave3, "input_lock"))
	_check("第三波有相机锁定 + cine 编排", _has_op(wave3, "camera") and _has_cine(wave3))
	_check("第三波用「走进框线」触发（region_entered）", _has_wait(wave3, "region_entered"))
	_check("第三波用真实自杀链（不再用 enemies_leave）", not _has_op(wave3, "enemies_leave"))
	_check("第三波切到尾声场景", _has_op(wave3, "scene_change"))
	var elites: Array = (raw["waves"] as Array).map(func(w: Dictionary) -> Array: return w.get("units", []) if int(w.get("id", 0)) == 3 else [])[2]
	var camera_step: Dictionary = (wave3["steps"] as Array).filter(func(s: Dictionary) -> bool: return str(s.get("op", "")) == "camera")[0]
	_check("相机锁定的格子与第三波一致（%s）" % str(elites.size()), (camera_step["cells"] as Array).size() == 3)
	# 用户 2026-12-05：心控 + 自杀之后要等 1 秒再把镜头平移回沃雅妮莎
	var vodya_cine: Dictionary = {}
	for ch_step: Variant in (wave3["steps"] as Array):
		var step: Dictionary = ch_step as Dictionary
		if str(step.get("op", "")) == "cine" and str(step.get("id", "")) == "w3_vodya":
			vodya_cine = step
			break
	_check("第三波有「与海为敌」演出", not vodya_cine.is_empty())
	var vodya_steps: Array = vodya_cine.get("steps", []) as Array
	var sea_foe_index: int = -1
	var pan_index: int = -1
	for index: int in vodya_steps.size():
		var s: Dictionary = vodya_steps[index] as Dictionary
		if str(s.get("skill", "")) == "vodyanitsa_sea_foe":
			sea_foe_index = index
		elif sea_foe_index >= 0 and str(s.get("do", "")) == "camera" \
				and str(s.get("mode", "")) == "follow" and str(s.get("unit", "")) == "vodyanitsa":
			if pan_index < 0:
				pan_index = index
	_check("自杀之后有「镜头平移回沃雅妮莎」（自杀 idx=%d / 平移 idx=%d）" % [sea_foe_index, pan_index],
		sea_foe_index >= 0 and pan_index > sea_foe_index)
	var wait_between: float = 0.0
	for index: int in range(sea_foe_index + 1, maxi(sea_foe_index + 1, pan_index)):
		var s2: Dictionary = vodya_steps[index] as Dictionary
		if str(s2.get("do", "")) == "wait":
			wait_between += float(s2.get("seconds", 0.0))
	_check("平移前先等约 1 秒（%.2f）" % wait_between, wait_between >= 0.99)

	# 静默强杀 -> 真尸体（独立场景）
	await _test_silent_kill_corpse()

	# 真场景：跳到第三波
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = LEVEL
	scene.auto_advance = false
	scene.story_scene_change_enabled = false   # 测试里拦截真正的换场景
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()
	await _frames(4)
	# 先把前两波清掉（真实玩法会打掉），避免撤场动作后波次系统又刷下一波
	await _clear_waves(scene, 3)
	for i: int in 5:
		scene.story_runner.skip_chapter()
		await _frames(3)
	_check("进入第三波（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == "wave_3")
	var enemies_before: int = _alive_enemies(scene)
	_check("第三波精英在场（%d）" % enemies_before, enemies_before > 0)
	# 停在「心控 + 命令自杀」刚结束的那一刻：玩家此刻就该看见三具尸体。
	# （真实机型这里没有任何「下一手推进」来帮忙补同步，所以这条断言能抓住漏同步）
	var corpses_before_vodya: int = _corpse_count(scene)
	var vodya_guard: int = 0
	while vodya_guard < 4000 and not scene.story_host.adapter.flag("cine_w3_vodya_done"):
		vodya_guard += 1
		if scene.story_view.is_busy():
			scene.story_view.advance()
		await _frames(1)
	_check("心控+自杀刚结束就多出 3 具尸体（%d -> %d）" % [corpses_before_vodya, _corpse_count(scene)],
		_corpse_count(scene) - corpses_before_vodya >= 3)

	# 自杀单位 = 尸体：必须和其他尸体完全一致（不显示血条、不显示监视圈）
	# 用户 2026-12-05 真机截图：8/8 的活人身上盖着红叉 —— 视图没刷新，停在死前的画面
	var stale: Array = []
	var dead_views: int = 0
	for uid_v: Variant in scene._unit_views.keys():
		var view: UnitView = scene._unit_views[uid_v]
		if view == null or view.unit == null or not view.unit.is_dead():
			continue
		dead_views += 1
		if view._hp_bar != null and view._hp_bar.visible:
			stale.append(int(uid_v))
	_check("阵亡单位不显示血条（死视图 %d 个，残留 %s）" % [dead_views, str(stale)],
		dead_views > 0 and stale.is_empty())

	# 镜头行为：自杀后等 1 秒 -> 平移回沃雅妮莎，所以此刻相机应该在她附近（不是纵火者那片）
	var vodya_cell: Vector2i = scene.grid.get_cell_of(2)
	var cam: Camera2D = scene.camera_controller.camera if scene.camera_controller != null else null
	if cam != null and vodya_cell.x >= 0:
		var cam_pos: Vector2 = cam.global_position
		var to_vodya: float = cam_pos.distance_to(BoardInteraction.cell_center(vodya_cell))
		var to_arsonists: float = cam_pos.distance_to(BoardInteraction.cell_center(Vector2i(10, 12)))
		_check("镜头已经平移回沃雅妮莎身边（到她 %.0f / 到纵火者 %.0f）" % [to_vodya, to_arsonists],
			to_vodya < to_arsonists)

	# 推完演出对话：剧本会执行 enemies_leave（撤场）并给出「到薇斯纳家」的目标
	# 演出是异步的（走位/抱人/施法/等 3 秒）：一边点对白一边等目标出现
	await _play_until_objective(scene, 4000)
	_check("演出后三名纵火者都倒下（在场 %d）" % _alive_enemies(scene), _alive_enemies(scene) == 0)
	_check("地上留下尸体（%d 具）" % _corpse_count(scene), _corpse_count(scene) >= 3)
	# 表现层断言：心控特效要打在**被控者**身上（施法者在镜头外，只有目标处能看到）
	var charm_fx_cells: Array[String] = []
	for log_line: Variant in scene.presentation_log:
		var entry: String = str(log_line)
		if entry.begins_with("skill_fx:vodyanitsa_charm@"):
			charm_fx_cells.append(entry.get_slice("@", 1))
	var caster_cell: String = str(scene.grid.get_cell_of(2))
	var on_targets: int = 0
	for cell_text: String in charm_fx_cells:
		if cell_text != caster_cell:
			on_targets += 1
	_check("心控特效也打在目标身上（共 %d 处，目标处 %d 处）" % [charm_fx_cells.size(), on_targets],
		on_targets >= 3)
	_check("目标变成「走进红色框线」（实际「%s」）" % scene.story_view.objective_text(),
		scene.story_view.objective_text().contains("框线"))
	# 表现层断言（AGENTS §5）：光有状态不够，玩家看得见的东西也要能断言
	_check("撤退区域真的画出来（%d 格）" % scene.exit_region_cells().size(),
		scene.exit_region_cells().size() == 9)
	_check("屏幕边缘指引三角已激活", scene.story_beacon != null and scene.story_beacon.active)
	var vodya_view = scene._unit_views.get(2, null)
	_check("沃雅妮莎背对镜头（朝北，面向纵火者）：%s" % ("-" if vodya_view == null else vodya_view.facing()),
		vodya_view != null and vodya_view.facing() == "north")
	# 走到门口（(53,43) 的门）→ 剧本请求切场景（测试拦截）
	# 门格本身是关门地形，站到门口相邻格即可（radius 1 判定）
	var door: Vector2i = Vector2i(91, 31)
	var placed: bool = scene.grid.place_unit(1, Vector2i(door.x - 1, door.y))
	_check("能站进红色框线（%s）" % str(door), placed)
	await _wait_scene_change(scene, 240)
	_check("到门口后剧本请求切到尾声场景（%s）" % scene.last_story_scene_change,
		scene.last_story_scene_change == "res://scenes/battle/house.tscn")

	scene.queue_free()
	await _frames(1)

	# 尾声场景
	var house = load("res://scenes/battle/house.tscn").instantiate()
	house.return_on_finish = false
	get_root().add_child(house)
	await _frames(4)
	_check("尾声场景启动", house.view != null and house.view.is_busy())
	var guard: int = 0
	while guard < 40 and house.view.is_busy():
		house.view.advance()
		await _frames(2)
		guard += 1
	# 尾声的未知剧本动作必须留痕（AGENTS §11.2：表现层统一走 Reject，不许只 push_warning）
	Reject.clear()
	house._on_action({"op": "nonsense_op_for_test"})
	_check("尾声未知动作进了 Reject（%s）" % str(Reject.recent()), Reject.contains("尾声"))
	# 尾声剧情数据必须由场景/数据传入，不许写死在脚本里（AGENTS §12.2）
	var house_src: String = FileAccess.get_file_as_string("res://scripts/ui/house_scene.gd")
	_check("尾声脚本里没有写死剧情数据路径", not house_src.contains("res://data/story/"))
	var house_tscn: String = FileAccess.get_file_as_string("res://scenes/battle/house.tscn")
	_check("尾声场景里声明了剧情数据路径", house_tscn.contains("fairy_village_epilogue.json"))
	_check("场景实例能读到数据路径（%s）" % str(house.level_data_path),
		str(house.level_data_path) == "res://data/story/fairy_village_epilogue.json")
	await _frames(4)
	_check("尾声播完（finished=%s）" % str(house.finished), house.finished)
	house.queue_free()
	await _frames(1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 反复「杀光敌人 + 推进波次」直到第 3 波刷出（模拟真实战斗节奏）
## 通用性：不经任何事件/演出的强杀也必须留尸（场景每帧幂等收口 corpse）。
## 单独用一个场景，避免杀掉被心控的目标影响 vodya 演出的对照。
func _test_silent_kill_corpse() -> void:
	var scene = load("res://scenes/tests/battle_3v3.tscn").instantiate()
	scene.pacing_enabled = false
	scene.level_id = LEVEL
	scene.auto_advance = false
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(3)
	scene.session.set_victory_enabled(false)
	scene._story_battle_start()   # 不开始剧本就没有敌人
	await _frames(6)
	var victim: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
			victim = unit
			break
	if victim == null:
		_check("静默强杀检查需要一个敌人（找不到）", false)
		scene.queue_free()
		return
	var victim_cell: Vector2i = scene.grid.get_cell_of(victim.unit_id)
	var before: int = _corpse_count(scene)
	victim.force_death()   # 不走事件、不走演出
	await _frames(3)
	_check("不经事件的强杀也会留尸（%s，%d -> %d）" % [str(victim_cell), before, _corpse_count(scene)],
		_corpse_count(scene) == before + 1 and scene.session.corpses.has(victim_cell))
	scene.queue_free()
	await _frames(1)


func _clear_waves(scene, until_wave: int) -> void:
	var guard: int = 0
	while guard < 12 and not scene.wave_director.spawned.has(until_wave):
		guard += 1
		for unit: UnitState in scene.scenario.units:
			if unit.side == UnitState.Side.ENEMY and not unit.is_dead():
				unit.apply_direct_hp_loss(unit.get_hp() + 999)
		var current_wave: int = scene.wave_director.current_wave_id()
		if current_wave > 0:
			scene.wave_director.notify_wave_cleared(current_wave)
		scene.wave_spawner.tick(scene.session.round_number())
		await _frames(4)


func _alive_enemies(scene) -> int:
	var n: int = 0
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_gone():
			n += 1
	return n


func _has_cine(chapter: Dictionary) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		if str(step.get("op", "")) == "cine":
			return true
	return false


func _corpse_count(scene) -> int:
	if scene.session == null or scene.session.corpses == null:
		return 0
	return scene.session.corpses.count()


func _has_op(chapter: Dictionary, op: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		if str(step.get("op", "")) == op:
			return true
	return false


func _has_wait(chapter: Dictionary, kind: String) -> bool:
	for step: Dictionary in (chapter.get("steps", []) as Array):
		var w: Variant = step.get("wait", null)
		if w is Dictionary and str((w as Dictionary).get("type", "")) == kind:
			return true
	return false


## 一边点对白一边等「走进框线」的目标出现（演出是异步的，不能只点几下就断言）。
func _play_until_objective(scene, max_frames: int) -> void:
	for frame: int in max_frames:
		if scene.story_view.objective_text().contains("框线"):
			return
		if scene.story_view.is_busy():
			scene.story_view.advance()
		await _frames(1)


func _wait_scene_change(scene, max_frames: int) -> void:
	for frame: int in max_frames:
		if scene.last_story_scene_change == "res://scenes/battle/house.tscn":
			return
		await _frames(1)


func _drain_dialogue(scene, limit: int) -> void:
	var guard: int = 0
	while guard < limit and scene.story_view.is_busy():
		scene.story_view.advance()
		await _frames(2)
		guard += 1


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
