extends SceneTree
## 新家具：31 件目录、占格、kind/tintable、四向变体、烘焙图尺寸。

var _checks: int = 0
var _failures: int = 0
const NEW_IDS: Array[String] = [
	"billiardstable", "cryo_generator_i", "cryo_generator_ii", "cryo_generator_iii",
	"sbz_gravship_crate", "sbz_large_gravship_crate", "sbz_long_gravship_crate",
	"refrigerated_box_trucks", "barrel_a", "barrel_b", "bundle_a", "bundle_b", "bundle_c",
	"canister_a", "crate_a", "crate_b", "crate_c", "crate_d", "crate_e", "crate_f", "crate_g",
	"african_violet", "aquarium", "aquarium_basic", "atwood_candles", "house_plant", "water_plant",
]


func _initialize() -> void:
	print("=== 新家具目录 / 烘焙 ===")
	var catalog: Dictionary = ConfigLoader.read_json("res://data/mapgen/furniture_catalog.json")
	var items: Array = catalog.get("items", [])
	_check("目录 78 件（实际 %d）" % items.size(), items.size() == 78)   # +1: target.png（2026-11-28）
	for id: String in NEW_IDS:
		var found: Dictionary = {}
		for item: Dictionary in items:
			if str(item.get("id", "")) == id:
				found = item
				break
		if found.is_empty():
			_check("%s 在目录" % id, false)
			continue
		var variants: Array = found.get("variants", [])
		_check("%s 有 %d 个朝向/变体" % [id, variants.size()], variants.size() >= 1)
		var first: Dictionary = variants[0] if not variants.is_empty() else found
		var piece: Dictionary = (first.get("pieces", []) as Array)[0] if not (first.get("pieces", []) as Array).is_empty() else {}
		var texture: Texture2D = load("res://" + str(piece.get("file", ""))) as Texture2D
		_check("%s 烘焙图尺寸 = 占格×32" % id,
			texture != null and texture.get_width() == int(first.get("w", 0)) * 32
			and texture.get_height() == int(first.get("h", 0)) * 32)
	_check("低温发生器 I 全掩体 5×5", _has(items, "cryo_generator_i", "IMPASSABLE_COVER", 5, 5))
	_check("台球桌半掩 2×3", _has(items, "billiardstable", "PASSABLE_COVER", 2, 3))
	_check("冷藏货车全掩体且含 3×2 朝向", _has(items, "refrigerated_box_trucks", "IMPASSABLE_COVER", 2, 3)
		and _has_variant(items, "refrigerated_box_trucks", 3, 2))
	_check("木桶 A 可染色", _has_tint(items, "barrel_a", true))
	_check("木桶 B 可染色", _has_tint(items, "barrel_b", true))
	_check("台球桌不可染色", _has_tint(items, "billiardstable", false))
	_check("室内盆栽全掩体", _has(items, "house_plant", "IMPASSABLE_COVER", 1, 1))
	_check("水生植物装饰", _has(items, "water_plant", "OPEN", 1, 1))
	_check("非洲紫罗兰四变体", _variant_count(items, "african_violet") == 4)
	_check("阿特伍德蜡烛四变体", _variant_count(items, "atwood_candles") == 4)
	_check("水生植物四变体", _variant_count(items, "water_plant") == 4)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _has(items: Array, id: String, kind: String, w: int, h: int) -> bool:
	for item: Dictionary in items:
		if str(item.get("id", "")) == id:
			return str(item.get("kind", "")) == kind and int(item.get("w", 0)) == w and int(item.get("h", 0)) == h
	return false


func _has_tint(items: Array, id: String, tintable: bool) -> bool:
	for item: Dictionary in items:
		if str(item.get("id", "")) == id:
			return bool(item.get("tintable", false)) == tintable
	return false


func _has_variant(items: Array, id: String, w: int, h: int) -> bool:
	for item: Dictionary in items:
		if str(item.get("id", "")) == id:
			for v: Dictionary in (item.get("variants", []) as Array):
				if int(v.get("w", 0)) == w and int(v.get("h", 0)) == h: return true
	return false


func _variant_count(items: Array, id: String) -> int:
	for item: Dictionary in items:
		if str(item.get("id", "")) == id:
			return (item.get("variants", []) as Array).size()
	return -1


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
