class_name HediffDefinition
extends RefCounted
## 数据层：Hediff（状态效果）的静态定义。从 res://data/hediffs/*.json 加载。
##
## 依据 B5 / P0-3（已确认）：
##   叠层：max_stacks 封顶；叠满后再施加只刷新持续时间（不继续涨叠层）。
##   持续时间：每个 Hediff 在「拥有者自己回合开始时」执行
##             ① 结算持续效果（扣血等） → ② duration - 1 → ③ 减到 0 则移除
##
## 修饰以「每层」为单位写在配置里，实例层再乘以层数（multiply 是 factor^stacks）。
##
## 蹲伏会「立刻扑灭燃烧」（D4），因此燃烧定义里带 cleared_by_crouch。


var id: String = ""
var display_name: String = ""
var max_stacks: int = 1
var duration_turns: int = 1
## 表格「效果」列：Hediff 的实际作用说明
var description: String = ""
## 表格「持续时间」列的单位；飞行类用「次开火」
var duration_unit: String = "回合"
## 是否在拥有者回合开始递减 duration；飞行这类「按次数」的 Hediff 为 false
var advance_on_turn: bool = true

## 每层施加的修饰
var flat_per_stack: Dictionary = {}
var percent_per_stack: Dictionary = {}
var multiply_per_stack: Dictionary = {}

## 每层在回合开始时的固定扣血（0 = 无）
var tick_damage: int = 0
## 条件替换扣血：满足 tick_damage_alt_if 时改用这个值（0 = 不启用）
var tick_damage_alt: int = 0
## 条件："no_guard" = 护盾与护甲均为 0；"has_guard" = 护盾或护甲任一不为 0
var tick_damage_alt_if: String = ""
## 扣血是否无视护甲与减伤（燃烧 = true）
var tick_ignores_defense: bool = true
## 是否会被蹲伏立刻清除
var cleared_by_crouch: bool = false
## 是否代表「蹲伏」姿态（用于 is_crouched 判定，避免另存一份布尔状态）
var grants_crouch: bool = false
## 是否属于「可被驱散」的减益（供后续驱散技能使用）
var is_debuff: bool = true
## 同名不同后缀的 Hediff 属于同一族（如 燃烧 / 燃烧·III）：新的顶掉旧的。
## 留空时由 display_name 在「·」前的部分自动推导（燃烧·III -> 燃烧）。
var family: String = ""
## 每个 Hediff 在「拥有者自己回合开始时」对 AP 上限的修正（每层合计，负值降低）。
## 由 TurnStartAction 在回合开始时读取一次：本回合 AP / AP 上限 = max(0, balance.ap_max + delta)。
## 迷茫 = { ap_max_delta = -1, duration_turns = 1, max_stacks = 1 }：生效一次后随 duration 正常清除。
var ap_max_delta: int = 0
## 幽灵隐现：持有此 Hediff 时该单位不可被攻击（can_be_targeted = false；任何伤害都无效）。
var untargetable: bool = false
## 显形规则：>0 时，若该单位周围（切比雪夫 ≤ 半径）出现敌方活跃单位，则移除本 Hediff（直到重新施加）。
var reveal_enemy_within: int = 0
## 无实体：>0 时，任何受到的伤害（按次）被压到该值：min(amount, fixed)。0 = 不限制。
var incoming_damage_fixed: int = 0
## 网困：持有此 Hediff 时不能主动移动（移动动作被拒）。
var immobilize: bool = false
## 最终闪避率乘数（网困 = 0.5）：在总闪避率（含最终闪避加成、clamp 之后）上相乘。
var final_evasion_multiplier: float = 1.0
## 解网要花一整回合：拥有者自身回合开始时若持有此类 Hediff，则本回合 AP 清 0 并移除它。
var lose_turn_to_remove: bool = false
## 攻击方最终命中率乘数（翔闪飞行 -20% = 0.8），在全部命中修正之后、必中武器覆写之前相乘。
var shot_chance_multiplier: float = 1.0
## 受伤时概率免伤并瞬移（翔闪飞行）：0 = 无；chance ∈ (0,1]，range = 正交方向最大瞬移距离。
var blink_on_damage_chance: float = 0.0
var blink_on_damage_range: int = 0
## 状态覆盖贴图（透明 PNG；如【被困网中】的摊开的网）：表现层 UnitView 唯一读取并绘制。
var overlay_texture: String = ""
## 程序化覆盖样式（如 "spider_web" 简笔画蜘蛛网）；非空时优先于 overlay_texture，不依赖贴图
var overlay_style: String = ""
var overlay_scale: float = 1.0


static func from_dict(data: Dictionary) -> HediffDefinition:
	var definition: HediffDefinition = HediffDefinition.new()
	definition.id = str(data.get("id", ""))
	definition.display_name = str(data.get("name", definition.id))
	definition.max_stacks = maxi(1, int(data.get("max_stacks", 1)))
	definition.duration_turns = maxi(1, int(data.get("duration_turns", 1)))
	definition.description = str(data.get("description", ""))
	definition.duration_unit = str(data.get("duration_unit", "回合"))
	definition.advance_on_turn = bool(data.get("advance_on_turn", true))
	definition.flat_per_stack = (data.get("flat_per_stack", {}) as Dictionary).duplicate()
	definition.percent_per_stack = (data.get("percent_per_stack", {}) as Dictionary).duplicate()
	definition.multiply_per_stack = (data.get("multiply_per_stack", {}) as Dictionary).duplicate()
	definition.tick_damage = int(data.get("tick_damage", 0))
	definition.tick_damage_alt = int(data.get("tick_damage_alt", 0))
	definition.tick_damage_alt_if = str(data.get("tick_damage_alt_if", ""))
	definition.tick_ignores_defense = bool(data.get("tick_ignores_defense", true))
	definition.family = str(data.get("family", "")).strip_edges()
	definition.cleared_by_crouch = bool(data.get("cleared_by_crouch", false))
	definition.grants_crouch = bool(data.get("grants_crouch", false))
	definition.is_debuff = bool(data.get("is_debuff", true))
	definition.ap_max_delta = int(data.get("ap_max_delta", 0))
	definition.untargetable = bool(data.get("untargetable", false))
	definition.reveal_enemy_within = int(data.get("reveal_enemy_within", 0))
	definition.incoming_damage_fixed = int(data.get("incoming_damage_fixed", 0))
	definition.immobilize = bool(data.get("immobilize", false))
	definition.final_evasion_multiplier = clampf(float(data.get("final_evasion_multiplier", 1.0)), 0.0, 10.0)
	definition.lose_turn_to_remove = bool(data.get("lose_turn_to_remove", false))
	definition.shot_chance_multiplier = clampf(float(data.get("shot_chance_multiplier", 1.0)), 0.0, 10.0)
	definition.blink_on_damage_chance = clampf(float(data.get("blink_on_damage_chance", 0.0)), 0.0, 1.0)
	definition.blink_on_damage_range = maxi(0, int(data.get("blink_on_damage_range", 0)))
	definition.overlay_texture = str(data.get("overlay_texture", ""))
	definition.overlay_style = str(data.get("overlay_style", ""))
	definition.overlay_scale = maxf(0.1, float(data.get("overlay_scale", 1.0)))
	return definition


## 同名不同后缀的一族（新顶旧）：显式 family 优先，否则取 display_name 在「·」之前的部分。
func family_key() -> String:
	if not family.is_empty():
		return family
	var display: String = display_name.strip_edges()
	var dot: int = display.find("·")
	return display.substr(0, dot).strip_edges() if dot > 0 else display


## 本回合开始时的扣血（每层累积）。
## 条件伤害在每次结算时按当前护盾 / 护甲判断（不锁定在施加时）。
func tick_damage_for(stacks: int, shield: float, armor: float) -> int:
	if tick_damage_alt > 0:
		var use_alt: bool = false
		match tick_damage_alt_if:
			"no_guard":
				use_alt = is_zero_approx(shield) and is_zero_approx(armor)
			"has_guard":
				use_alt = not is_zero_approx(shield) or not is_zero_approx(armor)
		if use_alt:
			return tick_damage_alt * stacks
	return tick_damage * stacks


func is_valid() -> bool:
	return not id.is_empty()
