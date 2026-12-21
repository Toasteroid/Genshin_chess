extends SceneTree
## 2026-12-21 用户口径：血条旁「血量 + 护盾」数字、Inscribed 血条更长、BOSS 血条固定屏幕上方。
## 走真实 BattleScene（battle_anisya_slam_ui.tscn）注入探测单位：真实 UnitView / HpBarView / BattleHUD / BossHealthBars。
const UnitState = preload("res://scripts/core/unit_state.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const BossHealthBarsClass = preload("res://scripts/ui/battle/boss_health_bars.gd")
const HpBarViewClass = preload("res://scripts/ui/battle/hp_bar_view.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 血条护盾数字 / Inscribed 长度 / BOSS 顶栏（真实场景） ===")
	await _test_real_scene_bars()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _open(scene_path: String):
	var scene = load(scene_path).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	get_root().add_child(scene)
	await _frames(5)
	scene.session.set_victory_enabled(false)
	if not scene.session.is_over():
		scene._advance_until_player_turn()
	await _frames(6)
	if scene.story_view != null:
		scene.story_view.visible = false
	return scene


func _close(scene) -> void:
	scene.queue_free()
	await _frames(1)


func _make_unit(id: int, rank: String, hp: int, max_hp: int, shield: float, cap: float, display_name: String) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(id, UnitState.Side.ENEMY, {
		"id": "probe_%d" % id,
		"name": display_name,
		"rank": rank,
		"level1": {"HP": max_hp, "SPEED": 4},
		"level2": {"ARMOR": 0, "DEF": 0},
	})
	if hp < max_hp:
		unit.apply_direct_hp_loss(max_hp - hp)
	if shield > 0.0:
		unit.add_shield_skill_cap(cap)
		unit.set_shield(shield)
	return unit


func _spawn_probe(scene, unit: UnitState) -> UnitView:
	var placed_cell: Vector2i = Vector2i(-1, -1)
	for x: int in range(40, 62):
		for y: int in range(40, 62):
			var cell: Vector2i = Vector2i(x, y)
			if scene.grid.place_unit(unit.unit_id, cell):
				placed_cell = cell
				break
		if placed_cell.x >= 0:
			break
	_check("探针单位 u%d 落到空格 %s" % [unit.unit_id, str(placed_cell)], placed_cell.x >= 0)
	scene.scenario.units.append(unit)
	scene.unit_views.spawn_unit(unit)
	return scene.unit_views.view_of(unit.unit_id)


func _test_real_scene_bars() -> void:
	var scene = await _open("res://scenes/tests/battle_anisya_slam_ui.tscn")
	var font: Font = ThemeDB.fallback_font
	# ① 9 血 3 盾：红色 HP + 银灰护盾，居中；破盾后回正；死亡血条消失
	var shielded: UnitState = _make_unit(901, "Normal", 9, 9, 3.0, 3.0, "护盾测试兵")
	var s_view: UnitView = _spawn_probe(scene, shielded)
	await _frames(3)
	_check("真实 UnitView：9/9 + 3/3 显示「9/9 3/3」（%s）" % s_view.hp_text(), s_view.hp_text() == "9/9 3/3")
	var s_parts: Array[Dictionary] = s_view.hp_text_parts()
	var s_layout: Dictionary = s_view.hp_text_layout(font)
	_check("真实 UnitView：HP 红 / 护盾银灰 两段整体居中（parts=%d / center=%.3f）" % [
		s_parts.size(), float(s_layout.get("start_x", 0.0)) + float(s_layout.get("total_width", 0.0)) * 0.5],
		s_parts.size() == 2 and (s_parts[0].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.HP_TEXT_COLOR)
		and (s_parts[1].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.SHIELD_TEXT_COLOR)
		and absf(float(s_layout.get("start_x", 0.0)) + float(s_layout.get("total_width", 0.0)) * 0.5) < 0.01)
	var s_bar_view: HpBarView = s_view._hp_bar as HpBarView
	_check("真实血条进度：护盾段可见且与 HP 共享宽度（hp=%.2f shield=%.2f）" % [
		s_bar_view.progress().x if s_bar_view != null else -1.0, s_bar_view.progress().y if s_bar_view != null else -1.0],
		s_bar_view != null and absf(s_bar_view.progress().x - 9.0 / 12.0) < 0.001
		and absf(s_bar_view.progress().y - 3.0 / 12.0) < 0.001)
	shielded.set_shield(0.0)
	s_view.refresh()
	await _frames(3)
	var s_layout_after: Dictionary = s_view.hp_text_layout(font)
	_check("真实 UnitView：破盾后只剩「9/9」并回正居中（center=%.3f / bar shield=%.2f）" % [
		float(s_layout_after.get("start_x", 0.0)) + float(s_layout_after.get("total_width", 0.0)) * 0.5,
		s_bar_view.progress().y if s_bar_view != null else -1.0],
		s_view.hp_text() == "9/9" and s_view.hp_text_parts().size() == 1
		and absf(float(s_layout_after.get("start_x", 0.0)) + float(s_layout_after.get("total_width", 0.0)) * 0.5) < 0.01
		and s_bar_view != null and s_bar_view.progress().y < 0.001)
	shielded.apply_direct_hp_loss(99)
	scene.unit_views.refresh(901)
	scene.unit_views.sync_dead_views(scene.scenario)
	await _frames(3)
	_check("真实 UnitView：被打死后血条子节点隐藏（visible=%s）" % str(s_bar_view.visible if s_bar_view != null else "无"),
		s_bar_view == null or not s_bar_view.visible)

	# ② Inscribed 级敌人：血条视觉长度比 Normal/Elite 长；帧贴图正确
	var normal_unit: UnitState = _make_unit(902, "Normal", 9, 9, 0.0, 0.0, "普通测试兵")
	var n_view: UnitView = _spawn_probe(scene, normal_unit)
	var elite_unit: UnitState = _make_unit(903, "Elite", 9, 9, 0.0, 0.0, "精英测试兵")
	var e_view: UnitView = _spawn_probe(scene, elite_unit)
	var insc_unit: UnitState = _make_unit(904, "Inscribed", 9, 9, 3.0, 3.0, "铭记测试兵")
	var i_view: UnitView = _spawn_probe(scene, insc_unit)
	await _frames(4)
	var n_bar: HpBarView = n_view._hp_bar as HpBarView
	var e_bar: HpBarView = e_view._hp_bar as HpBarView
	var i_bar: HpBarView = i_view._hp_bar as HpBarView
	_check("真实血条：Inscribed 帧 = HPBar_Inscribe（%s）" % str(i_view._hp_frame_key()),
		i_view._hp_frame_key() == "Inscribed" and n_view._hp_frame_key() == "Normal" and e_view._hp_frame_key() == "Elite")
	_check("真实视觉长度：Inscribed > Normal == Elite（%.1f > %.1f == %.1f）" % [
		i_bar.bar_size().x if i_bar != null else -1.0, n_bar.bar_size().x if n_bar != null else -1.0,
		e_bar.bar_size().x if e_bar != null else -1.0],
		i_bar != null and n_bar != null and e_bar != null
		and i_bar.bar_size().x > n_bar.bar_size().x
		and absf(n_bar.bar_size().x - e_bar.bar_size().x) < 0.001)
	_check("真实 Inscribed 带盾数字：9/9 3/3（%s）" % i_view.hp_text(), i_view.hp_text() == "9/9 3/3")

	# ③ BOSS：血条固定在屏幕上方；棋盘头顶不画；破盾文字回正；被打死消失
	var boss: UnitState = _make_unit(905, "BOSS", 30, 30, 8.0, 8.0, "测试首领")
	var boss_view: UnitView = _spawn_probe(scene, boss)
	await _frames(3)
	_check("真实 BOSS 视图：不在棋盘头顶画血条（uses_screen_boss_bar=%s / world_bar=%s）" % [
		str(boss_view.uses_screen_boss_bar()), str(boss_view._hp_bar.visible if boss_view._hp_bar != null else "无")],
		boss_view.uses_screen_boss_bar() and (boss_view._hp_bar == null or not boss_view._hp_bar.visible))
	var boss_bars = scene.hud.boss_bars
	_check("BattleHUD 建出 BossHealthBars 且挂在 CanvasLayer 下（%s / %s）" % [
		str(boss_bars != null), str(boss_bars.get_parent() is CanvasLayer if boss_bars != null else false)],
		boss_bars != null and boss_bars.get_parent() is CanvasLayer and boss_bars.get_parent().name == "BattleHUD")
	if boss_bars != null:
		boss_bars.refresh()
		await _frames(3)
		var rect: Rect2 = boss_bars.get_global_rect()
		var vp_w: float = scene.get_viewport().get_visible_rect().size.x
		var center_x: float = rect.position.x + rect.size.x * 0.5
		_check("BOSS 顶栏固定屏幕上方居中（anchor=%.2f/%.2f top=%.2f, rect.y=%.1f, center=%.1f vs %.1f）" % [
			boss_bars.anchor_left, boss_bars.anchor_right, boss_bars.anchor_top, rect.position.y, center_x, vp_w * 0.5],
			boss_bars.anchor_left == 0.5 and boss_bars.anchor_right == 0.5 and boss_bars.anchor_top == 0.0
			and rect.position.y <= 24.0 and absf(center_x - vp_w * 0.5) < 1.0
			and boss_bars.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		_check("BOSS 顶栏显示（visible=%s / rows=%d / ids=%s）" % [
			str(boss_bars.visible), boss_bars.row_count(), str(boss_bars.boss_unit_ids())],
			boss_bars.visible and boss_bars.row_count() == 1 and boss_bars.boss_unit_ids() == [905])
		var parts: Array[Dictionary] = boss_bars.parts_for(905)
		_check("BOSS 顶栏数字：30/30（红）+ 8/8（银灰），居中排版来源同一 HpTextLayout（%s）" % boss_bars.hp_text_for(905),
			boss_bars.hp_text_for(905) == "30/30 8/8" and parts.size() == 2
			and (parts[0].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.HP_TEXT_COLOR)
			and (parts[1].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.SHIELD_TEXT_COLOR))
		var p0: Vector2 = boss_bars.progress_for(905)
		_check("BOSS 顶栏血条进度与护盾共享宽度（hp=%.3f shield=%.3f）" % [p0.x, p0.y],
			absf(p0.x - 30.0 / 38.0) < 0.001 and absf(p0.y - 8.0 / 38.0) < 0.001)
		boss.apply_direct_hp_loss(4)
		boss.set_shield(5.0)
		boss_bars.refresh()
		await _frames(2)
		_check("BOSS 顶栏实时更新：26/30 5/8（%s）" % boss_bars.hp_text_for(905),
			boss_bars.hp_text_for(905) == "26/30 5/8")
		boss.set_shield(0.0)
		boss_bars.refresh()
		await _frames(2)
		_check("BOSS 顶栏破盾后回正为 26/30（%s / parts=%d）" % [boss_bars.hp_text_for(905), boss_bars.parts_for(905).size()],
			boss_bars.hp_text_for(905) == "26/30" and boss_bars.parts_for(905).size() == 1)
		boss.apply_direct_hp_loss(100)
		boss_bars.refresh()
		await _frames(2)
		_check("BOSS 被打死后顶栏一块消失（visible=%s / rows=%d）" % [str(boss_bars.visible), boss_bars.row_count()],
			not boss_bars.visible and boss_bars.row_count() == 0 and boss_bars.boss_unit_ids().is_empty())
	await _close(scene)
