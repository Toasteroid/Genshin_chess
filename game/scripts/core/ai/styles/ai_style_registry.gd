class_name AiStyleRegistry
extends RefCounted
## 逻辑层：AI 风格模块注册表（v2.1）。
##
## 解析顺序（先具体后通用，永远有结果）：
##   1. 显式 id：单位数据 ai_style / AI profile 的 style 字段（数据驱动，优先级最高）
##   2. 运行时注册的模块（AiStyleRegistry.register），按注册顺序 matches()
##   3. 内置模块（BUILTIN），按顺序 matches()
##   4. 默认模块 DEFAULT_PATH
##
## 「新增特殊逻辑」= 写一个模块 + 在数据里写 ai_style = 它的 id；**不改** TacticalAi。
## 运行时注册只给测试/特殊模式用（生产应走数据 + BUILTIN 登记）。

const DIRE: String = "res://scripts/core/ai/styles/"
const MELEE_PATH: String = DIRE + "ai_style_melee.gd"
const RANGED_PATH: String = DIRE + "ai_style_ranged.gd"
const ARTILLERY_PATH: String = DIRE + "ai_style_artillery.gd"
const TOWERGUARD_PATH: String = DIRE + "ai_style_towerguard.gd"
const MUTANT_PATH: String = DIRE + "ai_style_mutant.gd"
const GHOST_PATH: String = DIRE + "ai_style_ghost.gd"
const DEFAULT_PATH: String = RANGED_PATH

## 内置模块（顺序即自动匹配优先级）。新增通用风格在这里登记。
const BUILTIN: Array[String] = [MELEE_PATH, RANGED_PATH, ARTILLERY_PATH, TOWERGUARD_PATH, MUTANT_PATH, GHOST_PATH]

## 运行时注册（测试插桩 / 特殊玩法）；不进存档。
static var _custom: Array[String] = []
## 模块缓存：path -> GDScript（避免每帧 load）
static var _cache: Dictionary = {}


static func module(path: String) -> GDScript:
	if _cache.has(path):
		return _cache[path] as GDScript
	var script: GDScript = load(path) as GDScript
	if script == null:
		push_error("AiStyleRegistry: 模块加载失败 %s" % path)
		return null
	_cache[path] = script
	return script


## 运行时注册一个模块（测试/特殊模式）。重复注册会被忽略。
static func register(path: String) -> bool:
	if not ResourceLoader.exists(path):
		push_error("AiStyleRegistry: 注册了不存在的模块 %s" % path)
		return false
	if _custom.has(path):
		return true
	_custom.insert(0, path)   # 后注册的优先，方便测试覆盖内置
	return true


## 清空运行时注册（每个测试用例结束时调用，避免互相污染）。
static func clear_custom() -> void:
	_custom.clear()


static func custom_paths() -> Array[String]:
	var out: Array[String] = []
	out.assign(_custom)
	return out


## 按 id 找模块（内置 + 运行时）；找不到返回 null 并留痕。
static func by_id(style_id: StringName) -> GDScript:
	if style_id == &"":
		return null
	for path: String in _all_paths():
		var script: GDScript = module(path)
		if script != null and script.id() == style_id:
			return script
	return null


## 解析某单位该用哪个风格模块。永不返回 null（最差回落到默认）。
static func resolve(style_id: StringName, actor: UnitState, weapon: WeaponState) -> GDScript:
	var explicit: GDScript = by_id(style_id)
	if explicit != null:
		return explicit
	if style_id != &"":
		push_warning("AiStyleRegistry: 未知 ai_style '%s'，回落到自动匹配" % str(style_id))
	for path: String in _all_paths():
		var script: GDScript = module(path)
		if script != null and script.matches(actor, weapon):
			return script
	var fallback: GDScript = module(DEFAULT_PATH)
	if fallback == null:
		push_error("AiStyleRegistry: 默认模块也加载失败")
	return fallback


## 该单位实际用的风格 id（战报/调试用）。
static func style_id_of(style_id: StringName, actor: UnitState, weapon: WeaponState) -> StringName:
	var script: GDScript = resolve(style_id, actor, weapon)
	return script.id() if script != null else &""


static func _all_paths() -> Array[String]:
	var out: Array[String] = []
	out.assign(_custom)
	out.append_array(BUILTIN)
	return out
