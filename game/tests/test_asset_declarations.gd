extends SceneTree
## 素材声明表（data/ui/asset_declarations.json）的守护测试。
##
## 口径来自 DECISIONS A-31 + 用户 2026-11-22 的五条素材原则：
##   tiles 全是地表(OPEN) / furniture 全是半身掩体 / wall 除岩浆墙外全身掩体、
##   岩浆墙=纯障碍、沙袋=半身掩体 / plant 32×32 纯装饰(OPEN)、64×64 树全身掩体且**只占 1×1**。
##
## 除正例外必须包含反例（CONVENTIONS §5.4）：kind 拼错、尺寸非 32 倍数、
## 占格大于图、表里缺规则 —— 四种都必须被判定为错误。

const AssetDeclarations = preload("res://scripts/shared/asset_declarations.gd")
const CellKind = preload("res://scripts/shared/cell_kind.gd")

const FOLDERS: Array[String] = [
	"res://assets/tiles",
	"res://assets/ui/furniture",
	"res://assets/ui/furniture_hd",
	"res://assets/ui/wall",
	"res://assets/ui/plant",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 素材声明表 ===")
	var table: Dictionary = AssetDeclarations.load_table()
	var assets: Array = []
	for folder: String in FOLDERS:
		_collect(folder, assets)
	var sizes: Dictionary = {}
	for asset: Dictionary in assets:
		sizes[str(asset["path"])] = asset["px"]

	_test_table_shape(table)
	_test_coverage(table, assets)
	_test_spot_checks(table, sizes)
	_test_kind_names()
	_test_negatives(table, assets)
	_test_removed_assets()

	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_table_shape(table: Dictionary) -> void:
	_eq("version", int(table.get("version", 0)), 1)
	_eq("cell_px", int(table.get("cell_px", 0)), 32)
	_eq("anchor", str(table.get("anchor", "")), "top_left")
	var rules: Array = table.get("rules", [])
	_eq("规则条数", rules.size(), 33)   # 21 + P2 高清 3 + B5 furniture_hd ×4 + B7 多格 furniture_hd ×5（2026-12-31）
	var ids: Array[String] = []
	for rule: Variant in rules:
		ids.append(str((rule as Dictionary).get("id", "")))
	_eq("规则 id 唯一", _unique(ids), ids.size())
	_eq("排除项条数", (table.get("exclude", []) as Array).size(), 1)


func _test_coverage(table: Dictionary, assets: Array) -> void:
	_eq("素材总数（tiles+furniture+furniture_hd+wall+plant）", assets.size(), 440)   # +1: 整图家具 target.png（2026-11-28）+1: void.png（2026-12-31）+ B5 42 + B6 单格 12 + B7 多格 42（2026-12-31）
	var report: Dictionary = AssetDeclarations.audit(table, assets)
	_eq("已声明", (report["declared"] as Array).size(), 434)   # 330 + 6 张烘焙门图标（2026-11-24）+ target.png + void.png + B5 42 + B6 12 + B7 42
	_eq("未声明", (report["unmatched"] as Array).size(), 0)
	_eq("被排除", (report["excluded"] as Array).size(), 6)
	_eq("尺寸/占格不自洽", (report["errors"] as Array).size(), 0)
	if not (report["unmatched"] as Array).is_empty():
		print("  未声明样例：", (report["unmatched"] as Array).slice(0, 5))
	if not (report["errors"] as Array).is_empty():
		print("  不自洽样例：", (report["errors"] as Array).slice(0, 5))
	_eq("tiles 已声明", _count_prefix(report["declared"], "res://assets/tiles/"), 36)
	_eq("furniture 已声明（切块后 113 块）", _count_prefix(report["declared"], "res://assets/ui/furniture/"), 113)
	_eq("furniture_hd 已声明（B5 42 + B6 单格 12 + B7 多格 42 = 96 张）", _count_prefix(report["declared"], "res://assets/ui/furniture_hd/"), 96)
	_eq("wall 已声明", _count_prefix(report["declared"], "res://assets/ui/wall/"), 134)   # 128 + 6 张 door_*.png
	_eq("plant 已声明", _count_prefix(report["declared"], "res://assets/ui/plant/"), 55)
	_eq("menuicon 被排除", _count_prefix(report["excluded"], "res://assets/ui/wall/"), 6)


func _test_spot_checks(table: Dictionary, sizes: Dictionary) -> void:
	# —— 用户 2026-11-22 的五条原则 ——
	_expect(table, sizes, "res://assets/tiles/pavedtile.png", "ground", "OPEN", 1, 1)
	_expect(table, sizes, "res://assets/tiles/gravel.png", "ground", "OPEN", 1, 1)
	_expect(table, sizes, "res://assets/tiles/roughhewnrock.png", "ground", "OPEN", 1, 1)
	_expect(table, sizes, "res://assets/tiles/roughstone.png", "ground", "OPEN", 1, 1)
	# 镂空地形格（用户 2026-12-31）：透明地形贴图，语义是 BLOCKER（不可通行/挡视线/无掩体）
	_expect(table, sizes, "res://assets/tiles/void.png", "ground", "BLOCKER", 1, 1)
	# 家具 = 半身掩体；已切成 32×32 小块（每块 1×1），原物件的整体尺寸记在 sliced_objects
	_expect(table, sizes, "res://assets/ui/furniture/tableshort_back.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture/tablelong_back_r0c0.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture/tablelong_back_r2c0.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture/tablelong_side_r0c2.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture/doublebed_back_r1c1.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture/bed_back_r1c0.png", "half_cover", "PASSABLE_COVER", 1, 1)
	# —— B5 家具 HD（2026-12-31）：每格 256 视觉（运行时 32 格），不能按像素算成 8×8 ——
	_expect(table, sizes, "res://assets/ui/furniture_hd/armchair_N.png", "half_cover", "PASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/furniture_hd/shelf_N.png", "half_cover", "PASSABLE_COVER", 2, 1)
	_expect(table, sizes, "res://assets/ui/furniture_hd/bed_N.png", "half_cover", "PASSABLE_COVER", 1, 2)
	_expect(table, sizes, "res://assets/ui/furniture_hd/target_S.png", "decor", "OPEN", 1, 1)
	# B7 多格：2×2 / 3×1 / 1×3 / 2×3 / 3×2 整件占格；不能按像素算成 16×16 等
	_expect(table, sizes, "res://assets/ui/furniture_hd/doublebed_S.png", "half_cover", "PASSABLE_COVER", 2, 2)
	_expect(table, sizes, "res://assets/ui/furniture_hd/tablelong_E.png", "half_cover", "PASSABLE_COVER", 3, 1)
	_expect(table, sizes, "res://assets/ui/furniture_hd/tablelong_N.png", "half_cover", "PASSABLE_COVER", 1, 3)
	_expect(table, sizes, "res://assets/ui/furniture_hd/billiardstable_N.png", "half_cover", "PASSABLE_COVER", 2, 3)
	_expect(table, sizes, "res://assets/ui/furniture_hd/billiardstable_E.png", "half_cover", "PASSABLE_COVER", 3, 2)
	# 切块没有丢掉「原物件占几格」这一信息（A-31 的占地声明）
	var sliced: Dictionary = table.get("sliced_objects", {})
	_eq("sliced_objects 记录 tablelong_back = 1×3", str(_cells_of(sliced, "tablelong_back")), str([1, 3]))
	_eq("sliced_objects 记录 doublebed_back = 2×2", str(_cells_of(sliced, "doublebed_back")), str([2, 2]))
	_eq("sliced_objects 条目数", sliced.size() - 1, 36)
	# 墙：六种全身掩体 / 岩浆墙纯障碍 / 沙袋半身
	_expect(table, sizes, "res://assets/ui/wall/rock_atlas/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/rockflecked_atlas/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/compactedmachinery_atlas/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/wall_atlas_bricks/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/wall_atlas_planks/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/wall_atlas_smooth/r0c3.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/rockflecked_atlas_m/r0c3.png", "lava_wall", "BLOCKER", 1, 1)
	_expect(table, sizes, "res://assets/ui/wall/sandbags_atlas/r0c3.png", "half_cover", "PASSABLE_COVER", 1, 1)
	# 植物：32×32 装饰 / 64×64 树全身掩体且只占 1×1；P2 高清 256 草 / 512 树沿用同一语义
	_expect(table, sizes, "res://assets/ui/plant/dandelion/dandelion.png", "decor", "OPEN", 1, 1)
	_expect(table, sizes, "res://assets/ui/plant/treeoak/treeoaka.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_check("树声明了向上溢出", _entry(sizes, table, "res://assets/ui/plant/treeoak/treeoaka.png").get("overflow", "") == "up")
	_expect(table, sizes, "res://assets/ui/plant/dandelion/dandelionb.png", "decor", "OPEN", 1, 1)
	_check("P2 高清草 256 声明为 1×1 装饰、无溢出",
		_entry(sizes, table, "res://assets/ui/plant/dandelion/dandelionb.png").get("overflow", "") == "none")
	_expect(table, sizes, "res://assets/ui/plant/grass/grassa.png", "decor", "OPEN", 1, 1)
	_expect(table, sizes, "res://assets/ui/plant/treepine/treepinea.png", "full_cover", "IMPASSABLE_COVER", 1, 1)
	_check("P2 高清树 512 仍声明向上溢出",
		_entry(sizes, table, "res://assets/ui/plant/treepine/treepinea.png").get("overflow", "") == "up")
	# 装饰既然等于空地，就不能被当成掩体（反过来说：OPEN 的 is_cover 为 false）
	_check("装饰(OPEN)不算掩体", not CellKind.is_cover(CellKind.Type.OPEN))
	_check("装饰(OPEN)不挡视线也不挡路",
		not CellKind.blocks_los(CellKind.Type.OPEN) and not CellKind.blocks_movement(CellKind.Type.OPEN))


func _test_kind_names() -> void:
	_eq("from_name OPEN", CellKind.from_name("OPEN"), CellKind.Type.OPEN)
	_eq("from_name PASSABLE_COVER", CellKind.from_name("PASSABLE_COVER"), CellKind.Type.PASSABLE_COVER)
	_eq("from_name IMPASSABLE_COVER", CellKind.from_name("IMPASSABLE_COVER"), CellKind.Type.IMPASSABLE_COVER)
	_eq("from_name BLOCKER", CellKind.from_name("BLOCKER"), CellKind.Type.BLOCKER)
	_eq("from_name 拼错 -> -1", CellKind.from_name("COVER"), -1)
	_eq("from_name 空 -> -1", CellKind.from_name(""), -1)


func _test_negatives(table: Dictionary, assets: Array) -> void:
	# 1) kind 拼错
	_check("反例：kind 拼错必须报错",
		not AssetDeclarations.validate(table, {"kind": "COVER"}, Vector2i(32, 32)).is_empty())
	# 2) 尺寸不是 32 的倍数
	_check("反例：62x32 必须报错",
		not AssetDeclarations.validate(table, {"kind": "OPEN"}, Vector2i(62, 32)).is_empty())
	# 3) 占格大于图
	_check("反例：32x32 声明 2x2 必须报错",
		not AssetDeclarations.validate(table,
			{"kind": "OPEN", "footprint": {"w": 2, "h": 2}}, Vector2i(32, 32)).is_empty())
	# 4) 表里缺规则 -> 必须报"未声明"，而不是静默放行
	var broken: Dictionary = table.duplicate(true)
	var kept: Array = []
	for rule: Variant in broken.get("rules", []):
		if str((rule as Dictionary).get("id", "")) != "plant_decor":
			kept.append(rule)
	broken["rules"] = kept
	var plant_assets: Array = []
	for asset: Dictionary in assets:
		if str(asset["path"]).begins_with("res://assets/ui/plant/"):
			plant_assets.append(asset)
	var report: Dictionary = AssetDeclarations.audit(broken, plant_assets)
	# B3 接入后：plant_decor(32) 只剩 6 张未上场旧草；256 高清草（B2 15 + B3 20）走 plant_decor_hd，树走 tree_hd。
	_eq("反例：删掉 plant_decor 后未声明数量", (report["unmatched"] as Array).size(), 6)
	# 5) 合法条目必须返回空串（与反例成对，防止"永远报错"的假通过）
	_eq("正例：合法条目无错误",
		AssetDeclarations.validate(table, {"kind": "OPEN"}, Vector2i(32, 32)), "")


func _test_removed_assets() -> void:
	_check("underwall.png（1x1 破损图）已删除",
		not FileAccess.file_exists("res://assets/tiles/underwall.png"))
	for name: String in ["rock_atlas", "sandbags_atlas", "wall_atlas_bricks"]:
		_check("图集原图已移出项目：%s" % name,
			not FileAccess.file_exists("res://assets/ui/wall/%s.png" % name))


func _expect(table: Dictionary, sizes: Dictionary, path: String,
		category: String, kind: String, w: int, h: int) -> void:
	var entry: Dictionary = _entry(sizes, table, path)
	var label: String = path.get_file()
	_eq("%s 分类" % label, str(entry.get("category", "")), category)
	_eq("%s kind" % label, str(entry.get("kind", "")), kind)
	_eq("%s 占格 w" % label, int(entry.get("cells_w", 0)), w)
	_eq("%s 占格 h" % label, int(entry.get("cells_h", 0)), h)
	_eq("%s 自洽" % label, str(entry.get("error", "")), "")


## JSON 数字读出来是 float，比对前先转 int（否则 [1.0, 3.0] != [1, 3]）
func _cells_of(sliced: Dictionary, name: String) -> Array[int]:
	var raw: Variant = sliced.get(name, [])
	var out: Array[int] = []
	for item: Variant in (raw as Array):
		out.append(int(item))
	return out


func _entry(sizes: Dictionary, table: Dictionary, path: String) -> Dictionary:
	if not sizes.has(path):
		_check("素材存在：%s" % path, false)
		return {}
	return AssetDeclarations.resolve(table, path, sizes[path])


func _collect(dir_path: String, out: Array) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if not file_name.to_lower().ends_with(".png"):
			continue
		var full: String = dir_path.path_join(file_name)
		var image: Image = Image.load_from_file(full)
		var size: Vector2i = Vector2i.ZERO
		if image != null and not image.is_empty():
			size = Vector2i(image.get_width(), image.get_height())
		out.append({"path": full, "px": size})
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)


func _count_prefix(list: Array, prefix: String) -> int:
	var n: int = 0
	for item: Variant in list:
		if str(item).begins_with(prefix):
			n += 1
	return n


func _unique(list: Array[String]) -> int:
	var seen: Dictionary = {}
	for item: String in list:
		seen[item] = true
	return seen.size()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("[FAIL] " + label)


func _eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s（实际 %s，期望 %s）" % [label, str(actual), str(expected)], actual == expected)
