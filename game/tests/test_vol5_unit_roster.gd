extends SceneTree
## vol5 新增敌人单位数据层（doc/关卡说明/复仇者们/新增敌人单位（小型）.md）：
##   · 6 个小型敌人（指挥官 / 政委 / 生化兵 / 战犬训练员 / 工程兵 / 灵能士兵）的属性、位阶、武器、小人资产；
##   · 敌人带 WILL 但永不溃退（UnitState.has_will() 按阵营判定），WILL 只降低心控命中率。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")
const AttributeSet = preload("res://scripts/systems/combat/attribute_set.gd")
const ControlFormula = preload("res://scripts/systems/combat/control_formula.gd")

## id -> [rank, role, main, side, HP, SPEED, SHOOT, STRIKE, MOTIVE, WILL, DEF, SHOOT_DIM, STRIKE_DIM, ARMOR, SHIELD]
const EXPECTED: Dictionary = {
	"fatui_commander": ["Inscribed", "support", "heavysmg", "longsword", 19, 4, 0.58, 0.63, 164, 92, 7, 0.10, 0.10, 1, 5],
	"fatui_commissar": ["Inscribed", "support", "heavysmg", "longsword", 23, 4, 0.63, 0.68, 172, 98, 7, 0.10, 0.10, 1, 7],
	"fatui_biochemicals": ["Normal", "strike", "fatui_rifle", "fatui_pistol", 5, 6, 0.55, 0.55, 101, 0, 1, 0.0, 0.0, 0, 1],
	"fatui_houndtrainer": ["Elite", "support", "fatui_rifle", "fatui_pistol", 3, 5, 0.60, 0.60, 155, 0, 1, 0.0, 0.0, 0, 3],
	"fatui_meteorology": ["Elite", "support", "sword_01", "fatui_pistol", 4, 4, 0.45, 0.45, 82, 0, 3, 0.0, 0.0, 0, 8],
	"fatui_psychics": ["Elite", "strike", "fatui_rifle", "fatui_pistol", 8, 3, 0.60, 0.55, 84, 46, 2, 0.0, 0.0, 0, 5],
}

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== vol5 新增敌人单位数据层（属性 / 武器 / 资产 / WILL 口径） ===")
	_test_configs()
	_test_will_semantics()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _test_configs() -> void:
	for id: String in EXPECTED.keys():
		var exp: Array = EXPECTED[id] as Array
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % id)
		var want_volume: String = "shared" if id in ["fatui_commander", "fatui_commissar"] else "vol5"
		_check("%s 配置可读且 id/volume 正确（%s；第六章复用升 shared）" % [id, want_volume],
			not cfg.is_empty() and str(cfg.get("id", "")) == id and str(cfg.get("volume", "")) == want_volume)
		if cfg.is_empty():
			continue
		var l1: Dictionary = cfg.get("level1", {}) as Dictionary
		var l2: Dictionary = cfg.get("level2", {}) as Dictionary
		var eq: Dictionary = cfg.get("equipment", {}) as Dictionary
		var ok_rank: bool = str(cfg.get("rank", "")) == str(exp[0]) and str(cfg.get("role", "")) == str(exp[1])
		var ok_weapon: bool = str(eq.get("main", "")) == str(exp[2]) and str(eq.get("side", "")) == str(exp[3])
		var ok_l1: bool = int(l1.get("HP", -1)) == int(exp[4]) and int(l1.get("SPEED", -1)) == int(exp[5]) \
			and absf(float(l1.get("SHOOT", -1.0)) - float(exp[6])) < 0.001 \
			and absf(float(l1.get("STRIKE", -1.0)) - float(exp[7])) < 0.001 \
			and int(l1.get("MOTIVE", -1)) == int(exp[8]) and int(l1.get("WILL", -1)) == int(exp[9])
		var ok_l2: bool = int(l2.get("DEF", -1)) == int(exp[10]) \
			and absf(float(l2.get("SHOOT_DIM", -1.0)) - float(exp[11])) < 0.001 \
			and absf(float(l2.get("STRIKE_DIM", -1.0)) - float(exp[12])) < 0.001 \
			and int(l2.get("ARMOR", -1)) == int(exp[13]) and int(l2.get("SHIELD", -1)) == int(exp[14])
		_check("%s 位阶/定位 = %s/%s" % [id, str(exp[0]), str(exp[1])], ok_rank)
		_check("%s 主/副武器 = %s / %s" % [id, str(exp[2]), str(exp[3])], ok_weapon)
		_check("%s 六项属性（HP/SPEED/SHOOT/STRIKE/MOTIVE/WILL）与设计文档一致" % id, ok_l1)
		_check("%s 防御五项（DEF/SHOOT_DIM/STRIKE_DIM/ARMOR/SHIELD）与设计文档一致" % id, ok_l2)
		var pawn_ok: bool = ResourceLoader.exists("res://assets/ui/pawns/enemy/done/%s_body_front.png" % id) \
			and ResourceLoader.exists("res://assets/ui/pawns/enemy/done/%s_head_front.png" % id) \
			and ResourceLoader.exists("res://assets/ui/pawns/enemy/done/%s_apparel_south.png" % id)
		_check("%s 小人素材存在（body/head/apparel）" % id, pawn_ok)
		_check("%s 声明了 ai_profile" % id, not str(cfg.get("ai_profile", "")).is_empty())


func _test_will_semantics() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_commander.json")
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.ENEMY, cfg)
	_check("指挥官带 WILL=92 但敌人不参与溃退判定（has_will=false）",
		absf(unit.attributes.get_final(AttributeSet.WILL) - 92.0) < 0.001 and not unit.has_will())
	var ally: UnitState = UnitState.new()
	ally.setup(2, UnitState.Side.PLAYER, ConfigLoader.read_json("res://data/units/vodyanitsa.json"))
	_check("我方单位照常参与意志系统（has_will=true）", ally.has_will())
	_check("WILL 让心控几乎必失败：WILL 92 -> %.2f、WILL 46 -> %.2f、WILL 0 -> %.2f" % [
		ControlFormula.success_chance(92.0), ControlFormula.success_chance(46.0), ControlFormula.success_chance(0.0)],
		absf(ControlFormula.success_chance(92.0) - 0.23) < 0.001
		and absf(ControlFormula.success_chance(46.0) - 0.69) < 0.001
		and absf(ControlFormula.success_chance(0.0) - 1.0) < 0.001)
