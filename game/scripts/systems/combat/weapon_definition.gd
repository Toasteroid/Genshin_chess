class_name WeaponDefinition
extends RefCounted
## 数据层：武器静态定义。从 res://data/weapons/*.json 加载。
##
## 依据 doc/战棋战斗机制.md：
##   ATTACK / DEF_PEN / ARMOR_PIERCE_RATE / ARMOR_PIERCE_SUM 是固定四件套。
##   此外每把武器可带 0~N 个特效（effects），文档明确要求「单独维护一个特效列表」。
##
## 扩展字段（已与用户确认）：
##   kind           ranged / melee
##   max_range      最大射程（欧氏格数）；近战为 1
##   ammo_cap       弹匣容量；0 表示无限（近战武器）
##   burst          一次开火行为射出的子弹数（三连击 = 3），每发独立判定命中
##   accuracy_profile  距离 -> 命中侧系数的覆写曲线，空数组表示走标准公式


enum Kind { RANGED, MELEE }

var id: String = ""
var display_name: String = ""
var kind: int = Kind.RANGED

var attack: float = 0.0
var def_pen: float = 0.0
var armor_pierce_rate: float = 0.0
var armor_pierce_sum: float = 0.0

var max_range: int = 1
var ammo_cap: int = 0
var burst: int = 1
var accuracy_profile: Array = []
var effects: Array = []
## UI-18：这一枪飞出去的子弹长什么样（res://assets/projectile/*.png）。
## 空字符串 = 不画弹道（近战/无需弹道的武器）。表现层只读这个字段，不自己猜。
var projectile: String = ""
## T-103：这把武器额外授予的回合外行动 id（与角色配置取并集，A-04「配置 + 装备」）。
var reactions: Array = []
## 棋盘小人手上拿的武器贴图（res://assets/equipment/**，32×32 图标，不带 .png）。
## 表现层只读：位置/角度由 PawnSprite 的 weapon_fit 决定，武器定义只管“拿哪把”。
var sprite: String = ""
## 开发者模式专属（仅 DevMode 开启时可选/可装配；普通模式隐藏并拒绝）
var dev_only: bool = false
## 最终必中：命中率恒为 100%（无视距离衰减/闪避/掩体；仍要求射程/LoS/弹药合法）
var guaranteed_hit: bool = false


static func from_dict(data: Dictionary) -> WeaponDefinition:
	var weapon: WeaponDefinition = WeaponDefinition.new()
	weapon.id = str(data.get("id", ""))
	weapon.display_name = str(data.get("name", weapon.id))
	weapon.kind = Kind.MELEE if str(data.get("kind", "ranged")) == "melee" else Kind.RANGED
	weapon.attack = float(data.get("attack", 0.0))
	weapon.def_pen = float(data.get("def_pen", 0.0))
	weapon.armor_pierce_rate = float(data.get("armor_pierce_rate", 0.0))
	weapon.armor_pierce_sum = float(data.get("armor_pierce_sum", 0.0))
	weapon.max_range = maxi(1, int(data.get("max_range", 1)))
	weapon.ammo_cap = maxi(0, int(data.get("ammo_cap", 0)))
	weapon.burst = maxi(1, int(data.get("burst", 1)))
	weapon.accuracy_profile = (data.get("accuracy_profile", []) as Array).duplicate()
	weapon.effects = (data.get("effects", []) as Array).duplicate()
	weapon.projectile = str(data.get("projectile", ""))
	weapon.reactions = (data.get("reactions", []) as Array).duplicate()
	weapon.sprite = str(data.get("sprite", ""))
	weapon.dev_only = bool(data.get("dev_only", false))
	weapon.guaranteed_hit = bool(data.get("guaranteed_hit", false))
	return weapon


func is_melee() -> bool:
	return kind == Kind.MELEE


## 弹匣容量为 0 视为无限弹药（近战武器）。
func has_infinite_ammo() -> bool:
	return ammo_cap <= 0


func has_effect(effect_kind: String) -> bool:
	for effect: Dictionary in effects:
		if str(effect.get("kind", "")) == effect_kind:
			return true
	return false


## 取某个特效的数值参数，缺省返回 default_value。
func effect_value(effect_kind: String, key: String, default_value: float = 0.0) -> float:
	for effect: Dictionary in effects:
		if str(effect.get("kind", "")) == effect_kind:
			return float(effect.get(key, default_value))
	return default_value


func is_valid() -> bool:
	return not id.is_empty()
