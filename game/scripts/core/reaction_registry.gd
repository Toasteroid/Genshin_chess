class_name ReactionRegistry
extends RefCounted
## 逻辑层：反应（回合外行动）的**配置化注册**（T-103 / A-04）。
##
## 解决的问题：以前「谁能有监视」写在代码里（OverwatchAction 里直接 new 一个模块）。
## 现在改成「角色配置的 reactions 列表 + 武器定义的 reactions 列表」共同决定 ——
## 将来给某个角色加「借机攻击 / 矛墙反击 / 结阵」，只改数据 + 在这里登记一次构造器。
##
## 依赖：core（模块）→ systems/combat（武器）+ systems/conditions（条件校验）→ shared。反向边 0。
## 不做什么：不持有单位/棋盘状态、不推进战斗；认不出的配置只记 errors，不崩
##（与 BattleScenario 的装配口径一致）。

const DEFAULT_DIR: String = "res://data/reactions/"
const OpportunistModuleClass = preload("res://scripts/core/opportunist_module.gd")
const CounterFireModuleClass = preload("res://scripts/core/counter_fire_module.gd")

## id -> ReactionDefinition
var _definitions: Dictionary = {}
## 装配期发现的问题（未知 id / 未知种类 / 非法条件）。只记录，不抛。
var errors: Array[String] = []

var grid: GridState = null
var balance: CombatBalance = null
var rng: DeterministicRng = null
var unit_lookup: Callable = Callable()
## 事件流（T-106）：监视开火也要逐发跳字
var events: Array = []

## 模块种类 -> 构造器 Callable(def, unit, weapon) -> ReactionModule。
## 新增一种反应类型 = 在这里登记一次，不碰战斗流程（A-02）。
var _kind_builders: Dictionary = {}


func setup(
	p_grid: GridState,
	p_balance: CombatBalance,
	p_rng: DeterministicRng,
	p_unit_lookup: Callable,
	p_events: Array = []
) -> ReactionRegistry:
	grid = p_grid
	balance = p_balance
	rng = p_rng
	unit_lookup = p_unit_lookup
	events = p_events
	_kind_builders = {
		&"overwatch": Callable(self, "_build_overwatch"),
		&"opportunist": Callable(self, "_build_opportunist"),
		&"counter_fire": Callable(self, "_build_counter_fire"),
	}
	return self


func load_all(dir: String = DEFAULT_DIR) -> bool:
	_definitions.clear()
	errors.clear()
	var index_path: String = dir + "_index.json"
	var index: Dictionary = ConfigLoader.read_json(index_path)
	if index.is_empty():
		errors.append("反应索引读不到：%s" % index_path)
		return false
	for raw_id: Variant in index.get("ids", []):
		var id: String = str(raw_id)
		var data: Dictionary = ConfigLoader.read_json("%s%s.json" % [dir, id])
		if data.is_empty():
			errors.append("反应定义读不到：%s%s.json" % [dir, id])
			continue
		var definition: ReactionDefinition = ReactionDefinition.from_dict(data)
		if definition.id != StringName(id):
			errors.append("反应 %s 的 id 字段与文件名不一致（%s）" % [id, definition.id])
		if definition.module_kind == &"":
			errors.append("反应 %s 没有 module 字段" % id)
		if definition.points.is_empty():
			errors.append("反应 %s 没有有效的插入点（points）" % id)
		if definition.condition != null:
			var condition_error: String = ConditionRule.validate(definition.condition)
			if not condition_error.is_empty():
				errors.append("反应 %s 的条件非法：%s" % [id, condition_error])
		_definitions[definition.id] = definition
	return errors.is_empty()


func definition(id: StringName) -> ReactionDefinition:
	return _definitions.get(id, null) as ReactionDefinition


func ids() -> Array:
	return _definitions.keys()


## 某个单位 + 某把武器共同授予的反应 id（去重、保序）。
## 用户 2026-12-30 第 2 轮 bug 1（监视口径）：监视的激活条件 = 配备任意远程武器（主武器或副武器任一远程）。
## 数据面 = ReactionDefinition.requires_ranged_weapon（overwatch.json = true）：
##   · 需要远程武器的定义：只要 weapon 是远程武器就自动授予（不看单位 reactions，避免各角色 JSON 重复/漏配）；
##   · 单位/武器显式列出的 reactions 里，若定义要求远程武器而 weapon 不是远程 → 不授予。
func granted_ids(unit: UnitState, weapon: WeaponState) -> Array[StringName]:
	var out: Array[StringName] = []
	var ranged_ok: bool = _is_ranged_weapon(weapon)
	var candidates: Array = []
	if unit != null:
		candidates.append_array(unit.reaction_ids())
	if weapon != null and weapon.definition != null:
		candidates.append_array(weapon.definition.reactions)
	for raw: Variant in candidates:
		var id: StringName = StringName(str(raw))
		if out.has(id):
			continue
		var def: ReactionDefinition = definition(id)
		if def != null and def.requires_ranged_weapon and not ranged_ok:
			continue
		out.append(id)
	if ranged_ok:
		for raw_key: Variant in _definitions.keys():
			var id2: StringName = StringName(str(raw_key))
			var def2: ReactionDefinition = _definitions[raw_key] as ReactionDefinition
			if def2 != null and def2.requires_ranged_weapon and not out.has(id2):
				out.append(id2)
	return out


## 该武器是否属于「远程武器」（有定义的远程类型；近战武器不算）。
static func _is_ranged_weapon(weapon: WeaponState) -> bool:
	return weapon != null and weapon.definition != null and not weapon.definition.is_melee()


## 监视使用的武器（唯一口径，bug 1）：远程主武器优先；主武器近战/为空 → 远程副武器；
## 两者都不是远程 → null（监视不可用）。UI（SkillCatalog）与 AI 都走这一处。
static func pick_ranged_weapon(main_weapon: WeaponState, side_weapon: WeaponState) -> WeaponState:
	if _is_ranged_weapon(main_weapon):
		return main_weapon
	if _is_ranged_weapon(side_weapon):
		return side_weapon
	return null


## 单位 + 武器是否被授予了某条反应（未授予 -> 技能置灰并说明原因，A-27）。
func can_use(unit: UnitState, weapon: WeaponState, id: StringName) -> bool:
	if definition(id) == null:
		return false
	return granted_ids(unit, weapon).has(id)


## 按配置构造该单位此刻应有的反应模块（条件已挂上；条件是否成立由模块自己判）。
func build_for(unit: UnitState, weapon: WeaponState) -> Array[ReactionModule]:
	var out: Array[ReactionModule] = []
	for id: StringName in granted_ids(unit, weapon):
		var module: ReactionModule = build(id, unit, weapon)
		if module != null:
			out.append(module)
	return out


func build(id: StringName, unit: UnitState, weapon: WeaponState) -> ReactionModule:
	var found: ReactionDefinition = definition(id)
	if found == null:
		errors.append("未定义的反应 id：%s" % id)
		push_error("ReactionRegistry: 未定义的反应 id %s" % id)
		return null
	var builder: Callable = _kind_builders.get(found.module_kind, Callable())
	if not builder.is_valid():
		errors.append("反应 %s 的模块种类 %s 没有构造器" % [id, found.module_kind])
		push_error("ReactionRegistry: 反应 %s 的模块种类 %s 没有构造器" % [id, found.module_kind])
		return null
	var module: ReactionModule = builder.call(found, unit, weapon) as ReactionModule
	if module != null:
		module.definition_id = found.id
		module.condition = found.condition
	return module


# ---------------------------------------------------------------- 各类构造器

## 监视：模块只关心「敌人走进 LoS + 射程」。AP 在开启时已付清（R-32）。
func _build_overwatch(found: ReactionDefinition, unit: UnitState, weapon: WeaponState) -> ReactionModule:
	var module: OverwatchModule = OverwatchModule.new(unit, weapon, grid, balance, rng, unit_lookup, events)
	module.priority = 10
	module.reaction_points_override = found.points
	module.ap_policy_override = found.ap_policy
	module.definition_label = found.label
	return module


## 训练假人反击（vol4）：被动常驻反应，监听 ACTION_END / MOVE_END；对手方每行动一次就三连击（统一开火链）。
func _build_counter_fire(found: ReactionDefinition, unit: UnitState, weapon: WeaponState) -> ReactionModule:
	var module: CounterFireModule = CounterFireModuleClass.new(unit, weapon, grid, balance, rng, unit_lookup, events)
	module.configure(found.params)
	module.priority = 30
	module.reaction_points_override = found.points
	module.ap_policy_override = found.ap_policy
	module.definition_label = found.label
	return module


## 借机攻击：被动常驻反应，监听 MOVE_TILE_PRE；以主武器正常开火。
func _build_opportunist(found: ReactionDefinition, unit: UnitState, weapon: WeaponState) -> ReactionModule:
	var module: ReactionModule = OpportunistModuleClass.new(unit, weapon, grid, balance, rng, unit_lookup, events)
	module.priority = 20
	module.reaction_points_override = found.points
	module.ap_policy_override = found.ap_policy
	module.definition_label = found.label
	return module
