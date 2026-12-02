extends SceneTree
## NPC / 敌人小人：配置有分层 pawn，且头像/行动轴头像文件存在。

var _checks: int = 0
var _failures: int = 0
const IDS: Array[String] = [
	"visage", "prasatige", "fatui_guerrilla", "fatui_line_infantry",
	"fatui_7thguard_arsonist", "fatui_7thguard_captain",
]


func _initialize() -> void:
	print("=== NPC/敌人 小人 & 头像 ===")
	for id: String in IDS:
		var path: String = "res://data/units/%s.json" % id
		var cfg: Dictionary = ConfigLoader.read_json(path)
		_check("%s 配置读取" % id, not cfg.is_empty())
		var unit: UnitState = UnitState.new()
		unit.setup(1, UnitState.Side.ENEMY, cfg)
		_check("%s 有分层 pawn" % id, not unit.pawn_layers().is_empty())
		var sprite: PawnSprite = PawnSprite.new()
		sprite.setup(unit.pawn_layers())
		_check("%s 小人素材能装配" % id, sprite.has_sprite())
		var avatar: String = str(cfg.get("avatar", ""))
		_check("%s 有头像名" % id, not avatar.is_empty())
		_check("%s 大头像存在" % id, ResourceLoader.exists(
			"res://assets/ui/avatar/avatar_pic/%s.png" % avatar))
		_check("%s 圆形头像存在" % id, ResourceLoader.exists(
			"res://assets/ui/avatar/avatar_circle/%s.png" % avatar))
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
