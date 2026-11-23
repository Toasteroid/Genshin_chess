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


## 一次受伤结算的结果。用具名字段而不是裸 Dictionary（AGENTS.md §8.2）。
class DamageOutcome extends RefCounted:
	var shield_damage: float = 0.0
	var hp_damage: int = 0
	var shield_after: float = 0.0
	var hp_after: int = 0
	var became_downed: bool = false
	var died: bool = false


var unit_id: int = -1
var side: int = Side.PLAYER
var attributes: AttributeSet = AttributeSet.new()

var _hp: int = 1
var _ap: int = 0
var _will: float = 0.0
var _shield: float = 0.0
var _shield_skill_caps: Array[float] = []
var _hediffs: Array[HediffInstance] = []

var _is_downed: bool = false
var _downed_turns_left: int = 0
var _is_retreating: bool = false
var _is_dead: bool = false
var _on_overwatch: bool = false

var _main_weapon_id: String = ""
var _side_weapon_id: String = ""
var _armor_id: String = ""
## UI-17：棋盘小人的图层路径（来自单位配置的 `pawn` 段；空 = 没有分层素材）
var _pawn_layers: Dictionary = {}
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


## 能否行动（未死、未倒地、未撤离）。
func is_active() -> bool:
	return not _is_dead and not _is_downed and not _is_retreating


## 是否可以被敌人选为目标。倒地者无敌（P0-10）。
func can_be_targeted() -> bool:
	return is_active()


func get_hediffs() -> Array[HediffInstance]:
	return _hediffs


func main_weapon_id() -> String:
	return _main_weapon_id


func side_weapon_id() -> String:
	return _side_weapon_id


func armor_id() -> String:
	return _armor_id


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
	unit_id = p_unit_id
	side = p_side

	_apply_attribute_section(config.get("level1", {}) as Dictionary)
	_apply_attribute_section(config.get("level2", {}) as Dictionary)
	_apply_attribute_section(config.get("level3", {}) as Dictionary)

	var equipment: Dictionary = config.get("equipment", {}) as Dictionary
	assign_equipment(
		str(equipment.get("main", "")),
		str(equipment.get("side", "")),
		str(equipment.get("armor", ""))
	)

	_pawn_layers = (config.get("pawn", {}) as Dictionary).duplicate()

	_hp = get_max_hp()
	_will = get_will_max()


func _apply_attribute_section(section: Dictionary) -> void:
	for attr: String in section.keys():
		attributes.set_base(attr, section[attr])


## UI-17：棋盘小人的图层配置（没有配置 = 空字典，表现层退回自绘圆点）。
## 只搬数据，不认角色名、不拼路径 —— 路径拼装与方向选择都是表现层的事。
func pawn_layers() -> Dictionary:
	return _pawn_layers


func assign_equipment(main_weapon: String, side_weapon: String, armor: String) -> void:
	_main_weapon_id = main_weapon
	_side_weapon_id = side_weapon
	_armor_id = armor


# ---------------------------------------------------------------- HP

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
	if not is_active() or amount <= 0.0:
		return outcome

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

	if _hp <= 0:
		_handle_zero_hp(outcome)
	return outcome


## 直接扣血，绕过护盾（供 Hediff 这类「扣血」使用，口径由调用方决定）。
func apply_direct_hp_loss(amount: int) -> DamageOutcome:
	var outcome: DamageOutcome = DamageOutcome.new()
	outcome.shield_after = _shield
	outcome.hp_after = _hp
	if not is_active() or amount <= 0:
		return outcome
	_hp = maxi(0, _hp - amount)
	outcome.hp_damage = amount
	outcome.hp_after = _hp
	if _hp <= 0:
		_handle_zero_hp(outcome)
	return outcome


func _handle_zero_hp(outcome: DamageOutcome) -> void:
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


# ---------------------------------------------------------------- AP / WILL

func begin_turn(ap_max: int) -> void:
	_ap = ap_max
	_on_overwatch = false


func set_ap(value: int) -> void:
	_ap = maxi(0, value)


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


func set_shield(value: float) -> void:
	_shield = maxf(0.0, value)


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
func apply_hediff(definition: HediffDefinition) -> HediffInstance:
	for hediff: HediffInstance in _hediffs:
		if hediff.definition.id == definition.id:
			hediff.reapply()
			_sync_hediff_modifier(hediff)
			return hediff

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


## 回合开始推进所有 Hediff：先结算扣血，再递减，归零则移除。
## 返回本回合因 Hediff 造成的总扣血。
func advance_hediff_turns_by_one() -> int:
	var total_damage: int = 0
	for hediff: HediffInstance in _hediffs.duplicate():
		var damage: int = hediff.tick_damage()
		if damage > 0 and is_active():
			total_damage += apply_direct_hp_loss(damage).hp_damage
		if hediff.advance_turn():
			_remove_hediff(hediff)
	return total_damage


func _remove_hediff(hediff: HediffInstance) -> void:
	attributes.remove_modifier(hediff.source_id)
	_hediffs.erase(hediff)
	reconcile_hp_to_max()


func _sync_hediff_modifier(hediff: HediffInstance) -> void:
	attributes.set_modifier(hediff.source_id, hediff.flat(), hediff.percent(), hediff.multiply())
	reconcile_hp_to_max()


# ---------------------------------------------------------------- 序列化

func to_dict() -> Dictionary:
	var hediffs: Array = []
	for hediff: HediffInstance in _hediffs:
		hediffs.append(hediff.to_dict())
	return {
		"unit_id": unit_id,
		"side": side,
		"attributes": attributes.to_dict(),
		"hp": _hp,
		"ap": _ap,
		"will": _will,
		"shield": _shield,
		"shield_skill_caps": _shield_skill_caps.duplicate(),
		"hediffs": hediffs,
		"is_downed": _is_downed,
		"downed_turns_left": _downed_turns_left,
		"is_retreating": _is_retreating,
		"is_dead": _is_dead,
		"on_overwatch": _on_overwatch,
		"main_weapon": _main_weapon_id,
		"side_weapon": _side_weapon_id,
		"armor": _armor_id,
		"armor_pierced": _armor_pierced,
	}


## definition_lookup 接受 hediff_id 返回 HediffDefinition（由配置表提供）。
func load_from_dict(data: Dictionary, definition_lookup: Callable) -> bool:
	unit_id = int(data.get("unit_id", -1))
	side = int(data.get("side", Side.PLAYER))
	attributes.load_from_dict(data.get("attributes", {}) as Dictionary)
	_hp = int(data.get("hp", 0))
	_ap = int(data.get("ap", 0))
	_will = float(data.get("will", 0.0))
	_shield = float(data.get("shield", 0.0))

	_shield_skill_caps.clear()
	for cap: Variant in (data.get("shield_skill_caps", []) as Array):
		_shield_skill_caps.append(float(cap))

	_hediffs.clear()
	for entry: Dictionary in (data.get("hediffs", []) as Array):
		var definition: HediffDefinition = definition_lookup.call(str(entry.get("id", ""))) as HediffDefinition
		if definition == null:
			continue
		var hediff: HediffInstance = HediffInstance.new(
			definition,
			int(entry.get("stacks", 1)),
			int(entry.get("remaining_turns", 1))
		)
		hediff.source_id = str(entry.get("source_id", ""))
		_hediffs.append(hediff)
		_sync_hediff_modifier(hediff)

	_is_downed = bool(data.get("is_downed", false))
	_downed_turns_left = int(data.get("downed_turns_left", 0))
	_is_retreating = bool(data.get("is_retreating", false))
	_is_dead = bool(data.get("is_dead", false))
	_on_overwatch = bool(data.get("on_overwatch", false))
	_main_weapon_id = str(data.get("main_weapon", ""))
	_side_weapon_id = str(data.get("side_weapon", ""))
	_armor_id = str(data.get("armor", ""))
	_armor_pierced = float(data.get("armor_pierced", 0.0))
	if _armor_pierced > 0.0:
		attributes.set_modifier("armor_pierce", {AttributeSet.ARMOR: -_armor_pierced}, {}, {})
	return true
