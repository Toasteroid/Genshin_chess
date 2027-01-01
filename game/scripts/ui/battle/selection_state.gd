class_name SelectionState
extends RefCounted
## 表现层：玩家当前选中了什么（UI-03）。
##
## 纯值对象 —— 只记「选中了谁 / 处于哪种模式 / 悬停在哪一格」：
##   · **不读棋盘、不算可达性、不判断某格有没有单位**；
##   · 那些由调用方（场景 + BoardInteraction + BattlePathfinder）先判定，
##     再把结论交给这里（`pick_*` 的入参是**已经算好的一击**，不是坐标或 id）。
##
## 四条转移（TASKS_BATTLE §4 / UI-03）：
##   点我方单位 → UNIT
##   点敌人     → ATTACK_TARGET（仅当已有 UNIT）
##   点可达空地 → MOVE_TARGET（仅当已有 UNIT；可达性由调用方判断）
##   点其他/取消 → NONE


enum Mode { NONE, UNIT, ATTACK_TARGET, MOVE_TARGET, HEAL_TARGET, SKILL_TARGET, SKILL_DIRECTION, SKILL_ENDPOINT, SKILL_LANDING, GEAR_TARGET }

var mode: int = Mode.NONE
## 当前被操作的我方单位；NONE 时为 -1
var selected_unit_id: int = -1
## ATTACK_TARGET 时的目标单位；其余模式为 -1
var target_unit_id: int = -1
## 鼠标悬停格（仅记录，不做判定）
var hover_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
## HEAL_TARGET 时正在施放的**装备授予技能** id（点目标后用它去构造 HealAction）
var pending_skill_id: StringName = &""
## 下一次开火用哪把武器："main" / "secondary"（Shift+点击）。只是选择状态，不读武器数据。
var weapon_slot: String = "main"
## SKILL_TARGET：正在为哪个角色技能选目标 + 技能射程（格；<0 = 不限）+ 多目标上限/已选
var pending_skill_range: int = -1
var pending_skill_max_targets: int = 1
var pending_targets: Array[int] = []
## 枭首这类「点尸体格」的技能：SKILL_TARGET 也接受尸体格
var pending_skill_allow_corpse: bool = false
## 抱起这类「点倒地友方」的技能：SKILL_TARGET 接受倒地友方（不是敌人）
var pending_skill_allow_downed: bool = false
## 竖中指这类「敌我均可（不含自己）」的技能：SKILL_TARGET 接受友军
var pending_skill_allow_ally: bool = false
## 撬棍打击这类「只认正交相邻格」的技能：SKILL_TARGET 要求曼哈顿距离 1
var pending_skill_orthogonal: bool = false
## 竖中指这类「射程 = 副武器射程」的技能：SKILL_TARGET 用欧氏格数（向下取整）判距离
var pending_skill_euclidean: bool = false
## 翔坠等待落点：以半径（圆与格相交）决定绿色虚线候选格
var pending_skill_radius: float = 0.0
## 需要视线的远程目标技能（如明媚的春光）：绿色虚线候选与点击都过滤无视线目标
var pending_skill_requires_los: bool = false
## 可破坏道具选格技能（第六章【狂野打击】）：SKILL_TARGET 允许点击射程内的靶子/高价值物品格
var pending_skill_allow_prop: bool = false


# ---------------------------------------------------------------- 静态判定

## 能否被「选中来操作」：我方 且 能行动。
## 倒地 / 死亡 / 已撤离都不可选中（R-15 / R-16）。
static func can_select(unit: UnitState) -> bool:
	return unit != null and unit.side == UnitState.Side.PLAYER and unit.is_active()


## 能否被「选为攻击目标」：敌方 且 可被瞄准。
##
## 注意 `is_active()` 与 `can_be_targeted()` **目前恰好同值，但语义不同**：
## 前者问「能不能行动」，后者问「能不能挨打」。将来出现「蹲伏 / 掩体导致
## 不可选中」这类规则时两者会分叉 —— 所以这里坚持用 can_be_targeted()，不要合并。
## 能否被「选为治疗目标」：**同阵营** 且 能行动（含自己）。敌人永远不行。
static func can_heal(unit: UnitState, healer_side: int) -> bool:
	return unit != null and unit.side == healer_side and unit.is_active()


static func can_attack(unit: UnitState) -> bool:
	return unit != null and unit.side != UnitState.Side.PLAYER and unit.can_be_targeted()


## 能否被「选为抱起目标」：**同阵营** 且 **倒地**（活着的人不用救，死人不该抱）。
## 抱起规则本体在 core/carry_action.gd，这里只回答"这个单位是不是个合法候选"。
static func can_carry_target(unit: UnitState, carrier_side: int) -> bool:
	return unit != null and unit.side == carrier_side and unit.is_downed() and not unit.is_carried()


# ---------------------------------------------------------------- 状态转移

## 点我方单位：可选中就选中，否则（他人单位 / 倒地 / 死亡 / 空）清空。
func pick_unit(unit: UnitState) -> bool:
	if not can_select(unit):
		clear()
		return false
	selected_unit_id = unit.unit_id
	target_unit_id = -1
	mode = Mode.UNIT
	return true


## 点敌人：只有已经选中我方单位时才进入 ATTACK_TARGET，否则清空。
func pick_enemy(unit: UnitState) -> bool:
	if mode != Mode.UNIT or not can_attack(unit):
		clear()
		return false
	target_unit_id = unit.unit_id
	mode = Mode.ATTACK_TARGET
	return true


## 点可达空地：只有已经选中我方单位时才转到 MOVE_TARGET。
## **可达性必须由调用方先判断**（BattlePathfinder），本类不查棋盘。
func pick_reachable_cell(cell: Vector2i) -> bool:
	if mode != Mode.UNIT:
		clear()
		return false
	hover_cell = cell
	target_unit_id = -1
	mode = Mode.MOVE_TARGET
	return true


## 进入「选择治疗目标」：治疗者锁定、等玩家点一个友方（含自己）。
## 可行性（次数 / AP / 有没有人需要治疗）由调用方先判，本类只记状态。
func begin_heal_target(healer_unit_id: int, skill_id: StringName) -> void:
	selected_unit_id = healer_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	mode = Mode.HEAL_TARGET


## 进入「为角色技能选方向」：点正上/下/左/右相邻格决定方向。
func begin_skill_direction(caster_unit_id: int, skill_id: StringName, range_tiles: int = 1) -> void:
	selected_unit_id = caster_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	pending_skill_range = maxi(1, range_tiles)
	pending_skill_requires_los = false
	pending_skill_allow_prop = false
	mode = Mode.SKILL_DIRECTION


## 进入「为角色技能选目标」：只记状态；射程/合法性由 ClickRouter + 意图层判断。
func begin_skill_target(
	caster_unit_id: int, skill_id: StringName, range_tiles: int = -1,
	max_targets: int = 1, allow_corpse: bool = false, allow_downed: bool = false,
	allow_ally: bool = false, orthogonal: bool = false, euclidean: bool = false,
	requires_los: bool = false, allow_prop: bool = false
) -> void:
	selected_unit_id = caster_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	pending_skill_range = range_tiles
	pending_skill_max_targets = maxi(1, max_targets)
	pending_targets.clear()
	pending_skill_allow_corpse = allow_corpse
	pending_skill_allow_downed = allow_downed
	pending_skill_allow_ally = allow_ally
	pending_skill_orthogonal = orthogonal
	pending_skill_euclidean = euclidean
	pending_skill_requires_los = requires_los
	pending_skill_allow_prop = allow_prop
	mode = Mode.SKILL_TARGET


## 进入「为角色技能选终点」：点一个格子作为终点（大风车这类直线移动技能）。
func begin_skill_endpoint(caster_unit_id: int, skill_id: StringName, range_tiles: int = 5) -> void:
	selected_unit_id = caster_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	pending_skill_range = maxi(1, range_tiles)
	pending_targets.clear()
	pending_skill_allow_corpse = false
	pending_skill_allow_downed = false
	pending_skill_allow_ally = false
	pending_skill_orthogonal = false
	pending_skill_euclidean = false
	pending_skill_requires_los = false
	pending_skill_allow_prop = false
	mode = Mode.SKILL_ENDPOINT


## 进入「装备授予的投掷小道具选落点」：射程（欧氏半径）由装备 grants 数据给出；
## 落点合法性由 ThrowItemAction 统一判定（候选高亮与动作同源）。
func begin_gear_target(caster_unit_id: int, skill_id: StringName, range_tiles: float = 8.0) -> void:
	selected_unit_id = caster_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	pending_skill_range = -1
	pending_skill_max_targets = 1
	pending_targets.clear()
	pending_skill_allow_corpse = false
	pending_skill_allow_downed = false
	pending_skill_allow_ally = false
	pending_skill_orthogonal = false
	pending_skill_euclidean = false
	pending_skill_requires_los = false
	pending_skill_allow_prop = false
	pending_skill_radius = maxf(0.0, range_tiles)
	mode = Mode.GEAR_TARGET


## 进入「翔坠落点选择」：必须选格，不可取消（右键/Esc 被拒绝）
func begin_skill_landing(caster_unit_id: int, skill_id: StringName, radius: float) -> void:
	selected_unit_id = caster_unit_id
	target_unit_id = -1
	pending_skill_id = skill_id
	pending_skill_range = -1
	pending_skill_radius = maxf(0.0, radius)
	pending_targets.clear()
	pending_skill_allow_corpse = false
	pending_skill_allow_downed = false
	pending_skill_allow_ally = false
	pending_skill_orthogonal = false
	pending_skill_euclidean = false
	pending_skill_requires_los = false
	pending_skill_allow_prop = false
	mode = Mode.SKILL_LANDING


## 多目标技能：点一个敌人加入/移出选择（上限 max_targets）；返回当前已选数量。
func toggle_skill_target(unit_id: int) -> int:
	if pending_targets.has(unit_id):
		pending_targets.erase(unit_id)
	elif pending_targets.size() < pending_skill_max_targets:
		pending_targets.append(unit_id)
	return pending_targets.size()


## 点空处 / 不可达格 / 按 Esc 取消：回到 NONE。
## 刻意**不动** `hover_cell` —— 它记的是鼠标位置，与「选中了谁」无关（高亮还要用）。
func clear() -> void:
	mode = Mode.NONE
	selected_unit_id = -1
	target_unit_id = -1
	pending_skill_id = &""
	pending_skill_range = -1
	pending_skill_max_targets = 1
	pending_targets.clear()
	pending_skill_allow_corpse = false
	pending_skill_allow_downed = false
	pending_skill_allow_ally = false
	pending_skill_orthogonal = false
	pending_skill_euclidean = false
	pending_skill_requires_los = false
	pending_skill_allow_prop = false
	pending_skill_radius = 0.0
	weapon_slot = "main"


## 切换开火武器槽（"main" / "secondary"）。合法性（有没有副武器）由意图层判断。
func set_weapon_slot(slot: String) -> void:
	weapon_slot = "secondary" if slot == "secondary" else "main"


func is_secondary() -> bool:
	return weapon_slot == "secondary"


## 悬停格只做记录（高亮用），不参与判定。
func set_hover(cell: Vector2i) -> void:
	hover_cell = cell


# ---------------------------------------------------------------- 查询

func is_empty() -> bool:
	return mode == Mode.NONE


## 模式名，供日志与断言使用（不要用裸 enum 数字写日志）。
func mode_name() -> String:
	match mode:
		Mode.NONE:
			return "NONE"
		Mode.UNIT:
			return "UNIT"
		Mode.ATTACK_TARGET:
			return "ATTACK_TARGET"
		Mode.MOVE_TARGET:
			return "MOVE_TARGET"
		Mode.HEAL_TARGET:
			return "HEAL_TARGET"
		Mode.SKILL_TARGET:
			return "SKILL_TARGET"
		Mode.SKILL_DIRECTION:
			return "SKILL_DIRECTION"
		Mode.SKILL_ENDPOINT:
			return "SKILL_ENDPOINT"
		Mode.SKILL_LANDING:
			return "SKILL_LANDING"
		Mode.GEAR_TARGET:
			return "GEAR_TARGET"
	return "UNKNOWN(%d)" % mode
