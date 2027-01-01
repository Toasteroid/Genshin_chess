class_name BattleSession
extends RefCounted
## 逻辑层：战斗编排层（B 方案）。
##
## 唯一职责：按顺序把「该压的栈」压上去，并把事件攒进队列。
## 本层**不含任何战斗规则**（规则在 TurnManager / AttackResolver / ReactionModule 里）。
##
## 为什么是这个形状（用户已确认）：
##   逻辑层不自己往前冲，而是被表现层一步一步「拨动」：
##       while session.advance() != BattleOver:
##           for e in session.drain_events(): await play(e)
##   所以逻辑层里没有 await，画面与逻辑永远同步，
##   每一次 advance() 之间都是天然存档点。
##
## 一个单位回合被拆成三个栈动作：
##       TurnStartAction  -> 开 TURN_START 插入点 + 结算 Hediff/倒地/撤退
##       UnitTurnAction   -> 等玩家/AI 提交行动（阻塞点）
##       TurnEndAction    -> 开 TURN_END 插入点 + 出行动轴
##
## 大回合推进：TurnManager 的行动轴空了就开新的大回合并刷新 AP。


const RevealRuleClass = preload("res://scripts/core/reveal_rule.gd")
const AreaStrikeActionClass = preload("res://scripts/core/area_strike_action.gd")
const TauntMoveActionClass = preload("res://scripts/core/taunt_move_action.gd")
const FearMoveActionClass = preload("res://scripts/core/fear_move_action.gd")

enum State { IDLE, WAITING_INPUT, BATTLE_OVER }
enum Phase { NEED_TURN_START, NEED_UNIT_TURN, NEED_TURN_END }

const MAX_ADVANCE_LOOPS: int = 1000
## 极限保护：任何一方无法结束战斗时，回合数也不能无限增长。
const MAX_ROUNDS: int = 200


var grid: GridState
var units: Array = []
## Hediff 定义查询（光环同步等需要；BattleScenario.make_session 注入）
var hediff_lookup: Callable = Callable()
var turn_manager: TurnManager
var director: BattleDirector
var rng: DeterministicRng
var balance: CombatBalance
## 靶标（可破坏道具）只读引用：由 BattleScenario.make_session 注入；技能动作（翔坠/大风车）可打靶标。
var targets: TargetState = null
## 地形贴图名查询（cell -> 地形名）：由 BattleScenario.terrain_lookup 注入；脚底抹油用（缺失则不判定）。
var terrain_name_of: Callable = Callable()
## 本场战斗已偷到的战利品（劫越）：[{thief_id, thief_config, unit_id, unit_config, weapon_id}]。
## 只记本场、不写盘；背包/存档接口留待未来（见 InventoryBridge）。
var loot_items: Array[Dictionary] = []

var _events: Array = []
## 已 drain 事件的历史账本（只追加；不存档）：剧本 event_count 触发器读取。
var _event_history: Array = []
var _phase: int = Phase.NEED_TURN_START
var _current_unit: UnitState = null
var _unit_turn: UnitTurnAction = null
## P5+ 看板遥测：只读观察者信号（payload 字段固定；无监听者时零额外状态变化）。
signal telemetry_event(payload: Dictionary)
var _telemetry_seq: int = 0
var _telemetry_last_action_seq: int = -1
var _telemetry_end_turn_key: String = ""
## 【威权时代】额外回合调度（vol5 元帅被动）：状态所有者是 core/authority_era_turn.gd
var _authority_era: AuthorityEraTurn = AuthorityEraTurn.new()
var _over: bool = false
var _over_text: String = ""
## 尚未刷出的敌人数（波次系统上报）。>0 时不算胜利，见 _check_battle_over()
var pending_spawns: int = 0
var _modules: Array = []
## 反应源登记键（`u<unit_id>|<reaction definition id>`）：保证同一单位同一条反应只有一个模块。
## 与 `_modules` 同属本会话所有；写入只经过 register_reaction。
var _reaction_keys: Dictionary = {}
## 尸体场（战斗状态）：单位死亡原地留尸；撤场不留
var corpses: CorpseField = CorpseField.new()
var _corpse_ids: Dictionary = {}
## 以牙还牙：已经扫描过的攻击事件下标（drain_events 后归零）
var _retaliate_cursor: int = 0


func setup(
	p_grid: GridState,
	p_units: Array,
	p_balance: CombatBalance,
	p_rng: DeterministicRng
) -> void:
	grid = p_grid
	units = p_units.duplicate()
	balance = p_balance
	rng = p_rng

	var typed: Array[UnitState] = []
	for unit: UnitState in units:
		typed.append(unit)

	turn_manager = TurnManager.new()
	turn_manager.setup(typed, balance, rng)
	turn_manager.axis_whitelist = Callable(self, "is_on_turn_axis")

	director = BattleDirector.new()
	_phase = Phase.NEED_TURN_START
	_events.clear()
	_event_history.clear()
	_modules.clear()
	_reaction_keys.clear()
	_over = false
	_over_text = ""
	_ensure_damage_hooks()


## 死亡 → 尸体同步（撤场/剧本离场不算死亡，不会留尸）
## 公开出口：把「已死亡的单位」同步进尸体场（演出里直接执行动作时用）。
## 正常推进路径由 advance() 内部调用，这里只是同一件事的对外入口。
func sync_deaths() -> void:
	_sync_corpses()


func _sync_corpses() -> void:
	if grid == null or corpses == null:
		return
	for unit: UnitState in units:
		if not unit.is_dead() or _corpse_ids.has(unit.unit_id):
			continue
		_corpse_ids[unit.unit_id] = true
		var cell: Vector2i = grid.get_cell_of(unit.unit_id)
		if cell.x >= 0:
			corpses.add(cell, unit.unit_id, "south", unit.rank)


## 回收单位（训练道具清理）时把它的尸体从尸体场移除，避免训练结束后还留着假人尸体。
func discard_corpse(unit_id: int) -> void:
	_corpse_ids.erase(unit_id)
	if corpses == null:
		return
	for cell: Variant in corpses.cells():
		var entry: Dictionary = corpses.at(cell as Vector2i)
		if int(entry.get("unit_id", -1)) == unit_id:
			corpses.remove_at(cell as Vector2i)


## 控制名单只保留仍可行动的控制体；加冕易伤每回合按名单重算
func _sync_control_auras() -> void:
	for unit: UnitState in units:
		if unit.controlled_ids().is_empty():
			continue
		var alive: Array[int] = []
		for controlled_id: int in unit.controlled_ids():
			for other: UnitState in units:
				if other.unit_id == controlled_id and not other.is_gone():
					alive.append(controlled_id)
					break
		if alive != unit.controlled_ids():
			unit.set_controlled_ids(alive)
		unit.sync_crown_aura()


## 显形规则（reveal_enemy_within Hediff）：敌方进入半径 → 移除 Hediff + 广播 REVEALED。
## 唯一触发点：advance() 每轮循环开头 + 每次 director 行动结算后（移动/传送/生成/显形都会即时走到）；
## 表现层据此刷新虚化视图。
func _refresh_reveals() -> void:
	var revealed: Array = RevealRuleClass.apply_reveals(grid, units)
	for info: Dictionary in revealed:
		_events.append(BattleEvent.make(
			BattleEvent.Kind.REVEALED, int(info.get("unit_id", -1)), -1, 0.0, str(info.get("hediff_id", ""))))


## 攻击事件 → 帕拉萨提【以牙还牙】（玩家/AI 攻击都走这里；攻击被闪避也触发）。
## 返回 true = 本次扫描入栈了反击（调用方在 WAITING_INPUT 打转前要再跑一轮）。
func _queue_retaliations() -> bool:
	var queued: bool = false
	while _retaliate_cursor < _events.size():
		var event: BattleEvent = _events[_retaliate_cursor] as BattleEvent
		_retaliate_cursor += 1
		if event == null or event.kind != BattleEvent.Kind.ACTION_PERFORMED or event.text != "attack":
			continue
		var defender: UnitState = _unit_of(event.other_id)
		var attacker: UnitState = _unit_of(event.unit_id)
		if defender == null or attacker == null or defender.is_gone() or attacker.is_gone():
			continue
		if not defender.has_passive("retaliate"):
			continue
		var attacker_cell: Vector2i = grid.get_cell_of(attacker.unit_id)
		if attacker_cell.x < 0:
			continue
		director.push(RetaliateAction.new(defender, attacker_cell, grid, units, _events))
		queued = true
	return queued


func _unit_of(unit_id: int) -> UnitState:
	for unit: UnitState in units:
		if unit.unit_id == unit_id:
			return unit
	return null


func begin() -> void:
	_ensure_damage_hooks()
	turn_manager.begin_round()
	_events.append(BattleEvent.make(
		BattleEvent.Kind.ROUND_START, -1, -1, float(turn_manager.round_number())
	))


# ---------------------------------------------------------------- 推进

## 推进一步。返回 State。
func advance() -> int:
	if _over:
		return State.BATTLE_OVER

	var guard: int = 0
	while true:
		guard += 1
		_ensure_damage_hooks()
		_sync_corpses()
		_sync_control_auras()
		_refresh_reveals()
		_queue_retaliations()
		if guard > MAX_ADVANCE_LOOPS:
			push_error("BattleSession.advance: 推进次数超限，可能存在死循环")
			return State.IDLE

		if _check_battle_over():
			return State.BATTLE_OVER

		if not director.is_idle():
			var state: int = director.run_until_blocked()
			# 行动结算后立刻重算显形：我方只花 1 AP 移动（回合未结束、停在 WAITING_INPUT）
			# 也必须马上现形；只在循环开头刷新会把显形拖到结束回合/下一次推进（用户 2026-12-21 报障）。
			_refresh_reveals()
			if state == BattleDirector.RunState.WAITING_INPUT:
				# 本步开火事件可能刚产生（尚未被表现层 drain）：先入账反击，
				# 再停在等待输入 —— 否则玩家回合里被攻击触发的【以牙还牙】
				# 要拖到下一次操作、且 drain 会把事件清掉导致永不触发。
				if _queue_retaliations():
					continue
				# 【威权时代】（vol5 元帅被动）：额外回合先收尾，再按「HP 掉过血」立刻插队。
				if _authority_era.finish_if_done(self):
					continue
				if _authority_era.begin_if_pending(self):
					continue
				return State.WAITING_INPUT
			if _authority_era.finish_if_done(self):
				continue
			continue

		if _authority_era.begin_if_pending(self):
			continue
		if not _push_next_phase_action():
			if turn_manager.is_round_over():
				_start_new_round()
				continue
			return State.IDLE

	return State.IDLE


func is_extra_turn_active() -> bool:
	return _authority_era.active



## 玩家 / AI 提交一个行动。
func submit(action: BattleAction) -> bool:
	if _over or _unit_turn == null or _unit_turn.is_finished():
		return false
	# 【威权时代】额外回合：AP 只能用于移动（不能开火 / 放技能 / 解渔网 / 任何其他操作）
	if _current_unit != null and _current_unit.is_move_only_turn() and not (action is MoveAction):
		push_warning("BattleSession: 威权时代额外回合的 AP 只能用于移动 → 拒绝 %s" % action.label())
		return false
	_ensure_damage_hooks()
	# 「任何单位使用技能」的唯一留痕点：玩家点击与 AI 决策都从 submit 进来，不按阵营/单位分叉。
	# 只认 action.skill_id（内置动作 结束回合/待机/开门/蹲伏/监视 没有 skill_id → 不飘）。
	if action.skill_id != &"":
		var actor_id: int = _current_unit.unit_id if _current_unit != null else -1
		_events.append(BattleEvent.make(
			BattleEvent.Kind.SKILL_USED, actor_id, -1, 0.0, str(action.skill_id)))
	var submit_actor_id: int = _current_unit.unit_id if _current_unit != null else -1
	director.push(action)
	if telemetry_event.get_connections().size() > 0 and submit_actor_id >= 0:
		_telemetry_seq += 1
		_telemetry_last_action_seq = _telemetry_seq
		emit_telemetry({
			"type": "action", "seq": _telemetry_seq, "round": round_number(),
			"actor_id": submit_actor_id, "action": action,
		})
	return true


## 玩家点「结束回合 / 放弃剩余 AP」。
func end_turn() -> void:
	if _unit_turn != null:
		var already_ended: bool = _unit_turn.is_finished()
		_unit_turn.request_end_turn()
		if not already_ended and telemetry_event.get_connections().size() > 0 and _current_unit != null and _current_unit.side == UnitState.Side.PLAYER:
			var end_key: String = "%d:%d" % [round_number(), _current_unit.unit_id]
			if _telemetry_end_turn_key != end_key:
				_telemetry_end_turn_key = end_key
				_telemetry_seq += 1
				_telemetry_last_action_seq = _telemetry_seq
				emit_telemetry({
					"type": "action", "seq": _telemetry_seq, "round": round_number(),
					"actor_id": _current_unit.unit_id, "action": null, "synthetic": "END_TURN",
				})


## P5+ 遥测观察者入口（看板桥/测试用；不改变战斗状态）。
func last_action_seq() -> int:
	return _telemetry_last_action_seq


func emit_telemetry(payload: Dictionary) -> void:
	telemetry_event.emit(payload)


func report_ai_decision_telemetry(_scenario: BattleScenario, actor: UnitState, decision: AiDecision,
		submitted: bool, action_seq: int = -1) -> void:
	if telemetry_event.get_connections().size() == 0 or actor == null or decision == null:
		return
	emit_telemetry({
		"type": "ai_decision", "round": round_number(), "actor_id": actor.unit_id,
		"decision": decision, "submitted": submitted, "action_seq": action_seq,
	})


## 「等待」技能：0 AP，把自己推到本大回合行动轴最末端。
func wait_current() -> bool:
	if _unit_turn == null or _unit_turn.is_finished():
		return false
	if not turn_manager.wait():
		return false
	_unit_turn.request_end_turn()
	return true


## 把反应模块挂到行动栈上（监视等）。
## **所有权**：本会话是「有哪些反应源」的唯一所有者。
## 同一 (单位, 反应 id) 只允许一个模块：重复开启 = **替换**旧模块（先从导演注销），绝不叠加。
## 叠加的后果是结构性的：一个 MOVE_TILE 插入点会 poll 出两个同源行动 → 两次齐射 / 两条弹道
## （2026-12-07 用户报「监视先后飞两枚子弹」，探针实测同一单位两个 overwatch 模块、双倍伤害）。
func register_reaction(module: InterruptSource) -> void:
	if module == null:
		return
	var key: String = _reaction_key(module)
	if key.is_empty():
		# 无法归类的反应源不能进栈：它既去不了重，也说不清属于谁（§11 不许静默）
		push_error("BattleSession: 反应模块缺少 (归属单位 / 模块 id)，拒绝登记：%s" % str(module))
		return
	var previous: InterruptSource = _reaction_keys.get(key, null)
	if previous == module:
		return                      # 幂等：同一实例重复登记不产生第二份
	if previous != null:
		_modules.erase(previous)
		if director != null:
			director.unregister_source(previous)
	_reaction_keys[key] = module
	_modules.append(module)
	if director != null:
		director.register_source(module)


## 反应源的登记键：同一单位 + **同一条反应定义** = 同一条反应源（换武器/重新开启都算替换）。
## 用定义 id（data/reactions/<id>.json）而不是模块种类：同一模块种类将来可以有多个变体
##（例如两种不同条件的监视），它们必须各自保留，不能互相顶掉。代码直构的模块没有定义 id，退回模块 id。
func _reaction_key(module: InterruptSource) -> String:
	var reaction: ReactionModule = module as ReactionModule
	if reaction == null:
		return ""
	var owner: UnitState = reaction.owner_unit()
	var id: String = String(reaction.definition_id) if not reaction.definition_id.is_empty() \
		else reaction.module_id()
	if owner == null or id.is_empty():
		return ""
	return "u%d|%s" % [owner.unit_id, id]


## 移除某个单位的全部反应模块（事务回滚/快照回收该单位时调用；写入口仍只有本类）。
func unregister_reactions_of(unit_id: int) -> int:
	var removed_count: int = 0
	for i: int in range(_modules.size() - 1, -1, -1):
		var module: InterruptSource = _modules[i] as InterruptSource
		var reaction: ReactionModule = module as ReactionModule
		var owner: UnitState = reaction.owner_unit() if reaction != null else null
		if owner == null or owner.unit_id != unit_id:
			continue
		var key: String = _reaction_key(module)
		if not key.is_empty() and _reaction_keys.get(key, null) == module:
			_reaction_keys.erase(key)
		_modules.remove_at(i)
		if director != null:
			director.unregister_source(module)
		removed_count += 1
	return removed_count


## 只读查询（装配校验 / 测试 / 诊断）：当前登记的反应模块。
## 写入口只有 register_reaction —— 其它任何脚本不得直接改这份列表。
func reaction_modules() -> Array:
	return _modules.duplicate()


## 一次受伤事件后的士气广播（目击者 -1）。
## 由 AttackAction 的 on_damage 回调触发，战斗逻辑仍在逻辑层内闭环。
func broadcast_damage_will(target: UnitState) -> void:
	if target == null or balance == null or grid == null:
		return
	var changes: Array = WillBroadcaster.broadcast(
		target, units, grid,
		-float(balance.will_loss_damaged),
		balance.will_witness_range
	)
	for change: Dictionary in changes:
		_events.append(BattleEvent.make(
			BattleEvent.Kind.LINE_TRIGGER,
			int(change["unit_id"]),
			target.unit_id,
			float(change["delta"]),
			"will_changed"
		))


## 单位 HP 归零 / 死亡时的士气广播（-15 / 再 -15）。
func broadcast_downed_will(target: UnitState, died: bool) -> void:
	if target == null or balance == null or grid == null:
		return
	var delta: float = -float(balance.will_loss_downed)
	if died:
		delta -= float(balance.will_loss_death_extra)
	var changes: Array = WillBroadcaster.broadcast(
		target, units, grid, delta, balance.will_witness_range
	)
	for change: Dictionary in changes:
		_events.append(BattleEvent.make(
			BattleEvent.Kind.LINE_TRIGGER,
			int(change["unit_id"]),
			target.unit_id,
			float(change["delta"]),
			"will_changed"
		))


# ---------------------------------------------------------------- 查询

func current_unit() -> UnitState:
	return _current_unit


func state() -> int:
	if _over:
		return State.BATTLE_OVER
	if director != null and director.has_blocking_action():
		return State.WAITING_INPUT
	return State.IDLE


func is_over() -> bool:
	return _over


func over_text() -> String:
	return _over_text


## 通用事务快照（悔棋/回滚用）：只捕获本会话自己持有的可变运行态（所有者入口）。
## 搭配网格/单位/武器/目标等各自所有者的快照一起用于 BattleTransaction。
func capture_runtime_snapshot() -> Dictionary:
	return {
		"corpses": corpses.to_snapshot() if corpses != null else {},
		"corpse_ids": _corpse_ids.keys().duplicate(),
		"rng": rng.to_dict() if rng != null else {},
		"over": _over,
		"over_text": _over_text,
		"pending_spawns": pending_spawns,
		"turn": to_turn_snapshot(),
	}


func restore_runtime_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		return
	if corpses != null and data.has("corpses"):
		corpses.restore_snapshot(data.get("corpses", {}) as Dictionary)
	if data.has("corpse_ids"):
		_corpse_ids.clear()
		for raw_id: Variant in (data.get("corpse_ids", []) as Array):
			_corpse_ids[int(raw_id)] = true
	var rng_data: Dictionary = data.get("rng", {}) as Dictionary
	if rng != null and not rng_data.is_empty():
		rng.load_from_dict(rng_data)
	if data.has("over"):
		_over = bool(data["over"])
	if data.has("over_text"):
		_over_text = str(data["over_text"])
	if data.has("pending_spawns"):
		pending_spawns = maxi(0, int(data["pending_spawns"]))
	var turn_data: Dictionary = data.get("turn", {}) as Dictionary
	if not turn_data.is_empty():
		restore_turn_snapshot(turn_data)


## 回合状态快照（存档用）：action axis / 大回合数等
func to_turn_snapshot() -> Dictionary:
	return turn_manager.to_snapshot() if turn_manager != null else {}


## 回填回合状态（必须在 make_session 之后）
func restore_turn_snapshot(data: Dictionary) -> void:
	if turn_manager != null and data is Dictionary:
		turn_manager.restore_snapshot(data)


func round_number() -> int:
	return turn_manager.round_number() if turn_manager != null else 0


## 取走事件（取完即清空）。表现层在自己的循环里消费它。
func drain_events() -> Array:
	var out: Array = _events.duplicate()
	for event: Variant in out:
		_event_history.append(event)
	_events.clear()
	_retaliate_cursor = 0
	return out


func peek_events() -> Array:
	return _events.duplicate()


## 已 drain 事件账本（只读）：剧本 event_count 触发器用（按 BattleEvent.kind_name 等过滤）。
func event_history_size() -> int:
	return _event_history.size()


## 取 index 之后的已入账事件（副本）。
func event_history_from(index: int) -> Array:
	return _event_history.slice(maxi(0, index))


## 当前尚未 drain 的事件条数（StoryWorldAdapter 换章游标用：它们属于上一章）。
func pending_event_count() -> int:
	return _events.size()


## 事件数组本身（不是副本）。供行动在结算时直接追加事件。
## 只有同一个动作栈内的行动会用到，外部请用 drain_events() / peek_events()。
func event_sink() -> Array:
	return _events


func trace() -> Array[String]:
	return director.trace() if director != null else []


# ---------------------------------------------------------------- 内部

func _push_next_phase_action() -> bool:
	match _phase:
		Phase.NEED_TURN_START:
			var unit_id: int = turn_manager.resolve_current()
			if unit_id == -1:
				return false
			_current_unit = turn_manager.get_unit(unit_id)
			if _current_unit == null:
				return false
			# 在场光环（指挥等）：每个回合开始同步一遍 —— 源死了/离场了，光环在这一刻摘掉
			AuraField.sync(units, hediff_lookup, _events)
			director.push(TurnStartAction.new(
				_current_unit, balance, rng, turn_manager, _events
			))
			# 延迟区域轰炸（燃烧羽翼）：施法者的下一个自己回合开始前落弹（LIFO：压栈后先于 TurnStart 执行）
			if _current_unit.has_area_strike():
				director.push(AreaStrikeActionClass.new(_current_unit, units, grid, _events, balance))
			# 安妮西娅【翔坠】：下个自己回合开始不再自动落击——由表现层进入落点选择，
			# 玩家点击落点后提交 SlamStrikeAction（无目标/无处可落也不会吞二段）。
			# 嘲讽强制移动（马克西姆【竖中指】）：目标下个自己回合开始前移动到马克西姆周围
			if _current_unit.has_taunt():
				director.push(TauntMoveActionClass.new(_current_unit, units, grid, _events))
			# 恐惧（vol5 政委【冷峻无情的至冬人】）：目标自己的下一个回合开始前不受控四处乱跑（4 格内随机空格）
			if _current_unit.has_hediff(FearMoveActionClass.FEAR_ID):
				director.push(FearMoveActionClass.new(_current_unit, units, grid, _events, rng))
			_phase = Phase.NEED_UNIT_TURN
			return true

		Phase.NEED_UNIT_TURN:
			if _current_unit == null:
				return false
			_unit_turn = UnitTurnAction.new(_current_unit)
			director.push(_unit_turn)
			_phase = Phase.NEED_TURN_END
			return true

		Phase.NEED_TURN_END:
			# 心控时长（愚人众【心灵的终结】：控制 1 回合）：被控单位自己的回合结束时倒计时，
			# 到期自动解除并留下战报（不静默）。无限持续的控制（伴尔共沦）不受影响。
			if _current_unit != null:
				var controller_id: int = _current_unit.controller_id()
				if _current_unit.tick_control_turn():
					_events.append(BattleEvent.make(
						BattleEvent.Kind.ACTION_PERFORMED, controller_id, _current_unit.unit_id,
						0.0, "control:expired"))
			director.push(TurnEndAction.new(_current_unit, turn_manager, _events,
				Callable(grid, "get_cell_of"), terrain_name_of))
			_phase = Phase.NEED_TURN_START
			_current_unit = null
			_unit_turn = null
			return true

	return false


func _start_new_round() -> void:
	_events.append(BattleEvent.make(
		BattleEvent.Kind.ROUND_END, -1, -1, float(turn_manager.round_number())
	))
	turn_manager.begin_round()
	# 第二关救援的「每大回合」内容计时：幸存者倒计时 + 装饰性巡逻。
	# 只放在这里（唯一的新回合入口）：读档走 make_session 的 begin_round，不会白扣一回合。
	var died: Array[int] = SurvivorTimer.tick(units)
	if not died.is_empty():
		_sync_corpses()
	if patrol != null and patrol_enabled:
		patrol.advance()
	_events.append(BattleEvent.make(
		BattleEvent.Kind.ROUND_START, -1, -1, float(turn_manager.round_number())
	))
	_phase = Phase.NEED_TURN_START


## 受伤规避钩子：给每个单位装上「翔闪」这类由会话裁判的受伤规避（幂等）。
## 唯一安装点：本方法（setup/begin/submit/advance 每次进入都会补齐新入场的单位）。
func _ensure_damage_hooks() -> void:
	for unit: UnitState in units:
		if unit != null and not unit.has_damage_avoid_hook():
			unit.set_damage_avoid_hook(Callable(self, "try_blink_on_damage").bind(unit))


## 受伤规避（翔闪飞行）：50% 免伤并瞬移。返回 true = 本次伤害被完全免掉。
## 唯一调用点：UnitState.apply_damage / apply_direct_hp_loss → _damage_avoid_hook。
func try_blink_on_damage(unit: UnitState) -> bool:
	if unit == null or not unit.is_active() or grid == null or rng == null:
		return false
	var chance: float = unit.blink_on_damage_chance()
	if chance <= 0.0:
		return false
	if not rng.roll_chance(chance):
		return false
	_blink_teleport(unit)
	return true


## 瞬移：正交 4 方向 × 距离 1..max 里的「空格且可站立」候选随机挑一个（传送，不看路径）。
## 没有合法落点：仍免伤、不移动，并留日志（不是静默）。
func _blink_teleport(unit: UnitState) -> void:
	var max_distance: int = unit.blink_on_damage_range()
	var from_cell: Vector2i = grid.get_cell_of(unit.unit_id)
	var candidates: Array[Vector2i] = []
	if max_distance > 0 and from_cell.x >= 0:
		for direction: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for step_index: int in range(1, max_distance + 1):
				var cell: Vector2i = from_cell + direction * step_index
				if not grid.is_inside(cell):
					continue
				if not grid.is_terrain_walkable(cell):
					continue
				if grid.get_occupant(cell) >= 0:
					continue
				if grid.is_prop(cell):
					continue
				if grid.is_door(cell) and not grid.is_door_open(cell):
					continue
				candidates.append(cell)
	if candidates.is_empty():
		push_warning("[翔闪] u%d 免伤触发但附近没有合法落点：仍免伤、不移动" % unit.unit_id)
		_events.append(BattleEvent.make(BattleEvent.Kind.ACTION_PERFORMED, unit.unit_id, -1, 0.0,
			"blink_no_cell", [], "semion_blink"))
		return
	var pick: Vector2i = candidates[rng.roll_int(0, candidates.size() - 1)]
	grid.remove_unit(unit.unit_id)
	if not grid.place_unit(unit.unit_id, pick):
		push_error("[翔闪] u%d 瞬移落格失败 %s，已回到原位" % [unit.unit_id, str(pick)])
		grid.place_unit(unit.unit_id, from_cell)
		return
	_events.append(BattleEvent.make(BattleEvent.Kind.MOVED, unit.unit_id, -1, 0.0, "blink",
		[pick.x, pick.y], "semion_blink"))
	print("[战报] 翔闪：u%d 免伤并瞬移 %s -> %s" % [unit.unit_id, str(from_cell), str(pick)])


## 记录一件战利品（劫越）：只记本场；未来的背包/存档持久化走 InventoryBridge（唯一入口）。
## 唯一写入点：RobAction.loot_callback → 这里；其它脚本不得改 loot_items。
func record_loot(entry: Dictionary) -> void:
	loot_items.append(entry.duplicate(true))
	print("[战报] 战利品登记：%s（偷窃者 u%d / %s）" % [
		str(entry.get("weapon_id", "")), int(entry.get("thief_id", -1)), str(entry.get("thief_config", ""))])


## 战斗结束时的战利品结算口径：偷窃者仍存活（未死亡/未撤离/未离场）才成立。
func surviving_loot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in loot_items:
		var thief: UnitState = _unit_of(int(entry.get("thief_id", -1)))
		if thief == null or thief.is_gone() or thief.is_retreating():
			continue
		out.append(entry.duplicate(true))
	return out


## 玩家当前可操作的我方单位白名单（空 = 全部可操作）。
## 特训章只允许操作被特训的民兵；表现层（BattlePresenter）对不在白名单的我方单位自动结束回合。
var controlled_units: Array[int] = []


func set_controlled_units(ids: Array) -> void:
	controlled_units.clear()
	for raw: Variant in ids:
		var unit_id: int = int(raw)
		if not controlled_units.has(unit_id):
			controlled_units.append(unit_id)
	# 白名单变更当回合生效：不在白名单里的我方单位立刻从剩余行动轴摘掉（TurnManager 是行动轴所有者）
	if turn_manager != null:
		var removed: Array = turn_manager.prune_axis_excluded()
		if not removed.is_empty():
			print("[行动轴] 白名单变更：摘掉 %d 个不可操作的我方单位 %s" % [removed.size(), str(removed)])


## 行动轴白名单判定（用户 2026-12-31：白名单外我方单位不进行动轴，全局统一）。
## 与 is_player_controlled 的差别：这里**不**排除被敌方心控的我方单位 ——
## 被心控的我方单位仍要占行动轴（它的回合结束才会走心控倒计时 tick_control_turn）。
func is_on_turn_axis(unit_id: int) -> bool:
	# 被玩家心控的敌人（side 翻成 PLAYER、original_side 仍是 ENEMY）：白名单只列原本我方单位 →
	# 它不受白名单限制，直接算「在轴上」（用户 2026-12-30 bug 1；TurnManager 侧还有 original_side 前置判定）。
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id and unit.side == UnitState.Side.PLAYER \
				and unit.original_side() != UnitState.Side.PLAYER:
			return true
	if controlled_units.is_empty():
		return true
	return controlled_units.has(unit_id)


func is_player_controlled(unit_id: int) -> bool:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit == null or unit.unit_id != unit_id:
			continue
		# 被敌方心控的我方单位由 AI 代打，玩家不能操作它（无论白名单是否为空）
		if unit.is_enemy_controlled():
			return false
		# 被玩家心控的敌人：side 已翻成 PLAYER，但 control_units 白名单只列原本我方单位 ——
		# 它现在是玩家友军，应归玩家操作（用户 2026-12-30 bug 1）
		if unit.original_side() != UnitState.Side.PLAYER:
			return true
		break
	if controlled_units.is_empty():
		return true
	return controlled_units.has(unit_id)


## 是否允许「敌人全灭 = 胜利」。剧本关（教学/演出关）由剧本决定何时通关，设为 false；
## 失败判定不受影响（我方全灭仍然判负）。
var victory_enabled: bool = true
## 装饰性巡逻驱动（第二关线列军）：由场景创建，按大回合推进。
var patrol: PatrolDriver = null
## 巡逻是否在走。默认 true（纯逻辑会话按大回合动）；
## 剧本关在「战斗真正开始」前由场景置 false —— 否则玩家还在第④章走动，
## 红格标的那个士兵已经沿路线走开，F 交互永远等不到人（2026-12-13 真机验收暴露）。
var patrol_enabled: bool = true
## 结束条件的唯一判据（关卡 JSON 的 clear 段）。为空 = 装配错误，见 set_clear。
var clear_rule: LevelClearRule = null


func set_victory_enabled(enabled: bool) -> void:
	victory_enabled = enabled


## 装配结束条件（唯一来源：关卡 JSON 的 clear 段）。数据有问题必须报错，不静默退回旧行为。
func set_clear(rule: LevelClearRule) -> void:
	clear_rule = rule
	if rule == null:
		push_error("BattleSession: 没有结束条件（LevelClearRule 为空）")
		return
	if not rule.is_valid():
		for message: String in rule.errors:
			push_error("BattleSession: 结束条件无效：" + message)
		return
	print("[结束条件] %s（%s）" % [rule.type, rule.summary()])


## 已救出的幸存者数量 —— **唯一口径**：由单位状态派生（is_retreating），
## 不是场景里那个事件累加计数器（那会在读档后归零，用户 2026-12-13 报障的同类问题）。
func rescued_count() -> int:
	return SurvivorTimer.rescued(units)


## 结束条件求值用的上下文（规则只读它，不自己扫单位）
func clear_context() -> Dictionary:
	var players_active: int = 0
	var enemies_alive: int = 0
	for unit: UnitState in units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			players_active += 1
		elif unit.side == UnitState.Side.ENEMY and not unit.is_gone() and not unit.is_scripted_idle():
			# scripted_idle 敌方单位（训练假人 / 剧情单位）不计入「敌方全灭」判定（T0 口径）
			enemies_alive += 1
	return {
		"rescued": rescued_count(),
		"survivors_remaining": SurvivorTimer.remaining(units),
		"enemies_alive": enemies_alive,
		"pending_spawns": pending_spawns,
		"players_active": players_active,
		"round": round_number(),
		"protected_alive": true,
		# 作乱型（第六章）：累计得分唯一账本在 TargetState，不另存计数器（读档/悔棋/快照一致）
		"score": targets.score() if targets != null else 0,
	}


## 高价值物品累计得分（第六章作乱）：唯一来源 TargetState.score()，会话只是只读出口。
func score() -> int:
	return targets.score() if targets != null else 0


## 巡逻驱动开关（所有者是会话：表现层调这个方法，不再直接写字段）
func set_patrol_enabled(enabled: bool) -> void:
	patrol_enabled = enabled


func is_patrol_enabled() -> bool:
	return patrol_enabled


## 还没入场的敌人数（波次待刷）。>0 时**不许判胜**：否则「开局没敌人」会立刻 victory。
## 所有者是 BattleSession（胜负判定的唯一出口），由表现层按 WaveDirector.remaining_wave_count() 更新。
func set_pending_spawns(count: int) -> void:
	pending_spawns = maxi(0, count)


func get_pending_spawns() -> int:
	return pending_spawns


## 内容层主动结束战斗（救援关：幸存者全部解决 / 救满最高档）。
## 与 _check_battle_over 共用同一份状态与 BATTLE_OVER 事件，不另开一条"结束"路径。
func force_over(reason: String) -> void:
	if _over:
		return
	_over = true
	_over_text = reason
	_events.append(BattleEvent.make(BattleEvent.Kind.BATTLE_OVER, -1, -1, 0.0, reason))


func _check_battle_over() -> bool:
	if _over:
		return true
	# 结束条件只有一份：LevelClearRule（关卡 JSON 的 clear 段）。
	# 这里**不再**写「敌方全灭 = 胜利」—— 营救关里敌人全灭根本不是结束条件
	#（用户 2026-12-13 报障：把第二关 6 名巡逻兵打光就判胜，越过救援结算）。
	var ctx: Dictionary = clear_context()
	if clear_rule != null and clear_rule.is_valid():
		# 失败优先：我方全灭（防御型还包括守护目标死亡）必须立刻判负
		if clear_rule.failed(ctx):
			_finish("defeat", 0.0)
			return true
		if turn_manager.round_number() >= MAX_ROUNDS:
			_finish("stalemate", 0.0)
			return true
		# 剧本关在「战斗真正开始」前不判结束（victory_enabled 是剧情闸门，不是胜负条件）
		if victory_enabled and clear_rule.complete(ctx):
			var text: String = clear_rule.outcome(ctx)
			_finish(text, 1.0 if text == "victory" else 0.0)
			return true
		return false
	# 没有结束条件 = 装配错误（set_clear 已 push_error）。为了不把游戏卡死，退回最保守的判负。
	if turn_manager.is_defeat():
		_finish("defeat", 0.0)
		return true
	if turn_manager.round_number() >= MAX_ROUNDS:
		_finish("stalemate", 0.0)
		return true
	return false


func _finish(text: String, value: float) -> void:
	_over = true
	_over_text = text
	_events.append(BattleEvent.make(BattleEvent.Kind.BATTLE_OVER, -1, -1, value, text))
