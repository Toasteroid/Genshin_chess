extends SceneTree
## 2026-12-27 用户报障：副武器无法换弹。若当前单位手持（held_weapon_slot=side）带弹药的副武器，技能栏应出现【换弹】且实际给副武器换弹。
const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 副武器换弹：手持副武器时的换弹选项与执行 ===")
	await _test_real_reload_secondary()
	await _test_empty_side_while_holding_main()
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


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _test_real_reload_secondary() -> void:
	# 真实选人请求给车尔尼配 主武器=单手剑（无限弹药近战）+ 副武器=制式手枪（有限弹药 2 发）
	BattleRequestClass.set_pending(LEVEL_ID, MAP_PATH, [{
		"config": "jeremia", "main_weapon": "sword_01", "side_weapon": "standard_pistol",
		"armor": "", "gear": "",
	}], {})
	var battle = BattleScenePack.instantiate()
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	battle.story_runner.skip_chapter()
	await _frames(8)
	_check("到达车尔尼特训章 vol4_2_jeremia（%s）" % battle.story_runner.current_chapter(),
		battle.story_runner.current_chapter() == "vol4_2_jeremia")
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	_check("对白推进完成（%s）" % str(adv), adv)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 1)
	_check("轮到车尔尼（input=u%d）" % battle.input_unit_id, battle.input_unit_id == 1)
	var actor: UnitState = battle.scenario.unit_by_id(1)
	var main_w: WeaponState = battle.scenario.main_weapon_of(1)
	var side_w: WeaponState = battle.scenario.side_weapon_of(1)
	_check("真实选人请求生效：主武器单手剑（近战无限）+ 副武器制式手枪（%d/%d）" % [
		side_w.ammo if side_w != null else -1, side_w.definition.ammo_cap if side_w != null and side_w.definition != null else -1],
		main_w != null and main_w.definition.id == "sword_01"
		and side_w != null and side_w.definition.id == "standard_pistol"
		and side_w.ammo == 2 and actor.held_weapon_slot() == "main")
	# 走到假人 101 的 3 格内（副武器制式手枪 6 格）
	var moved: Dictionary = battle.story_host.port.move_unit(1, Vector2i(22, 76))
	await _frames(8)
	_check("车尔尼就位到假人 3 格内 (22,76)（%s）" % str(moved.get("ok", false)),
		bool(moved.get("ok", false)) and battle.grid.get_cell_of(1) == Vector2i(22, 76))
	# 手持主武器（默认）时：主武器是无限弹药近战，旧逻辑只检查主武器 → 换弹按钮隐藏/不可用（维持）
	var reload_before: SkillSlot = battle.hud.skill_bar.slot_of(SkillCatalog.RELOAD)
	_check("开火前（手持主武器，主武器为无限弹药近战）：换弹选项不显示（visible=%s）" % (
		str(reload_before.visible) if reload_before != null else "null"),
		reload_before != null and not reload_before.visible)
	# 真实点击副武器射击 → 真实点击假人 101
	var selected: bool = await driver._select_actor(1)
	var armed: bool = await driver._click_skill_button("sub_weapon_fire")
	await _frames(4)
	_check("真实点击【副武器射击】进入选目标（selected=%s armed=%s）" % [str(selected), str(armed)],
		selected and armed)
	# 真实攻击两段式：第一次点目标=锁定，第二次点同一个目标=开火
	await driver._click_world(battle.grid.get_cell_of(101))
	await _frames(4)
	await driver._click_world(battle.grid.get_cell_of(101))
	await _frames(22)
	_check("真实点击目标：副武器开火后手持槽位=side、副武器弹药 %d/2、AP=%d" % [side_w.ammo, actor.get_ap()],
		side_w.ammo == 1 and actor.held_weapon_slot() == "side" and actor.get_ap() == 1)
	# 此时手持带弹药的副武器：换弹选项必须出现且可用（旧逻辑只检查主武器 → 隐藏）
	var reload_slot: SkillSlot = battle.hud.skill_bar.slot_of(SkillCatalog.RELOAD)
	_check("手持带弹药的副武器时技能栏出现【换弹】且可用（visible=%s available=%s reason=%s）" % [
		str(reload_slot.visible) if reload_slot != null else "null",
		str(reload_slot.is_available()) if reload_slot != null else "null",
		reload_slot.unavailable_reason() if reload_slot != null else "null"],
		reload_slot != null and reload_slot.visible and reload_slot.is_available())
	# 真实点击【换弹】→ 副武器补满 2/2、主武器不变、AP 1→0、账本 ACTION reload
	var clicked_reload: bool = await driver._click_skill_button("reload")
	await _frames(22)
	_check("真实点击【换弹】：副武器弹匣 %d→2、主武器不变、ACTION reload=%d" % [
		side_w.ammo, battle.story_host.adapter.event_count({"kind": "ACTION", "unit": 1, "text": "reload"})],
		clicked_reload and side_w.ammo == 2 and main_w.ammo == 0 and not main_w.disabled
		and battle.story_host.adapter.event_count({"kind": "ACTION", "unit": 1, "text": "reload"}) >= 1)
	# 换满后再看：选项仍可见但置灰「弹匣是满的」
	var reload_full: SkillSlot = battle.hud.skill_bar.slot_of(SkillCatalog.RELOAD)
	_check("副武器满弹匣后换弹选项仍可见但置灰（visible=%s available=%s reason=%s）" % [
		str(reload_full.visible) if reload_full != null else "null",
		str(reload_full.is_available()) if reload_full != null else "null",
		reload_full.unavailable_reason() if reload_full != null else "null"],
		reload_full != null and reload_full.visible and not reload_full.is_available()
		and reload_full.unavailable_reason() == "弹匣是满的")
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)


## 用户 2026-12-30 bug 4：副武器打空后「无法换弹」——
## 旧逻辑只认「最近一次开火的槽位」（held_weapon_slot）：副武器打空后若最后开火的不是它（或手持停在满弹的主武器），
## 换弹只检查手持武器 → 显示「弹匣是满的」/给满弹的主武器换弹（no_reload_needed）；副武器又没子弹开不了枪 → 槽位永远切不回 side。
## 口径：reload_target = 手持 → 主武器 → 副武器，取第一把「可换弹且需要换弹」的。
func _test_empty_side_while_holding_main() -> void:
	BattleRequestClass.set_pending(LEVEL_ID, MAP_PATH, [{
		"config": "jeremia", "main_weapon": "standard_pistol", "side_weapon": "standard_pistol",
		"armor": "", "gear": "",
	}], {})
	var battle = BattleScenePack.instantiate()
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	battle.story_runner.skip_chapter()
	await _frames(8)
	var adv: bool = await driver._advance_dialogue(150)
	await _frames(6)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 1)
	var actor: UnitState = battle.scenario.unit_by_id(1)
	var main_w: WeaponState = battle.scenario.main_weapon_of(1)
	var side_w: WeaponState = battle.scenario.side_weapon_of(1)
	_check("装配：主/副武器都是制式手枪（adv=%s）" % str(adv),
		main_w != null and side_w != null and main_w.definition.id == "standard_pistol"
		and side_w.definition.id == "standard_pistol")
	if main_w == null or side_w == null:
		return
	# 场景 ①：副武器打空（0 发）、主武器满弹匣、手持槽位停在主武器（最近一次开火的是主武器）
	main_w.ammo = main_w.definition.ammo_cap
	side_w.ammo = 0
	actor.set_held_weapon_slot("main")
	battle._refresh_skill_bar(actor)
	await _frames(6)
	var reload_slot: SkillSlot = battle.hud.skill_bar.slot_of(SkillCatalog.RELOAD)
	_check("副武器打空 + 手持满弹主武器：换弹选项必须可见且可用（visible=%s available=%s reason=%s）——旧代码置灰「弹匣是满的」" % [
		str(reload_slot.visible) if reload_slot != null else "null",
		str(reload_slot.is_available()) if reload_slot != null else "null",
		reload_slot.unavailable_reason() if reload_slot != null else "null"],
		reload_slot != null and reload_slot.visible and reload_slot.is_available())
	var clicked: bool = await driver._click_skill_button("reload")
	await _frames(22)
	_check("真实点击【换弹】给副武器补满：side=%d main=%d AP=%d" % [side_w.ammo, main_w.ammo, actor.get_ap()],
		clicked and side_w.ammo == side_w.definition.ammo_cap and main_w.ammo == main_w.definition.ammo_cap
		and actor.get_ap() == 1)
	# 场景 ②：两把都空、手持停在主武器 → 第一发换主武器，第二发仍能换副武器（旧代码第二次显示「弹匣是满的」）
	main_w.ammo = 0
	side_w.ammo = 0
	actor.set_ap(2)
	actor.set_held_weapon_slot("main")
	battle._refresh_skill_bar(actor)
	await _frames(6)
	var do1: bool = await driver._click_skill_button("reload")
	await _frames(22)
	var main_first: bool = main_w.ammo == main_w.definition.ammo_cap and side_w.ammo == 0
	battle._refresh_skill_bar(actor)
	await _frames(6)
	var slot2: SkillSlot = battle.hud.skill_bar.slot_of(SkillCatalog.RELOAD)
	var avail2: bool = slot2 != null and slot2.visible and slot2.is_available()
	var do2: bool = await driver._click_skill_button("reload")
	await _frames(22)
	# 注：两次换弹耗光 2 AP 后单位回合自动结束（新回合 AP 刷新回 2），所以这里只断言两把弹匣都真补满
	_check("两把都空：第一发换主武器（%s）→ 第二发仍可换副武器并补满（avail=%s do2=%s main=%d side=%d AP=%d）" % [
		str(main_first), str(avail2), str(do2), main_w.ammo, side_w.ammo, actor.get_ap()],
		do1 and main_first and avail2 and do2 and main_w.ammo == main_w.definition.ammo_cap
		and side_w.ammo == side_w.definition.ammo_cap)
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
