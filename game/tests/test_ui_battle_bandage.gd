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
	_check("技能栏共 11 个按钮（10 通用 + 1 授予，实际 %d）" % _live_children(scene.skill_bar),
		_live_children(scene.skill_bar) == 11)
	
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
	var actor: UnitState = scene.session.current_unit()
	_check("推进到我方回合", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	actor.grant_skill(SKILL, {"amount": 2, "uses_per_battle": 1, "ap_cost": 1,
		"ends_turn": false, "label": "使用绷带", "kind": "heal",
		"deny_when_full": "血量已满，不需要包扎"})
	scene.hud.refresh_skill_bar(actor)
	var slot: SkillSlot = scene.skill_bar.slot_of(SKILL)
	_check("授予后按钮在栏里", slot != null)
	if slot == null:
		return
	if actor.get_hp() >= actor.get_max_hp():
		actor.apply_damage(3.0)
		scene.hud.refresh_skill_bar(actor)
	_check("掉血后按钮可用", slot.is_available())
	
	# 没受伤时点下去应当被拒绝（并且不花 AP）
	var hp_before: int = actor.get_hp()
	var ap_before: int = actor.get_ap()
	var uses_before: int = actor.skill_uses_left(SKILL)
	await scene.intents.cast_heal(actor, SKILL)
	_check("回复 2 点血（%d -> %d）" % [hp_before, actor.get_hp()], actor.get_hp() == hp_before + 2)
	_check("只花 1 AP（%d -> %d）" % [ap_before, actor.get_ap()], actor.get_ap() == ap_before - 1)
	_check("消耗一次（%d -> %d）" % [uses_before, actor.skill_uses_left(SKILL)],
		actor.skill_uses_left(SKILL) == 0)
	_check("不结束回合（仍是 u%d）" % actor.unit_id,
		scene.session.current_unit() != null and scene.session.current_unit().unit_id == actor.unit_id)
	scene.hud.refresh_skill_bar(actor)
	_check("用完后置灰", not slot.is_available())
	_check("用完后的文案是「技能已耗尽：不可用」（%s）" % slot.unavailable_reason(),
		slot.unavailable_reason() == "技能已耗尽：不可用")


## build() 用 queue_free（延迟释放），当帧的子节点数会把旧的那排也算进去。
func _live_children(node: Node) -> int:
	var n: int = 0
	for child: Node in node.get_children():
		if not child.is_queued_for_deletion():
			n += 1
	return n


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
