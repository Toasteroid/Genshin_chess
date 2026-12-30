class_name WeaponState
extends RefCounted
## 逻辑层：一把武器在战斗中的实例状态（当前弹匣）。
##
## 依据 P0-3（已确认方案 b）：弹药是「武器实例」的状态，不是单位属性。
## 单位换武器时整体替换 WeaponState，弹药自然复位，不需要手工同步。


var definition: WeaponDefinition
var ammo: int = 0
## growth 特效累计的攻击加成（只影响这把武器实例）
var growth_bonus: float = 0.0
## 被【劫越】偷走后本场禁用：不可开火、不可装填（定义仍在，只是不可用）。
var disabled: bool = false
## 装备槽位（"main"/"side"）：由 BattleScenario 装配时写入（同一把武器可在不同实例上属于不同槽）；
## 逻辑层开火成功后据此把 UnitState.held_weapon_slot 记为本次实际使用的武器槽。空 = 测试中手工创建的武器实例。
var slot: String = ""


const SLOT_MAIN: String = "main"
const SLOT_SIDE: String = "side"


func _init(p_definition: WeaponDefinition = null) -> void:
	definition = p_definition
	if definition != null:
		ammo = definition.ammo_cap


func has_infinite_ammo() -> bool:
	return definition != null and definition.has_infinite_ammo()


func is_empty() -> bool:
	if has_infinite_ammo():
		return false
	return ammo <= 0


func can_fire() -> bool:
	return definition != null and not disabled and not is_empty()


## 本次开火最多能打出几发（受弹匣与 burst 共同限制）。
## burst_override > 0 = 这一次开火临时用别的连击数（【权能法度】3 连击，无视武器原连击次数；
## 不改武器数据、不留状态）。0 = 用武器自己的 burst。
func available_shots(burst_override: int = 0) -> int:
	if definition == null or disabled or is_empty():
		return 0
	var shots: int = burst_override if burst_override > 0 else definition.burst
	if has_infinite_ammo():
		return shots
	return mini(shots, ammo)


func needs_reload() -> bool:
	if definition == null or disabled or has_infinite_ammo():
		return false
	return ammo < definition.ammo_cap


## 扣弹，返回实际扣除数。
func grown_attack() -> float:
	return float(definition.attack if definition != null else 0.0) + growth_bonus


func grow_attack(amount: float, max_bonus: float) -> void:
	growth_bonus = minf(max_bonus, growth_bonus + maxf(0.0, amount))


func spend(count: int) -> int:
	if has_infinite_ammo() or count <= 0:
		return 0
	var spent: int = mini(count, ammo)
	ammo -= spent
	return spent


## 通用事务快照/回滚（悔棋等底层回滚用）：只保存实例可变状态，不替换 definition。
func capture_state() -> Dictionary:
	return {"ammo": ammo, "growth_bonus": growth_bonus, "disabled": disabled}


func restore_state(data: Dictionary) -> void:
	ammo = maxi(0, int(data.get("ammo", ammo)))
	growth_bonus = float(data.get("growth_bonus", growth_bonus))
	disabled = bool(data.get("disabled", disabled))


## 换弹：把弹匣补满（备弹默认无限，P1-4）。
func reload() -> bool:
	if definition == null or disabled or has_infinite_ammo():
		return false
	if ammo >= definition.ammo_cap:
		return false
	ammo = definition.ammo_cap
	return true


# ---------------------------------------------------------------- 序列化

func to_dict() -> Dictionary:
	return {
		"id": definition.id if definition != null else "",
		"ammo": ammo,
		"disabled": disabled,
	}


func load_from_dict(data: Dictionary, definition_lookup: Callable) -> bool:
	var loaded_definition: WeaponDefinition = definition_lookup.call(str(data.get("id", ""))) as WeaponDefinition
	if loaded_definition == null:
		push_error("WeaponState: 找不到武器定义 %s" % str(data.get("id", "")))
		return false
	definition = loaded_definition
	ammo = int(data.get("ammo", definition.ammo_cap))
	disabled = bool(data.get("disabled", false))
	return true
