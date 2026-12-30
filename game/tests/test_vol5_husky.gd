extends SceneTree
## vol5 哈士奇（战犬训练员【释放战犬】的召唤物）：数据层 + 只有 body 层的动物小人（pawn_sprite 单层小人扩展）。
## 来源：doc/关卡说明/复仇者们/新增敌人单位（小型）.md「愚人众战犬训练员」段；
##       小人素材：textures/things/pawn/animal/husky（上/下/侧三视图，用户 2026-12-29 提供）。

const ConfigLoader = preload("res://scripts/shared/config_loader.gd")
const WeaponRegistryClass = preload("res://scripts/systems/combat/weapon_registry.gd")
const PawnSpriteClass = preload("res://scripts/ui/battle/pawn_sprite.gd")
const HUSKY_BODY: String = "res://assets/ui/pawns/enemy/done/husky_body"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== vol5 哈士奇（召唤物数据 + 单层动物小人） ===")
	_test_pawn_assets()
	_test_pawn_sprite()
	_test_unit_config()
	_test_weapon()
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


func _test_pawn_assets() -> void:
	for suffix: String in ["front", "back", "side"]:
		var path: String = "%s_%s.png" % [HUSKY_BODY, suffix]
		_check("哈士奇小人素材 %s 已导入" % path, ResourceLoader.exists(path)
			and load(path) is Texture2D)


## 动物小人只有 body 一层（没有 head/apparel）——pawn_sprite 必须能画它。
func _test_pawn_sprite() -> void:
	var sprite: PawnSprite = PawnSpriteClass.new()
	sprite.setup({"body": HUSKY_BODY})
	_check("只有 body 层的动物小人 has_sprite() == true", sprite.has_sprite())
	var rect: Rect2 = sprite.canvas_rect()
	_check("动物小人能算出画布矩形（%s）" % str(rect), rect.size.x > 0.0 and rect.size.y > 0.0)
	_check("没配 head/apparel 的动物小人不会去取别的层（head='%s' apparel='%s'）" % [
		sprite.layer_path("head"), sprite.layer_path("apparel")],
		sprite.layer_path("head").is_empty() and sprite.layer_path("apparel").is_empty()
		and sprite.active_layers().has("body") and sprite.draws_body())
	sprite.set_facing("north")
	_check("背面朝向取 body_back（%s）" % sprite.layer_path("body"),
		sprite.layer_path("body").ends_with("husky_body_back.png"))
	sprite.set_facing("west")
	_check("西向用 side 镜像（mirrored=%s / %s）" % [str(sprite.is_mirrored()), sprite.layer_path("body")],
		sprite.is_mirrored() and sprite.layer_path("body").ends_with("husky_body_side.png"))


func _test_unit_config() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_husky.json")
	_check("fatui_husky 配置可读且 volume=vol5", not cfg.is_empty()
		and str(cfg.get("id", "")) == "fatui_husky" and str(cfg.get("volume", "")) == "vol5")
	if cfg.is_empty():
		return
	var l1: Dictionary = cfg.get("level1", {}) as Dictionary
	var l2: Dictionary = cfg.get("level2", {}) as Dictionary
	_check("属性 HP4 / SPEED8 / STRIKE0.70 / MOTIVE195（%s）" % str(l1),
		int(l1.get("HP", -1)) == 4 and int(l1.get("SPEED", -1)) == 8
		and absf(float(l1.get("STRIKE", -1.0)) - 0.70) < 0.001
		and int(l1.get("MOTIVE", -1)) == 195)
	_check("属性 DEF1 / ARMOR0 / SHIELD0（%s）" % str(l2),
		int(l2.get("DEF", -1)) == 1 and int(l2.get("ARMOR", -1)) == 0 and int(l2.get("SHIELD", -1)) == 0)
	_check("只带近战主武器 husky_bite（无副武器）",
		str((cfg.get("equipment", {}) as Dictionary).get("main", "")) == "husky_bite"
		and (cfg.get("equipment", {}) as Dictionary).get("side", null) == null)
	var pawn: Dictionary = cfg.get("pawn", {}) as Dictionary
	_check("小人只配 body 层（%s）" % str(pawn),
		str(pawn.get("body", "")) == HUSKY_BODY and not pawn.has("head"))
	_check("side_hint=enemy 且 ai_profile=default",
		str(cfg.get("side_hint", "")) == "enemy" and str(cfg.get("ai_profile", "")) == "default")


func _test_weapon() -> void:
	var index: Dictionary = ConfigLoader.read_json("res://data/weapons/_index.json")
	_check("husky_bite 已登记在 weapons/_index.json",
		(index.get("files", []) as Array).has("husky_bite.json"))
	var registry: WeaponRegistry = WeaponRegistryClass.new()
	registry.load_all()
	var bite: WeaponDefinition = registry.get_definition("husky_bite")
	_check("husky_bite 被 WeaponRegistry 加载", bite != null)
	if bite == null:
		return
	_check("咬合：近战 1 格 / 伤害 2 / 单段（is_melee=%s range=%d attack=%d burst=%d）" % [
		str(bite.is_melee()), int(bite.max_range), int(bite.attack), int(bite.burst)],
		bite.is_melee() and int(bite.max_range) == 1
		and int(bite.attack) == 2 and int(bite.burst) == 1)
