class_name SummonAction
extends BattleAction
## vol5 愚人众战犬训练员【释放战犬】（模块清单 §3.6）：入场一次，在自身正左 / 正右两格各放 1 条哈士奇。
## 复用 BattleScenario.spawn_unit（不造第二套刷怪）；视图由表现层的 sync_new_units 补齐（与波次同一入口）。
## 成功才消费 uses_per_battle 次数、写 CD；一格都放不下 → reject("no_space")（有日志）。

var caster: UnitState
var scenario: BattleScenario
var config_id: String = "fatui_husky"
var offsets: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0)]
var events: Array = []
var cost: ApEconomy.Cost = null
var cooldown: int = 0
var spawned_ids: Array[int] = []
var rejected_reason: String = ""
## 会话（可空：纯逻辑测试可只给 scenario）。召唤物必须像波次刷怪一样登记进会话/行动轴
## （用户 2026-12-30 bug 7：哈士奇不进行动条 —— 旧代码只 spawn_unit，没 add_unit_late / session.units / 被动反应）。
var session: BattleSession = null


func _init(p_caster: UnitState, p_scenario: BattleScenario, p_config_id: String,
		p_offsets: Array, p_events: Array = [], p_cost: ApEconomy.Cost = null,
		p_cooldown: int = 0, p_session: BattleSession = null) -> void:
	caster = p_caster
	scenario = p_scenario
	config_id = p_config_id
	offsets.clear()
	for raw: Variant in p_offsets:
		if raw is Vector2i:
			offsets.append(raw)
	if offsets.is_empty():
		offsets = [Vector2i(-1, 0), Vector2i(1, 0)]
	events = p_events
	cost = p_cost
	cooldown = p_cooldown
	session = p_session


func step() -> InterruptContext:
	if caster == null or scenario == null or scenario.grid == null:
		_reject("no_context")
		return null
	if not caster.is_active():
		_reject("not_active")
		return null
	if not skill_id.is_empty() and caster.skill_uses_left(skill_id) == 0:
		_reject("no_uses")
		return null
	if cost != null and not ApEconomy.can_purchase(caster.get_ap(), cost):
		_reject("no_ap")
		return null
	var origin: Vector2i = scenario.grid.get_cell_of(caster.unit_id)
	if origin.x < 0:
		_reject("off_board")
		return null
	# spawn_unit 的 entry 是关卡 JSON 的写法：side 要字符串（"ENEMY" / "PLAYER"），不是 UnitState.Side 整数
	var side_name: String = "ENEMY" if caster.side == UnitState.Side.ENEMY else "PLAYER"
	for offset: Vector2i in offsets:
		var cell: Vector2i = origin + offset
		if not scenario.grid.is_inside(cell) or not scenario.grid.is_terrain_walkable(cell):
			continue
		if scenario.grid.get_occupant(cell) >= 0:
			continue
		var spawned: UnitState = scenario.spawn_unit({"config": config_id, "side": side_name}, cell)
		if spawned == null:
			continue
		spawned_ids.append(spawned.unit_id)
		# 与 WaveSpawner._on_wave_requested 同一套「运行时入场」登记：进行动轴（下回合起占位）+ 会话单位表 + 被动反应
		if session != null:
			session.turn_manager.add_unit_late(spawned)
			if not session.units.has(spawned):
				session.units.append(spawned)
			scenario.register_passive_reactions(session, spawned)
	if spawned_ids.is_empty():
		_reject("no_space")
		return null
	if cost != null:
		caster.spend_ap(cost)
	if not skill_id.is_empty():
		caster.consume_skill_use(skill_id)
		if cooldown > 0:
			caster.set_skill_cd(skill_id, cooldown)
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id, -1, float(spawned_ids.size()),
		"summon:" + config_id))
	complete()
	return InterruptContext.make(InterruptContext.Point.ACTION_END, caster.unit_id)


func _reject(reason: String) -> void:
	rejected_reason = reason
	push_warning("SummonAction rejected: %s（caster=%s）" % [reason, str(caster)])
	events.append(BattleEvent.make(
		BattleEvent.Kind.ACTION_PERFORMED, caster.unit_id if caster != null else -1, -1, 0.0,
		"rejected:" + reason))
	complete()


func interrupt_unit_id() -> int:
	return caster.unit_id if caster != null else -1


func label() -> String:
	return "summon(%s ×%d)" % [config_id, spawned_ids.size()]
