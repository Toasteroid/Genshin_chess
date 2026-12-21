extends SceneTree
## 2026-12-20：护盾削减反馈验收。
##   ① 攻击确实削减护盾（不扣 HP）；护盾归零发 SHIELD_BROKEN；溢出部分才扣 HP；
##   ② 逐发发出 SHIELD_DAMAGED（银灰色 -X），与 SHOT_RESOLVED（红色 HP -X / MISS）分离；
##   ③ 不能再把护盾命中当成 MISS / 无文字。
const UnitState = preload("res://scripts/core/unit_state.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const AttackActionClass = preload("res://scripts/core/attack_action.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const DeterministicRng = preload("res://scripts/systems/rng/deterministic_rng.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")
const FloatTextLayer = preload("res://scripts/ui/battle/float_text_layer.gd")
const FloatTextComponents = preload("res://scripts/ui/battle/float_text_components.gd")
const CombatEvasion = preload("res://scripts/systems/combat/evasion.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance
var _weapons: WeaponRegistry


func _initialize() -> void:
	print("=== 护盾削减事件 / 飘字 ===")
	_balance = CombatBalance.load_from()
	_weapons = WeaponRegistry.new()
	_weapons.load_all()
	_test_attack_resolver_shield()
	_test_event_to_float_text()
	_test_rocket_shield()
	_test_tower_evasion_expected()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _unit(p_id: int, p_side: int, hp: int = 10, extra: Dictionary = {}) -> UnitState:
	var config: Dictionary = {
		"id": "shield_probe_%d" % p_id,
		"level1": {"HP": hp, "SPEED": 6, "MOTIVE": 100, "WILL": 40, "SHOOT": 1.0, "STRIKE": 1.0},
		"level2": {"DEF": 0, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "ARMOR": 0, "SHIELD": 0, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {},
		"equipment": {"main": "sword_01", "side": "", "armor": null, "gear": null},
	}
	for section: String in extra.keys():
		var part: Dictionary = config[section] as Dictionary
		var src: Dictionary = extra[section] as Dictionary
		for key: String in src.keys():
			part[key] = src[key]
	var unit: UnitState = UnitState.new()
	unit.setup(p_id, p_side, config)
	return unit


func _cell_kind_open(_cell: Vector2i) -> int:
	return CellKind.Type.OPEN


func _run_attack(attacker: UnitState, defender: UnitState, weapon_id: String) -> Array:
	var events: Array = []
	attacker.set_ap(2)
	var weapon = _weapons.create_state(weapon_id)
	var action = AttackActionClass.new(
		attacker, defender, weapon, Vector2i(1, 1), Vector2i(2, 1), false,
		Callable(self, "_cell_kind_open"), _balance, DeterministicRng.new(7), events,
		ApEconomy.fixed_cost(1, false))
	action.step()
	return events


func _events_of(events: Array, kind: int) -> Array:
	var out: Array = []
	for raw: Variant in events:
		var e: BattleEvent = raw as BattleEvent
		if e != null and e.kind == kind:
			out.append(e)
	return out


func _test_attack_resolver_shield() -> void:
	# 枪：3 伤害打完护盾（12→9），HP 不变
	var attacker: UnitState = _unit(1, UnitState.Side.PLAYER)
	var defender: UnitState = _unit(2, UnitState.Side.ENEMY, 10, {"level2": {"SHIELD": 12}})
	_check("护盾初始 12", absf(defender.get_shield() - 12.0) < 0.001 and defender.get_hp() == 10)
	var events: Array = _run_attack(attacker, defender, "standard_pistol")
	_check("枪命中护盾：护盾 12→9，HP 10 不变（护盾 %.1f / HP %d）" % [defender.get_shield(), defender.get_hp()],
		absf(defender.get_shield() - 9.0) < 0.001 and defender.get_hp() == 10)
	var shots: Array = _events_of(events, BattleEvent.Kind.SHOT_RESOLVED)
	var shields: Array = _events_of(events, BattleEvent.Kind.SHIELD_DAMAGED)
	var misses: Array = []
	for e: BattleEvent in shots:
		if e.text == "miss":
			misses.append(e)
	_check("护盾命中发 SHIELD_DAMAGED 3（%d 条），不是 MISS（miss=%d）" % [shields.size(), misses.size()],
		shields.size() == 1 and absf((shields[0] as BattleEvent).amount - 3.0) < 0.001
		and misses.is_empty() and shots.size() == 1 and (shots[0] as BattleEvent).text == "hit")
	_check("护盾命中不产生红色 HP 飘字（SHOT_RESOLVED amount=0）", (shots[0] as BattleEvent).amount == 0.0)
	_check("未破盾时不发 SHIELD_BROKEN", _events_of(events, BattleEvent.Kind.SHIELD_BROKEN).is_empty())

	# 剑 7 打 6 盾 + 10 HP：盾 6→0、HP 10→9，破盾 + 溢出 HP 都要有事件
	var atk2: UnitState = _unit(3, UnitState.Side.PLAYER)
	var def2: UnitState = _unit(4, UnitState.Side.ENEMY, 10, {"level2": {"SHIELD": 6}})
	var events2: Array = _run_attack(atk2, def2, "sword_01")
	_check("溢出伤害：盾 6→0、HP 10→9（盾 %.1f / HP %d）" % [def2.get_shield(), def2.get_hp()],
		absf(def2.get_shield()) < 0.001 and def2.get_hp() == 9)
	var sh2: Array = _events_of(events2, BattleEvent.Kind.SHIELD_DAMAGED)
	var brk2: Array = _events_of(events2, BattleEvent.Kind.SHIELD_BROKEN)
	var shot2: Array = _events_of(events2, BattleEvent.Kind.SHOT_RESOLVED)
	_check("溢出：SHIELD_DAMAGED 6 + SHIELD_BROKEN + SHOT_RESOLVED HP 1",
		sh2.size() == 1 and absf((sh2[0] as BattleEvent).amount - 6.0) < 0.001
		and brk2.size() == 1 and shot2.size() == 1 and absf((shot2[0] as BattleEvent).amount - 1.0) < 0.001)
	# 完全被护甲挡下（伤害 0）但有护盾？ 盾仍应被削减 0 -> 不出盾伤事件；不产生 MISS
	# 纯破盾（无溢出）：4 伤害打 4 盾，HP 不变
	var atk3: UnitState = _unit(5, UnitState.Side.PLAYER)
	var def3: UnitState = _unit(6, UnitState.Side.ENEMY, 10, {"level2": {"SHIELD": 4}})
	var events3: Array = _run_attack(atk3, def3, "standard_pistol") # 3 伤害
	# second hit: 1 shield left, 3 dmg -> 1 shield + 2 hp
	var events3b: Array = _run_attack(atk3, def3, "standard_pistol")
	_check("连续命中：第一发盾 4→1，第二发盾 1→0 + HP 10→8（盾 %.1f / HP %d）" % [def3.get_shield(), def3.get_hp()],
		absf(def3.get_shield()) < 0.001 and def3.get_hp() == 8)
	_check("第二发同时有 SHIELD_BROKEN 与 SHIELD_DAMAGED（1）与 HP 事件（2）",
		_events_of(events3, BattleEvent.Kind.SHIELD_DAMAGED).size() == 1
		and _events_of(events3b, BattleEvent.Kind.SHIELD_BROKEN).size() == 1
		and _events_of(events3b, BattleEvent.Kind.SHIELD_DAMAGED).size() == 1
		and absf((_events_of(events3b, BattleEvent.Kind.SHIELD_DAMAGED)[0] as BattleEvent).amount - 1.0) < 0.001
		and absf((_events_of(events3b, BattleEvent.Kind.SHOT_RESOLVED)[0] as BattleEvent).amount - 2.0) < 0.001)


func _test_event_to_float_text() -> void:
	var layer: FloatTextLayer = FloatTextLayer.new()
	get_root().add_child(layer)
	# 走事件对象（与 BattlePresenter 同源：事件字段 → 飘字）
	var ev_shield: BattleEvent = BattleEvent.make(BattleEvent.Kind.SHIELD_DAMAGED, 1, 2, 3.0, "shield_damage")
	var ev_break: BattleEvent = BattleEvent.make(BattleEvent.Kind.SHIELD_BROKEN, 1, 2, 0.0, "shield_broken")
	var ev_hp: BattleEvent = BattleEvent.make(BattleEvent.Kind.SHOT_RESOLVED, 1, 2, 2.0, "hit")
	for ev: BattleEvent in [ev_shield, ev_break, ev_hp]:
		layer.on_event(ev.kind, ev.amount, Vector2(20, 20), ev.text)
	var texts: PackedStringArray = layer.recent_texts()
	var entries: Array[Dictionary] = layer.entries()
	var has_shield_color: bool = false
	var has_red: bool = false
	for entry: Dictionary in entries:
		var col: Color = entry["color"] as Color
		if str(entry["text"]) == "-3":
			has_shield_color = col.r > 0.65 and col.g > 0.65 and col.b > 0.70 and col.b >= col.r
		if str(entry["text"]) == "-2":
			has_red = col.r > 0.85 and col.r > col.g
	_check("事件流飘字：银灰盾伤 -3 + 破盾 + 红色 HP -2（%s）" % str(texts),
		texts.has("-3") and texts.has("破盾") and texts.has("-2") and has_shield_color and has_red)
	layer.queue_free()


## 用户报「塔卫闪避异常高」的数值复核：设计 DEF=13 → 基础闪避 24.5%，不是“几乎必闪”。
## 其余闪避只能来自掩体（非探身半掩体 +20%；监视探身+不可通过掩体 +40% 封顶 64.5%）
## 与武器穿透（def_pen）；塔卫被动「如磐石一般」只加 DIM，不加闪避/DEF。
func _test_tower_evasion_expected() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/units/fatui_towerguard.json")) as Dictionary
	var def_value: float = float((raw.get("level2", {}) as Dictionary).get("DEF", 0.0))
	var base: float = CombatEvasion.defense_evasion(def_value, _balance.defense_softness)
	var half: float = CombatEvasion.total_evasion(def_value, _balance.cover_half, 0.0, _balance.defense_softness, _balance.evasion_min, _balance.evasion_max)
	var full_exposed: float = CombatEvasion.total_evasion(def_value, _balance.cover_full, 0.0, _balance.defense_softness, _balance.evasion_min, _balance.evasion_max)
	var pierced: float = CombatEvasion.total_evasion(def_value, 0.0, 0.10, _balance.defense_softness, _balance.evasion_min, _balance.evasion_max)
	_check("塔卫 DEF=13 → 基础闪避 %.2f%%（不是异常高）" % (base * 100.0),
		absf(def_value - 13.0) < 0.001 and absf(base - 13.0 / 53.0) < 0.001)
	_check("塔卫闪避上限：半掩体 %.2f%% / 探身全掩体 %.2f%%（低于“几乎不可命中”）" % [half * 100.0, full_exposed * 100.0],
		absf(half - (base + 0.20)) < 0.001 and absf(full_exposed - (base + 0.40)) < 0.001
		and full_exposed < 0.65)
	_check("def_pen 0.10 会把基础闪避压到 %.2f%%" % (pierced * 100.0), absf(pierced - (base - 0.10)) < 0.001)
	var bulwark: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hediffs/towerguard_bulwark.json")) as Dictionary
	var flat: Dictionary = (bulwark.get("flat_per_stack", {}) as Dictionary) if bulwark is Dictionary else {}
	_check("塔卫增益「如磐石一般」只加 SHOOT_DIM/STRIKE_DIM，不含 DEF/闪避",
		not flat.has("DEF") and not flat.has("EVASION") and flat.has("SHOOT_DIM") and flat.has("STRIKE_DIM"))


func _test_rocket_shield() -> void:
	var RocketBurstActionClass = load("res://scripts/core/rocket_burst_action.gd") as GDScript
	var caster: UnitState = _unit(11, UnitState.Side.ENEMY)
	caster.set_ap(2)
	var target: UnitState = _unit(12, UnitState.Side.PLAYER, 10, {"level2": {"SHIELD": 4}})
	# RocketBurstAction 与 AttackAction 共用 VolleyEvents.emit_shot 的通用出口（护盾归零样例）。
	var events: Array = []
	var VolleyEventsClass = load("res://scripts/core/volley_events.gd") as GDScript
	VolleyEventsClass.emit_shot(events, 11, 12, true, 0.0, 2.0, true)
	_check("emit_shot（护盾归零）：SHIELD_DAMAGED 2 + SHIELD_BROKEN + SHOT_RESOLVED 0/hit",
		events.size() == 3 and (events[0] as BattleEvent).kind == BattleEvent.Kind.SHIELD_DAMAGED
		and (events[1] as BattleEvent).kind == BattleEvent.Kind.SHIELD_BROKEN
		and (events[2] as BattleEvent).kind == BattleEvent.Kind.SHOT_RESOLVED
		and (events[2] as BattleEvent).text == "hit" and (events[2] as BattleEvent).amount == 0.0)
