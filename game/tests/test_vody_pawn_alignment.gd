extends SceneTree
## Vody 偏移归一化守卫：不再使用 layer_fit，头发/衣服 PNG 四周留有空白。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Vody 图层偏移归一 ===")
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/vodyanitsa.json")
	var pawn: Dictionary = cfg.get("pawn", {}) as Dictionary
	_check("Vody 已移除 layer_fit", not pawn.has("layer_fit"))
	_check("Vody 保留 head_scale=0.6", is_equal_approx(float(pawn.get("head_scale", 1.0)), 0.6))
	var tints: Dictionary = pawn.get("tints", {}) as Dictionary
	_check("身体是肉色（%s）" % str(tints.get("body", "")), str(tints.get("body", "")) == "#EDC29E")
	_check("头部是肉色（%s）" % str(tints.get("head", "")), str(tints.get("head", "")) == "#EDC29E")
	for layer: String in ["apparel", "hair"]:
		var base: String = str(pawn.get(layer, ""))
		for suffix: String in ["south", "east", "north"]:
			var path: String = "%s_%s.png" % [base, suffix]
			var texture: Texture2D = load(path)
			_check("%s/%s 图片存在" % [layer, suffix], texture != null)
			if texture == null:
				continue
			var used: Rect2i = texture.get_image().get_used_rect()
			_check("%s/%s 四周留白（used=%s）" % [layer, suffix, str(used)],
				used.position.x >= 2 and used.position.y >= 2
				and used.end.x <= 254 and used.end.y <= 254)
			if layer == "hair" and suffix != "south":
				_check("%s/%s 保留原宽度（%d）" % [layer, suffix, used.size.x], used.size.x >= 145)
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.PLAYER, cfg)
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(unit.pawn_layers())
	_check("Vody 小人可装配", sprite.has_sprite())
	_check("衣服使用默认 offset", sprite._layer_fit_of("apparel").is_equal_approx(Vector4(0, 0, 1, 1)))
	_check("头发使用默认 offset", sprite._layer_fit_of("hair").is_equal_approx(Vector4(0, -0.25, 1, 1)))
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
