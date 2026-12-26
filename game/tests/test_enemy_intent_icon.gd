extends SceneTree
## 敌人意图图标（用户 2026-12-06 极简口径）契约：
##   · 只有四个图标：move / shoot / wait / other，穷举全部决策；
##   · 只显示**下一手**；
##   · 大回合开始算一次，玩家回合内不变；它自己行动时按「下一手」更新；回合结束 / 死亡 / **离场**清空；
##   · 本大回合不在行动轴上的敌人（波次刷出来、排到下一轮）按「下一轮首次行动」**预判**（不是不画）；
##   · 画在 HP 条外侧左端，边长 = 血条高 × 1.2；
##   · 图标 == 执行器在同一状态下会做的那一手（同源输入）。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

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
	await _test_lifecycle()
	await _test_retreat_clears_icon()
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
	# 取图属于表现层：BattleStyle（唯一入口）持有图标 → 清单 key 的映射；EnemyIntent 只回答语义。
	for icon: StringName in EnemyIntent.ICONS:
		var path: String = BattleStyleClass.intent_icon_path(icon)
		_check("图标 %s 有贴图（%s）" % [str(icon), path],
			not path.is_empty() and ResourceLoader.exists(path))
		_check("图标 %s 能加载" % str(icon), BattleStyleClass.intent_icon(icon) != null)
	# 2026-12-27 第二批：四类意图图标统一 128×128 透明方图（§9 开放点确认；按原比例缩放进固定槽）
	for icon: StringName in EnemyIntent.ICONS:
		var intent_tex: Texture2D = BattleStyleClass.intent_icon(icon)
		_check("意图图标 %s 统一 128×128 透明方图（实际 %s）" % [
			str(icon), str(intent_tex.get_size()) if intent_tex != null else "无贴图"],
			intent_tex != null and intent_tex.get_size() == Vector2(128, 128))
	_check("非法图标不画错图（路径为空）", BattleStyleClass.intent_icon_path(&"nope").is_empty())
	_check("非法图标取贴图返回 null", BattleStyleClass.intent_icon(&"nope") == null)


# ---------------------------------------------------------------- ③ 第 1 轮：不在行动轴上的按「下一轮首次行动」预判
## 用户口径（2026-12-06）：波次刷出来、本轮不在行动轴上的敌人，按下一轮首次行动来预判图标。
func _test_no_icon_when_not_in_axis() -> void:
	var out_of_axis: int = 0
	var missing: Array[int] = []
	var wrong: Array[String] = []
	var not_wait: int = 0
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.ENEMY or not unit.is_active():
			continue
		if _scene.session.turn_manager.action_axis_display().has(unit.unit_id):
			continue
		out_of_axis += 1
		var icon: StringName = _scene.enemy_intent_icon_of(unit.unit_id)
		if icon == &"":
			missing.append(unit.unit_id)
			continue
		# 预判 = 现在就把 AP 补满算一次（不改持久状态）
		var saved_ap: int = unit.get_ap()
		unit.set_ap(_scene.balance.ap_max)
		var expected: StringName = EnemyIntent.of_unit(unit, _scene.scenario, _scene.session,
			_scene.pathfinder, _scene.balance, _scene._preview_inputs_of(unit))
		unit.set_ap(saved_ap)
		if expected != &"" and expected != icon:
			wrong.append("%d:%s≠%s" % [unit.unit_id, str(icon), str(expected)])
		if icon != &"wait":
			not_wait += 1
	_check("第 1 轮：有敌人不在行动轴上（%d）" % out_of_axis, out_of_axis > 0)
	_check("第 1 轮：不在轴上的敌人也有预判图标（缺 %s）" % str(missing), missing.is_empty())
	_check("第 1 轮：预判 == 满 AP 下的首次行动（不一致 %s）" % str(wrong), wrong.is_empty())
	# 它们下一轮会「先放技能再移动」，所以预判不该全是「待机」
	_check("第 1 轮：预判不是清一色待机（非 wait %d 个）" % not_wait, not_wait > 0)
	# 预判不能改到真实 AP
	var ap_changed: Array[int] = []
	for unit2: UnitState in _scene.scenario.units:
		if unit2.side == UnitState.Side.ENEMY and unit2.is_active() \
				and unit2.get_ap() < 0:
			ap_changed.append(unit2.unit_id)
	_check("预判不改真实 AP（异常 %s）" % str(ap_changed), ap_changed.is_empty())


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
	var before: Dictionary = _scene.intent_presenter.icons.duplicate()
	_scene._refresh_enemy_intent_icons()
	_check("重复刷新图标幂等", before == _scene.intent_presenter.icons)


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
	# 图标没有底板：只有一圈 ~1px 的暗色边缘阴影（用户 2026-12-06）
	var offsets: Array[Vector2] = UnitView.intent_icon_shadow_offsets()
	var thin: bool = offsets.size() >= 8
	for offset: Vector2 in offsets:
		if offset.length() < 0.5 or offset.length() > 2.0:
			thin = false
	_check("图标用边缘阴影而不是黑底（%d 个偏移，都在 1px 量级）" % offsets.size(), thin)
	# 补全自愈：清掉之后 0.5 秒内会补回来（只补缺的，不改已有的）
	_scene._clear_enemy_intent_icon(uid)
	await _frames(40)
	_check("清掉之后会被补全（%s）" % str(_scene.enemy_intent_icon_of(uid)),
		EnemyIntent.ICONS.has(_scene.enemy_intent_icon_of(uid)))
	# 已经行动完（行动轴上但 AP=0）的敌人不会被补回来
	var spent_uid: int = _first_enemy_with_ap()
	if spent_uid >= 0:
		var spent_unit: UnitState = _scene.scenario.unit_by_id(spent_uid)
		var saved: int = spent_unit.get_ap()
		spent_unit.set_ap(0)
		_scene._clear_enemy_intent_icon(spent_uid)
		await _frames(40)
		_check("行动完（AP=0）的敌人不会被补回图标（%s）" % str(_scene.enemy_intent_icon_of(spent_uid)),
			_scene.enemy_intent_icon_of(spent_uid) == &"")
		spent_unit.set_ap(saved)


# ---------------------------------------------------------------- ⑦ 离场清空
## 契约（ARCHITECTURE §7.2 / 用户 2026-12-06 口径）：死亡**或离场**都要清空意图图标。
## 旧实现只删视图、不清 icons 字典 —— 而 `ensure_missing()` 只补「缺的」，
## 于是已离场单位的图标会永远留在字典里，`enemy_intent_icon_of()` 谎报它还打算做什么。
func _test_retreat_clears_icon() -> void:
	var uid: int = _first_enemy_with_ap()
	_check("拿到一个有 AP 的敌人用于离场测试（u%d）" % uid, uid >= 0)
	if uid < 0:
		return
	_scene._update_enemy_intent_icon(uid)
	_check("离场前它有图标（%s）" % str(_scene.enemy_intent_icon_of(uid)),
		_scene.enemy_intent_icon_of(uid) != &"")
	_scene.session.event_sink().append(
		BattleEvent.make(BattleEvent.Kind.UNIT_RETREATED, uid))
	await _scene._play_events()
	_check("离场后意图图标清空（%s）" % str(_scene.enemy_intent_icon_of(uid)),
		_scene.enemy_intent_icon_of(uid) == &"")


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
