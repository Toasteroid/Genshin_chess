class_name CombatTarget
extends RefCounted
## 统一的可射击目标适配器：单位与可破坏物都走同一条 AttackResolver 管线。
## 这里只做状态代理，不写命中/伤害公式。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const TRAINING_PROFILE_PATH: String = "res://data/combat/target_profiles/training_dummy.json"

var unit: UnitState = null
var target_state: TargetState = null
var cell: Vector2i = Vector2i(-1, -1)
## 多格 / 特殊部位预留（ARCHITECTURE.md §9.3）：命中格与部位 id。
## 一个目标 = (单位, 命中格)；hit_cell 缺省 (-1,-1) = 用 cell（锚点）；part_id 为空 = 整只单位。
var hit_cell: Vector2i = Vector2i(-1, -1)
var part_id: String = ""
var profile: Dictionary = {}
var max_hp: int = 0


static func for_unit(p_unit: UnitState, p_profile_override: Dictionary = {},
		p_hit_cell: Vector2i = Vector2i(-1, -1), p_anchor_cell: Vector2i = Vector2i(-1, -1)) -> CombatTarget:
	var target: CombatTarget = CombatTarget.new()
	target.unit = p_unit
	target.hit_cell = p_hit_cell
	# 部位解析：命中格 − 锚点 = 相对偏移（UnitState 只认相对偏移，见 ARCHITECTURE.md §9.2）。
	if p_unit != null and p_hit_cell.x >= 0 and p_anchor_cell.x >= 0:
		target.part_id = str(p_unit.part_at_offset(p_hit_cell - p_anchor_cell).get("id", ""))
	target.profile = {"kind": "unit", "guaranteed_hit": false, "can_peek": true}
	for key: Variant in p_profile_override.keys():
		target.profile[key] = p_profile_override[key]
	return target


static func for_training_target(p_targets: TargetState, p_cell: Vector2i) -> CombatTarget:
	var target: CombatTarget = CombatTarget.new()
	target.target_state = p_targets
	target.cell = p_cell
	target.max_hp = p_targets.hp(p_cell) if p_targets != null and p_targets.has(p_cell) else 0
	var data: Dictionary = ConfigLoader.read_json(TRAINING_PROFILE_PATH)
	if data.is_empty():
		push_error("CombatTarget: 训练靶 profile 读取失败 " + TRAINING_PROFILE_PATH)
		target.profile = {}
	else:
		target.profile = data.duplicate(true)
	target.profile["kind"] = "prop"
	return target


func is_unit() -> bool:
	return unit != null


func is_active() -> bool:
	if unit != null:
		return unit.is_active()
	return target_state != null and target_state.has(cell)


func can_be_targeted() -> bool:
	if unit != null:
		return unit.can_be_targeted()
	return target_state != null and target_state.has(cell)


func is_flying() -> bool:
	return unit.is_flying() if unit != null else false


func evasion_next_attack_bonus() -> float:
	return unit.evasion_next_attack_bonus() if unit != null else 0.0


## 常驻最终闪避 + 近距离最终闪避（沧桑 / 腾挪）；一次性加成仍走 evasion_next_attack_bonus。
func evasion_bonus_vs_distance(distance_tiles: float) -> float:
	return unit.evasion_bonus_vs_distance(distance_tiles) if unit != null else 0.0


## 最终闪避率乘数（网困 = 0.5）。
func final_evasion_multiplier() -> float:
	return unit.final_evasion_multiplier() if unit != null else 1.0


func get_shield() -> float:
	return unit.get_shield() if unit != null else 0.0


func get_hp() -> int:
	if unit != null:
		return unit.get_hp()
	return target_state.hp(cell) if target_state != null and target_state.has(cell) else 0


func get_max_hp() -> int:
	if unit != null:
		return unit.get_max_hp()
	return max_hp


func apply_damage(amount: float) -> UnitState.DamageOutcome:
	if unit != null:
		return unit.apply_damage(amount)
	var outcome: UnitState.DamageOutcome = UnitState.DamageOutcome.new()
	outcome.shield_after = 0.0
	var before: int = get_hp()
	outcome.hp_after = before
	if target_state == null or not target_state.has(cell) or amount <= 0.0:
		return outcome
	var destroyed: bool = target_state.damage(cell, int(round(amount)))
	outcome.hp_after = get_hp()
	outcome.hp_damage = maxi(0, before - outcome.hp_after)
	outcome.shield_damage = 0.0
	outcome.died = destroyed
	return outcome


func apply_armor_pierce(amount: float) -> float:
	return unit.apply_armor_pierce(amount) if unit != null else 0.0


func get_armor() -> float:
	if unit != null:
		return unit.attributes.get_final(AttributeSet.ARMOR)
	return 0.0


func attributes_proxy() -> AttributeSet:
	return unit.attributes if unit != null else null
