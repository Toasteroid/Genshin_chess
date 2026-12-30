class_name UnitState
extends RefCounted
## 逻辑层：单个单位的可变状态唯一所有者（HP / AP / WILL / 护盾 / Hediff / 倒地 / 撤离）。
##
## 职责边界（AGENTS.md §8.3）：
##   本类拥有上述全部状态并提供修改入口；其他脚本只读。
##   棋盘位置属于 GridState，不在本类。
##
## 关键规则（均已确认）：
##   P0-2  HP 上限被削到低于当前 HP 时，当前 HP 同步压到上限。
##   P0-3  Hediff 在拥有者回合开始：① 结算效果 → ② duration-1 → ③ 归零则移除。
##   B5    叠满层后重复施加只刷新持续时间。
##   敌人 HP 归零立刻死亡；我方 HP 归零进入倒地（无敌，4~8 回合后死亡）。
##   倒地期间完全无敌：不接受任何伤害。


enum Side { PLAYER, ENEMY }


## 手持武器槽位（2026-12-27 用户确认）：默认主武器；"最近一次开火实际使用的武器" 更新它。
const HELD_SLOT_MAIN: String = "main"
const HELD_SLOT_SIDE: String = "side"


const UnitConfigReaderClass = preload("res://scripts/systems/assembly/unit_config_reader.gd")


## 一次受伤结算的结果。用具名字段而不是裸 Dictionary（AGENTS.md §8.2）。
class DamageOutcome extends RefCounted:
	var shield_damage: float = 0.0
	var hp_damage: int = 0
	var shield_after: float = 0.0
	var hp_after: int = 0
	var became_downed: bool = false
	var died: bool = false
	## 本次伤害被「免伤 + 瞬移」（翔闪）完全规避
	var avoided: bool = false


var unit_id: int = -1
var side: int = Side.PLAYER
var attributes: AttributeSet = AttributeSet.new()

var _hp: int = 1
var _ap: int = 0
## 本回合开始时发的 AP（只读查询用；守卫：spend_ap 不会改它）
var _ap_max: int = 0
var _will: float = 0.0
var _shield: float = 0.0
var _shield_skill_caps: Array[float] = []
var _hediffs: Array[HediffInstance] = []

var _is_downed: bool = false
var _downed_turns_left: int = 0
var _is_retreating: bool = false
var _is_dead: bool = false
## 剧本/演出把单位撤下场（不是战死：不计入击杀，也不触发死亡事件）
var _left_battle: bool = false
## 角色技能冷却：skill_id -> 剩余回合（每个大回合开始 -1）
var _skill_cd: Dictionary = {}
## 心控：被谁控制（-1 = 未控制）。被控期间 side 变为 PLAYER、由玩家操作。
var _controlled_by: int = -1
## 控制方阵营（Side.PLAYER / Side.ENEMY）与剩余控制回合数（0 = 无限持续）
var _control_controller_side: int = Side.PLAYER
var _control_turns_left: int = 0
## 【一心三用】一次普通射击同时打的目标数（1 = 普通单位；数据面：被动技能 JSON 的 targets）
var _multi_shot_targets: int = 1
## 【指挥】等「在场光环」：本单元自己发出的光环 Hediff id（被动 effect=aura 写进来；空 = 不发）
var _aura_hediff_id: String = ""
## 由 AuraField 挂在本单元身上的光环 Hediff id（光环源消失时按这份名单摘掉）
var _aura_hediff_ids: Array[String] = []
## 被控前的原阵营（解除控制时还原；-1 = 未被控）
var _side_before_control: int = -1
## 自己控制的单位 id 列表（沃雅妮莎的加冕/与海为敌用）
var _controlled_ids: Array[int] = []
## 加冕易伤 Hediff 定义（由 ControlAction 注入，回合开始重算层数用）
var _crown_definition: HediffDefinition = null
## 单位位阶（Normal / Elite / Inscribed / BOSS）；心控只对 Normal/Elite 生效
var rank: String = "Normal"
## 元素（cryo/anemo/hydro/pyro/electro/geo…），冬之凯风/元素协同用
var element: String = ""
## 来自单位配置 id（重试时判断是否已入场，避免重复 spawn）
var config_id: String = ""
## 阵亡表现（数据面）："corpse"（默认：压暗躯体 + 叉）| "stand"（不显示尸体：小人保持站立姿态，
## 由剧本接管走位/消失 —— 用户 2026-12-30 第 2 轮 bug 9：元帅被击杀后不应显示尸体）。
var _death_visual: String = "corpse"
## BOSS 专属血条 UI 样式 id（单位配置 boss_bar_style；表现层 BossHealthBars 读，逻辑层不依赖）。
var _boss_bar_style: String = ""
## BOSS 固定行动循环（模块清单 §3.12，用户已敲定）：按回合序号取动作的技能 id 表（空 = 不做循环，走自由 AI）。
## 数据来自 unit JSON 的 `action_cycle` 数组；**只读**（AI 的固定循环策略按 action_cycle_cursor % size 取表项）。
var action_cycle: Array[String] = []
## 固定行动循环游标：自己**成功施放**了几次循环技能（从 0 开始，每个循环技能 +1）。
## 用户 2026-12-30 第 2 轮 bug 8：旧代码用 (session.round_number()-1)%size —— 全局大回合序号错位
## （BOSS 晚入场/上一波拖了几回合时，第一回合放成别的技能、翔风剑被推到第 2 回合）。
var action_cycle_cursor: int = 0


## 阵亡表现："stand" = 死亡时不画尸体（UnitView 画站立小人；剧本走位接管）。
func death_visual() -> String:
	return _death_visual


## 该 BOSS 专属血条/数字 UI 的样式 id（单位配置 boss_bar_style；空 = 默认位阶条）。
func boss_bar_style() -> String:
	return _boss_bar_style


## 配置里的阵营名（"PLAYER" / "ENEMY"）→ Side 枚举；未知返回 -1（调用方负责报错，禁止静默降级）。
static func side_from_name(name: String) -> int:
	match name.strip_edges().to_upper():
		"PLAYER": return Side.PLAYER
		"ENEMY": return Side.ENEMY
	return -1


## 固定循环：一手循环技能成功施放后游标 +1（AiDriver.submit_one 唯一调用点）。
func advance_action_cycle() -> void:
	action_cycle_cursor += 1
## 被动技能标记（wings/control_immune/retaliate/bloodline/winter_wind…）
var _passives: Array[String] = []
## 免疫的 Hediff 族（vol5 生化兵【滤毒罐】：免疫「中毒」族伤害）—— 族名 = HediffDefinition.family_key()（名字里「·」前那段）
var _immune_families: Array[String] = []
## 飞行状态：shots = 剩余可开火次数（-1 = 整场；<=0 落地）
var _flying: bool = false
var _flying_shots: int = -1
## 剧本待机（引导 NPC）：在场、可被交互，但不占回合槽位（教学期间沃雅妮莎不抢回合）
var _scripted_idle: bool = false
var _on_overwatch: bool = false
## 抱人关系（唯一所有者 = 本类）：抱着谁 / 被谁抱着 / 被抱起前站的那格（保底归位用）
var _carry: UnitCarryState = UnitCarryState.new()
## 幸存者死亡倒计时（剩余大回合数；-1 = 不是幸存者）。数据来自关卡 units 条目的 dying_in，
## 按**大回合**递减（幸存者不排行动轴，用不了"自己的回合"那套）。
var _survivor: UnitSurvivorState = UnitSurvivorState.new()
## 延迟区域轰炸的待落弹状态（列表，见 add_area_strike / area_strikes）：
##   {center: Vector2i, cells: Array[Vector2i], damage: int, label: String}
## 拥有者 = 施法者自己；它的下一个自己回合开始前由 AreaStrikeAction 结算并清除；
## 死亡/撤退/离场/倒地时立即清除（预警一起消失）。
var _pending_strikes: UnitPendingStrikes = UnitPendingStrikes.new()
## 延迟单体攻击（安妮西娅【翔坠】）：
##   {radius: float, damage: int, label: String}
## 拥有者 = 施法者自己；下一个自己回合开始时由玩家选择落点，SlamStrikeAction 结算并清除。
## 嘲讽标记（马克西姆【竖中指】）：{source_id: int, label: String}
## 拥有者 = 被嘲讽者；自己的下一个回合开始前由 TauntMoveAction 强制移动到 source 周围并清除。
var _taunt: Dictionary = {}
## 「下 1 次攻击总闪避率 +N」：由竖中指成功授予；下一次成为单位攻击目标时消耗（无论命中/闪避）。
var _evasion_next_attack_bonus: float = 0.0
var _imbalance_loss_per_tile: int = 0
## 常驻「最终闪避率」加成（沧桑 +0.45；每次受击都生效、不消耗）。
var _static_evasion_bonus: float = 0.0
## 近距离「最终闪避率」加成（腾挪）：{radius: float, bonus: float}；直线距离 < radius 的敌人攻击时生效。
var _near_evasion: Dictionary = {}
## 专注：倍率表（第 1/2/3+ 次命中）与「对每个目标已命中次数」。
var _focus_multipliers: Array[float] = []
var _focus_hits: Dictionary = {}
## 脚底抹油：本回合结束站在浅水/沙地 → 下一大回合必定最先行动且该回合 SPEED+5。
var _slip_ready: bool = false
var _slip_active: bool = false
var _slip_terrain_prefixes: Array[String] = []
## 受伤规避回调（BattleSession 安装；翔闪飞行期间 50% 免伤 + 瞬移）。无回调 = 不免伤。
var _damage_avoid_hook: Callable = Callable()

var _main_weapon_id: String = ""
var _side_weapon_id: String = ""
## 当前手持槽位（main / side）：默认 main；唯一正常写入口是 note_weapon_fired（由 CombatFireService 在真实开火成功后调用）。
## 序列化进 to_dict()/load_from_dict()，随 BattleTransaction 快照/回滚、存档与对拍一起保持。
var _held_weapon_slot: String = HELD_SLOT_MAIN
var _armor_id: String = ""
## UI-17：棋盘小人的图层路径（来自单位配置的 `pawn` 段；空 = 没有分层素材）
var _pawn_layers: Dictionary = {}
## 本次移动的真实路径（不含起点）。逻辑层只记录，表现层消费后清空。
var _last_move_path: Array[Vector2i] = []
## 本场战斗已被碎甲削掉的总护甲。护甲是「永久降低」，因此单独记一份累计值，
## 避免反复在修饰源上做减法回滚。
var _armor_pierced: float = 0.0


# ---------------------------------------------------------------- 只读查询

func get_max_hp() -> int:
	return maxi(0, attributes.get_final_int(AttributeSet.HP))


func get_hp() -> int:
	return _hp


func get_ap() -> int:
	return _ap


func get_will() -> float:
	return _will


func get_will_max() -> float:
	return attributes.get_final(AttributeSet.WILL)


func get_shield() -> float:
	return _shield


func is_dead() -> bool:
	return _is_dead


## 剧本撤场（演出/过场用）。与战死区分：击杀统计、死亡事件都按 is_dead 算。
func leave_battle() -> void:
	_left_battle = true
	_clear_pending_states()


func is_gone() -> bool:
	return _is_dead or _left_battle


## 剧情/技能强杀（不走倒地判定）：与海为敌的自杀、剧本处决用。会留尸体。
func force_death() -> void:
	if _is_dead:
		return
	_hp = 0
	_is_downed = false
	_is_dead = true
	_ap = 0
	_clear_pending_states()


## 指定 Hediff 的层数（没有返回 0）
func hediff_stacks(hediff_id: String) -> int:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == hediff_id:
			return hediff.stacks
	return 0


## 加冕易伤：每回合按「仍在场的控制体」重算层数（0 则移除）
func sync_crown_aura() -> void:
	if _crown_definition == null:
		return
	var count: int = _controlled_ids.size()
	if count > 0:
		apply_hediff_stacks(_crown_definition, mini(count, maxi(1, _crown_definition.max_stacks)))
	else:
		remove_hediff(str(_crown_definition.id))


## ---------------------------------------------------------------- 被动 / 飞行

func add_passive(passive: String) -> void:
	if not _passives.has(passive):
		_passives.append(passive)


func has_passive(passive: String) -> bool:
	return _passives.has(passive)


func passives() -> Array[String]:
	return _passives.duplicate()


## 免疫某族 Hediff 的持续伤害（数据：被动 immune_hediff_family.immune_families）。
func add_immune_family(family_key: String) -> void:
	var key: String = family_key.strip_edges()
	if not key.is_empty() and not _immune_families.has(key):
		_immune_families.append(key)


## 该族 Hediff 的持续伤害是否被免疫（settle_hediff_at 读）。
func is_immune_to_family(family_key: String) -> bool:
	return _immune_families.has(family_key)


func immune_families() -> Array[String]:
	return _immune_families.duplicate()


# ---------------------------------------------------------------- 【威权时代】（vol5 元帅被动）
## 待兑现的「HP 下降 → 额外回合」次数（每次 HP 下降 +1，BattleSession 每次消费 1 个）。
var _authority_era_turns: int = 0
## 本回合是否处于【威权时代】额外回合（AP 只能用于移动）。
var _move_only_turn: bool = false


func authority_era_turns() -> int:
	return _authority_era_turns


func consume_authority_era_turn() -> void:
	_authority_era_turns = maxi(0, _authority_era_turns - 1)


func is_move_only_turn() -> bool:
	return _move_only_turn


func set_move_only_turn(value: bool) -> void:
	_move_only_turn = value


## HP 下降记账（唯一触发点：apply_damage / apply_direct_hp_loss；只对拥有 authority_era 被动的在场敌人）。
func _note_hp_drop_authority_era() -> void:
	if side != Side.ENEMY or not has_passive("authority_era"):
		return
	if _is_dead or _is_retreating or _left_battle or _hp <= 0:
		return
	_authority_era_turns += 1


## 进入飞行：shots = 可开火次数（-1 = 整场）
func set_flying(shots: int = -1) -> void:
	_flying = true
	_flying_shots = shots


func is_flying() -> bool:
	return _flying


## 落地（测试/剧情用）
func land() -> void:
	_flying = false
	_flying_shots = -1
	remove_hediff("alyosha_takeoff")


## 记一次飞行开火；返回是否仍在飞行
func consume_flying_shot() -> bool:
	if not _flying:
		return false
	if _flying_shots > 0:
		_flying_shots -= 1
		var takeoff: HediffInstance = get_hediff("alyosha_takeoff")
		if takeoff != null:
			takeoff.remaining_turns = maxi(0, _flying_shots)
		if _flying_shots <= 0:
			_flying = false
			remove_hediff("alyosha_takeoff")
	return _flying


func flying_shots_left() -> int:
	return _flying_shots


## 心控：目标被 caster 控制。
## controller_side = 控制方的阵营：PLAYER（沃雅妮莎/伴尔共沦）→ 目标 side 变 PLAYER，玩家手动操作；
## ENEMY（愚人众【心灵的终结】）→ 目标仍属我方但由 AI 代打（玩家不能操作它）。
## turns > 0 = 持续到被控单位自己的第 turns 个回合结束（0 = 无限持续，直到死亡/与海为敌）。
func set_controlled_by(caster_unit_id: int, controller_side: int = Side.PLAYER, turns: int = 0) -> void:
	if _controlled_by < 0:
		_side_before_control = side
	_controlled_by = caster_unit_id
	_control_controller_side = controller_side
	_control_turns_left = maxi(0, turns)
	if controller_side == Side.PLAYER:
		side = Side.PLAYER


## 解除心控。**不还原阵营**：与海为敌（自杀）依赖「被控单位死亡时仍属玩家侧」不算敌人击杀
##（test_control_corpses 守卫）；阵营还原只发生在有限时长控制**到期**（tick_control_turn）时。
func clear_controlled() -> void:
	_controlled_by = -1
	_control_turns_left = 0
	_control_controller_side = Side.PLAYER


## 被敌方心控（玩家不能操作它；表现层按 AI 代打处理）
func is_enemy_controlled() -> bool:
	return _controlled_by >= 0 and _control_controller_side == Side.ENEMY


## 心控前的原阵营（未被心控时 = 当前 side）：用于区分「原本就是我方的单位」与
## 「被玩家心控后 side 变成 PLAYER 的敌人」——行动轴白名单只约束原本我方的单位（用户 2026-12-30 bug 1）。
func original_side() -> int:
	return _side_before_control if _side_before_control >= 0 else side


## 剩余控制回合数（0 = 无限持续 / 未被控）
func control_turns_left() -> int:
	return _control_turns_left


## 【一心三用】：一次普通射击同时打的目标数（被动技能 JSON 的 targets 写进来；默认 1）。
func set_multi_shot_targets(count: int) -> void:
	_multi_shot_targets = maxi(1, count)


func multi_shot_targets() -> int:
	return _multi_shot_targets


## 【指挥】光环源：本单元发出的光环 Hediff id（空 = 不发光环）。
func set_aura_hediff_id(id: String) -> void:
	_aura_hediff_id = id


func aura_hediff_id() -> String:
	return _aura_hediff_id


## 本单元身上由光环系统挂上的 Hediff id（唯一写入者是 AuraField）。
func aura_hediff_ids() -> Array[String]:
	return _aura_hediff_ids


func note_aura_hediff(id: String) -> void:
	if not id.is_empty() and not _aura_hediff_ids.has(id):
		_aura_hediff_ids.append(id)


func forget_aura_hediff(id: String) -> void:
	_aura_hediff_ids.erase(id)


## 被控单位自己的回合结束：有限时长控制倒计时。返回 true = 本次到期并已解除控制。
func tick_control_turn() -> bool:
	if _controlled_by < 0 or _control_turns_left <= 0:
		return false
	_control_turns_left -= 1
	if _control_turns_left > 0:
		return false
	clear_controlled()
	if _side_before_control >= 0:
		side = _side_before_control
		_side_before_control = -1
	return true


func is_controlled() -> bool:
	return _controlled_by >= 0


func controller_id() -> int:
	return _controlled_by


## 自己的控制名单（加冕易伤/与海为敌）
func controlled_ids() -> Array[int]:
	return _controlled_ids.duplicate()


func add_controlled_id(unit_id: int) -> void:
	if not _controlled_ids.has(unit_id):
		_controlled_ids.append(unit_id)


func clear_controlled_ids() -> void:
	_controlled_ids.clear()


func set_controlled_ids(ids: Array[int]) -> void:
	_controlled_ids = ids.duplicate()


func set_crown_definition(definition: HediffDefinition) -> void:
	_crown_definition = definition


## 移除指定 Hediff（技能收尾用；找不到返回 false）
func remove_hediff(hediff_id: String) -> bool:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == hediff_id:
			_remove_hediff(hediff)
			return true
	return false


## 按指定层数挂 Hediff（加冕易伤这类「层数=控制数」的情况；不叠加而是直接设层数）
func apply_hediff_stacks(definition: HediffDefinition, stacks: int) -> HediffInstance:
	var instance: HediffInstance = apply_hediff(definition)
	instance.stacks = clampi(stacks, 1, maxi(1, definition.max_stacks))
	_sync_hediff_modifier(instance)
	return instance


## 技能冷却剩余回合（0 = 可用）
func get_skill_cd(skill_id: StringName) -> int:
	return int(_skill_cd.get(String(skill_id), 0))


func set_skill_cd(skill_id: StringName, turns: int) -> void:
	if turns <= 0:
		_skill_cd.erase(String(skill_id))
	else:
		_skill_cd[String(skill_id)] = turns


## 每个大回合开始调用：所有技能 CD -1
func tick_skill_cds() -> void:
	for key: String in _skill_cd.keys():
		var left: int = int(_skill_cd[key]) - 1
		if left <= 0:
			_skill_cd.erase(key)
		else:
			_skill_cd[key] = left


## 剧本待机（引导 NPC）：在场但不占回合槽位。数据里由 script.idle_units 声明。
func set_scripted_idle(idle: bool) -> void:
	_scripted_idle = idle


# ---------------------------------------------------------------- 抱人关系（CarryAction 唯一写入口）

func set_carrying(id: int) -> void:
	_carry.set_carrying(id)


func carrying_id() -> int:
	return _carry.carrying_id()


func is_carrying() -> bool:
	return _carry.is_carrying()


func set_carried_by(id: int) -> void:
	_carry.set_carried_by(id)


func carried_by_id() -> int:
	return _carry.carried_by_id()


func is_carried() -> bool:
	return _carry.is_carried()


func set_carried_from_cell(cell: Vector2i) -> void:
	_carry.set_carried_from_cell(cell)


func carried_from_cell() -> Vector2i:
	return _carry.carried_from_cell()


# ---------------------------------------------------------------- 幸存者计时（第二关救援）

func set_survivor_turns_left(turns: int) -> void:
	_survivor.set_turns(turns)
	# 倒地计时与幸存者计时是**同一个数**（展示层只读 death_countdown()）。
	# 两份不同步会出现「头上写 8、实际 5 回合后死」这种骗人的数字。
	if _is_downed and not _is_dead:
		_downed_turns_left = maxi(0, turns)


func survivor_turns_left() -> int:
	return _survivor.turns_left()


func is_survivor() -> bool:
	return _survivor.is_survivor()


## 一个大回合过去：递减倒计时。返回 true = 这一回合死了（留尸体）。
func tick_survivor() -> bool:
	if not _survivor.is_survivor() or is_gone():
		return false
	var left: int = _survivor.count_down()
	# 同步倒地计时（唯一真相仍是幸存者计时，倒地计时只是它的镜像）
	_downed_turns_left = left
	if left > 0:
		return false
	force_death()
	return true


func is_scripted_idle() -> bool:
	return _scripted_idle


func is_downed() -> bool:
	return _is_downed





func is_retreating() -> bool:
	return _is_retreating


func is_on_overwatch() -> bool:
	return _on_overwatch


## 蹲伏不是独立布尔状态，而是由「grants_crouch 的 Hediff 存在」推导，
## 避免出现「Hediff 已过期但布尔还亮着」的两份真相。
func is_crouched() -> bool:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.grants_crouch:
			return true
	return false


## 是否参与意志/WILL 系统。文档：敌人没有 WILL，除特殊机制外不会溃退。
func has_will() -> bool:
	return side != Side.ENEMY


## 能否行动（未死、未倒地、未撤退、**未离场**）。
## 离场（剧本撤场 / 跳过波次撤场）必须是"不活跃"，否则：
##   演出 targets:"*" 会把已经不存在的敌人算进目标（真机 2026-12-05：心控对着 16 个目标唱），
##   其它按 is_active() 过滤的系统也会把离场单位当活人。
func is_active() -> bool:
	return not _is_dead and not _is_downed and not _is_retreating and not _left_battle


## 是否可以被敌人选为目标。倒地者无敌（P0-10）；带 untargetable Hediff 者不可被攻击（幽灵隐现）。
func can_be_targeted() -> bool:
	return is_active() and not is_untargetable()


## 是否处于「不可被攻击」状态（任一 Hediff 定义 untargetable=true）。
func is_untargetable() -> bool:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null and hediff.definition.untargetable:
			return true
	return false


## 「受到的伤害固定为 N」：多个来源取最小正整数；0 = 无限制（无实体用）。
func incoming_damage_fixed() -> int:
	var best: int = 0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition == null:
			continue
		var fixed: int = hediff.definition.incoming_damage_fixed
		if fixed > 0 and (best == 0 or fixed < best):
			best = fixed
	return best


func get_hediffs() -> Array[HediffInstance]:
	return _hediffs


func main_weapon_id() -> String:
	return _main_weapon_id


func side_weapon_id() -> String:
	return _side_weapon_id


## 当前手持武器槽位（main / side），只读查询。
func held_weapon_slot() -> String:
	return _held_weapon_slot


## 显式设置手持槽位（走查/测试/快照恢复）；只接受 main / side（兼容旧 UI 命名 secondary）。
func set_held_weapon_slot(slot: String) -> void:
	if slot == HELD_SLOT_SIDE or slot == "secondary":
		_held_weapon_slot = HELD_SLOT_SIDE
	elif slot == HELD_SLOT_MAIN:
		_held_weapon_slot = HELD_SLOT_MAIN
	else:
		push_warning("UnitState.set_held_weapon_slot: 非法槽位 %s（u%d），保持 %s" % [
			slot, unit_id, _held_weapon_slot])


## 真实开火成功后由 CombatFireService 调用：把「最近一次开火使用的武器」记为当前手持槽位。
## weapon.slot 由装配期写入（main/side）；测试中手工创建的 WeaponState 没有 slot 时按武器 id 与装备槽比对回退。
func note_weapon_fired(weapon: WeaponState) -> void:
	if weapon == null:
		return
	var slot: String = weapon.slot
	if slot != HELD_SLOT_MAIN and slot != HELD_SLOT_SIDE and weapon.definition != null:
		var wid: String = str(weapon.definition.id)
		var matches_main: bool = _main_weapon_id == wid
		var matches_side: bool = _side_weapon_id == wid
		if matches_main != matches_side:
			slot = HELD_SLOT_MAIN if matches_main else HELD_SLOT_SIDE
	if slot == HELD_SLOT_MAIN or slot == HELD_SLOT_SIDE:
		_held_weapon_slot = slot


func armor_id() -> String:
	return _armor_id


func gear_id() -> String:
	return _gear_id


func get_armor_pierced() -> float:
	return _armor_pierced


## 碎甲：本场战斗永久降低护甲，最多削到 0（A3：削完就没了）。
## 返回实际削掉的护甲值。
func apply_armor_pierce(amount: float) -> float:
	if amount <= 0.0 or _is_dead:
		return 0.0
	var armor_now: float = maxf(0.0, attributes.get_final(AttributeSet.ARMOR))
	var applied: float = minf(amount, armor_now)
	if applied <= 0.0:
		return 0.0
	_armor_pierced += applied
	attributes.set_modifier("armor_pierce", {AttributeSet.ARMOR: -_armor_pierced}, {}, {})
	return applied


# ---------------------------------------------------------------- 初始化

## 从单位配置（res://data/units/*.json）初始化。
## config 结构固定为 level1 / level2 / level3 / equipment 四段，缺段视为空。
func setup(p_unit_id: int, p_side: int, config: Dictionary) -> void:
	rank = str(config.get("rank", "Normal"))
	element = str(config.get("element", ""))
	config_id = str(config.get("id", ""))
	unit_id = p_unit_id
	side = p_side

	var setup: Dictionary = UnitConfigReaderClass.read_setup(config)
	_apply_attribute_section(setup["level1"])
	_apply_attribute_section(setup["level2"])
	_apply_attribute_section(setup["level3"])

	_reaction_ids.clear()
	for reaction_id: String in setup["reactions"]:
		_reaction_ids.append(reaction_id)

	var equipment: Dictionary = setup["equipment"]
	assign_equipment(str(equipment["main"]), str(equipment["side"]), str(equipment["armor"]))

	_pawn_layers = setup["pawn"]

	_hp = get_max_hp()
	_will = get_will_max()
	# 入场护盾（护具盾）= 二级属性 SHIELD；掉完不恢复（CombatShield 的口径）。
	# 缺省 SHIELD=0 → 现有单位行为完全不变（vol1/vol2 全部为 0）。
	var initial_shield: float = float((setup["level2"] as Dictionary).get("SHIELD", 0.0))
	if initial_shield > 0.0:
		_shield = initial_shield
	# 技能盾上限：可选 level3.shield_cap（与旧的 level3.shield_skill_cap 属性不同，后者不参与运行时）。
	# 缺省 0 → 不登记上限；现有单位的技能盾上限仍只由被动（双翼等）显式 add_shield_skill_cap 提供。
	var shield_cap_value: float = float((setup["level3"] as Dictionary).get("shield_cap", 0.0))
	if shield_cap_value > 0.0:
		add_shield_skill_cap(shield_cap_value)
	_setup_parts(config)
	_death_visual = str(config.get("death_visual", "corpse"))
	_boss_bar_style = str(config.get("boss_bar_style", ""))
	action_cycle.clear()
	for raw_cycle_id: Variant in (config.get("action_cycle", []) as Array):
		var cycle_id: String = str(raw_cycle_id)
		if not cycle_id.is_empty():
			action_cycle.append(cycle_id)


## 多格 / 特殊部位 BOSS 预留（ARCHITECTURE.md §9.2）：读 unit JSON 的 parts[]（cells 是相对锚点的偏移）。
## 没有 parts 字段 = 1×1 无部位（现有一切单位都是这样）。数据面在生产内容里尚未启用。
func _setup_parts(config: Dictionary) -> void:
	_parts.clear()
	var raw_parts: Variant = config.get("parts", null)
	if not (raw_parts is Array):
		return
	for raw: Variant in (raw_parts as Array):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw as Dictionary
		var part_id: String = str(p.get("id", ""))
		if part_id.is_empty():
			push_error("UnitState._setup_parts: 部位缺 id（%s）" % str(p))
			continue
		var cells: Array[Vector2i] = []
		for raw_cell: Variant in (p.get("cells", []) as Array):
			if raw_cell is Array and (raw_cell as Array).size() == 2:
				cells.append(Vector2i(int((raw_cell as Array)[0]), int((raw_cell as Array)[1])))
		if cells.is_empty():
			push_error("UnitState._setup_parts: 部位 %s 没有格" % part_id)
			continue
		var part_hp_max: int = int(p.get("hp_max", p.get("hp", 0)))
		var part_hp: int = int(p.get("hp", part_hp_max))
		_parts.append({"id": part_id, "cells": cells, "hp": part_hp, "hp_max": part_hp_max})


func _apply_attribute_section(section: Dictionary) -> void:
	for attr: String in section.keys():
		attributes.set_base(attr, section[attr])


## 角色配置声明的回合外行动 id（见 reaction_ids()）。
var _reaction_ids: Array[String] = []

## 装备授予的技能（T-108）：skill_id -> 授予定义 + 剩余次数。
## 归属单位状态（「这个角色这场还能不能用绷带」是它自己的资源）。
var _skill_uses: Dictionary = {}
var _gear_id: String = ""


## 装配期写入「手上拿的武器贴图」（表现层只读；逻辑不用它）。
## 不写在单位 JSON 里，而是跟着**主武器**走：换武器就换贴图。
func set_pawn_weapon(sprite_path: String) -> void:
	if sprite_path.is_empty():
		_pawn_layers.erase("weapon")
	else:
		_pawn_layers["weapon"] = sprite_path


## 这个单位装备的是不是这件特殊装备（只读查询；装配期由 assign_equipment 写入）。
func has_gear(id: String) -> bool:
	return _gear_id == id


## R-10：连击特效欠下的**免费主武器射击**次数（0 = 没有）。
## 归属「单位状态」而不是回合/会话：这笔账是「这个单位欠自己一枪」。
var _pending_combo_shots: int = 0


## UI-17：棋盘小人的图层配置（没有配置 = 空字典，表现层退回自绘圆点）。
## 只搬数据，不认角色名、不拼路径 —— 路径拼装与方向选择都是表现层的事。
func pawn_layers() -> Dictionary:
	return _pawn_layers


## 记录一次移动的真实寻路路径（表现层用来逐格播放，避免直线漂移）。
func set_move_path(path: Array[Vector2i]) -> void:
	_last_move_path = path.duplicate()


## 表现层查看路径；只有「当前格已经等于路径终点」时才消费。
## 不能在移动提交前就 take：那会把真实路径提前清掉，退回直线漂移。
func peek_move_path() -> Array[Vector2i]:
	return _last_move_path.duplicate()


func clear_move_path() -> void:
	_last_move_path.clear()


## 角色配置声明的回合外行动 id（data/reactions/*.json 的 id）。
## T-103 / A-04：谁能有哪种反应由配置决定，代码不按角色名写死。
func reaction_ids() -> Array[String]:
	return _reaction_ids


func assign_equipment(main_weapon: String, side_weapon: String, armor: String, gear: String = "") -> void:
	_main_weapon_id = main_weapon
	_side_weapon_id = side_weapon
	_armor_id = armor
	_gear_id = gear


# ---------------------------------------------------------------- HP

## T-109：护具把 flat / percent / multiply 折进属性（A-09：以「来源」为单位整份登记/整份移除）。
## 谁给什么由装配层（BattleScenario + EquipmentRegistry）决定；本类只管登记与重算。
func apply_equipment_modifier(source_id: String, flat: Dictionary, percent: Dictionary,
		multiply: Dictionary) -> void:
	attributes.set_modifier(source_id, flat, percent, multiply)
	reconcile_hp_to_max()


## T-108：记录装备授予的技能与剩余次数（grant 来自 data/equipments/*.json 的 grants 段）。
func grant_skill(skill_id: StringName, grant: Dictionary) -> void:
	var copy: Dictionary = grant.duplicate(true)
	copy["uses_max"] = int(grant.get("uses_per_battle", 1))
	copy["uses_left"] = int(grant.get("uses_per_battle", 1))
	_skill_uses[skill_id] = copy


func skill_grants() -> Dictionary:
	return _skill_uses


## 卸下装备时撤销它授予的技能（换小道具用；不碰其它来源的技能）。
func revoke_skill(skill_id: StringName) -> void:
	_skill_uses.erase(skill_id)


## 剩余次数；-1 表示这个技能没被授予 / 无限次。
func skill_uses_left(skill_id: StringName) -> int:
	if not _skill_uses.has(skill_id):
		return -1
	return int((_skill_uses[skill_id] as Dictionary).get("uses_left", 0))


## 用掉一次。没有剩余返回 false（调用方据此拒绝，且不产生副作用）。
func consume_skill_use(skill_id: StringName) -> bool:
	if not _skill_uses.has(skill_id):
		return false
	var grant: Dictionary = _skill_uses[skill_id]
	var left: int = int(grant.get("uses_left", 0))
	if left <= 0:
		return false
	grant["uses_left"] = left - 1
	return true


## R-10：记录一次「欠自己一枪」（连击特效奖励）。不循环触发由调用方用 allow_combo=false 保证。
func grant_combo_shot() -> void:
	_pending_combo_shots += 1


func has_combo_shot() -> bool:
	return _pending_combo_shots > 0


func pending_combo_shots() -> int:
	return _pending_combo_shots


## 用掉一次欠账。没有欠账返回 false（调用方据此拒绝行动，且不产生副作用）。
func consume_combo_shot() -> bool:
	if _pending_combo_shots <= 0:
		return false
	_pending_combo_shots -= 1
	return true


## 放弃/回合结束：欠账作废（R-10 的「立刻」= 不能攒到以后的回合）。
func clear_combo_shots() -> void:
	_pending_combo_shots = 0


## HP 上限变化后调用：把当前 HP 压回上限（P0-2 = a）。
func reconcile_hp_to_max() -> void:
	if _is_downed:
		return
	_hp = mini(_hp, get_max_hp())


func heal(amount: int) -> int:
	if _is_dead or _is_downed or amount <= 0:
		return 0
	var before: int = _hp
	_hp = mini(get_max_hp(), _hp + amount)
	return _hp - before


## 结算一次伤害：护盾先承伤，溢出打 HP。倒地/死亡的单位直接无视。
func apply_damage(amount: float) -> DamageOutcome:
	var outcome: DamageOutcome = DamageOutcome.new()
	outcome.shield_after = _shield
	outcome.hp_after = _hp
	if not is_active() or amount <= 0.0 or is_untargetable():
		return outcome
	if _try_avoid_damage(outcome):
		return outcome
	var fixed_incoming: int = incoming_damage_fixed()
	if fixed_incoming > 0:
		amount = minf(amount, float(fixed_incoming))

	var split: Array[float] = CombatDamage.apply_to_shield_and_hp(_shield, float(_hp), amount)
	var shield_left: float = split[0]
	var hp_left_float: float = split[1]

	outcome.shield_damage = _shield - shield_left
	outcome.shield_after = shield_left
	_shield = shield_left

	var hp_loss: int = _hp - int(floor(hp_left_float))
	if hp_loss <= 0:
		return outcome

	_hp = maxi(0, _hp - hp_loss)
	outcome.hp_damage = hp_loss
	outcome.hp_after = _hp
	_note_hp_drop_authority_era()

	if _hp <= 0:
		_handle_zero_hp(outcome)
	return outcome


## 直接扣血，绕过护盾（供 Hediff 这类「扣血」使用，口径由调用方决定）。
func apply_direct_hp_loss(amount: int) -> DamageOutcome:
	var outcome: DamageOutcome = DamageOutcome.new()
	outcome.shield_after = _shield
	outcome.hp_after = _hp
	if not is_active() or amount <= 0 or is_untargetable():
		return outcome
	if _try_avoid_damage(outcome):
		return outcome
	var fixed_incoming: int = incoming_damage_fixed()
	if fixed_incoming > 0:
		amount = mini(amount, fixed_incoming)
	_hp = maxi(0, _hp - amount)
	outcome.hp_damage = amount
	outcome.hp_after = _hp
	_note_hp_drop_authority_era()
	if _hp <= 0:
		_handle_zero_hp(outcome)
	return outcome


func _handle_zero_hp(outcome: DamageOutcome) -> void:
	_clear_pending_states()
	if side == Side.ENEMY:
		# 敌人没有倒地：HP 归零立刻死
		_is_dead = true
		outcome.died = true
	else:
		# 立刻标记倒地，避免出现「HP 已为 0 但仍算可行动」的窗口。
		# 倒计时由调用方随后调用 enter_downed() 写入。
		_is_downed = true
		_on_overwatch = false
		_ap = 0
		outcome.became_downed = true


# ---------------------------------------------------------------- 倒地

## 我方单位 HP 归零后进入倒地。downed_turns 是倒地瞬间 roll 出的 4~8。
func enter_downed(downed_turns: int) -> void:
	if side == Side.ENEMY or _is_dead:
		return
	_hp = 0
	_is_downed = true
	_downed_turns_left = maxi(1, downed_turns)
	_on_overwatch = false
	_clear_crouch_hediffs()
	_ap = 0


func get_downed_turns_left() -> int:
	return _downed_turns_left


## 「还要几个回合死」：倒地单位头上的数字就用它（幸存者 / 普通倒地同一口径）。
## 返回 -1 = 不适用（没倒地 / 已死 / 已离场 / 已撤离）。
func death_countdown() -> int:
	if _is_dead or _left_battle or _is_retreating:
		return -1
	if _survivor.is_survivor():
		return _survivor.turns_left()
	if _is_downed:
		return _downed_turns_left
	return -1


## 倒地者自己回合开始：递减倒计时（倒地那一回合不减，由调用方保证）。返回 true 表示已死亡。
func advance_downed_turn() -> bool:
	if not _is_downed:
		return false
	if _downed_turns_left <= 0:
		# 说明倒地后还没调用过 enter_downed() 写入倒计时，此时不应误判死亡。
		push_warning("UnitState: 倒地者 %d 的倒计时未初始化，忽略本次推进" % unit_id)
		return false
	_downed_turns_left -= 1
	if _downed_turns_left <= 0:
		_is_dead = true
		_is_downed = false
		return true
	return false


## 被队友【协助撤退】：永久离场，但不算永久死亡（P1-D）。
func evacuate() -> void:
	_is_downed = false
	_is_retreating = true
	_hp = 0
	_on_overwatch = false
	_clear_crouch_hediffs()


## 剧情强制撤退（敌人逃跑）：算存活但离场。
func begin_retreat() -> void:
	_is_retreating = true
	_on_overwatch = false
	_clear_crouch_hediffs()
	_ap = 0
	_clear_pending_states()


# ---------------------------------------------------------------- AP / WILL

func begin_turn(ap_max: int) -> void:
	_ap = ap_max
	_ap_max = ap_max
	_on_overwatch = false


## 本回合的 AP 上限（剧本 ap_spent_at_least 等只读查询用）。
func get_max_ap() -> int:
	return _ap_max


func set_ap(value: int) -> void:
	_ap = maxi(0, value)
	# TurnManager 用 set_ap(ap_max) 发回合 AP；这里顺带记下本回合发过的上限（只升不降）
	_ap_max = maxi(_ap_max, _ap)


## Hediff 对「本回合 AP 上限」的合计修正（负 = 降低）。
## 唯一消费点：TurnStartAction 在本单位回合开始时读取一次。
func hediff_ap_max_delta() -> int:
	var total: int = 0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null:
			total += hediff.definition.ap_max_delta * hediff.stacks
	return total


## 把本回合的 AP / AP 上限压到给定值（只降不升；TurnStartAction 唯一调用点）。
func apply_turn_ap_cap(cap: int) -> void:
	var value: int = maxi(0, cap)
	if value < _ap_max:
		_ap_max = value
	if value < _ap:
		_ap = value


func spend_ap(cost: ApEconomy.Cost) -> bool:
	if not ApEconomy.can_purchase(_ap, cost):
		return false
	_ap = ApEconomy.ap_after(_ap, cost)
	return true


func change_will(delta: float) -> void:
	_will = maxf(0.0, _will + delta)


# ---------------------------------------------------------------- 护盾

func add_shield_skill_cap(cap: float) -> void:
	_shield_skill_caps.append(cap)


## 技能给盾：shield = max(旧, min(旧+给予, 所有技能上限的最高值))。
func apply_skill_shield(grant: float) -> float:
	var cap_max: float = CombatShield.cap_from(_shield_skill_caps)
	_shield = CombatShield.apply_skill_shield(_shield, grant, cap_max)
	return _shield


## 当前技能盾上限（0 = 没有技能护盾上限；AI/UI 据此判断龟裂皮肤是否值得放）。
func skill_shield_cap() -> float:
	return CombatShield.cap_from(_shield_skill_caps)


## 护盾显示上限（表现层用，不改规则）：技能盾上限；没有登记上限时至少等于当前盾。
func shield_display_max() -> float:
	return maxf(skill_shield_cap(), _shield)


func set_shield(value: float) -> void:
	_shield = maxf(0.0, value)


# ---------------------------------------------------------------- 延迟区域轰炸（待落弹）

## 唯一写入口：施法动作把「下回合开始时落弹」的区域登记到施法者自己身上。
## 一个施放者可以同时挂 N 个落弹区（火力支援 = 3 个 3×3），每个区各自有中心 / 格 / 伤害 / label。
## cells 只接受 Vector2i（越界格子由施法方按 GridState 过滤）；非法数据 push_error 并拒绝。
func add_area_strike(p_center: Vector2i, p_cells: Array, p_damage: int, p_label: String = "") -> void:
	var cells: Array = []
	for raw: Variant in p_cells:
		if raw is Vector2i:
			cells.append(raw)
	if cells.is_empty() or p_damage <= 0:
		push_error("UnitState.add_area_strike: 非法打击数据（cells=%d damage=%d）" % [cells.size(), p_damage])
		return
	_pending_strikes.add(p_center, cells, p_damage, p_label)


func has_area_strike() -> bool:
	return not _pending_strikes.is_empty()


## 只读副本（表现层/测试/执行动作都读这一份）：按登记顺序返回每个落弹区。
func area_strikes() -> Array:
	return _pending_strikes.zones()


func clear_area_strikes() -> void:
	_pending_strikes.clear()


## 多格 / 特殊部位预留（ARCHITECTURE.md §9.2）：部位数据（相对锚点的偏移 + 部位 hp）。无部位 = 空。
var _parts: Array = []


## 多格 / 特殊部位预留（ARCHITECTURE.md §9.2/§9.3）：命中格相对锚点的偏移是否落在某个部位上。
## 返回部位状态只读副本（id / cells / hp / hp_max）；不在任何部位上 → {}（= 整只单位）。
func part_at_offset(offset: Vector2i) -> Dictionary:
	for raw: Variant in _parts:
		var part: Dictionary = raw as Dictionary
		if (part.get("cells", []) as Array).has(offset):
			return part.duplicate(true)
	return {}


## 多格 / 特殊部位预留（ARCHITECTURE.md §9.3）：部位血量快照（只读副本）。1×1 无部位 → 空数组。
func parts_state() -> Array:
	return _parts.duplicate(true)


## 多格 / 特殊部位预留（ARCHITECTURE.md §9.3）：对部位造成伤害 —— **只改部位 hp，不碰本体 HP / 护盾**（归集规则待 §9.4 数据面）。
## 返回实际扣掉的部位 hp（0 = 没有这个部位 / 伤害 <= 0 / 已空）。PART_DAMAGED / PART_DESTROYED 事件随 §9.4 一起接。
func apply_part_damage(part_id: String, amount: float) -> int:
	if amount <= 0.0:
		return 0
	for raw: Variant in _parts:
		var part: Dictionary = raw as Dictionary
		if str(part.get("id", "")) != part_id:
			continue
		var before: int = int(part.get("hp", 0))
		var after: int = maxi(0, before - int(round(amount)))
		part["hp"] = after
		return before - after
	return 0


## 存档用：部位只存 id + hp（cells / hp_max 来自单位配置，随 setup 重建）。
func _parts_save_list() -> Array:
	var out: Array = []
	for raw: Variant in _parts:
		var part: Dictionary = raw as Dictionary
		out.append({"id": str(part.get("id", "")), "hp": int(part.get("hp", 0))})
	return out


## 读档：把存档里的部位 hp 按 id 写回（找不到的 id 忽略）。
func _restore_parts_from_save(data: Dictionary) -> void:
	var saved: Variant = data.get("parts", null)
	if not (saved is Array) or _parts.is_empty():
		return
	for raw: Variant in (saved as Array):
		if not (raw is Dictionary):
			continue
		var saved_part: Dictionary = raw as Dictionary
		var sid: String = str(saved_part.get("id", ""))
		for raw_part: Variant in _parts:
			var part: Dictionary = raw_part as Dictionary
			if str(part.get("id", "")) != sid:
				continue
			part["hp"] = clampi(int(saved_part.get("hp", part.get("hp", 0))), 0, int(part.get("hp_max", 0)))


## 延迟单体攻击（翔坠）：登记/读取/清除。
func set_delayed_strike(p_radius: float, p_damage: int, p_label: String = "") -> void:
	if p_radius <= 0.0 or p_damage <= 0:
		push_error("UnitState.set_delayed_strike: 非法数据（radius=%.2f damage=%d）" % [p_radius, p_damage])
		return
	_pending_strikes.set_delayed(p_radius, p_damage, p_label)


func has_delayed_strike() -> bool:
	return _pending_strikes.has_delayed()


func delayed_strike() -> Dictionary:
	return _pending_strikes.delayed()


func clear_delayed_strike() -> void:
	_pending_strikes.clear_delayed()


## 嘲讽标记：被谁（source_id）在什么技能（label）下嘲讽。
func set_taunt(p_source_id: int, p_label: String = "") -> void:
	_taunt = {"source_id": p_source_id, "label": p_label}


func has_taunt() -> bool:
	return not _taunt.is_empty()


func taunt() -> Dictionary:
	return _taunt.duplicate(true)


func clear_taunt() -> void:
	_taunt.clear()


## 失衡光环：自身在场时，敌人失衡移动每格损失的生命（0 = 无光环；真实伤害，无视护盾/护甲）。
func set_imbalance_loss_per_tile(value: int) -> void:
	_imbalance_loss_per_tile = maxi(0, value)


func imbalance_loss_per_tile() -> int:
	return _imbalance_loss_per_tile


## 「下 1 次攻击总闪避率 +N」：刷新（不叠加）。
func grant_next_attack_evasion(bonus: float) -> void:
	_evasion_next_attack_bonus = maxf(0.0, bonus)


func evasion_next_attack_bonus() -> float:
	return _evasion_next_attack_bonus


## 消耗下一次攻击闪避加成（返回被消耗的值并清零）。
func consume_next_attack_evasion() -> float:
	var bonus: float = _evasion_next_attack_bonus
	_evasion_next_attack_bonus = 0.0
	return bonus


## 常驻最终闪避加成（沧桑 +0.45）：每次受击都生效、不消耗。
func set_static_evasion_bonus(bonus: float) -> void:
	_static_evasion_bonus = maxf(0.0, bonus)


func static_evasion_bonus() -> float:
	return _static_evasion_bonus


## 近距离最终闪避（腾挪）：直线距离 < radius 的敌人攻击时额外 +bonus。
func set_near_evasion(radius: float, bonus: float) -> void:
	if radius <= 0.0 or bonus <= 0.0:
		_near_evasion.clear()
		return
	_near_evasion = {"radius": radius, "bonus": bonus}


func evasion_bonus_vs_distance(distance_tiles: float) -> float:
	var total: float = _static_evasion_bonus
	if not _near_evasion.is_empty() and distance_tiles < float(_near_evasion.get("radius", 0.0)):
		total += float(_near_evasion.get("bonus", 0.0))
	return total


## 专注：配置倍率表 / 查询对某目标「这一次命中」的倍率 / 记录一次命中。
func configure_focus(multipliers: Array) -> void:
	_focus_multipliers.clear()
	for raw: Variant in multipliers:
		_focus_multipliers.append(maxf(1.0, float(raw)))


func has_focus() -> bool:
	return not _focus_multipliers.is_empty()


func focus_multiplier_for(target_id: int) -> float:
	if _focus_multipliers.is_empty():
		return 1.0
	var hits: int = int(_focus_hits.get(str(target_id), _focus_hits.get(target_id, 0)))
	var index: int = mini(hits, _focus_multipliers.size() - 1)
	return _focus_multipliers[index]


func record_focus_hit(target_id: int) -> void:
	if _focus_multipliers.is_empty():
		return
	var key: String = str(target_id)
	_focus_hits[key] = int(_focus_hits.get(key, 0)) + 1


## 脚底抹油：地形前缀配置 / 回合结束标记 / 下一大回合激活。
func configure_slip(prefixes: Array) -> void:
	_slip_terrain_prefixes.clear()
	for raw: Variant in prefixes:
		_slip_terrain_prefixes.append(str(raw))


func has_slip_passive() -> bool:
	return not _slip_terrain_prefixes.is_empty()


func slip_matches_terrain(terrain_name: String) -> bool:
	if terrain_name.is_empty():
		return false
	for prefix: String in _slip_terrain_prefixes:
		if not prefix.is_empty() and terrain_name.begins_with(prefix):
			return true
	return false


func mark_slip_ready() -> void:
	_slip_ready = true


func is_slip_ready() -> bool:
	return _slip_ready


## 大回合开始时调用（TurnManager.begin_round）：ready → active。
func consume_slip_ready() -> bool:
	if not _slip_ready:
		return false
	_slip_ready = false
	_slip_active = true
	return true


func is_slip_active() -> bool:
	return _slip_active


func end_slip_turn() -> void:
	_slip_active = false
	attributes.remove_modifier("passive:jeremia_slip_speed")


## Hediff 派生的通用规则查询 ------------------------------------------------

## 网困等：持有 immobilize 的 Hediff 时不能主动移动。
func is_immobilized() -> bool:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null and hediff.definition.immobilize:
			return true
	return false


## 最终闪避率乘数（网困 0.5；无则为 1.0）：多个 Hediff 连乘。
func final_evasion_multiplier() -> float:
	var factor: float = 1.0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null:
			factor *= hediff.definition.final_evasion_multiplier
	return maxf(0.0, factor)


## 攻击方最终命中率乘数（翔闪飞行 0.8；无则为 1.0）：多个 Hediff 连乘。
func shot_chance_multiplier() -> float:
	var factor: float = 1.0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null:
			factor *= hediff.definition.shot_chance_multiplier
	return maxf(0.0, factor)


func blink_on_damage_chance() -> float:
	var chance: float = 0.0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null:
			chance = maxf(chance, hediff.definition.blink_on_damage_chance)
	return clampf(chance, 0.0, 1.0)


func blink_on_damage_range() -> int:
	var max_range: int = 0
	for hediff: HediffInstance in _hediffs:
		if hediff.definition != null and hediff.definition.blink_on_damage_chance > 0.0:
			max_range = maxi(max_range, hediff.definition.blink_on_damage_range)
	return max_range


## 拥有者回合开始：找出「要花整回合解开」的 Hediff（网困），移除它们并返回 id 列表。
## 唯一调用点：TurnStartAction（回合开始把本回合 AP 压到 0）。
func consume_turn_skip_hediffs() -> Array[String]:
	var removed: Array[String] = []
	for hediff: HediffInstance in _hediffs.duplicate():
		if hediff.definition != null and hediff.definition.lose_turn_to_remove:
			removed.append(hediff.definition.id)
			_remove_hediff(hediff)
	return removed


## Hediff 覆盖表现（表现层只读）：[{id, texture, style, scale}]；数据来自 HediffDefinition.overlay_texture / overlay_style。
func hediff_overlays() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hediff: HediffInstance in _hediffs:
		if hediff.definition == null:
			continue
		if hediff.definition.overlay_texture.is_empty() and hediff.definition.overlay_style.is_empty():
			continue
		out.append({"id": hediff.definition.id, "texture": hediff.definition.overlay_texture,
			"style": hediff.definition.overlay_style, "scale": hediff.definition.overlay_scale})
	return out


## 受伤规避回调安装（唯一安装点：BattleSession._ensure_damage_hooks）。
func set_damage_avoid_hook(hook: Callable) -> void:
	_damage_avoid_hook = hook


func has_damage_avoid_hook() -> bool:
	return _damage_avoid_hook.is_valid()


## 受伤规避（翔闪）：回调由 BattleSession 安装；返回 true 表示这一次伤害已被完全规避。
func _try_avoid_damage(outcome: DamageOutcome) -> bool:
	if not _damage_avoid_hook.is_valid():
		return false
	if bool(_damage_avoid_hook.call()):
		outcome.avoided = true
		return true
	return false


## 死亡/倒地/撤退/离场时统一清掉所有待结算状态（待落弹/延迟单体/嘲讽/闪避加成/脚底抹油）。
func _clear_pending_states() -> void:
	_pending_strikes.clear()
	_pending_strikes.clear_delayed()
	_taunt.clear()
	_authority_era_turns = 0
	_move_only_turn = false
	_evasion_next_attack_bonus = 0.0
	if _slip_active:
		_slip_active = false
		attributes.remove_modifier("passive:jeremia_slip_speed")
	_slip_ready = false


# ---------------------------------------------------------------- 监视 / 蹲伏

func set_on_overwatch(value: bool) -> void:
	_on_overwatch = value


## 移除所有蹲伏姿态 Hediff。
func _clear_crouch_hediffs() -> void:
	for hediff: HediffInstance in _hediffs.duplicate():
		if hediff.definition.grants_crouch:
			_remove_hediff(hediff)


## 蹲伏时会立刻扑灭燃烧类 Hediff（D4）。
func clear_hediffs_by_crouch() -> Array[String]:
	var removed: Array[String] = []
	for hediff: HediffInstance in _hediffs.duplicate():
		if hediff.cleared_by_crouch():
			removed.append(hediff.definition.id)
			_remove_hediff(hediff)
	return removed


# ---------------------------------------------------------------- Hediff

## 施加或刷新一个 Hediff（B5：叠满只刷新持续时间）。
## 同名不同后缀的 Hediff 属于同一族（燃烧 / 燃烧·III）：新的顶掉旧的（用户 2026-12-28 口径）。
func apply_hediff(definition: HediffDefinition) -> HediffInstance:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == definition.id:
			hediff.reapply()
			_sync_hediff_modifier(hediff)
			return hediff
	var new_family: String = definition.family_key()
	if not new_family.is_empty():
		var replaced: Array[HediffInstance] = []
		for hediff: HediffInstance in _hediffs:
			if hediff.definition != null and hediff.definition.id != definition.id \
					and hediff.definition.family_key() == new_family:
				replaced.append(hediff)
		for old: HediffInstance in replaced:
			_remove_hediff(old)

	var new_hediff: HediffInstance = HediffInstance.new(definition)
	new_hediff.source_id = "hediff:%s:%d" % [definition.id, unit_id]
	_hediffs.append(new_hediff)
	_sync_hediff_modifier(new_hediff)
	return new_hediff


func has_hediff(hediff_id: String) -> bool:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == hediff_id:
			return true
	return false


func get_hediff(hediff_id: String) -> HediffInstance:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == hediff_id:
			return hediff
	return null


## 回合开始推进所有 Hediff（批量接口）：先结算扣血，再递减，归零则移除。
## 返回本回合因 Hediff 造成的总扣血。
##
## 关心中间时机的调用方（TurnStartAction）必须用 settle_first_hediff() 一个一个结算 ——
## HEDIFF_TICK 插入点的粒度是「每个 Hediff」（A-15），一批算完再开点就晚了。
func advance_hediff_turns_by_one() -> int:
	var total_damage: int = 0
	var cursor: int = 0
	while cursor < hediff_count():
		var before: int = hediff_count()
		total_damage += settle_hediff_at(cursor)
		# 只有「没被移除」才往下走；被移除的会把后一个顶到这个下标上
		if hediff_count() == before:
			cursor += 1
	return total_damage


func hediff_count() -> int:
	return _hediffs.size()


## 第 index 个 Hediff 的 id（越界返回空串）。按施加顺序，索引稳定到下一次移除为止。
func hediff_id_at(index: int) -> StringName:
	if index < 0 or index >= _hediffs.size():
		return &""
	return StringName(_hediffs[index].definition.id)


## 结算**一个** Hediff：持续效果扣血 -> duration-1 -> 归零则移除。返回这一个造成的扣血。
##
## 为什么要有「按下标结算」：HEDIFF_TICK 插入点的粒度是「每个 Hediff」（A-15），
## 调用方需要在两个 Hediff 之间拿到控制权；一次循环算完就开不了点。
## 调用方负责维护游标（被移除时下标不前进）。
func settle_hediff_at(index: int) -> int:
	if index < 0 or index >= _hediffs.size():
		return 0
	var hediff: HediffInstance = _hediffs[index]
	# 条件扣血按结算当下的护盾 / 护甲判断（真实伤害仍直接扣 HP，不消耗盾/甲）。
	var damage: int = hediff.tick_damage_for(get_shield(), attributes.get_final(AttributeSet.ARMOR))
	# 免疫族（vol5 生化兵【滤毒罐】：免疫「中毒」族伤害）→ 持续伤害记 0，Hediff 本身照常计时/到期
	if damage > 0 and hediff.definition != null and is_immune_to_family(hediff.definition.family_key()):
		damage = 0
	var dealt: int = 0
	if damage > 0 and is_active():
		dealt = apply_direct_hp_loss(damage).hp_damage
	if hediff.definition == null or hediff.definition.advance_on_turn:
		if hediff.advance_turn():
			_remove_hediff(hediff)
	return dealt


func _remove_hediff(hediff: HediffInstance) -> void:
	attributes.remove_modifier(hediff.source_id)
	_hediffs.erase(hediff)
	reconcile_hp_to_max()


func _sync_hediff_modifier(hediff: HediffInstance) -> void:
	attributes.set_modifier(hediff.source_id, hediff.flat(), hediff.percent(), hediff.multiply())
	reconcile_hp_to_max()


# ---------------------------------------------------------------- 序列化

## 恢复「每个技能一份计数字典」时把指定字段压回 int（JSON 数字一律是 float）。
## 只动列出的字段：技能数据里的 amount/ap_cost 这类可能是小数，不能被截断。
func _restore_int_fields(table: Dictionary, int_fields: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw_key: Variant in table.keys():
		var entry: Variant = table[raw_key]
		if entry is Dictionary:
			var copy: Dictionary = (entry as Dictionary).duplicate(true)
			for field: Variant in int_fields:
				var name: String = str(field)
				if copy.has(name):
					copy[name] = int(copy[name])
			out[raw_key] = copy
		else:
			out[raw_key] = entry
	return out


## 读档回填：只恢复技能 CD（begin_round 会在建 session 时把所有 CD 再 tick 一次，
## 所以必须先让 begin_round 跑，再把它 tick 掉的这一轮补回来；否则每次读档敌人 CD 都会白减 1）。
func restore_skill_cds(table: Dictionary) -> void:
	_skill_cd.clear()
	for raw_key: Variant in table.keys():
		var value: Variant = table[raw_key]
		# skill_cd 是「技能 id -> 剩余回合数」的扁平表；JSON 读回来是 float，这里压回 int
		# （不压的话 5 会变 5.0，逐项对拍就永远是红的）。
		_skill_cd[raw_key] = int(value) if (value is int or value is float) else value


func to_dict() -> Dictionary:
	var out: Dictionary = UnitSerializer.to_dict(self)
	# 多格 / 特殊部位预留（ARCHITECTURE.md §9.3）：部位 hp 随存档走；**没有部位的单位不写这个键**（现有存档/to_dict 形状不变）
	if not _parts.is_empty():
		out["parts"] = _parts_save_list()
	# 固定行动循环游标：只有带 action_cycle 的单位（BOSS）才写，普通单位 to_dict 形状不变
	if not action_cycle.is_empty() or action_cycle_cursor != 0:
		out["action_cycle_cursor"] = action_cycle_cursor
	return out


## definition_lookup 接受 hediff_id 返回 HediffDefinition（由配置表提供）。
func load_from_dict(data: Dictionary, definition_lookup: Callable) -> bool:
	var ok: bool = UnitSerializer.load_from_dict(self, data, definition_lookup)
	_restore_parts_from_save(data)
	action_cycle_cursor = maxi(0, int(data.get("action_cycle_cursor", 0)))
	return ok