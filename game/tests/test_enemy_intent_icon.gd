extends SceneTree
## 敌人意图图标（用户 2026-12-06 极简口径）契约：
##   · 只有四个图标：move / shoot / wait / other，穷举全部决策；
##   · 只显示**下一手**；
##   · 大回合开始算一次，玩家回合内不变；它自己行动时按「下一手」更新；回合结束清空；
##   · 本大回合不会行动的敌人（波次刷出来、排到下一轮）不画图标（不许谎报「待机」）；
##   · 画在 HP 条外侧左端，边长 = 血条高 × 1.2；
##   · 图标 == 执行器在同一状态下会做的那一手（同源输入）。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌人意图图标：四个图标 + 下一手 + 血条左端 ===")
	_test_mapping()
	_test_textures()
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.enemy_aim_seconds = 0.0
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(8)
	for i: int in 3:
		_scene.story_runner.skip_chapter()
		await _frames(2)
	_scene._story_battle_start()
	await _frames(8)
	await _scene._advance_until_player_turn()
	_test_no_icon_when_not_in_axis()
	await _test_enemy_phase()
	_test_icons_after_round_start()
	_test_lifecycle()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	_scene.queue_free()
	await _frames(2)
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 映射（穷举 Kind）
func _test_mapping() -> void:
	var expect: Dictionary = {
		AiDecision.Kind.MOVE: &"move",
		AiDecision.Kind.ATTACK: &"shoot",
		AiDecision.Kind.COMBO: &"shoot",
		AiDecision.Kind.END_TURN: &"wait",
		AiDecision.Kind.OVERWATCH: &"other",
		AiDecision.Kind.RELOAD: &"other",
		AiDecision.Kind.HEAL: &"other",
		AiDecision.Kind.OPEN_DOOR: &"other",
		AiDecision.Kind.SKILL_AIM: &"other",
		AiDecision.Kind.SKILL_DEFENSE: &"other",
		AiDecision.Kind.SKILL_BURN: &"other",
	}
	for kind: int in expect.keys():
		var decision: AiDecision = AiDecision.make(kind, "unit_test")
		var icon: StringName = EnemyIntent.icon_of(decision)
		_check("%s -> %s（实际 %s）" % [AiDecision.kind_name(kind), str(expect[kind]), str(icon)],
			icon == expect[kind])
	_check("空决策不会崩，兜底 other", EnemyIntent.icon_of(null) == &"other")
	_check("近战开火也只是「开火」这一类（四个图标不增不减）", EnemyIntent.ICONS.size() == 4)


# ---------------------------------------------------------------- ② 贴图
func _test_textures() -> void:
	for icon: StringName in EnemyIntent.ICONS:
		var path: String = EnemyIntent.texture_path_of(icon)
		_check("图标 %s 有贴图（%s）" % [str(icon), path],
			not path.is_empty() and ResourceLoader.exists(path))
		_check("图标 %s 能加载" % str(icon), EnemyIntent.texture_of(icon) != null)
	_check("非法图标不画错图（路径为空）", EnemyIntent.texture_path_of(&"nope").is_empty())
	_check("非法图标取贴图返回 null", EnemyIntent.texture_of(&"nope") == null)


# ---------------------------------------------------------------- ③ 第 1 轮：不行动的敌人不画图标
func _test_no_icon_when_not_in_axis() -> void:
	var in_axis: int = 0
	var drawn: int = 0
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		if _scene.session.turn_manager.action_axis_display().has(unit.unit_id):
			in_axis += 1
		if _scene.enemy_intent_icon_of(unit.unit_id) != &"":
			drawn += 1
	_check("第 1 轮：没有敌人在行动轴上（%d）" % in_axis, in_axis == 0)
	_check("第 1 轮：不行动的敌人不画图标（画了 %d 个）" % drawn, drawn == 0)


# ---------------------------------------------------------------- ④ 推进一轮（进入第 2 大回合）
func _test_enemy_phase() -> void:
	_scene.session.end_turn()
	_scene._advance_until_player_turn()
	var idle: int = 0
	for f: int in 600:
		await process_frame
		var cur: UnitState = _scene.session.current_unit()
		if not _scene.driver.is_running() and cur != null and cur.side == UnitState.Side.PLAYER:
			idle += 1
			if idle >= 3:
				break
	var in_axis: int = 0
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		if _scene.session.turn_manager.action_axis_display().has(unit.unit_id):
			in_axis += 1
	_check("第 2 轮：敌人回到行动轴上（%d 个）" % in_axis, in_axis > 0)


# ---------------------------------------------------------------- ⑤ 第 2 轮：人人有正确的图标
func _test_icons_after_round_start() -> void:
	_scene._refresh_enemy_intent_icons()
	var total: int = 0
	var missing: Array[int] = []
	var view_mismatch: Array[int] = []
	var disagree: Array[String] = []
	var placement_checked: bool = false
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		total += 1
		var icon: StringName = _scene.enemy_intent_icon_of(unit.unit_id)
		if not EnemyIntent.ICONS.has(icon):
			missing.append(unit.unit_id)
			continue
		var view: UnitView = _scene.unit_views.views.get(unit.unit_id, null)
		if view == null or view.intent_icon != icon:
			view_mismatch.append(unit.unit_id)
		var inputs: Dictionary = _scene._preview_inputs_of(unit)
		var expected: StringName = EnemyIntent.of_unit(unit, _scene.scenario, _scene.session,
			_scene.pathfinder, _scene.balance, inputs)
		if expected != &"" and expected != icon:
			disagree.append("%d:%s≠%s" % [unit.unit_id, str(icon), str(expected)])
		if not placement_checked and view != null:
			placement_checked = true
			var rect: Rect2 = view.intent_icon_rect(0.0, UnitView.HP_BAR_HEIGHT)
			_check("图标在血条外侧左端（center.x=%.1f）" % rect.get_center().x,
				rect.get_center().x < -UnitView.HP_BAR_WIDTH * 0.5)
			_check("图标边长 = 血条高 × 1.2（%.2f）" % rect.size.x,
				absf(rect.size.x - UnitView.HP_BAR_HEIGHT * 1.2) < 0.01)
			_check("图标与血条垂直居中（center.y=%.1f）" % rect.get_center().y,
				absf(rect.get_center().y - UnitView.HP_BAR_HEIGHT * 0.5) < 0.01)
	_check("第 2 轮：敌人数量 > 0（%d）" % total, total > 0)
	_check("第 2 轮：每个敌人都有四个图标之一（缺 %s）" % str(missing), missing.is_empty())
	_check("第 2 轮：图标已推到小人视图（不一致 %s）" % str(view_mismatch), view_mismatch.is_empty())
	_check("第 2 轮：图标 == 执行器会做的那一手（不一致 %s）" % str(disagree), disagree.is_empty())
	var before: Dictionary = _scene.enemy_intent_icons.duplicate()
	_scene._refresh_enemy_intent_icons()
	_check("重复刷新图标幂等", before == _scene.enemy_intent_icons)


# ---------------------------------------------------------------- ⑥ 清空 / 重算
func _test_lifecycle() -> void:
	var uid: int = _first_enemy_with_ap()
	_check("拿到一个有 AP 的敌人用于生命周期测试（u%d）" % uid, uid >= 0)
	if uid < 0:
		return
	_scene._clear_enemy_intent_icon(uid)
	_check("清空后字典里没有它（%s）" % str(_scene.enemy_intent_icon_of(uid)),
		_scene.enemy_intent_icon_of(uid) == &"")
	var view: UnitView = _scene.unit_views.views.get(uid, null)
	_check("清空后视图也收起图标", view != null and view.intent_icon == &"")
	_scene._update_enemy_intent_icon(uid)
	var again: StringName = _scene.enemy_intent_icon_of(uid)
	_check("重算后图标回来（%s）" % str(again), EnemyIntent.ICONS.has(again))
	if view != null:
		_check("重算后视图也同步（%s）" % str(view.intent_icon), view.intent_icon == again)


func _first_enemy_with_ap() -> int:
	for unit: UnitState in _scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY and unit.is_active() and unit.get_ap() > 0:
			return unit.unit_id
	return -1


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
