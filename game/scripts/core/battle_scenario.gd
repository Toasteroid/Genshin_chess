class_name BattleScenario
extends RefCounted

const DevModeClass = preload("res://scripts/core/dev_mode.gd")
## 逻辑层：把一份 JSON 战斗配置装配成「可以直接开打」的对象。
##
## 职责：读配置 → 建 GridState（格子类型 + 单位落格）→ 建 UnitState → 建武器实例 → 建随机流。
## **不含任何战斗规则**，也不在运行期持有战斗状态：
##   棋盘的唯一所有者仍是 GridState，单位状态的唯一所有者仍是 UnitState（A-17）。
##
## 为什么需要它：
##   此前每场战斗的单位都是测试里手搓的（见 test_battle_session.gd），
##   没法从配置装配一场 3v3，AI 的验收（headless 3v3 双方自动打完）就无从谈起。
##   T-104「角色配置加载器」目前只做最小可用版：单位配置 + 战斗场景配置两层。
##
## 数据约定（单文件关卡：见 data/maps/*.json 里带 units 的文件）：
##   grid_size / seed / cells[] / units[]
##   每个 unit：unit_id、side（PLAYER|ENEMY）、config（data/units/<name>.json）、
##             cell、main_weapon / side_weapon / armor（可省略，回落到单位配置的 equipment）
##             level1_override 可选，仅供测试场景微调（例如固定行动轴顺序）
##
## 装配出错不抛异常、不半途崩：全部记进 errors，调用方用 has_errors() 判断。


const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const ContentRegistryClass = preload("res://scripts/systems/assembly/content_registry.gd")
const ScenarioReaderClass = preload("res://scripts/systems/assembly/scenario_reader.gd")

const UNITS_DIR: String = "res://data/units/"
const DEFAULT_SEED: int = 1
const DEFAULT_GRID: Vector2i = Vector2i(20, 20)


var id: String = ""
var grid: GridState = null
var units: Array[UnitState] = []
var errors: Array[String] = []

var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _seed: int = DEFAULT_SEED
var _main_weapons: Dictionary = {}
var _side_weapons: Dictionary = {}
var _by_id: Dictionary = {}
## int -> Vector2i：配置里写的出生格，adopt_grid() 用它把单位重新落格
var _spawn_cells: Dictionary = {}
## int -> String：角色定位（shield / strike / support），决定用哪种头像框
## 靶子（可破坏道具）：唯一状态所有者是 TargetState；剧本/表现层只读它
var targets: TargetState = null
## unit_id -> 单位配置（skills 等原始数据；角色技能读取用）
var _unit_configs: Dictionary = {}
## 章节作用域（战斗装配期只允许本卷 + shared；null = 不做作用域检查，测试/工具场景）。
var volume_scope = null
var _character_skills: Dictionary = {}
## 关卡级单位限制（config_id -> {actions: [...], skills: {only/except/extra}}）。
## 内容只声明数据，执行必须在公用装配层（AGENTS §12：地图不写规则）。
var _restrictions: Dictionary = {}
## 装饰性巡逻路线（unit_id -> {path: Array[Vector2i], stride, index}），数据来自关卡 units 条目的 patrol。
var _patrols: Dictionary = {}
## 撤离区格子（第二关救援；空 = 本关没有撤离区）
var _extraction: Array[Vector2i] = []
## 剧本待机单位 id（script.idle_units）：装配期读入，单位建好后统一打标
var _script_idle_ids: Array[int] = []
var _ai_profile_ids: Dictionary = {}
var ai_state: AiTacticalState = AiTacticalState.new()
## P4.1：AI 决策诊断环形缓冲（每场战斗独立；唯一写入入口 AiDriver；不进快照/悔棋/存档）
var ai_decision_log: AiDecisionLog = AiDecisionLog.new()
var _ai_tactics: AiTacticalStore = AiTacticalStore.new()
## 敌方技能动作取 HediffDefinition（场景装配时注入；逻辑层不引用 UI）
var hediff_lookup: Callable = Callable()
## 地形贴图名查询（cell -> 地形名；BattleScene 装配时注入 MapData.terrain_name_at）。
## 只读查询，供脚底抹油（浅水/沙地）这类地形规则使用；缺失时不判定（并会在装配时留日志）。
var terrain_lookup: Callable = Callable()
## 关卡/波次条目上的 start_hediffs（如军事演习）：装配时先记下，等 hediff_lookup 可用再挂。
var _pending_start_hediffs: Dictionary = {}
var _roles: Dictionary = {}
## int -> String：头像资源名（对应 assets/ui/avatar/avatar_pic/<name>.png）
var _avatars: Dictionary = {}
## int -> String：显示用单位名（来自单位配置的 name），供信息面板显示
var _names: Dictionary = {}
## T-103：反应注册表（make_session 时建立，与 session.rng 共用同一条随机流）
var _reactions: ReactionRegistry = null
## T-109：装备注册表（装配时建立；护具折算与特殊装备授权都在装配期做）
var _equipment: EquipmentRegistry = null


# ---------------------------------------------------------------- 装配入口

static func from_json(path: String, balance: CombatBalance, registry: WeaponRegistry) -> BattleScenario:
	var data: Dictionary = ContentRegistryClass.load_level_json(path)
	var scenario: BattleScenario = BattleScenario.new()
	scenario._balance = balance
	scenario._registry = registry
	if data.is_empty():
		scenario.errors.append("场景配置读取失败或不是 JSON 对象：%s" % path)
		return scenario
	scenario._build(data)
	scenario.id = str(data.get("id", path.get_file().get_basename()))
	return scenario


static func from_dict(data: Dictionary, balance: CombatBalance, registry: WeaponRegistry) -> BattleScenario:
	var scenario: BattleScenario = BattleScenario.new()
	scenario._balance = balance
	scenario._registry = registry
	scenario._build(data)
	scenario.id = str(data.get("id", ""))
	return scenario


func has_errors() -> bool:
	return not errors.is_empty()


func seed_value() -> int:
	return _seed


# ---------------------------------------------------------------- 查询

func unit_by_id(unit_id: int) -> UnitState:
	return _by_id.get(unit_id, null) as UnitState


func units_of_side(side: int) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for unit: UnitState in units:
		if unit.side == side:
			out.append(unit)
	return out


## 角色定位：shield（盾卫）/ strike（输出）/ support（辅助）。缺省为空串。
func role_of(unit_id: int) -> String:
	return str(_roles.get(unit_id, ""))


## 单位显示名（来自单位配置 name）。缺省返回 `u<id>`。
func name_of(unit_id: int) -> String:
	var stored: String = str(_names.get(unit_id, ""))
	return stored if not stored.is_empty() else "u%d" % unit_id


## 头像资源名（不含路径与扩展名）。缺省为空串。
func avatar_of(unit_id: int) -> String:
	return str(_avatars.get(unit_id, ""))


## int -> UnitState 的查找器，供 OverwatchModule / WillBroadcaster 等注入使用。
func lookup() -> Callable:
	return func(unit_id: int) -> UnitState:
		return unit_by_id(unit_id)


## 装饰性巡逻：该单位的路线（空 = 不巡逻）。
func patrol_plan_of(unit_id: int) -> Dictionary:
	var plan: Variant = _patrols.get(unit_id, {})
	return plan as Dictionary if plan is Dictionary else {}


func set_patrol_index(unit_id: int, index: int) -> void:
	if not _patrols.has(unit_id):
		return
	var plan: Dictionary = _patrols[unit_id] as Dictionary
	plan["index"] = index
	_patrols[unit_id] = plan


## 撤离区格子（第二关救援）：场景据此常驻高亮并把幸存者自动撤走。
func extraction_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _extraction:
		out.append(cell)
	return out


func _read_patrol_path(block: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var raw: Variant = block.get("path", [])
	if not (raw is Array):
		return out
	for entry: Variant in (raw as Array):
		if entry is Array and (entry as Array).size() == 2:
			out.append(Vector2i(int((entry as Array)[0]), int((entry as Array)[1])))
	return out


## 关卡级单位限制：禁用的动作 id（如 main_fire / rescue）—— 意图层点到时必须给出可见拒绝。
func forbidden_actions_of(unit_id: int) -> Array[String]:
	var out: Array[String] = []
	var block: Dictionary = restriction_of(unit_id)
	for raw: Variant in (block.get("actions", []) as Array):
		out.append(str(raw))
	return out


func is_action_forbidden(unit_id: int, action_id: String) -> bool:
	return forbidden_actions_of(unit_id).has(action_id)


## 该单位的关卡级限制（按单位配置 id 查；没配 = 空字典）。
func restriction_of(unit_id: int) -> Dictionary:
	var config: Dictionary = _unit_configs.get(unit_id, {}) as Dictionary
	var config_id: String = str(config.get("id", ""))
	if config_id.is_empty():
		return {}
	var block: Variant = _restrictions.get(config_id, {})
	return block as Dictionary if block is Dictionary else {}


## 关卡级技能限制：only（白名单，可含单位本来没有的技能）/ except（黑名单）/ extra（额外授予）。
## 返回新数组：不动单位配置本身，重试/换关不会互相污染。
func _apply_skill_restrictions(unit_id: int, base: Array[CharacterSkill]) -> Array[CharacterSkill]:
	var block: Dictionary = restriction_of(unit_id)
	if block.is_empty():
		return base
	var skills_block: Dictionary = block.get("skills", {}) as Dictionary
	if skills_block.is_empty():
		return base
	# only 的语义：**写了这个键就是白名单**（空数组 = 什么都不给）。
	# 没写 only 时才回落「base 减去 except」—— 否则「只给一个技能」得靠列黑名单，很容易漏。
	var has_only: bool = skills_block.has("only")
	var only: Array = skills_block.get("only", []) if skills_block.get("only", []) is Array else []
	var except: Array = skills_block.get("except", []) if skills_block.get("except", []) is Array else []
	var out: Array[CharacterSkill] = []
	if not has_only:
		for skill: CharacterSkill in base:
			if not except.has(str(skill.id)):
				out.append(skill)
	else:
		for raw: Variant in only:
			var wanted: String = str(raw)
			if except.has(wanted):
				continue
			var found: CharacterSkill = null
			for skill: CharacterSkill in base:
				if str(skill.id) == wanted:
					found = skill
					break
			if found == null:
				found = _load_extra_skill(wanted)
			if found == null:
				errors.append("restrictions：技能读取失败 %s" % wanted)
				continue
			out.append(found)
	for raw_extra: Variant in (skills_block.get("extra", []) as Array):
		var extra_id: String = str(raw_extra)
		if except.has(extra_id):
			continue
		var extra: CharacterSkill = _load_extra_skill(extra_id)
		if extra == null:
			errors.append("restrictions.extra 技能读取失败：%s" % extra_id)
			continue
		out.append(extra)
	return out


## 额外授予的技能同样要过章节作用域：vol2 的技能不能被 vol1 借用（V2 语义在运行期也成立）。
func _load_extra_skill(skill_id: String) -> CharacterSkill:
	if skill_id.is_empty():
		return null
	if volume_scope != null and not volume_scope.allows_content("skills", skill_id):
		errors.append("restrictions 技能越界：%s（不属于本卷）" % skill_id)
		return null
	var data: Dictionary = ContentRegistryClass.load_skill(skill_id)
	if data.is_empty():
		return null
	return CharacterSkill.from_dict(data)


## 角色技能（从单位配置解析并缓存；纯数据）
func character_skills_of(unit_id: int) -> Array[CharacterSkill]:
	if _character_skills.has(unit_id):
		return _character_skills[unit_id] as Array[CharacterSkill]
	var out: Array[CharacterSkill] = []
	var config: Dictionary = _unit_configs.get(unit_id, {}) as Dictionary
	if not config.is_empty():
		var errors: Array[String] = []
		out = CharacterSkill.read_all(config, errors)
		for message: String in errors:
			push_error("BattleScenario: 角色技能解析：%s" % message)
	out = _apply_skill_restrictions(unit_id, out)
	_character_skills[unit_id] = out
	# 角色技能自带的「每场战斗 N 次」登记到单位状态（供 AI/未来 UI 共用）。
	var skill_owner: UnitState = _by_id.get(unit_id, null) as UnitState
	if skill_owner != null:
		for skill: CharacterSkill in out:
			if skill.uses_per_battle > 0 and skill_owner.skill_uses_left(skill.id) < 0:
				skill_owner.grant_skill(skill.id, {"uses_per_battle": skill.uses_per_battle, "kind": "character"})
	return out


## 把条目声明的 start_hediffs 真正挂到单位上（需要 hediff_lookup；缺失/未知定义必须报错，不静默）。
func _apply_start_hediffs_for(unit: UnitState) -> void:
	if unit == null or not _pending_start_hediffs.has(unit.unit_id):
		return
	var ids: Array = _pending_start_hediffs[unit.unit_id] as Array
	_pending_start_hediffs.erase(unit.unit_id)
	if not hediff_lookup.is_valid():
		errors.append("start_hediffs 需要 hediff_lookup：单位 %d %s" % [unit.unit_id, str(ids)])
		push_error("BattleScenario: start_hediffs 需要 hediff_lookup（单位 %d）" % unit.unit_id)
		return
	for raw_id: Variant in ids:
		var hediff_id: String = str(raw_id)
		var definition: HediffDefinition = hediff_lookup.call(hediff_id) as HediffDefinition
		if definition == null:
			errors.append("start_hediffs 未知 Hediff：%s（单位 %d）" % [hediff_id, unit.unit_id])
			push_error("BattleScenario: start_hediffs 未知 Hediff %s（单位 %d）" % [hediff_id, unit.unit_id])
			continue
		unit.apply_hediff(definition)


## 按单位配置 id（如 "prasatige"）找它在场上的 unit_id。
## 剧本里不要硬编码动态分配的 unit_id —— spawn_unit 的顺序一变，id 就变了。
## 找不到返回 -1（调用方必须当成错误，不许静默）。
func unit_id_of_config(config_id: String) -> int:
	for unit: UnitState in units:
		var config: Dictionary = _unit_configs.get(unit.unit_id, {}) as Dictionary
		if str(config.get("id", "")) == config_id:
			return unit.unit_id
	return -1


func main_weapon_of(unit_id: int) -> WeaponState:
	return _main_weapons.get(unit_id, null) as WeaponState


func side_weapon_of(unit_id: int) -> WeaponState:
	return _side_weapons.get(unit_id, null) as WeaponState


## 近战武器（【权能法度】等「近战攻击」技能用的那一把）：副武器是近战 → 副武器；
## 否则主武器是近战 → 主武器；都不是 → null。**这是唯一一处近战武器挑选规则**。
func melee_weapon_of(unit_id: int) -> WeaponState:
	var side: WeaponState = side_weapon_of(unit_id)
	if side != null and side.definition != null and side.definition.is_melee():
		return side
	var main: WeaponState = main_weapon_of(unit_id)
	if main != null and main.definition != null and main.definition.is_melee():
		return main
	return null


## 当前手持武器（按 UnitState.held_weapon_slot 选择主/副武器）：换弹等「对当前手持武器」的操作统一走这里。
func held_weapon_of(unit_id: int) -> WeaponState:
	var unit: UnitState = unit_by_id(unit_id)
	if unit == null:
		return null
	if unit.held_weapon_slot() == UnitState.HELD_SLOT_SIDE:
		return side_weapon_of(unit_id)
	return main_weapon_of(unit_id)


## 单位的 AI profile；缺省回落 default。返回 null 表示配置缺失（调用方需留痕）。
func ai_weights_of(unit_id: int) -> AiWeights:
	return _ai_tactics.ai_weights_of(unit_id, _ai_profile_ids)



## 唯一回收入口（用户 2026-12-31 bug 1+3）：从 units 数组移除单位 + 清所有按 unit_id 索引的派生表 + grid。
## 只删 units 数组会留下 _by_id 等陈旧同 id 记录 → 刷波「unit_id 重复」/ 固定 id 剧本单位（阿廖莎 103）被旧记录冒名。
func discard_unit(unit_id: int) -> bool:
	var removed: bool = false
	for i: int in range(units.size() - 1, -1, -1):
		if (units[i] as UnitState).unit_id == unit_id:
			units.remove_at(i)
			removed = true
	for table: Dictionary in [_by_id, _unit_configs, _main_weapons, _side_weapons, _ai_profile_ids, _pending_start_hediffs, _patrols, _spawn_cells]:
		table.erase(unit_id)
	_ai_tactics.forget_unit(unit_id, ai_state, units)
	return removed


func tactical_of(unit_id: int) -> Dictionary:
	return _ai_tactics.tactical_of(unit_id)


func sync_tactical_provenance() -> void:
	_ai_tactics.sync_provenance(ai_state, units)


## 该单位是否阻挡别人通行：倒地 / 死亡 / 已撤离都不阻挡（R-16）。
func occupant_blocks() -> Callable:
	return func(unit_id: int) -> bool:
		var unit: UnitState = unit_by_id(unit_id)
		if unit == null:
			return false
		return not unit.is_dead() and not unit.is_retreating() and not unit.is_downed()


# ---------------------------------------------------------------- 产物

## 建会话并开打（setup + begin）。随机流与场景 seed 绑定，会话里可通过 session.rng 复用。
func make_session() -> BattleSession:
	for unit: UnitState in units:
		if _pending_start_hediffs.has(unit.unit_id):
			_apply_start_hediffs_for(unit)
	var session: BattleSession = BattleSession.new()
	session.setup(grid, units, _balance, DeterministicRng.new(_seed))
	session.terrain_name_of = terrain_lookup
	session.hediff_lookup = hediff_lookup
	session.targets = targets
	session.begin()
	# 装饰性巡逻驱动：跟 session 一起建（不依赖场景），有路线才真的会走。
	session.patrol = PatrolDriver.new()
	session.patrol.setup(grid, self)
	# T-103：反应模块的来源 = 角色配置 + 武器定义（A-04），条件闸门用同一个随机流（R-34）
	_reactions = ReactionRegistry.new().setup(grid, _balance, session.rng, lookup(), session.event_sink())
	if not _reactions.load_all():
		for reaction_error: String in _reactions.errors:
			errors.append("反应注册：" + reaction_error)
	# 被动常驻反应（reaction JSON passive=true，如马克西姆【借机攻击】/vol4 假人【训练反击】）：
	# 开局自动登记；非被动的（如监视）仍必须由对应行动开启后才注册。
	for unit: UnitState in units:
		register_passive_reactions(session, unit)
	return session


## 把某个单位的被动常驻反应登记进会话（唯一入口）。
## 初始装配（make_session）、剧本 spawn_unit、波次刷怪（WaveSpawner）都必须走这里：
## 只调 scenario.spawn_unit 不会登记反应——vol4 剧本生成的假人因此不会反击（2026-12-27 根因）。
func register_passive_reactions(session: BattleSession, unit: UnitState) -> void:
	if session == null or unit == null or _reactions == null:
		return
	var main_weapon: WeaponState = main_weapon_of(unit.unit_id)
	for reaction_id: StringName in _reactions.granted_ids(unit, main_weapon):
		var definition: ReactionDefinition = _reactions.definition(reaction_id)
		if definition == null or not definition.passive:
			continue
		var module: ReactionModule = _reactions.build(reaction_id, unit, main_weapon)
		if module != null:
			session.register_reaction(module)


## 反应注册表。make_session() 之后可用；未建时返回 null，调用方必须显式处理（不许静默降级）。
func reaction_registry() -> ReactionRegistry:
	return _reactions


## 把装备折算进单位：护具 -> 属性修正（A-09 一份来源）；特殊装备 -> 授予技能。
## 装配期做，运行期不再碰（换装是另一个动作，将来走同样的入口）。
func _apply_equipment(unit: UnitState, armor_id: String, gear_id: String) -> void:
	if unit == null or _equipment == null:
		return
	if not armor_id.is_empty():
		var armor_def: EquipmentDefinition = _equipment.definition(armor_id)
		if armor_def != null and armor_def.dev_only and not DevModeClass.is_enabled():
			errors.append("护具 %s 是开发者模式专属（需开启开发者模式）" % armor_id)
			return
		var armor: Dictionary = _equipment.armor_modifiers(armor_id)
		if armor.is_empty():
			errors.append("护具 %s 未定义（单位 %d）" % [armor_id, unit.unit_id])
		else:
			unit.apply_equipment_modifier(
				str(armor["source_id"]), armor["flat"], armor["percent"], armor["multiply"])
	if not gear_id.is_empty():
		var gear_def: EquipmentDefinition = _equipment.definition(gear_id)
		if gear_def != null and gear_def.dev_only and not DevModeClass.is_enabled():
			errors.append("小道具 %s 是开发者模式专属（需开启开发者模式）" % gear_id)
			return
		var grant: Dictionary = _equipment.grants(gear_id)
		if grant.is_empty():
			errors.append("特殊装备 %s 未定义或没有 grants（单位 %d）" % [gear_id, unit.unit_id])
		else:
			unit.grant_skill(StringName(str(grant.get("skill", ""))), grant)


## 选人界面覆盖某 config 的四件套（只作用于该 config 的我方单位）。
func apply_player_loadout(config_id: String, main_id: String, side_id: String,
		armor_id: String, gear_id: String) -> int:
	if config_id.is_empty():
		return 0
	var applied: int = 0
	for unit: UnitState in units:
		if unit.config_id != config_id or unit.side != UnitState.Side.PLAYER:
			continue
		var old_armor: String = unit.armor_id()
		if not old_armor.is_empty() and old_armor != armor_id:
			unit.attributes.remove_modifier(old_armor)
		var old_gear: String = unit.gear_id()
		if not old_gear.is_empty() and old_gear != gear_id and _equipment != null:
			var old_grant: Dictionary = _equipment.grants(old_gear)
			if not old_grant.is_empty():
				unit.revoke_skill(StringName(str(old_grant.get("skill", ""))))
		unit.assign_equipment(main_id, side_id, armor_id, gear_id)
		_apply_equipment(unit, armor_id, gear_id)
		if not main_id.is_empty():
			var main_state: WeaponState = _make_weapon(main_id, unit.unit_id)
			if main_state != null:
				main_state.slot = WeaponState.SLOT_MAIN
				_main_weapons[unit.unit_id] = main_state
				if main_state.definition != null and not main_state.definition.sprite.is_empty():
					unit.set_pawn_weapon(main_state.definition.sprite)
		else:
			_main_weapons.erase(unit.unit_id)
		if not side_id.is_empty():
			var side_state: WeaponState = _make_weapon(side_id, unit.unit_id)
			if side_state != null:
				side_state.slot = WeaponState.SLOT_SIDE
				_side_weapons[unit.unit_id] = side_state
		else:
			_side_weapons.erase(unit.unit_id)
		applied += 1
	return applied


## 装备注册表（供 UI 查技能图标/文案；装配后可用）。
func equipment_registry() -> EquipmentRegistry:
	return _equipment


func make_pathfinder() -> BattlePathfinder:
	var finder: BattlePathfinder = BattlePathfinder.new()
	finder.setup(grid, occupant_blocks())
	# 友军可穿过（bug 7）：寻路需要知道占用格阵营；规则仍由 BattlePathfinder 统一持有
	finder.set_unit_side_lookup(func(unit_id: int) -> int: return unit_by_id(unit_id).side if unit_by_id(unit_id) != null else -1)
	return finder


## 用外部棋盘替换装配时自带的那块（典型场景：棋盘来自美术手绘的 TileMapLayer）。
## 会按配置里的出生格把每个单位重新落格；任一格不合法就返回 false 并记进 errors。
## 注意：棋盘状态的唯一所有者仍是 GridState（A-17），本方法只是「换个棋盘再落一次格」。
func adopt_grid(p_grid: GridState) -> bool:
	if p_grid == null:
		errors.append("adopt_grid: 传入的 GridState 为空")
		return false
	grid = p_grid
	var ok: bool = true
	for unit: UnitState in units:
		var cell: Vector2i = _spawn_cells.get(unit.unit_id, Vector2i(-1, -1))
		if cell.x < 0:
			errors.append("adopt_grid: 单位 %d 没有出生格" % unit.unit_id)
			ok = false
			continue
		if grid.is_prop(cell):
			errors.append("adopt_grid: 单位 %d 的出生点 %s 被家具占用" % [unit.unit_id, str(cell)])
			ok = false
			continue
		if not grid.place_unit(unit.unit_id, cell):
			errors.append("adopt_grid: 单位 %d 无法落在 %s" % [unit.unit_id, str(cell)])
			ok = false
	return ok


# ---------------------------------------------------------------- 内部装配

func _build(data: Dictionary) -> void:
	if _balance == null:
		errors.append("CombatBalance 未提供")
		return
	if _registry == null:
		errors.append("WeaponRegistry 未提供")
		return
	ai_state.clear()
	_ai_tactics.prepare(errors)

	# T-109：装备表（护具折算 / 特殊装备授权）。缺表不致命，但要记进 errors。
	_equipment = EquipmentRegistry.new()
	if not _equipment.load_all():
		for equipment_error: String in _equipment.errors:
			errors.append("装备注册：" + equipment_error)

	# 关卡级单位限制必须先读进来：单位装配时 character_skills_of 会用到它。
	var restrictions_raw: Variant = data.get("restrictions", {})
	_restrictions.clear()
	if restrictions_raw is Dictionary:
		for key: Variant in (restrictions_raw as Dictionary).keys():
			var block: Variant = (restrictions_raw as Dictionary)[key]
			if block is Dictionary:
				_restrictions[str(key)] = (block as Dictionary).duplicate(true)
	elif restrictions_raw != null:
		errors.append("restrictions 必须是对象（config_id -> 限制）")

	# 剧本待机单位（引导 NPC / 装饰性巡逻）：必须**先**标好，make_session 建行动轴时会跳过它们。
	# 放在装配期（不是场景里）：digest 工具、内容校验、测试走的都是同一条路径 ——
	# 否则「工具里它们会开火、游戏里不会」，基线测的就不是玩家看到的东西（第二关 B4 实测踩过）。
	var script_raw: Variant = data.get("script", {})
	if script_raw is Dictionary:
		for raw_id: Variant in ((script_raw as Dictionary).get("idle_units", []) as Array):
			_script_idle_ids.append(int(raw_id))

	# 撤离区（第二关救援）：格子数据在关卡 JSON 里，场景只负责高亮。
	_extraction = ExtractionZone.cells_from_level(data)
	_patrols.clear()

	grid = GridState.new()
	var size_read: Dictionary = ScenarioReaderClass.read_grid_size(data)
	if not str(size_read["error"]).is_empty():
		errors.append(str(size_read["error"]))
	grid.set_grid_size(size_read["size"])

	var seed_read: Dictionary = ScenarioReaderClass.read_seed(data)
	if not str(seed_read["error"]).is_empty():
		errors.append(str(seed_read["error"]))
	_seed = int(seed_read["seed"])

	_apply_cells(data.get("cells", []))
	_apply_units(data.get("units", []))
	_apply_targets(data.get("targets", null))


func _apply_targets(entries: Variant) -> void:
	targets = TargetState.new()
	var parsed: Dictionary = ScenarioReaderClass.read_targets(entries)
	for message: String in parsed["errors"]:
		errors.append(message)
	var list: Array = []
	for entry: Dictionary in parsed["targets"]:
		var cell: Vector2i = entry["cell"]
		if not grid.is_inside(cell):
			errors.append("靶子越界：%s" % str(cell))
			continue
		# TargetState 的数据形状用 [x, y]（纯数据，不依赖 Vector2i 的序列化）
		var item: Dictionary = {"cell": [cell.x, cell.y], "hp": int(entry["hp"])}
		if not str(entry.get("tier", "")).is_empty():
			item["tier"] = str(entry["tier"])
		if int(entry.get("score", 0)) > 0:
			item["score"] = int(entry["score"])
		list.append(item)
	for message: String in targets.setup(list):
		errors.append(message)


func _apply_cells(entries: Array) -> void:
	var parsed: Dictionary = ScenarioReaderClass.read_cells(entries)
	for message: String in parsed["errors"]:
		errors.append(message)
	for entry: Dictionary in parsed["cells"]:
		var cell: Vector2i = entry["cell"]
		var kind: int = CellKind.from_name(str(entry["kind_name"]).strip_edges().to_upper())
		if kind < 0:
			errors.append("未知的格子类型：%s" % str(entry["kind_name"]))
		elif not grid.is_inside(cell):
			errors.append("cells 越界：%s" % str(cell))
		else:
			grid.set_cell_kind(cell, kind)


func _apply_units(entries: Array) -> void:
	var auto_id: int = 1
	for entry: Dictionary in entries:
		var unit_id: int = int(entry.get("unit_id", auto_id))
		auto_id = maxi(auto_id, unit_id) + 1
		if _by_id.has(unit_id):
			errors.append("unit_id 重复：%d" % unit_id)
			continue

		var side: int = UnitState.side_from_name(str(entry.get("side", "PLAYER")))
		if side < 0:
			errors.append("未知阵营：%s" % str(entry.get("side", "")))
			continue

		var config_name: String = str(entry.get("config", ""))
		if config_name.is_empty():
			errors.append("单位 %d 缺少 config" % unit_id)
			continue
		# 章节隔离：装配期就走作用域（越界 = 装配错误，战斗拒绝开始）
		var config: Dictionary = ContentRegistryClass.load_unit_config_scoped(volume_scope, config_name)
		if config.is_empty():
			errors.append("单位配置读取失败：%s" % (UNITS_DIR + config_name + ".json"))
			continue
		ScenarioReaderClass.apply_level1_override(config, entry.get("level1_override", {}))
		_ai_profile_ids[unit_id] = str(config.get("ai_profile", "default"))
		_ai_tactics.resolve_unit_from_config(unit_id, config_name, config, entry, str(_ai_profile_ids[unit_id]), errors)

		var unit: UnitState = UnitState.new()
		_unit_configs[unit_id] = config
		# 关卡条目可以覆盖外观（pawn）：体型 / 衣服 / 头发 / 肤色逐人不同。
		# 约定由内容保证「体型与衣服后缀配对」（<item>_<type>_<dir>.png），这里只做键级合并。
		var setup_config: Dictionary = config
		var pawn_override: Variant = entry.get("pawn", null)
		if pawn_override is Dictionary and not (pawn_override as Dictionary).is_empty():
			setup_config = config.duplicate(true)
			var merged_pawn: Dictionary = (config.get("pawn", {}) as Dictionary).duplicate(true)
			for key: Variant in (pawn_override as Dictionary).keys():
				merged_pawn[key] = (pawn_override as Dictionary)[key]
			setup_config["pawn"] = merged_pawn
		unit.setup(unit_id, side, setup_config)
		PassiveSkills.apply(unit, config)
		var start_hediffs_raw: Variant = entry.get("start_hediffs", [])
		if start_hediffs_raw is Array and not (start_hediffs_raw as Array).is_empty():
			var start_ids: Array[String] = []
			for raw_id: Variant in (start_hediffs_raw as Array):
				start_ids.append(str(raw_id))
			_pending_start_hediffs[unit_id] = start_ids
		# 第二关救援：dying_in = 幸存者死亡倒计时（大回合，生成地图时 roll 好落盘）；
		# patrol = 装饰性巡逻路线（线列军不占回合、不开火，只按路线走）。
		var dying_in: Variant = entry.get("dying_in", null)
		if dying_in != null and int(dying_in) > 0:
			# 幸存者出生就是倒地的（地图.md：全部处于倒地状态），倒计时按大回合独立走。
			unit.enter_downed(int(dying_in))
			unit.set_survivor_turns_left(int(dying_in))
		var patrol_raw: Variant = entry.get("patrol", null)
		if patrol_raw is Dictionary:
			_patrols[unit_id] = {
				"path": _read_patrol_path(patrol_raw),
				"stride": maxi(1, int((patrol_raw as Dictionary).get("stride", 4))),
				"index": maxi(0, int((patrol_raw as Dictionary).get("start", 0))),
			}

		# JSON 里的 null 不能直接 str() —— 会变成字符串 "<null>"，制造一个不存在的武器 id。
		var equipment: Dictionary = config.get("equipment", {}) as Dictionary
		# 2026-12-31 修复：条目里显式写空串/null 视为「未覆盖」，回落单位配置 equipment。
		# 旧版 winter_palace 波次全部写 "main_weapon": ""，导致敌人没主武器、被小队排除、固守且只移动不开枪；
		# 旧存档 BattleSnapshot 重新 spawn 也会传空 main_weapon，这里回落可让旧档敌人恢复主武器。
		var main_id: String = ScenarioReaderClass.as_id(entry.get("main_weapon", ""))
		if main_id.is_empty():
			main_id = ScenarioReaderClass.as_id(equipment.get("main", ""))
		var side_id: String = ScenarioReaderClass.as_id(entry.get("side_weapon", ""))
		if side_id.is_empty():
			side_id = ScenarioReaderClass.as_id(equipment.get("side", ""))
		var armor_id: String = ScenarioReaderClass.as_id(entry.get("armor", ""))
		if armor_id.is_empty():
			armor_id = ScenarioReaderClass.as_id(equipment.get("armor", ""))
		var gear_id: String = ScenarioReaderClass.as_id(entry.get("gear", ""))
		if gear_id.is_empty():
			gear_id = ScenarioReaderClass.as_id(equipment.get("gear", ""))
		unit.assign_equipment(main_id, side_id, armor_id, gear_id)
		_apply_equipment(unit, armor_id, gear_id)

		if not main_id.is_empty():
			var main_state: WeaponState = _make_weapon(main_id, unit_id)
			if main_state != null:
				main_state.slot = WeaponState.SLOT_MAIN
				_main_weapons[unit_id] = main_state
				# 表现层：小人手上拿哪把（数据来自武器定义，不写在单位配置里）
				if main_state.definition != null and not main_state.definition.sprite.is_empty():
					unit.set_pawn_weapon(main_state.definition.sprite)
		if not side_id.is_empty():
			var side_state: WeaponState = _make_weapon(side_id, unit_id)
			if side_state != null:
				side_state.slot = WeaponState.SLOT_SIDE
				_side_weapons[unit_id] = side_state

		# 展示用元数据（进 JSON，不硬编码进 UI）：定位决定头像框，头像决定大头照。
		# 战斗配置可以按单位覆盖，缺省回落到单位配置。
		var role_value: String = str(entry.get("role", config.get("role", "")))
		if not role_value.is_empty():
			_roles[unit_id] = role_value
		var display_name: String = str(entry.get("name", config.get("name", "")))
		if not display_name.is_empty():
			_names[unit_id] = display_name
		var avatar_value: String = str(entry.get("avatar", config.get("avatar", "")))
		if not avatar_value.is_empty():
			_avatars[unit_id] = avatar_value

		var coords: Array = entry.get("cell", []) as Array
		if coords.size() == 2:
			var cell: Vector2i = Vector2i(int(coords[0]), int(coords[1]))
			_spawn_cells[unit_id] = cell
			if not grid.place_unit(unit_id, cell):
				errors.append("单位 %d 无法落在 %s（越界 / 地形不可走 / 该格已被占）" % [unit_id, str(cell)])
		else:
			errors.append("单位 %d 缺少合法的 cell：[x, y]" % unit_id)

		units.append(unit)
		_by_id[unit_id] = unit
		ai_state.set_tactical_provenance(unit_id, _ai_tactics.sources_of(unit_id))
		if _script_idle_ids.has(unit_id):
			unit.set_scripted_idle(true)
		# 关卡级技能限制在装配期就解析一次：白名单里写了不存在的技能必须**现在**报错，
		# 不能等玩家点到那个技能才发现（懒解析会把数据错误藏到运行时）。
		if not _restrictions.is_empty():
			character_skills_of(unit_id)


## 运行时波次生成入口（P0-3）：给 entry 指定 unit_id/cell，复用初始单位装配逻辑。
## 返回 null 表示装配/落格失败（错误进 errors，调用方必须报出来）。
func spawn_unit(entry: Dictionary, cell: Vector2i) -> UnitState:
	if entry == null:
		errors.append("spawn_unit: entry 为空")
		return null
	var next_id: int = 1
	for unit: UnitState in units:
		next_id = maxi(next_id, unit.unit_id + 1)
	var payload: Dictionary = entry.duplicate(true)
	payload["unit_id"] = int(entry.get("unit_id", next_id))
	payload["cell"] = [cell.x, cell.y]
	var before: int = units.size()
	_apply_units([payload])
	if units.size() == before:
		return null
	var unit: UnitState = units.back()
	if grid == null or grid.get_cell_of(unit.unit_id) != cell:
		errors.append("spawn_unit: 单位 %d 落格失败 %s" % [unit.unit_id, str(cell)])
		return null
	var before_errors: int = errors.size()
	_apply_start_hediffs_for(unit)
	if errors.size() > before_errors:
		return null
	return unit


func _make_weapon(weapon_id: String, unit_id: int) -> WeaponState:
	if not _registry.has_definition(weapon_id):
		errors.append("单位 %d 的武器不存在：%s" % [unit_id, weapon_id])
		return null
	var definition: WeaponDefinition = _registry.get_definition(weapon_id)
	if definition != null and definition.dev_only and not DevModeClass.is_enabled():
		errors.append("武器 %s 是开发者模式专属（需开启开发者模式）" % weapon_id)
		return null
	return _registry.create_state(weapon_id)



