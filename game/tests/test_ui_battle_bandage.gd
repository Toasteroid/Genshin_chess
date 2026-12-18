extends SceneTree
## 场景级验收：绷带（T-108）在**真场景**里能用、会变灰、文案对。
##
## 为什么单开一个套件：纯逻辑套件全绿盖不住「接线断了」——
## 这条链横跨 装备数据 -> UnitState 次数 -> SkillCatalog 条目 -> 技能栏按钮 -> 意图分发 -> HealAction。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const SKILL: StringName = &"bandage_aid"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	print("=== 场景级验收：绷带（T-108）===")
	_run.call_deferred()


func _run() -> void:
	var scene = await _spawn()
	if scene == null:
		_finish()
		return
	await _test_bar_wiring(scene)
	await _test_cast_for_real(scene)
	await _test_rejection_feedback(scene)
	await _test_heal_is_visible(scene)
	_finish()


func _finish() -> void:
	for scene in _scenes:
		if is_instance_valid(scene):
			scene.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _spawn():
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		_check("场景可加载", false)
		return null
	var scene = packed.instantiate()
	scene.pacing_enabled = false
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	return scene


## ① 技能栏接线（装备驱动）：装备授予的技能会出现在栏里，状态/文案来自配置
func _test_bar_wiring(scene) -> void:
	_check("场景装配出 session", scene.session != null)
	_check("场景建出技能栏", scene.skill_bar != null)
	if scene.session == null or scene.skill_bar == null or scene.scenario == null:
		return
	var layla: UnitState = scene.scenario.unit_by_id(1)
	_check("找到 u1（装了绷带）", layla != null)
	if layla == null:
		return
	var registry: EquipmentRegistry = scene.scenario.equipment_registry()
	_check("场景暴露装备注册表", registry != null)
	var granted: Array[SkillCatalog.Entry] = SkillCatalog.granted_entries(layla, registry)
	_check("u1 被授予 1 个技能（实际 %d）" % granted.size(), granted.size() == 1)
	
	# 按「u1 的回合」刷新这一排按钮（与 BattleHud.refresh_skill_bar 同一组参数）
	scene.skill_bar.refresh(layla, scene.scenario.main_weapon_of(1),
		scene.scenario.side_weapon_of(1), granted)
	var slot: SkillSlot = scene.skill_bar.slot_of(SKILL)
	_check("技能栏多出「使用绷带」按钮", slot != null)
	if slot == null:
		return
	_check("按钮可见", slot.visible)
	_check("按钮名字是「使用绷带」（%s）" % slot.entry_label, slot.entry_label == "使用绷带")
	_check("技能栏共 12 个按钮（11 通用 + 1 授予，实际 %d）" % _live_slots(scene.skill_bar),
		_live_slots(scene.skill_bar) == 12)
	
	_check("满血时不可用", not slot.is_available())
	_check("满血时的原因来自配置（%s）" % slot.unavailable_reason(),
		slot.unavailable_reason().contains("血量已满"))
	
	layla.apply_damage(3.0)
	scene.skill_bar.refresh(layla, scene.scenario.main_weapon_of(1),
		scene.scenario.side_weapon_of(1), SkillCatalog.granted_entries(layla, registry))
	_check("掉血后按钮变为可用", slot.is_available())


## ② 真的走一遍「技能栏 -> 意图分发 -> HealAction -> 结算」。
## 不依赖回合顺序（按 MOTIVE，u1 是最后一个）：给**当前行动者**临时授予绷带 ——
## 这正是装配期 _apply_equipment() 对装备做的事情，所以走的仍是同一条真实链路。
func _test_cast_for_real(scene) -> void:
	if scene.session == null or scene.intents == null:
		_check("场景有 intents", false)
		return
	# 按 MOTIVE，第一个行动者是敌方 u12 —— 先推进到我方的回合计（这是场景自己的职责）
	await scene._advance_until_player_turn()
	var healer: UnitState = scene.session.current_unit()
	_check("推进到我方回合", healer != null and healer.side == UnitState.Side.PLAYER)
	if healer == null or healer.side != UnitState.Side.PLAYER:
		return
	healer.grant_skill(SKILL, {"amount": 2, "uses_per_battle": 1, "ap_cost": 1,
		"ends_turn": false, "label": "使用绷带", "kind": "heal",
		"deny_when_full": "血量已满，不需要包扎"})
	scene.hud.refresh_skill_bar(healer)
	var slot: SkillSlot = scene.skill_bar.slot_of(SKILL)
	_check("授予后按钮在栏里", slot != null)
	if slot == null:
		return

	# 给一个**队友**掉血（这次要验的是治疗队友，不是自疗）
	var ally: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == healer.side and unit.unit_id != healer.unit_id and unit.is_active():
			ally = unit
			break
	_check("找到一个队友", ally != null)
	if ally == null:
		return
	ally.apply_damage(3.0)
	scene.hud.refresh_skill_bar(healer)
	_check("有人受伤后按钮可用", slot.is_available())

	# ① 点技能 -> 进入「选治疗目标」模式
	scene.intents.on_skill_pressed(SKILL)
	_check("点绷带后进入选目标模式（%s）" % scene.selection.mode_name(),
		scene.selection.mode == SelectionState.Mode.HEAL_TARGET)
	_check("记住了待施放的技能", scene.selection.pending_skill_id == SKILL)
	_check("技能还没花掉（次数 %d）" % healer.skill_uses_left(SKILL),
		healer.skill_uses_left(SKILL) == 1)

	# ② 点敌人：不允许，且不改血量
	var enemy: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side != healer.side and unit.is_active():
			enemy = unit
			break
	if enemy != null:
		var enemy_hp: int = enemy.get_hp()
		scene.intents.on_click(scene.grid.get_cell_of(enemy.unit_id))
		_check("点敌人不会治疗它（HP 不变）", enemy.get_hp() == enemy_hp)
		_check("提示写清了不能治疗敌人（%s）" % scene.hud_label.text,
			scene.hud_label.text.contains("不能治疗敌人"))

	# ③ 点队友：真的治疗（走 cast_heal 这条与点击分支相同的路径）
	var ally_hp: int = ally.get_hp()
	var ap_before: int = healer.get_ap()
	await scene.intents.cast_heal(healer, SKILL, ally)
	_check("队友回了 2 点血（%d -> %d）" % [ally_hp, ally.get_hp()],
		ally.get_hp() == mini(ally_hp + 2, ally.get_max_hp()))
	_check("治疗者只花 1 AP（%d -> %d）" % [ap_before, healer.get_ap()],
		healer.get_ap() == ap_before - 1)
	_check("消耗一次（剩 %d）" % healer.skill_uses_left(SKILL),
		healer.skill_uses_left(SKILL) == 0)
	_check("治完清掉选中状态（%s）" % scene.selection.mode_name(),
		scene.selection.mode != SelectionState.Mode.HEAL_TARGET)

	# ④ 用完再刷新：灰掉 + 精确文案
	scene.hud.refresh_skill_bar(healer)
	_check("用完后置灰", not slot.is_available())
	_check("用完后的文案是「技能已耗尽：不可用」（%s）" % slot.unavailable_reason(),
		slot.unavailable_reason() == "技能已耗尽：不可用")


## 只数**技能槽**：技能栏里还挂着悔棋按钮（BattleHud 建的外部控件），它不是技能。
# ---------------------------------------------------------------- ⑤ 被拒绝时必须让玩家看见
## 用户 2026-11-24 第三次报「绷带点击后不加血」。根因是一整类：
##   · 按钮把 `_available` 缓存在自己身上，点下去若不可用**只在控制台** push_warning；
##   · BattleIntents 完全信任这个缓存，点击被静默拦下 —— 玩家界面上一行字都没有。
## 这里钉三件事：① 被拒绝要变成 HUD 文案；② 判定用**实时状态**（缓存不该拦人）；③ 用完了也要说清。
func _test_rejection_feedback(scene) -> void:
	# 找一个有绷带的单位（Layla u1）
	var healer: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.skill_grants().has(&"bandage_aid"):
			healer = unit
			break
	_check("找到带绷带的单位", healer != null)
	if healer == null:
		return
	var ally: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == healer.side and unit.unit_id != healer.unit_id and unit.is_active():
			ally = unit
			break
	_check("找到队友", ally != null)
	if ally == null:
		return
	# 让 Layla 真的在行动：把回合推到它
	for i: int in 10:
		if scene.session.current_unit() != null and scene.session.current_unit().unit_id == healer.unit_id:
			break
		scene.intents.on_skill_pressed(&"end_turn")
		for j: int in 200:
			await process_frame
			if not scene.advance_busy:
				break
	if scene.session.current_unit() == null or scene.session.current_unit().unit_id != healer.unit_id:
		_check("轮到了带绷带的单位", false)
		return

	# ① 全员满血时按绷带 -> 必须给出 HUD 解释（旧代码：HUD 不变）
	healer.apply_damage(-999.0) if false else null
	for unit: UnitState in scene.scenario.units:
		if unit.side == healer.side and unit.unit_id != healer.unit_id:
			pass
	scene.hud.refresh_skill_bar(healer)
	scene.hud.set_hud("（清空）")
	# 把队友治满（若本来满血则无需处理），确保没人需要包扎
	ally.heal(999)
	healer.heal(999)
	scene.hud.refresh_skill_bar(healer)
	scene.hud.set_hud("（清空）")
	scene.intents.on_skill_pressed(&"bandage_aid")
	_check("没人需要包扎时，点击要给出 HUD 解释（实际：%s）" % scene.hud_label.text.substr(0, 40),
		scene.hud_label.text != "（清空）" and not scene.hud_label.text.is_empty())

	# ② 缓存过期不能拦人：技能栏在「全员满血」时刷新（灰），之后队友受伤且**不刷新技能栏**
	scene.selection.clear()   # 清掉 ① 留下的 HEAL_TARGET，否则这条断言会被上一个状态蒙混过关
	ally.apply_damage(3.0)
	var slot: SkillSlot = scene.skill_bar.slot_of(&"bandage_aid")
	_check("按钮此刻仍是「缓存为不可用」的状态（模拟真实过期）",
		slot != null and not slot.is_available())
	var hp_before: int = ally.get_hp()
	slot._on_pressed()   # 真实按钮路径
	_check("缓存过期时，点击仍然进入选目标模式（不被静默拦下，实际 mode=%s）" % scene.selection.mode_name(),
		scene.selection.mode == SelectionState.Mode.HEAL_TARGET)
	scene.intents.on_click(scene.grid.get_cell_of(ally.unit_id))
	for i: int in 200:
		await process_frame
		if not scene.advance_busy:
			break
	_check("缓存过期后点击依然治得了（%d -> %d）" % [hp_before, ally.get_hp()],
		ally.get_hp() == hp_before + 2)

	# ③ 用完之后再点 -> HUD 要说清「已耗尽」
	ally.apply_damage(3.0)
	scene.hud.refresh_skill_bar(healer)
	scene.hud.set_hud("（清空）")
	scene.intents.on_skill_pressed(&"bandage_aid")
	_check("用完后再点，HUD 说明「技能已耗尽」（实际：%s）" % scene.hud_label.text.substr(0, 40),
		scene.hud_label.text.contains("技能已耗尽"))


# ---------------------------------------------------------------- ⑥ 治疗必须「看得见」
## 用户 2026-11-24 第四次报「绷带 AP 消耗了但没有加血」。真相：逻辑加了血，
## 但 play_events **没有 HEALED 分支** -> 单位视图不刷新、没有 +N 飘字，玩家看到的就是没加血。
func _test_heal_is_visible(scene) -> void:
	var healer: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and unit.skill_grants().has(&"bandage_aid"):
			healer = unit
			break
	_check("找到带绷带的我方单位", healer != null)
	if healer == null:
		return
	var ally: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == healer.side and unit.unit_id != healer.unit_id and unit.is_active():
			ally = unit
			break
	_check("找到队友", ally != null)
	if ally == null:
		return
	# 让治疗者真的在行动
	for i: int in 12:
		var cur: UnitState = scene.session.current_unit()
		if cur != null and cur.unit_id == healer.unit_id:
			break
		scene.intents.on_skill_pressed(&"end_turn")
		for j: int in 200:
			await process_frame
			if not scene.advance_busy:
				break
	if scene.session.current_unit() == null or scene.session.current_unit().unit_id != healer.unit_id:
		_check("轮到了带绷带的单位", false)
		return
	# 前面的用例已经把绷带用掉了：这里重新授予一次（与装配期同一个 API），否则会因「已耗尽」被拒
	healer.grant_skill(&"bandage_aid", {"kind": "heal", "amount": 2, "uses_per_battle": 1,
		"ap_cost": 1, "ends_turn": false, "label": "使用绷带",
		"icon": "res://assets/ui/button/bandage_aid.png",
		"deny_when_full": "血量已满，不需要包扎"})
	healer.begin_turn(2)   # 给它 AP（治疗要 1 AP）
	ally.apply_damage(3.0)
	scene.unit_views.refresh(ally.unit_id)
	var view: UnitView = scene.unit_views.view_of(ally.unit_id)
	_check("单位视图存在", view != null)
	if view == null:
		return
	var text_before: String = view.hp_text()
	if scene.hud.float_text != null:
		scene.hud.float_text.clear_texts()
	await scene.intents.cast_heal(healer, &"bandage_aid", ally)
	for i: int in 200:
		await process_frame
		if not scene.advance_busy:
			break
	var expected: String = "%d/%d" % [ally.get_hp(), ally.get_max_hp()]
	_check("治疗后单位视图的血量数字必须刷新（%s -> %s，期望 %s）" % [text_before, view.hp_text(), expected],
		view.hp_text() == expected)
	_check("治疗事件被表现层处理（没被静默丢弃）",
		scene.hud.float_text != null and scene.hud.float_text.handled_kinds.has(BattleEvent.Kind.HEALED))
	var found_plus: bool = false
	for i: int in 30:
		for text: String in scene.hud.float_text.texts():
			if text.begins_with("+"):
				found_plus = true
		if found_plus:
			break
		await process_frame
	_check("治疗后必须有 +N 飘字（实际 %s）" % str(scene.hud.float_text.texts()), found_plus)
	# 任何单位「使用技能」都要飘蓝字：技能：【技能名】（真实入口：绷带 = 装备授予的治疗技能）
	var seen_skill_text: bool = false
	for text: String in scene.hud.float_text.recent_texts():
		if text.begins_with("技能：【") and text.contains("绷带"):
			seen_skill_text = true
	_check("施放绷带技能时飘出技能蓝字（实际 %s）" % str(scene.hud.float_text.recent_texts()),
		seen_skill_text)


## build() 用 queue_free（延迟释放），当帧还会残留旧槽位，所以要排除已标记删除的。
func _live_slots(node: Node) -> int:
	var n: int = 0
	for child: Node in node.get_children():
		if child is SkillSlot and not child.is_queued_for_deletion():
			n += 1
	return n


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
