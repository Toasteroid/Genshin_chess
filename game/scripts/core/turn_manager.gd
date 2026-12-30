class_name TurnManager
extends RefCounted
## 逻辑层：回合流转的唯一所有者（大回合 / 单位回合 / 行动轴 / AP 刷新）。
##
## 已确认的模型（Q1–Q5）：
##   「大回合」= 按 MOTIVE 从大到小排出行动轴，依次让每个单位行动一次。
##   每个单位在自己的回合开始前 AP = 2（全局常量 2）。
##   AP 归零 -> 自动结束该单位回合。
##   「放弃剩余 AP」是一个特殊的无收益技能（UI 放在技能栏里让玩家手动点）。
##   「等待」不花 AP，把自己挪到本大回合行动轴的最末端（战场兄弟 / 英雄无敌口径）。
##   因此同一单位可以在同一大回合内被轮到多次。
##   中途召唤/增援入场：当回合 AP = 0，不能行动，只进下一个大回合的行动轴。
##   倒地单位仍占一个回合槽位（倒计时在「自己回合开始」递减），AP = 0、无操作。
##   当一个单位在大回合结束时，全场 AP 均为 0；随后进入下一个大回合并刷新 AP。
##
## 行动轴的排序键（与 TurnOrder 一致）：
##   MOTIVE 降序 -> 同值我方优先 -> 同阵营同值按局内 ID 升序（确定性，禁止随机）


## 一个单位回合开始时的处理结果（由 TurnStartAction 产出）。
class TurnResult extends RefCounted:
	var unit_id: int = -1
	var hediff_damage: int = 0
	var downed_ticked: bool = false
	var died: bool = false
	var forced_retreat: bool = false
	var skipped: bool = false
	## 本回合整回合用于解网（网困）：AP 被压到 0
	var turn_spent: bool = false


var _units: Array[UnitState] = []
## 本大回合的行动轴（unit_id），[0] 是当前行动者
var _order: Array[int] = []
var _round: int = 0
var _balance: CombatBalance
var _rng: DeterministicRng
var _log: Array[String] = []
## 已经通过 wait() 预约了「结束时挪到轴末」而不是出轴
var _pending_wait: bool = false
## 行动轴白名单判定（Callable(unit_id) -> bool）。缺省 = 不做过滤（全部上轴）。
## 用户 2026-12-31：我方单位若不在 `BattleSession.controlled_units` 白名单内，**不进行动轴**
## （以前是「上轴后由 BattlePresenter 自动跳过」，现在把判定上移到行动轴这个唯一来源）。
## 由 BattleSession 注入（指向 `is_on_turn_axis`），TurnManager 不自己持有白名单。
var axis_whitelist: Callable = Callable()
## 本回合已结束行动的单位（冬之凯风判定用；等待不记录由调用方保证）
var _recent_units: Array[UnitState] = []
## 本大回合的**完整顺序**（行动轴显示用；_order 只保留还没行动的）
var _round_axis: Array[int] = []


func setup(units: Array[UnitState], balance: CombatBalance, rng: DeterministicRng) -> void:
	_units = units.duplicate()
	_balance = balance
	_rng = rng
	_round = 0
	_order.clear()
	_log.clear()


# ---------------------------------------------------------------- 查询

func round_number() -> int:
	return _round


func action_axis() -> Array[int]:
	return _order.duplicate()


## 行动轴显示用：本大回合的完整顺序（读档后也要完整，不能只剩剩下的几个人）。
## 结构 = [本回合已经行动过的（按原顺序）] + [还没行动的（当前顺序，wait 会把它挪到末尾）]，
## 这样「推迟行动」仍然体现为排到最后，而读档后整条轴的条目一个不少。
func action_axis_display() -> Array[int]:
	if _round_axis.is_empty():
		return _order.duplicate()
	var out: Array[int] = []
	for raw: int in _round_axis:
		var unit_id: int = int(raw)
		if _order.has(unit_id):
			continue
		var unit: UnitState = get_unit(unit_id)
		if unit == null or unit.is_gone():
			continue
		if _is_whitelist_excluded(unit):
			continue
		out.append(unit_id)
	for raw2: int in _order:
		var axis_unit: UnitState = get_unit(int(raw2))
		if axis_unit != null and _is_whitelist_excluded(axis_unit):
			continue
		out.append(int(raw2))
	return out


## 行动轴白名单判定（玩家单位且不在白名单里 = 不上轴）。
## 白名单变更（特训章切章 / vol5 A2↔A5 切换）时，本回合的轴里可能还留着上一阶段的可操作单位：
## 判定显示与 resolve_current 都把它们当「不在轴上的单位」处理，避免它们占着行动轴条目。
func _is_whitelist_excluded(unit: UnitState) -> bool:
	# 只约束「原本就是我方」的单位：被玩家心控的敌人（side 变 PLAYER，original_side = ENEMY）
	# 不受白名单约束，仍要出现在行动轴上（用户 2026-12-30 bug 1）。
	if axis_whitelist.is_valid() and unit.side == UnitState.Side.PLAYER \
			and unit.original_side() == UnitState.Side.PLAYER \
			and not bool(axis_whitelist.call(unit.unit_id)):
		return true
	return false


func current_id() -> int:
	if _order.is_empty():
		return -1
	return _order[0]


func current_unit() -> UnitState:
	return get_unit(current_id())


## 回合状态快照（打一半存档用）：大回合数 + 行动轴 + 等待标记 + 本回合已行动单位。
func to_snapshot() -> Dictionary:
	var recent: Array = []
	for unit: UnitState in _recent_units:
		recent.append(unit.unit_id)
	return {
		"round": _round,
		"order": _order.duplicate(),
		"round_axis": _round_axis.duplicate(),
		"pending_wait": _pending_wait,
		"recent_units": recent,
	}


## 回填回合状态。必须在 make_session（会 begin_round 重建行动轴/刷新 AP）之后调用，
## 否则刚恢复的轴和 AP 会被 begin_round 覆盖掉。
func restore_snapshot(data: Dictionary) -> void:
	_round = int(data.get("round", 0))
	_order.clear()
	for raw: Variant in (data.get("order", []) as Array):
		_order.append(int(raw))
	_round_axis.clear()
	for raw_axis: Variant in (data.get("round_axis", []) as Array):
		_round_axis.append(int(raw_axis))
	if _round_axis.is_empty():
		_round_axis = _order.duplicate()
	_pending_wait = bool(data.get("pending_wait", false))
	_recent_units.clear()
	for raw_id: Variant in (data.get("recent_units", []) as Array):
		var unit: UnitState = get_unit(int(raw_id))
		if unit != null:
			_recent_units.append(unit)


func is_round_over() -> bool:
	return _order.is_empty()


func log() -> Array[String]:
	return _log


func get_unit(unit_id: int) -> UnitState:
	for unit: UnitState in _units:
		if unit.unit_id == unit_id:
			return unit
	return null


func all_units() -> Array[UnitState]:
	return _units.duplicate()


## 能在行动轴上排队的单位：未死亡、未离场、未撤离、不是剧本待机 NPC（倒地者仍然占槽位）。
## is_gone() 覆盖「死亡」与「离场」两种：绕过 remove_unit 的路径也不该把离场单位排回轴上。
func _can_hold_turn_slot(unit: UnitState) -> bool:
	if unit.is_gone() or unit.is_retreating() or unit.is_scripted_idle():
		return false
	# 玩家不可操作（剧本 control_units 白名单外）的我方单位不占行动轴（用户 2026-12-31，全局统一）
	# 被玩家心控的敌人（original_side = ENEMY）不受白名单约束（用户 2026-12-30 bug 1）
	if unit.side == UnitState.Side.PLAYER and unit.original_side() == UnitState.Side.PLAYER \
			and axis_whitelist.is_valid() and not bool(axis_whitelist.call(unit.unit_id)):
		return false
	return true


## 白名单变更后把「已经不在白名单里的我方单位」从本大回合剩余行动轴里摘掉（当回合生效）。
## 当前正在行动的单位（_order[0]）不动：摘它会打断正在进行的回合。
## 返回被摘掉的 unit_id 列表（调用方/测试用）。
func prune_axis_excluded() -> Array[int]:
	var removed: Array[int] = []
	if not axis_whitelist.is_valid():
		return removed
	for index: int in range(_order.size() - 1, 0, -1):
		var unit_id: int = _order[index]
		var unit: UnitState = get_unit(unit_id)
		if unit == null or unit.side != UnitState.Side.PLAYER:
			continue
		if unit.original_side() != UnitState.Side.PLAYER:
			continue   # 被玩家心控的敌人不在白名单管理范围（bug 1）
		if bool(axis_whitelist.call(unit_id)):
			continue
		_order.remove_at(index)
		removed.append(unit_id)
	for index2: int in range(_round_axis.size() - 1, -1, -1):
		var axis_id: int = _round_axis[index2]
		if removed.has(axis_id):
			_round_axis.remove_at(index2)
	return removed


# ---------------------------------------------------------------- 大回合

## 开始一个新大回合：重建行动轴 + 刷新全场 AP。
func note_turn_ended(unit: UnitState) -> void:
	if unit != null:
		_recent_units.append(unit)


func recent_units() -> Array[UnitState]:
	return _recent_units.duplicate()


func is_pending_wait() -> bool:
	return _pending_wait


func begin_round() -> void:
	_round += 1
	_recent_units.clear()
	_order.clear()

	var entries: Array = []
	for unit: UnitState in _units:
		if not _can_hold_turn_slot(unit):
			continue
		var motive: float = unit.attributes.get_final(AttributeSet.MOTIVE)
		# 脚底抹油：本大回合必定最先行动（排在所有正常动机之前；同为触发者仍按 MOTIVE 排）
		if unit.is_slip_ready():
			motive += 1000000.0
		entries.append(TurnOrder.make_entry(
			unit.unit_id,
			motive,
			unit.side == UnitState.Side.PLAYER,
			unit
		))
	TurnOrder.sort_entries(entries)
	for entry: Dictionary in entries:
		_order.append(int(entry[TurnOrder.FIELD_UNIT_ID]))
	_round_axis = _order.duplicate()
	# 脚底抹油：ready → active（本回合 SPEED+5 由 TurnStartAction 挂上、TurnEndAction 收掉）
	for unit: UnitState in _units:
		if unit.is_slip_ready():
			unit.consume_slip_ready()

	# 技能冷却在每个大回合开始时 -1（每个单位每回合行动一次，与 AP 刷新同口径）
	for unit: UnitState in _units:
		unit.tick_skill_cds()

	# AP 在每个大回合开始时刷新一次（等待不刷 AP，否则等待会变成白赚 AP）
	for unit: UnitState in _units:
		if unit.is_active() and not unit.is_scripted_idle():
			unit.set_ap(_balance.ap_max)
		else:
			unit.set_ap(0)

	_log.append("round %d start, axis=%s" % [_round, str(_order)])


# ---------------------------------------------------------------- 单位回合
#
# 注意：本类**不再**负责 Hediff 结算、倒地倒计时、WILL 撤退判定。
# 这些是「回合开始时发生的规则」，已经搬进 TurnStartAction，
# 这样它们会自动获得 TURN_START 插入点，反应模块才能挂上去。
# 本类只剩「当前该谁」这一个纯查询。

## 跳过已死亡/已撤离的单位，返回当前该行动的单位 ID（-1 表示本大回合已无人可行动）。
func resolve_current() -> int:
	while not _order.is_empty():
		var unit: UnitState = current_unit()
		if unit == null or unit.is_dead() or unit.is_retreating():
			_order.pop_front()
			continue
		# 白名单外的我方单位（本回合中途被摘掉白名单）：跳过它，不占行动轴
		if _is_whitelist_excluded(unit):
			_order.pop_front()
			_round_axis.erase(unit.unit_id)
			continue
		return unit.unit_id
	return -1


## 结束当前单位的回合：清空其 AP 并移出行动轴（若已预约等待则挪到轴末）。
func end_turn() -> void:
	if _order.is_empty():
		return

	if _pending_wait:
		_pending_wait = false
		var waiting_unit: UnitState = current_unit()
		if waiting_unit != null:
			waiting_unit.end_slip_turn()
		var waiting_id: int = _order.pop_front()
		_order.append(waiting_id)
		_log.append("u%d waited, axis=%s" % [waiting_id, str(_order)])
		return

	var unit: UnitState = current_unit()
	if unit != null:
		unit.set_ap(0)
		unit.end_slip_turn()
		# 注意：这里**不清** on_overwatch。
		# 监视必须跨过自己的回合、一直保持到敌人回合结束；
		# 它的清除时机是「自己下一次回合开始」或「触发开火」。
	_order.pop_front()
	_log.append("round %d turn end, axis=%s" % [_round, str(_order)])


## 「放弃剩余 AP」技能：等价于直接结束回合。
func forfeit_turn() -> void:
	end_turn()


## 「等待」技能：不花 AP，把自己挪到本大回合行动轴的最末端。
## 注意：挪动延迟到 end_turn() 执行——这样「等待」和「结束回合」只需一条出口，
## 不会出现「已经挪过一次、end_turn 又弹一次」的错位。
## 已经是最后一个行动者时没有意义，返回 false 且不改变状态。
func wait() -> bool:
	if _order.size() <= 1:
		return false
	var unit: UnitState = current_unit()
	if unit == null:
		return false
	_pending_wait = true
	_log.append("u%d chooses wait" % unit.unit_id)
	return true


# ---------------------------------------------------------------- 入场 / 退场

## 中途入场（召唤物 / 增援）：本大回合 AP = 0 且不进行动轴，下一个大回合才参与。
func add_unit_late(unit: UnitState) -> void:
	_units.append(unit)
	unit.set_ap(0)
	_log.append("u%d joins late (AP=0, next round)" % unit.unit_id)


## 单位彻底离场（死亡 / 撤离 / 剧本撤场 / 跳过波次撤场）。
## 必须同时从**单位表**移除：行动轴每个大回合都会从单位表重建，
## 只从轴里删掉的话，下一个回合它就会「复活」回轴上
## （用户 2026-12-05 报障：跳过第一波后，第二波的行动轴又出现 12 个敌人头像）。
func remove_unit(unit_id: int) -> void:
	_remove_from_axis(unit_id)
	for index: int in range(_units.size() - 1, -1, -1):
		if _units[index].unit_id == unit_id:
			_units[index].end_slip_turn()
			_units.remove_at(index)


func _remove_from_axis(unit_id: int) -> void:
	_order.erase(unit_id)


# ---------------------------------------------------------------- 全灭判定

## 敌方全灭 -> 胜利。
func is_victory() -> bool:
	for unit: UnitState in _units:
		if unit.side == UnitState.Side.ENEMY and not unit.is_gone():
			return false
	return true


## 我方全员无法行动（倒地 / 撤离 / 死亡）-> 立刻战败（P0-B 已确认）。
func is_defeat() -> bool:
	for unit: UnitState in _units:
		if unit.side == UnitState.Side.PLAYER and unit.is_active():
			return false
	return true
