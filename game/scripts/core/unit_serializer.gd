class_name UnitSerializer
extends RefCounted
## UnitState 的序列化（拆自 unit_state.gd，A1 第五刀：只搬逻辑，字段名一字不改 → 存档兼容）。
## 唯一对外入口仍是 UnitState.to_dict() / load_from_dict()。


## 快照字典：字段名与历史存档完全一致（改名会破存档兼容）。
static func to_dict(unit: UnitState) -> Dictionary:
	var hediffs: Array = []
	for hediff: HediffInstance in unit._hediffs:
		hediffs.append(hediff.to_dict())
	return {
		"unit_id": unit.unit_id,
		"side": unit.side,
		"attributes": unit.attributes.to_dict(),
		"hp": unit._hp,
		"ap": unit._ap,
		"will": unit._will,
		"shield": unit._shield,
		"shield_skill_caps": unit._shield_skill_caps.duplicate(),
		"hediffs": hediffs,
		"is_downed": unit._is_downed,
		"downed_turns_left": unit._downed_turns_left,
		"is_retreating": unit._is_retreating,
		"is_dead": unit._is_dead,
		"on_overwatch": unit._on_overwatch,
		"main_weapon": unit._main_weapon_id,
		"side_weapon": unit._side_weapon_id,
		"held_weapon_slot": unit._held_weapon_slot,
		"armor": unit._armor_id,
		"armor_pierced": unit._armor_pierced,
		"pending_combo_shots": unit._pending_combo_shots,
		"gear": unit._gear_id,
		"skill_uses": unit._skill_uses.duplicate(true),
		"rank": unit.rank,
		"element": unit.element,
		"passives": unit._passives.duplicate(),
		"skill_cd": unit._skill_cd.duplicate(true),
		"flying": unit._flying,
		"flying_shots": unit._flying_shots,
		"scripted_idle": unit._scripted_idle,
		"carrying": unit._carry.carrying_id(),
		"carried_by": unit._carry.carried_by_id(),
		"carried_from_cell": [unit._carry.carried_from_cell().x, unit._carry.carried_from_cell().y],
		"survivor_turns_left": unit._survivor.turns_left(),
		"left_battle": unit._left_battle,
		"controlled_by": unit._controlled_by,
		"controlled_ids": unit._controlled_ids.duplicate(),
		"control_controller_side": unit._control_controller_side,
		"control_turns_left": unit._control_turns_left,
		"multi_shot_targets": unit._multi_shot_targets,
		"aura_hediff_id": unit._aura_hediff_id,
		"aura_hediff_ids": unit._aura_hediff_ids.duplicate(),
		"side_before_control": unit._side_before_control,
		"area_strikes": unit._pending_strikes.to_list(),
		"delayed_strike": unit._pending_strikes.delayed(),
		"taunt": unit._taunt.duplicate(true),
		"evasion_next_attack_bonus": unit._evasion_next_attack_bonus,
		"imbalance_loss_per_tile": unit._imbalance_loss_per_tile,
		"static_evasion_bonus": unit._static_evasion_bonus,
		"near_evasion": unit._near_evasion.duplicate(true),
		"focus_multipliers": unit._focus_multipliers.duplicate(),
		"focus_hits": unit._focus_hits.duplicate(true),
		"slip_ready": unit._slip_ready,
		"slip_active": unit._slip_active,
		"slip_terrain_prefixes": unit._slip_terrain_prefixes.duplicate(),
		"authority_era_turns": unit._authority_era_turns,
		"move_only_turn": unit._move_only_turn,
	}


## 读档（字段名与历史存档完全一致；旧档 area_strike 单条的迁移在 UnitPendingStrikes.load_from 里）
static func load_from_dict(unit: UnitState, data: Dictionary, definition_lookup: Callable) -> bool:
	unit.unit_id = int(data.get("unit_id", -1))
	unit.side = int(data.get("side", UnitState.Side.PLAYER))
	unit.attributes.load_from_dict(data.get("attributes", {}) as Dictionary)
	unit._hp = int(data.get("hp", 0))
	unit._ap = int(data.get("ap", 0))
	unit._will = float(data.get("will", 0.0))
	unit._shield = float(data.get("shield", 0.0))

	unit._shield_skill_caps.clear()
	for cap: Variant in (data.get("shield_skill_caps", []) as Array):
		unit._shield_skill_caps.append(float(cap))

	unit._hediffs.clear()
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
		unit._hediffs.append(hediff)
		unit._sync_hediff_modifier(hediff)

	unit._is_downed = bool(data.get("is_downed", false))
	unit._downed_turns_left = int(data.get("downed_turns_left", 0))
	unit._is_retreating = bool(data.get("is_retreating", false))
	unit._is_dead = bool(data.get("is_dead", false))
	unit._on_overwatch = bool(data.get("on_overwatch", false))
	unit._main_weapon_id = str(data.get("main_weapon", ""))
	unit._side_weapon_id = str(data.get("side_weapon", ""))
	var held_raw: String = str(data.get("held_weapon_slot", UnitState.HELD_SLOT_MAIN))
	unit._held_weapon_slot = UnitState.HELD_SLOT_SIDE if (held_raw == UnitState.HELD_SLOT_SIDE or held_raw == "secondary") else UnitState.HELD_SLOT_MAIN
	unit._armor_id = str(data.get("armor", ""))
	unit._armor_pierced = float(data.get("armor_pierced", 0.0))
	unit._pending_combo_shots = maxi(0, int(data.get("pending_combo_shots", 0)))
	unit._gear_id = str(data.get("gear", ""))
	# JSON 里整数会读成 float：技能次数/CD 是计数器，回填时必须还原成 int，
	# 否则「存前 int / 读回 float」会让逐项对拍永远差一格（2026-12-06 存档对拍实验抓到）。
	unit._skill_uses = unit._restore_int_fields(data.get("skill_uses", {}) as Dictionary,
		["uses_left", "uses_max"])
	unit.rank = str(data.get("rank", "Normal"))
	unit.element = str(data.get("element", ""))
	unit._passives.clear()
	for passive: Variant in (data.get("passives", []) as Array):
		unit._passives.append(str(passive))
	unit.restore_skill_cds(data.get("skill_cd", {}) as Dictionary)
	unit._flying = bool(data.get("flying", false))
	unit._flying_shots = int(data.get("flying_shots", -1))
	unit._scripted_idle = bool(data.get("scripted_idle", false))
	unit._survivor.set_turns(int(data.get("survivor_turns_left", -1)))
	unit._carry.load_fields(data)
	unit._left_battle = bool(data.get("left_battle", false))
	unit._controlled_by = int(data.get("controlled_by", -1))
	unit._control_controller_side = int(data.get("control_controller_side", UnitState.Side.PLAYER))
	unit._control_turns_left = int(data.get("control_turns_left", 0))
	unit._multi_shot_targets = maxi(1, int(data.get("multi_shot_targets", 1)))
	unit._aura_hediff_id = str(data.get("aura_hediff_id", ""))
	unit._aura_hediff_ids.clear()
	for raw_aura: Variant in (data.get("aura_hediff_ids", []) as Array):
		unit.note_aura_hediff(str(raw_aura))
	unit._side_before_control = int(data.get("side_before_control", -1))
	unit._controlled_ids.clear()
	for id: Variant in (data.get("controlled_ids", []) as Array):
		unit._controlled_ids.append(int(id))
	unit._pending_strikes.load_from(data)
	unit._pending_strikes.load_delayed_from(data)
	unit._taunt.clear()
	var taunt_raw: Variant = data.get("taunt", {})
	if taunt_raw is Dictionary and not (taunt_raw as Dictionary).is_empty():
		var taunt_dict: Dictionary = taunt_raw as Dictionary
		unit._taunt = {"source_id": int(taunt_dict.get("source_id", -1)), "label": str(taunt_dict.get("label", ""))}
	unit._evasion_next_attack_bonus = maxf(0.0, float(data.get("evasion_next_attack_bonus", 0.0)))
	unit._imbalance_loss_per_tile = maxi(0, int(data.get("imbalance_loss_per_tile", 0)))
	unit._static_evasion_bonus = maxf(0.0, float(data.get("static_evasion_bonus", 0.0)))
	unit._near_evasion.clear()
	var near_raw: Variant = data.get("near_evasion", {})
	if near_raw is Dictionary and not (near_raw as Dictionary).is_empty():
		var near_dict: Dictionary = near_raw as Dictionary
		var near_radius: float = float(near_dict.get("radius", 0.0))
		var near_bonus: float = float(near_dict.get("bonus", 0.0))
		if near_radius > 0.0 and near_bonus > 0.0:
			unit._near_evasion = {"radius": near_radius, "bonus": near_bonus}
	unit._focus_multipliers.clear()
	for raw_mult: Variant in (data.get("focus_multipliers", []) as Array):
		unit._focus_multipliers.append(maxf(1.0, float(raw_mult)))
	unit._focus_hits.clear()
	var hits_raw: Variant = data.get("focus_hits", {})
	if hits_raw is Dictionary:
		for key: Variant in (hits_raw as Dictionary).keys():
			unit._focus_hits[str(key)] = int((hits_raw as Dictionary)[key])
	unit._slip_ready = bool(data.get("slip_ready", false))
	unit._slip_active = bool(data.get("slip_active", false))
	unit._slip_terrain_prefixes.clear()
	for raw_prefix: Variant in (data.get("slip_terrain_prefixes", []) as Array):
		unit._slip_terrain_prefixes.append(str(raw_prefix))
	if unit._slip_active:
		unit.attributes.set_modifier("passive:jeremia_slip_speed", {AttributeSet.SPEED: 5.0}, {}, {})
	unit._authority_era_turns = maxi(0, int(data.get("authority_era_turns", 0)))
	unit._move_only_turn = bool(data.get("move_only_turn", false))
	if unit._is_dead or unit._is_retreating or unit._left_battle or unit._is_downed:
		unit._clear_pending_states()
	if unit._armor_pierced > 0.0:
		unit.attributes.set_modifier("armor_pierce", {AttributeSet.ARMOR: -unit._armor_pierced}, {}, {})
	return true

