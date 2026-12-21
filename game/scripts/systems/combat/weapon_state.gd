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
	return definition != null and not is_empty()


## 本次开火最多能打出几发（受弹匣与 burst 共同限制）。
func available_shots() -> int:
	if definition == null or is_empty():
		return 0
	if has_infinite_ammo():
		return definition.burst
	return mini(definition.burst, ammo)


func needs_reload() -> bool:
	if definition == null or has_infinite_ammo():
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
	return {"ammo": ammo, "growth_bonus": growth_bonus}


func restore_state(data: Dictionary) -> void:
	ammo = maxi(0, int(data.get("ammo", ammo)))
	growth_bonus = float(data.get("growth_bonus", growth_bonus))


## 换弹：把弹匣补满（备弹默认无限，P1-4）。
func reload() -> bool:
	if definition == null or has_infinite_ammo():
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
	}


func load_from_dict(data: Dictionary, definition_lookup: Callable) -> bool:
	var loaded_definition: WeaponDefinition = definition_lookup.call(str(data.get("id", ""))) as WeaponDefinition
	if loaded_definition == null:
		push_error("WeaponState: 找不到武器定义 %s" % str(data.get("id", "")))
		return false
	definition = loaded_definition
	ammo = int(data.get("ammo", definition.ammo_cap))
	return true
