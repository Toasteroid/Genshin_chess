extends SceneTree
## 场景级验收：绷带（T-108）在**真场景**里能用、会变灰、文案对。
##
## 为什么单开一个套件：纯逻辑套件全绿盖不住「接线断了」——
## 这条链横跨 装备数据 -> UnitState 次数 -> SkillCatalog 条目 -> 技能栏按钮 -> 意图分发 -> HealAction。

const SCENE_PATH: String = "res://scenes/battle/battle_scene_innertest.tscn"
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
	_check("技能栏共 11 个按钮（10 通用 + 1 授予，实际 %d）" % _live_slots(scene.skill_bar),
		_live_slots(scene.skill_bar) == 11)
	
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
