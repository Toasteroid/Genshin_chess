class_name SkillCatalog
extends RefCounted
## 表现层：技能栏的**唯一**声明处（UI-07）。
##
## 为什么集中在一个文件：
##   技能 → 图标 → 是否已实现 → 缺哪个 Action，这几件事如果散在按钮节点或场景里，
##   以后每加一个技能都要改三处。这里一张表说了算（AGENTS §8.6：单一职责 + 禁止硬编码）。
##
## 两类「不可用」要分清（用户口径 A-27：先摆齐后接线）：
##   · `implemented = false` → **还没做**（置灰 + 点击打日志指向任务号）；
##   · `implemented = true` 但当前局面不可用（没弹药 / 满弹匣 / 没武器）→ 也置灰，但这是**规则**造成的。
##
## 纯静态数据 + 纯判定函数：不持有状态，测试不需要节点树。

const MOVE: StringName = &"move"
const OVERWATCH: StringName = &"overwatch"
const MAIN_FIRE: StringName = &"main_weapon_fire"
const SUB_FIRE: StringName = &"sub_weapon_fire"
const MELEE_FIRE: StringName = &"melee_fire"
const CROUCH: StringName = &"squatdown"
const WAIT: StringName = &"wait"
const RESCUE: StringName = &"emergent_medical"
const RELOAD: StringName = &"reload"
const END_TURN: StringName = &"end_turn"
const DOOR: StringName = &"door"

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")


class Entry extends RefCounted:
	var id: StringName = &""
	var label: String = ""
	var icon_path: String = ""
	## 逻辑层是否已经有对应 Action；false 时按钮必须置灰并说明缺什么
	var implemented: bool = false
	## 未实现时指向 TASKS_BATTLE 的任务号（例："UI-20"），点击日志要打出来
	var missing_task: String = ""
	## 由装备授予的技能（T-108）才有：种类决定「点下去干什么」，不按技能名写死（A-04）
	var kind: StringName = &""
	## 角色技能条目（kind == "character" 时非空）
	var character_skill: CharacterSkill = null
	var granted: bool = false
	## 一场战斗的使用次数（0 = 不限）。按钮置灰文案由「技能已耗尽：不可用」统一负责
	var uses_max: int = 0
	var uses_left: int = 0
	var ap_cost: int = 1
	var ends_turn: bool = false
	## 治疗类技能在满血时的专用拒绝文案（来自配置，不写死在代码里）
	var deny_when_full: String = ""


## 技能表（顺序就是技能栏从左到右的顺序，见 玩家操控UI.md §1.2）。
static func entries() -> Array[Entry]:
	var out: Array[Entry] = [
		_make(MOVE, "移动", "move.png", true),
		_make(DOOR, "开门/关门", "open_door.png", true),
		_make(OVERWATCH, "监视", "overwatch.png", true),
		_make(MAIN_FIRE, "主武器射击", "main_weapon_fire.png", true),
		_make(SUB_FIRE, "副武器射击", "sub_weapon_fire.png", true),
		_make(MELEE_FIRE, "近战砍击", "melee_fire.png", true),
		_make(CROUCH, "蹲伏", "squatdown.png", true),
		_make(WAIT, "等待", "wait.png", true),
		_make(RESCUE, "协助撤退", "emergent_medical.png", true),
		_make(RELOAD, "换弹", "reload.png", true),
		_make(END_TURN, "结束回合", "endturn.png", true),
	]
	out[1].ap_cost = 0
	out[1].ends_turn = false
	return out


## 角色技能 → 技能栏条目（只暴露「已实现 + 主动」的技能；被动不占按钮）
static func character_entries(skills: Array[CharacterSkill]) -> Array[Entry]:
	var out: Array[Entry] = []
	for skill: CharacterSkill in skills:
		if not skill.implemented or skill.is_passive():
			continue
		var entry: Entry = Entry.new()
		entry.id = skill.id
		entry.label = skill.display_name
		entry.icon_path = skill.icon if not skill.icon.is_empty() else BattleStyleClass.skill_icon_path("main_weapon_fire.png")
		entry.implemented = true
		entry.kind = &"character"
		entry.ap_cost = skill.ap_cost
		entry.ends_turn = skill.ends_turn
		entry.character_skill = skill
		# 每场次数（如掷网 3 次）：按钮灰掉与「技能已耗尽」文案由 availability_of 现读 UnitState 判定
		entry.uses_max = skill.uses_per_battle
		out.append(entry)
	return out


## 角色技能 → 角色面板里的「被动」条目（用户 2026-12-05：帕拉萨提三个技能都是 passive，
## 面板原来只列主动技能，所以点开角色面板什么也看不到）。被动只展示、不可点击。
static func passive_entries(skills: Array[CharacterSkill]) -> Array[Entry]:
	var out: Array[Entry] = []
	for skill: CharacterSkill in skills:
		if not skill.implemented or not skill.is_passive():
			continue
		var entry: Entry = Entry.new()
		entry.id = skill.id
		entry.label = skill.display_name
		entry.icon_path = skill.icon if not skill.icon.is_empty() else BattleStyleClass.skill_icon_path("main_weapon_fire.png")
		entry.implemented = true
		entry.kind = &"passive"
		entry.ap_cost = 0
		entry.ends_turn = false
		entry.character_skill = skill
		entry.deny_when_full = ""
		out.append(entry)
	return out


static func _make(id: StringName, label: String, icon_file: String, implemented: bool,
		missing_task: String = "") -> Entry:
	var entry: Entry = Entry.new()
	entry.id = id
	entry.label = label
	entry.icon_path = BattleStyleClass.skill_icon_path(icon_file)
	entry.implemented = implemented
	entry.missing_task = missing_task
	return entry


static func entry_of(id: StringName) -> Entry:
	for entry: Entry in entries():
		if entry.id == id:
			return entry
	return null


## 已实现的技能数（终端状态应为 10：移动/监视/主武器/副武器/近战/蹲伏/等待/协助撤退/换弹/结束回合）
static func implemented_count() -> int:
	var n: int = 0
	for entry: Entry in entries():
		if entry.implemented:
			n += 1
	return n


## 装备授予的技能（T-108）：从**单位身上**的 grants 现读，次数是活的。
## 这样「用了一次就变灰」不需要额外同步 —— 次数只有 UnitState 一个真相。
static func granted_entries(unit: UnitState, registry: EquipmentRegistry) -> Array[Entry]:
	var out: Array[Entry] = []
	if unit == null or registry == null:
		return out
	var grants: Dictionary = unit.skill_grants()
	for raw_id: Variant in grants.keys():
		var grant: Dictionary = grants[raw_id] as Dictionary
		# 角色技能的「每场次数」登记（BattleScenario 写入 kind=character）只是 UnitState._skill_uses 的计数账本，
		# 不生成底部技能栏槽位：角色技能只由 character_entries() 进左下角角色技能面板。
		# 若在此生成同 id 的授予条目（character_skill 为空），hud.entry_of_skill 会先命中它 → availability_of 判「技能未实现」。
		if str(grant.get("kind", "")) == "character":
			continue
		var entry: Entry = Entry.new()
		entry.id = StringName(str(raw_id))
		entry.label = str(grant.get("label", entry.id))
		entry.icon_path = str(grant.get("icon", ""))
		entry.implemented = true
		entry.granted = true
		entry.kind = StringName(str(grant.get("kind", "")))
		entry.uses_max = int(grant.get("uses_max", grant.get("uses_per_battle", 0)))
		entry.uses_left = int(grant.get("uses_left", entry.uses_max))
		entry.ap_cost = int(grant.get("ap_cost", 1))
		entry.ends_turn = bool(grant.get("ends_turn", false))
		entry.deny_when_full = str(grant.get("deny_when_full", ""))
		out.append(entry)
	return out


## 按「条目」判可用性（装备授予的技能不在静态表里，只能按条目判）。
## 与 availability(id, ...) 的分工：这里是通用规则（次数 / 满血 / AP），那里是各技能的专属规则。
static func availability_of(
	entry: Entry,
	unit: UnitState,
	main_weapon: WeaponState,
	side_weapon: WeaponState,
	allies: Array = [],
	door_adjacent: bool = false,
	_door_open: bool = false
) -> Dictionary:
	if entry == null:
		return _state(false, false, "未知技能")
	if not entry.implemented:
		return _state(true, false, "未实现，见 TASKS_BATTLE %s" % entry.missing_task)
	if unit == null or not unit.is_active():
		return _state(true, false, "单位无法行动")
	# A-27 / 用户口径：场次限用的技能用完后按钮灰掉，并且**说清原因**。
	# 次数只有 UnitState 一个真相 —— 这里**现读**，不能用建按钮时的快照
	# （否则「用了一次」要等下一次重建技能栏才变灰）。
	if entry.uses_max > 0:
		var uses_left_now: int = unit.skill_uses_left(entry.id)
		if uses_left_now == 0:
			return _state(true, false, "技能已耗尽：不可用")
	if entry.kind == &"character":
		var skill: CharacterSkill = entry.character_skill
		if skill == null or not skill.implemented:
			return _state(false, false, "技能未实现")
		if unit == null:
			return _state(true, false, "没有行动单位")
		var cd: int = unit.get_skill_cd(skill.id)
		if cd > 0:
			return _state(true, false, "冷却中（%d 回合）" % cd)
		if skill.require_ap >= 0 and unit.get_ap() != skill.require_ap:
			return _state(true, false, "AP 必须恰好为 %d（当前 %d）" % [skill.require_ap, unit.get_ap()])
		if not ApEconomy.can_purchase(unit.get_ap(), ApEconomy.fixed_cost(skill.ap_cost, skill.ends_turn)):
			return _state(true, false, "AP 不足（需要 %d）" % skill.ap_cost)
		return _state(true, true, "")
	match entry.kind:
		&"heal":
			# 只要**有人**需要包扎就能点：自己受伤，或者同阵营有存活且未满血的队友
			if not _any_healable_target(unit, allies):
				var deny: String = entry.deny_when_full
				if deny.is_empty():
					deny = "血量已满"
				return _state(true, false, deny)
			if unit.get_ap() < entry.ap_cost:
				return _state(true, false, "AP 不足")
			return _state(true, true, "")
		&"throw":
			# 投掷小道具：次数在上方已统一判定；这里只校验 AP（射程/落点由选格模式与动作层判）
			if unit.get_ap() < entry.ap_cost:
				return _state(true, false, "AP 不足")
			return _state(true, true, "")
	if entry.granted:
		return _state(true, true, "")
	return availability(entry.id, unit, main_weapon, side_weapon, door_adjacent)


## 当前局面下这个技能该不该显示 / 能不能点。
## 返回 { visible: bool, enabled: bool, reason: String }，reason 只在不可用时非空。
## **纯判定**：不改状态、不查棋盘（瞄准合法性由 AttackPreview 管）。
static func availability(
	id: StringName,
	unit: UnitState,
	main_weapon: WeaponState,
	side_weapon: WeaponState,
	door_adjacent: bool = false
) -> Dictionary:
	var entry: Entry = entry_of(id)
	if entry == null:
		return _state(false, false, "未知技能")
	if not entry.implemented:
		return _state(true, false, "未实现，见 TASKS_BATTLE %s" % entry.missing_task)
	if unit == null or not unit.is_active():
		return _state(true, false, "单位无法行动")
	var ap: int = unit.get_ap()
	match id:
		DOOR:
			if not door_adjacent:
				return _state(false, false, "附近没有门（周围 8 格）")
			return _state(true, true, "")
		MOVE:
			return _state(true, ap > 0, "" if ap > 0 else "AP 不足")
		OVERWATCH:
			# 用户 2026-12-30 第 2 轮 bug 1（监视口径）：任意远程武器（主/副任一）即可监视；
			# 优先远程主武器，主武器近战则用远程副武器；两者都不是远程 → 按钮保留但置灰。
			var ow_weapon: WeaponState = overwatch_weapon(main_weapon, side_weapon)
			if ow_weapon == null:
				return _state(true, false, "监视不可用：该角色未装备远程武器")
			if ap < 1:
				return _state(true, false, "AP 不足")
			if ow_weapon.available_shots() <= 0:
				return _state(true, false, "没有弹药")
			return _state(true, true, "")
		MAIN_FIRE:
			if main_weapon == null or main_weapon.definition == null:
				return _state(false, false, "没有主武器")
			# R-10：欠一次连击时，主武器射击是 0 AP 的，AP=0 也能点（点敌人触发连击）
			if unit.has_combo_shot():
				return _state(true, true, "可连击（0 AP）")
			if ap < 1:
				return _state(true, false, "AP 不足")
			if main_weapon.available_shots() <= 0:
				return _state(true, false, "没有弹药，需要换弹")
			return _state(true, true, "")
		MELEE_FIRE:
			var melee: WeaponState = _melee_weapon(main_weapon, side_weapon)
			if melee == null:
				return _state(false, false, "没有近战武器")
			return _state(true, ap >= 1, "" if ap >= 1 else "AP 不足")
		WAIT:
			return _state(true, true, "")
		RELOAD:
			# 换弹目标（用户 2026-12-30 bug 4）：优先当前手持武器，其次主/副武器里「需要换弹」的那把。
			# 旧逻辑只认最近一次开火的槽位 → 副武器打空后若最后开火的是主武器，换弹永远指向满弹夹的主武器。
			var held: WeaponState = _held_weapon(unit, main_weapon, side_weapon)
			var target: WeaponState = reload_target(unit, main_weapon, side_weapon)
			# 没有需要换弹的武器时：手持本身就是可换弹武器 → 可见但置灰「弹匣是满的」；
			# 手持近战/无限弹药（且其他槽都满弹）→ 维持旧口径「这把武器不需要换弹」（技能栏隐藏该槽）。
			if not is_reloadable(held) and target == null:
				return _state(false, false, "这把武器不需要换弹")
			if ap < 1:
				return _state(true, false, "AP 不足")
			if target == null:
				return _state(true, false, "弹匣是满的")
			return _state(true, true, "")
		SUB_FIRE:
			# 副武器射击：1 AP、不结束回合（R-27）。没有副武器/近战副武器都不显示
			if side_weapon == null or side_weapon.definition == null \
					or side_weapon.definition.is_melee():
				return _state(false, false, "没有可用的副武器")
			if ap < 1:
				return _state(true, false, "AP 不足")
			if side_weapon.available_shots() <= 0:
				return _state(true, false, "副武器没有弹药")
			return _state(true, true, "")
		CROUCH:
			# 蹲伏：全部剩余 AP + 结束回合（R-26）；已经蹲着就不给点
			if unit.is_crouched():
				return _state(true, false, "已经在蹲伏")
			return _state(true, ap >= 1, "" if ap >= 1 else "AP 不足")
		RESCUE:
			# 协助撤退：目标合法性（相邻 + 倒地）需要棋盘信息，由场景判定并给 HUD 提示
			return _state(true, ap >= 1, "" if ap >= 1 else "AP 不足")
		END_TURN:
			return _state(true, true, "")
	return _state(false, false, "未实现")


## 是否存在**可治疗**的目标：自己未满血，或同阵营存活单位未满血。
static func _any_healable_target(unit: UnitState, allies: Array) -> bool:
	if unit == null:
		return false
	if unit.get_hp() < unit.get_max_hp():
		return true
	for raw: Variant in allies:
		var ally: UnitState = raw as UnitState
		if ally == null or ally.unit_id == unit.unit_id:
			continue
		if ally.side != unit.side or not ally.is_active():
			continue
		if ally.get_hp() < ally.get_max_hp():
			return true
	return false


## 这把武器是否是远程武器（有定义且不是近战）。
static func is_ranged_weapon(weapon: WeaponState) -> bool:
	return weapon != null and weapon.definition != null and not weapon.definition.is_melee()


## 监视使用的武器（用户 2026-12-30 第 2 轮 bug 1）：委托核心唯一口径 ReactionRegistry.pick_ranged_weapon。
static func overwatch_weapon(main_weapon: WeaponState, side_weapon: WeaponState) -> WeaponState:
	return ReactionRegistry.pick_ranged_weapon(main_weapon, side_weapon)


## 这把武器是否属于「可换弹」类型（有弹匣的远程武器）。
static func is_reloadable(weapon: WeaponState) -> bool:
	return weapon != null and weapon.definition != null \
		and not weapon.definition.is_melee() and not weapon.has_infinite_ammo()


## 换弹目标（唯一口径，用户 2026-12-30 bug 4）：依次看 当前手持 → 主武器 → 副武器，取第一把「可换弹且需要换弹」的；
## 都不需要换弹返回 null（调用方按「弹匣是满的」处理）。
static func reload_target(unit: UnitState, main_weapon: WeaponState, side_weapon: WeaponState) -> WeaponState:
	var held: WeaponState = _held_weapon(unit, main_weapon, side_weapon)
	for candidate: WeaponState in [held, main_weapon, side_weapon]:
		if is_reloadable(candidate) and candidate.needs_reload():
			return candidate
	return null


## 当前手持武器：按 UnitState.held_weapon_slot 取主/副武器（与 BattleScenario.held_weapon_of 同一规则）。
static func _held_weapon(unit: UnitState, main_weapon: WeaponState, side_weapon: WeaponState) -> WeaponState:
	if unit != null and unit.held_weapon_slot() == UnitState.HELD_SLOT_SIDE:
		return side_weapon
	return main_weapon


## 主/副武器里的那把手持近战（没有则 null）。
static func _melee_weapon(main_weapon: WeaponState, side_weapon: WeaponState) -> WeaponState:
	for weapon: WeaponState in [main_weapon, side_weapon]:
		if weapon != null and weapon.definition != null and weapon.definition.is_melee():
			return weapon
	return null


static func _state(visible: bool, enabled: bool, reason: String) -> Dictionary:
	return {"visible": visible, "enabled": enabled, "reason": reason}
