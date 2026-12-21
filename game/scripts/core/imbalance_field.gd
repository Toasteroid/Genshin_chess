extends RefCounted
## 公用「失衡移动」被动结算场（阿廖莎【地形战术】后半段）：
##   自身在场时，敌人每次失衡移动按实际位移距离 × 每格扣血（默认 2 = 200% / 格）直接损失生命。
## 规则唯一入口：Displacement.displace 在移动完成后调用 on_displaced()。
## 所有击退/牵引/推挤（无论我方还是敌方技能）都走 Displacement → 自动触发本被动；
## 每格数值来自数据（PassiveSkills 读取技能 JSON 的 damage_per_tile → UnitState.imbalance_loss_per_tile）。
## 伤害走 UnitState.apply_direct_hp_loss（真实伤害：无视护盾/护甲；不叠加多个光环，取最高者）。

const BattleEventClass = preload("res://scripts/core/battle_event.gd")

var units: Array = []
var events: Array = []


func _init(p_units: Array = [], p_events: Array = []) -> void:
	units = p_units
	events = p_events


## 失衡移动完成：先记 MOVED，再按场上敌方光环结算 200%×距离 的真实伤害。
## 返回结算明细（可能为空）：[{owner_id, unit_id, tiles, damage, hp_damage}]
func on_displaced(grid: GridState, mover_id: int, from_cell: Vector2i, moved_tiles: int, source_label: String = "") -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if moved_tiles <= 0:
		return results
	var mover: UnitState = _unit_by_id(mover_id)
	if mover == null:
		return results
	if events != null:
		events.append(BattleEventClass.make(BattleEventClass.Kind.MOVED, mover_id))
	# 找出敌方阵营中、仍在场的最高每格失衡光环（同值取 unit_id 小者，确定性）
	var best_owner: UnitState = null
	var per_tile: int = 0
	for raw: Variant in units:
		var owner: UnitState = raw as UnitState
		if owner == null or owner == mover or not owner.is_active():
			continue
		if owner.side == mover.side:
			continue
		var rate: int = owner.imbalance_loss_per_tile()
		if rate <= 0:
			continue
		if rate > per_tile or (rate == per_tile and (best_owner == null or owner.unit_id < best_owner.unit_id)):
			per_tile = rate
			best_owner = owner
	if best_owner == null or per_tile <= 0:
		return results
	var amount: int = per_tile * moved_tiles
	var outcome: UnitState.DamageOutcome = mover.apply_direct_hp_loss(amount)
	var info: Dictionary = {
		"owner_id": best_owner.unit_id,
		"unit_id": mover_id,
		"tiles": moved_tiles,
		"damage": amount,
		"hp_damage": outcome.hp_damage,
	}
	results.append(info)
	if events != null and outcome.hp_damage > 0:
		# 沿用旧地形战术事件文本（vol3 训练要求 wait: DAMAGE unit=2 text=terrain_push）：
		# 伤害来源是光环持有者（阿廖莎），不是位移技能施放者。
		events.append(BattleEventClass.make(
			BattleEventClass.Kind.DAMAGE_DEALT, best_owner.unit_id, mover_id,
			float(outcome.hp_damage), "terrain_push", [], source_label))
	return results


func _unit_by_id(unit_id: int) -> UnitState:
	for raw: Variant in units:
		var unit: UnitState = raw as UnitState
		if unit != null and unit.unit_id == unit_id:
			return unit
	return null
