extends SceneTree
## 地图素材索引「新鲜度」与「门语义」守卫（2026-12-31；事故见 doc/20261130_2251/REGRESSIONS.md 四十三）。
##
## 守两件事：
##   ① **新鲜度**：data/mapgen/asset_index.json / tile_colors.json 必须与「按当前
##      asset_declarations.json + 素材树重算」的结果**逐字节一致**
##      （生成器与守卫共用 AssetIndexBuilder.build —— 声明表改了没重跑 tools/sync/sync_map_assets.gd → 红）。
##   ② **门语义唯一真相**：门 = 声明表 `door: true`（+ kind=IMPASSABLE_COVER），
##      **不是** kind==OPEN 的代理；编辑器清单 editor_assets.json 的「门」页签只能是 door==true 的素材，
##      「墙」页签里不能有门。
const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const AssetIndexBuilder = preload("res://tools/sync/asset_index_builder.gd")
const INDEX_PATH: String = "res://data/mapgen/asset_index.json"
const COLORS_PATH: String = "res://data/mapgen/tile_colors.json"
const EDITOR_ASSETS_PATH: String = "res://data/mapgen/editor_assets.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 素材索引新鲜度 / 门语义守卫 ===")
	var table: Dictionary = AssetDeclarations.load_table()
	var built: Dictionary = AssetIndexBuilder.build(table)
	var want_index: String = JSON.stringify(built["index"], "  ")
	var want_colors: String = JSON.stringify(built["colors"], "  ")
	_check_text("asset_index.json == 生成器按当前声明表+素材树重算的结果", _read(INDEX_PATH), want_index)
	_check_text("tile_colors.json == 生成器按当前声明表+素材树重算的结果", _read(COLORS_PATH), want_colors)

	# —— 门语义：唯一真相 = 声明的 door 字段 ——
	var index: Dictionary = _parse(_read(INDEX_PATH))
	var assets: Array = index.get("assets", []) as Array
	var door_names: Array[String] = []
	var door_kind_bad: Array[String] = []
	for entry: Variant in assets:
		var row: Dictionary = entry as Dictionary
		if not bool(row.get("door", false)):
			continue
		var path: String = str(row.get("path", ""))
		door_names.append(path.get_file())
		if str(row.get("kind", "")) != "IMPASSABLE_COVER":
			door_kind_bad.append("%s:%s" % [path.get_file(), str(row.get("kind", ""))])
	door_names.sort()
	_eq("索引里 door=true 的素材 = 6 张 door_*.png（实际 %s）" % str(door_names),
		str(door_names), str(["door_autodoor.png", "door_doorsimple.png", "door_sandbags.png", "door_wallbricks.png", "door_wallplanks.png", "door_wallsmooth.png"]))
	_check("所有 door=true 的素材 kind=IMPASSABLE_COVER（异常 %s）" % str(door_kind_bad), door_kind_bad.is_empty())

	# —— 编辑器清单：门页签 = door==true；墙页签不含门 ——
	var editor: Dictionary = _parse(_read(EDITOR_ASSETS_PATH))
	var door_items: Array = []
	var wall_items: Array = []
	for tab_raw: Variant in (editor.get("tabs", []) as Array):
		var tab: Dictionary = tab_raw as Dictionary
		if str(tab.get("id", "")) == "door":
			door_items = tab.get("items", []) as Array
		elif str(tab.get("id", "")) == "wall":
			wall_items = tab.get("items", []) as Array
	_check("编辑器「门」页签 6 件（实际 %d）" % door_items.size(), door_items.size() == 6)
	var door_flag_missing: Array[String] = []
	for item_raw: Variant in door_items:
		var item: Dictionary = item_raw as Dictionary
		if not bool(item.get("door", false)):
			door_flag_missing.append(str(item.get("id", "")))
	_check("门页签里每件都带 door=true（缺失 %s）" % str(door_flag_missing), door_flag_missing.is_empty())
	_check("编辑器「墙」页签 128 件（实际 %d）" % wall_items.size(), wall_items.size() == 128)
	var door_in_wall: Array[String] = []
	for item_raw2: Variant in wall_items:
		var item2: Dictionary = item_raw2 as Dictionary
		if bool(item2.get("door", false)):
			door_in_wall.append(str(item2.get("id", "")))
	_check("墙页签里没有门（混入 %s）" % str(door_in_wall), door_in_wall.is_empty())

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _parse(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}


func _check_text(label: String, actual: String, expected: String) -> void:
	_checks += 1
	if actual == expected:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
		print("     实际长度 %d / 期望长度 %d；第一处差异：%s" % [actual.length(), expected.length(), _first_diff(actual, expected)])


func _first_diff(a: String, b: String) -> String:
	var limit: int = mini(mini(a.length(), b.length()), 100000)
	for i: int in limit:
		if a[i] != b[i]:
			var from: int = maxi(0, i - 40)
			return "第 %d 字符 实际…%s… / 期望…%s…" % [i, a.substr(from, mini(80, a.length() - from)), b.substr(from, mini(80, b.length() - from))]
	return "前缀相同，长度不同（实际 %d / 期望 %d）" % [a.length(), b.length()]


func _eq(label: String, actual: String, expected: String) -> void:
	_checks += 1
	if actual == expected:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] %s（实际 %s，期望 %s）" % [label, actual, expected])


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
