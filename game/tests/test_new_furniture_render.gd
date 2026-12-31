extends SceneTree
## 整图家具在 Godot 的落位：160/64 等**无 HD 映射**的旧整图必须按 footprint 中心画，而不是按左上格中心。
## 2026-12-31：`furniture:billiardstable` 已接入 B7 HD 整件，本夹具改用未接入 HD 的旧 item 守回退路径。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 新家具整图渲染 ===")
	var data: MapData = MapData.from_dict({
		"id": "new_furniture", "version": 1, "schema_version": 2, "size": [20, 20],
		"palette": {"terrain": ["soil"]},
		"layers": {"terrain": [[[400, 0]]]},
		"props": [{
			"item": "furniture:legacy_billiardstable", "layer": "furniture", "x": 10, "y": 10,
			"w": 2, "h": 3, "kind": "PASSABLE_COVER",
			"pieces": [{"file": "assets/misc_baked/billiardstable_r0.png", "col": 0, "row": 0}],
		}],
	})
	_check("MapData 干净（%s）" % str(data.errors), data.is_clean())
	var view: MapView = MapView.new()
	get_root().add_child(view)
	_check("MapView build（%s）" % str(view.errors), view.build(data))
	var props: Node = view.get_node_or_null("Props")
	_check("Props 有 1 张原图", props != null and props.get_child_count() == 1)
	if props != null and props.get_child_count() > 0:
		var sprite: Sprite2D = props.get_child(0) as Sprite2D
		_check("整图纹理 64×96", sprite.texture.get_width() == 64 and sprite.texture.get_height() == 96)
		_check("整图按 footprint 中心落位（%s）" % str(sprite.position),
			sprite.position.is_equal_approx(Vector2((10 + 1) * 32, (10 + 1.5) * 32)))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
