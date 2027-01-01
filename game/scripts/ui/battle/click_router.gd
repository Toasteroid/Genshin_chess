class_name ClickRouter
extends RefCounted
## 表现层：把「点在了哪一格」翻译成「该做什么」（UI-04b）。
##
## 纯判定 —— **不修改任何状态**，只返回一个结果对象，由场景去执行。
## 这样鼠标语义可以在 headless 下断言，不必模拟输入事件。
##
## 判定优先级：
##   格里是我方可操作单位                     → SELECT_UNIT
##   格里是敌人 且 已选中我方单位             → TARGET_ENEMY（选定并显示预判）
##   **格里是敌人 且 它已经是被锁定的目标**   → CONFIRM_TARGET（再点一次 = 确认开火）
##   空格 且 已选中我方单位 且 可达           → MOVE_TO
##   其余（越界 / 倒地者 / 没选中时的敌人 / 不可达空格）→ CLEAR
##
## 坑（2026-11-21 用户报「点第二次没反应」）：**PICK 曾经只允许从 UNIT 模式点敌人**，
## 于是第二次点击（此时模式已是 ATTACK_TARGET）落到 CLEAR —— 等于把选中清掉，什么都没发生。
## 「再点一次确认」必须是一个显式语义，不能靠 CLEAR 兜底。


enum Pick { CLEAR, SELECT_UNIT, TARGET_ENEMY, MOVE_TO, CONFIRM_TARGET, HEAL_TARGET, HEAL_INVALID, INTERACT, SKILL_TARGET, SKILL_DIRECTION, SKILL_ENDPOINT, SKILL_LANDING, GEAR_TARGET }

const TargetingClass = preload("res://scripts/systems/combat/targeting.gd")
## 治疗选择模式下点敌人 / 点倒地者 -> HEAL_INVALID（由场景给出「不能治疗敌人」的明确提示）


## 判定结果（值对象，便于断言）。
class Result extends RefCounted:
	var pick: int = Pick.CLEAR
	var cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var unit_id: int = -1
	## INTERACT 时由调用方注入的查询给出（"target" 等）；路由本身不认识具体玩法
	var interactable: String = ""


## `interactable_at`：把「这格有什么可交互的东西」交给调用方（BattleIntents）注入，
## 路由只做通用判定，不认识靶子/机关/门等具体玩法（AGENTS §8.6：不为新玩法改路由内部）。
static func decide(
	cell: Vector2i,
	grid: GridState,
	scenario: BattleScenario,
	selection: SelectionState,
	move_range: MoveRange,
	interactable_at: Callable = Callable(),
	corpses: CorpseField = null
) -> Result:
	var result: Result = Result.new()
	result.cell = cell
	if grid == null or not grid.is_inside(cell):
		return result

	# 角色技能选终点（大风车）：格子合法性由技能动作层判定（这里只把点击转交）
	if selection != null and selection.mode == SelectionState.Mode.SKILL_ENDPOINT:
		result.pick = Pick.SKILL_ENDPOINT
		return result

	# 翔坠选落点：所有格内点击都转交落点处理（由动作层校验/拒绝并给出 HUD 文案）
	if selection != null and selection.mode == SelectionState.Mode.SKILL_LANDING:
		result.pick = Pick.SKILL_LANDING
		return result

	# 投掷小道具选落点：所有格内点击都转交意图层处理（由 ThrowItemAction 校验/拒绝并给出 HUD 文案）
	if selection != null and selection.mode == SelectionState.Mode.GEAR_TARGET:
		result.pick = Pick.GEAR_TARGET
		return result

	# 角色技能选方向（地形战术）：只认正上/下/左/右相邻格
	if selection != null and selection.mode == SelectionState.Mode.SKILL_DIRECTION:
		var caster_cell_dir: Vector2i = grid.get_cell_of(selection.selected_unit_id)
		var delta: Vector2i = cell - caster_cell_dir
		var reach: int = maxi(1, selection.pending_skill_range)
		# 只认正上/下/左/右，长度 1..reach；选远处格子仍然表示同一条方向。
		if (delta.x == 0 or delta.y == 0) and (absi(delta.x) + absi(delta.y)) >= 1 				and (absi(delta.x) + absi(delta.y)) <= reach:
			result.pick = Pick.SKILL_DIRECTION
		return result

	# 角色技能选目标：只认「敌方 + 在射程内」，其余一律取消（Esc/空地也走 CLEAR）
	if selection != null and selection.mode == SelectionState.Mode.SKILL_TARGET:
		var caster_id: int = selection.selected_unit_id
		var caster_cell: Vector2i = grid.get_cell_of(caster_id)
		var occupant_skill: int = grid.get_occupant(cell)
		var target_unit: UnitState = scenario.unit_by_id(occupant_skill) if scenario != null else null
		# 可破坏道具选格（第六章【狂野打击】）：允许点射程内的靶子/高价值物品格（无目标单位，unit_id=-1）
		if selection.pending_skill_allow_prop:
			if scenario != null and scenario.targets != null and scenario.targets.has(cell):
				var prop_reach: int = selection.pending_skill_range
				if prop_reach < 0 or _chebyshev(caster_cell, cell) <= prop_reach:
					result.pick = Pick.SKILL_TARGET
					result.unit_id = -1
			return result
		# 抱起：目标不是敌人，而是**正上/下/左/右 range 格内倒地的同阵营单位**。
		# 这一支必须在 can_attack 之前判，否则倒地友方会被当成"不可选"直接清空。
		if selection.pending_skill_allow_downed:
			var caster_unit: UnitState = scenario.unit_by_id(caster_id) if scenario != null else null
			var caster_side: int = caster_unit.side if caster_unit != null else UnitState.Side.PLAYER
			if SelectionState.can_carry_target(target_unit, caster_side) 					and _orth_reach(caster_cell, cell, selection.pending_skill_range):
				result.pick = Pick.SKILL_TARGET
				result.unit_id = target_unit.unit_id
			return result
		# 竖中指：敌我均可（不含自己）；敌人必须可被攻击；射程用欧氏格数
		if selection.pending_skill_allow_ally:
			if target_unit == null or not target_unit.is_active() or target_unit.unit_id == caster_id:
				return result
			var allow_caster: UnitState = scenario.unit_by_id(caster_id) if scenario != null else null
			var same_side: bool = allow_caster != null and target_unit.side == allow_caster.side
			if not same_side and not SelectionState.can_attack(target_unit):
				return result
			var allow_reach: int = selection.pending_skill_range
			if allow_reach >= 0 and BoardMetrics.euclidean_tiles(caster_cell, cell) > allow_reach:
				return result
			result.pick = Pick.SKILL_TARGET
			result.unit_id = target_unit.unit_id
			return result
		if target_unit == null or not SelectionState.can_attack(target_unit):
			# 枭首：尸体格（只认敌方尸体，不认空格/我方单位）
			if corpses != null and corpses.has(cell) and selection.pending_skill_allow_corpse:
				if reach_from(caster_cell, cell, selection.pending_skill_range):
					result.pick = Pick.SKILL_TARGET
					result.unit_id = -1
			return result
		if selection.pending_skill_orthogonal and not _orth_reach(caster_cell, cell, 1):
			return result
		var reach: int = selection.pending_skill_range
		if reach >= 0:
			if selection.pending_skill_euclidean:
				if BoardMetrics.euclidean_tiles(caster_cell, cell) > reach:
					return result
			elif _chebyshev(caster_cell, cell) > reach:
				return result
		if selection.pending_skill_requires_los \
				and not TargetingClass.can_be_targeted(caster_cell, cell, Callable(grid, "cell_kind_at")):
			return result
		result.pick = Pick.SKILL_TARGET
		result.unit_id = target_unit.unit_id
		return result

	# 可交互物（靶子等）：只在非技能选择模式下优先；技能选择模式先走上面的分支
	if interactable_at.is_valid():
		var kind: String = str(interactable_at.call(cell))
		if not kind.is_empty():
			result.pick = Pick.INTERACT
			result.interactable = kind
			return result

	var occupant_id: int = grid.get_occupant(cell)

	# 治疗选择模式优先级最高：此时点谁就是在挑治疗目标，不是重新选中/开火
	if selection != null and selection.mode == SelectionState.Mode.HEAL_TARGET:
		if occupant_id < 0:
			return result   # 点空地 = 取消（CLEAR）
		var healer: UnitState = scenario.unit_by_id(selection.selected_unit_id) if scenario != null else null
		var healer_side: int = healer.side if healer != null else UnitState.Side.PLAYER
		var heal_target: UnitState = scenario.unit_by_id(occupant_id) if scenario != null else null
		result.unit_id = occupant_id
		if SelectionState.can_heal(heal_target, healer_side):
			result.pick = Pick.HEAL_TARGET
		else:
			result.pick = Pick.HEAL_INVALID
		return result

	if occupant_id >= 0:
		var unit: UnitState = scenario.unit_by_id(occupant_id) if scenario != null else null
		if SelectionState.can_select(unit):
			result.pick = Pick.SELECT_UNIT
			result.unit_id = unit.unit_id
			return result
		if selection != null and SelectionState.can_attack(unit):
			# 已经锁着这个目标 -> 再点一次是「确认开火」（UI-06 的临时交互）
			if selection.mode == SelectionState.Mode.ATTACK_TARGET \
					and selection.target_unit_id == unit.unit_id:
				result.pick = Pick.CONFIRM_TARGET
				result.unit_id = unit.unit_id
				return result
			# 已选中我方单位时点敌人 -> 选定目标（含「换一个目标」）
			if selection.mode == SelectionState.Mode.UNIT \
					or selection.mode == SelectionState.Mode.ATTACK_TARGET:
				result.pick = Pick.TARGET_ENEMY
				result.unit_id = unit.unit_id
				return result
		return result

	# 点可达空格 = 走这里。**锁着敌人（ATTACK_TARGET）时也算**：以前这里只认 UNIT，
	# 于是「锁定敌人后点黄色可达格」被判成 CLEAR —— 玩家看到的就是「点上去没反应」
	# （用户 2026-12-06 报障：标黄的格子点不动）。移动意图本来就该覆盖锁敌意图。
	if selection != null \
			and (selection.mode == SelectionState.Mode.UNIT \
				or selection.mode == SelectionState.Mode.ATTACK_TARGET) \
			and move_range != null and move_range.is_reachable(cell):
		result.pick = Pick.MOVE_TO
	return result


## 便于日志的可读名（不要用裸 enum 数字打日志）。
static func pick_name(pick: int) -> String:
	match pick:
		Pick.CLEAR:
			return "CLEAR"
		Pick.SELECT_UNIT:
			return "SELECT_UNIT"
		Pick.TARGET_ENEMY:
			return "TARGET_ENEMY"
		Pick.MOVE_TO:
			return "MOVE_TO"
		Pick.CONFIRM_TARGET:
			return "CONFIRM_TARGET"
		Pick.HEAL_TARGET:
			return "HEAL_TARGET"
		Pick.HEAL_INVALID:
			return "HEAL_INVALID"
		Pick.SKILL_TARGET:
			return "SKILL_TARGET"
		Pick.SKILL_DIRECTION:
			return "SKILL_DIRECTION"
		Pick.SKILL_ENDPOINT:
			return "SKILL_ENDPOINT"
		Pick.SKILL_LANDING:
			return "SKILL_LANDING"
		Pick.GEAR_TARGET:
			return "GEAR_TARGET"
	return "UNKNOWN(%d)" % pick


static func reach_from(caster_cell: Vector2i, cell: Vector2i, reach: int) -> bool:
	return reach < 0 or _chebyshev(caster_cell, cell) <= reach


## 正交射程（抱起：「正上/下/左/右 N 格」，斜角不算）
static func _orth_reach(caster_cell: Vector2i, cell: Vector2i, reach: int) -> bool:
	if caster_cell.x < 0 or cell.x < 0:
		return false
	if caster_cell.x != cell.x and caster_cell.y != cell.y:
		return false
	return absi(caster_cell.x - cell.x) + absi(caster_cell.y - cell.y) <= maxi(1, reach)


## 切比雪夫距离（技能射程判定用）
static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

