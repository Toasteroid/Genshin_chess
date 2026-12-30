extends SceneTree
## vol4 西蒙要求判定（用户 2026-12-27 报障：把假人打死后就应该立刻判定当前要求通过）。
## 旧代码等待词写错成 "UNIT_DIED"（真实事件词是 "DIED"）→ 击杀假人 102 后要求永不通过、剧本卡死在 vol4_3_semion。
## 真实入口：真实场景 → 真实点击【翔闪】→ 统一开火链击杀假人 102 → 真实点击后续对白 → 进入下一章。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 西蒙要求：击杀假人 102 立即通过 ===")
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground_2"
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 2})
	driver.running = true
	await _frames(2)
	# 跳到西蒙特训章
	for _i: int in 2:
		battle.story_runner.skip_chapter()
		await _frames(6)
	_check("到达 vol4_3_semion（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_3_semion")
	var dummy: UnitState = battle.scenario.unit_by_id(102)
	_check("假人 102 入场于 (19,80)（左半侧）HP20 且 scripted_idle",
		dummy != null and battle.grid.get_cell_of(102) == Vector2i(19, 80)
		and dummy.get_hp() == 20 and dummy.is_scripted_idle())
	# 真实点击读完开场对白，停在「要求」等待
	var adv0: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("真实点击对白读完，停在要求处（章节仍 vol4_3_semion / %s）" % str(adv0),
		adv0 and battle.story_runner.current_chapter() == "vol4_3_semion"
		and battle.story_runner.current_wait().get("type", "") == "event_count")
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 2)
	_check("轮到西蒙（current=u%d input=u%d）" % [_cur(battle), battle.input_unit_id],
		_cur(battle) == 2 and battle.input_unit_id == 2)
	# 假人 102 的被动反击必须已登记（剧本 spawn_unit 也走唯一入口 register_passive_reactions）
	var counter_registered: bool = false
	for m: Variant in battle.session.reaction_modules():
		var mod: ReactionModule = m as ReactionModule
		if mod != null and mod.module_id() == "counter_fire" and mod.owner_unit() != null and mod.owner_unit().unit_id == 102:
			counter_registered = true
	_check("剧本生成的假人 102 已登记被动反击 counter_fire（旧代码 spawn 不登记 → 从不攻击）", counter_registered)
	# 走到假人身旁（剧本端口 move_unit；走位本身由玩家完成，这里聚焦反击/击杀判定）
	var moved: Dictionary = battle.story_host.port.move_unit(2, Vector2i(20, 80))
	await _frames(6)
	_check("西蒙走到假人 102 身旁（(20,80)，%s）" % str(moved.get("ok", false)),
		bool(moved.get("ok", false)) and battle.grid.get_cell_of(2) == Vector2i(20, 80))
	var hp_before_counter: int = battle.scenario.unit_by_id(2).get_hp()
	var shots_before: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 102, "other": 2})
	var hits_before: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 102, "other": 2, "text": "hit"})
	var blink_before: int = battle.story_host.adapter.event_count({"kind": "MOVED", "unit": 2, "text": "blink"})
	# 真实点击【翔闪】（自身技能，0 AP）→ SKILL 事件满足第一条等待；行动结束立刻触发假人三连击
	var selected: bool = await driver._select_actor(2)
	var clicked: bool = await driver._click_skill_button("semion_blink")
	await _frames(45)
	_check("真实点击角色面板【翔闪】（selected=%s clicked=%s）" % [str(selected), str(clicked)],
		selected and clicked and battle.story_host.adapter.event_count(
			{"kind": "SKILL", "unit": 2, "text": "semion_blink"}) >= 1)
	_check("翔闪特效已播放（presentation_log 含 skill_fx:semion_blink）",
		battle.presentation_log.any(func(s: String) -> bool: return s.begins_with("skill_fx:semion_blink@")))
	var semion_now: UnitState = battle.scenario.unit_by_id(2)
	var blink_moved: int = battle.story_host.adapter.event_count({"kind": "MOVED", "unit": 2, "text": "blink"}) - blink_before
	var shots_delta: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 102, "other": 2}) - shots_before
	var hits_delta: int = battle.story_host.adapter.event_count({"kind": "SHOT", "unit": 102, "other": 2, "text": "hit"}) - hits_before
	var misses_delta: int = shots_delta - hits_delta
	var hp_now: int = semion_now.get_hp() if semion_now != null else -1
	var dmg_taken: int = hp_before_counter - hp_now
	# 西蒙假人 SHOOT=100% 但走正常防御/闪避链：3 发 AttackAction 各自判定命中（可 MISS），命中后每发 1 点；命中里要么扣血、要么被【翔闪】免伤瞬移
	_check("西蒙行动后假人 102 立刻三连击（SHOOT 100%×闪避链）：3 条 SHOT 事件（命中 %d / 未命中 %d）；命中中扣血 %d + 翔闪免伤瞬移 %d = %d（西蒙 HP %d→%d）" % [
		hits_delta, misses_delta, dmg_taken, blink_moved, hits_delta, hp_before_counter, hp_now],
		battle.scenario.unit_by_id(102) != null and shots_delta == 3
		and hits_delta >= 0 and misses_delta >= 0 and hits_delta + misses_delta == 3
		and dmg_taken >= 0 and blink_moved >= 0 and dmg_taken + blink_moved == hits_delta)
	_check("未击杀假人前章节仍停在 vol4_3_semion", battle.story_runner.current_chapter() == "vol4_3_semion")
	# 翔闪瞬移可能把西蒙带走：回到假人身旁再走统一开火链击杀（走位本身由玩家完成）
	if battle.grid.get_cell_of(2) != Vector2i(20, 80):
		battle.story_host.port.move_unit(2, Vector2i(20, 80))
		await _frames(6)
	# 用统一开火链把假人 102 打死（AttackAction → CombatFireService → AttackResolver，真实 DIED 事件）
	await battle._run_story_scripted_shots([{"unit": 2, "target": 102, "damage": 20.0, "shots": 1}], "")
	await _frames(10)
	_check("假人 102 已被击毁（gone=%s / DIED 事件=%d）" % [
		str(dummy.is_gone()), battle.story_host.adapter.event_count({"kind": "DIED", "unit": 102})],
		dummy.is_gone() and battle.story_host.adapter.event_count({"kind": "DIED", "unit": 102}) >= 1)
	# 击杀后要求立刻通过 → 后续对白出现 → 真实点击推进 → 进入维萨戈特训章
	var adv1: bool = await driver._advance_dialogue(150)
	await _frames(12)
	_check("击杀假人后要求立刻通过并推进到下一章（%s）" % battle.story_runner.current_chapter(),
		adv1 and battle.story_runner.current_chapter() == "vol4_4_visage")
	_check("假人 102 已回收（不在会话）",
		not battle.session.units.any(func(u: UnitState) -> bool: return u.unit_id == 102))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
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


func _cur(battle: Node) -> int:
	if battle.session == null or battle.session.current_unit() == null:
		return -1
	return battle.session.current_unit().unit_id


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false
