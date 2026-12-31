extends SceneTree
## M-14：地图素材契约测试。
## 守的是「地图生成/编辑器依赖的素材事实」：索引存在、条数对、分类对、尺寸对、语义对。
## 任何一个素材被挪走/改名/改尺寸，这里立刻红 —— 而不是等到地图铺出来才发现。
const INDEX_PATH: String = "res://data/mapgen/asset_index.json"
const COLORS_PATH: String = "res://data/mapgen/tile_colors.json"
const VALID_HINTS: Array[String] = ["ground", "grass", "tree", "debris", "wall", "furniture", "furniture_hd"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 地图素材契约（M-14）===")
	if not FileAccess.file_exists(INDEX_PATH):
		_check("素材索引存在", false)
		_finish()
		return
	var file: FileAccess = FileAccess.open(INDEX_PATH, FileAccess.READ)
	var index: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	_check("索引可解析", not index.is_empty())
	_check("版本 = 1", int(index.get("version", 0)) == 1)
	var assets: Array = index.get("assets", [])
	print("  素材总数：%d" % assets.size())
	_check("素材条数 > 300", assets.size() > 300)
	var by_hint: Dictionary = {}
	var bad_paths: Array[String] = []
	var bad_hints: Array[String] = []
	var bad_ground: Array[String] = []
	var bad_grass: Array[String] = []
	var bad_tree: Array[String] = []
	var bad_debris: Array[String] = []
	var bad_void: Array[String] = []
	for entry: Dictionary in assets:
		var hint: String = str(entry.get("layer_hint", ""))
		if not VALID_HINTS.has(hint):
			bad_hints.append(hint)
		by_hint[hint] = int(by_hint.get(hint, 0)) + 1
		var path: String = str(entry.get("path", ""))
		if not ResourceLoader.exists(path):
			bad_paths.append(path)
		var size: Array = entry.get("size", [0, 0])
		var kind: String = str(entry.get("kind", ""))
		# 地基层允许的语义只有三种：OPEN（可走）/ DEEP_WATER（水面，不可走不挡视线）/
		# BLOCKER（镂空地形格：不可通行 + 挡视线 + 无掩体；用户 2026-12-31）。
		# 规则按 kind 说话、不点名具体文件；「BLOCKER 必须是无地基（全透明贴图）」另有一条通用断言。
		var ground_kind_ok: bool = kind == "OPEN" or kind == "DEEP_WATER" or kind == "BLOCKER"
		# 地表逻辑恒为 1×1（cells_w/h==1）；回填后的 P0 高清贴图是 256×256（s=8），其余旧地表仍 32×32。
		var ground_px_ok: bool = int(size[0]) == 32 or (int(size[0]) == 256 and int(entry.get("cells_w", 0)) == 1 and int(entry.get("cells_h", 0)) == 1)
		if hint == "ground" and (not ground_px_ok or not ground_kind_ok):
			bad_ground.append(path.get_file())
		if hint == "ground" and kind == "BLOCKER" and not _all_transparent(path):
			bad_void.append(path.get_file())
		# P2 植被波：草 15 张 HD 256、其余旧 32；树全部 HD 512；碎石全部 HD 256。
		if hint == "grass" and (not (int(size[0]) == 32 or int(size[0]) == 256) or kind != "OPEN"):
			bad_grass.append(path.get_file())
		if hint == "tree" and (not (int(size[0]) == 64 or int(size[0]) == 512) or kind != "IMPASSABLE_COVER"):
			bad_tree.append(path.get_file())
		if hint == "debris" and (not (int(size[0]) == 32 or int(size[0]) == 256) or kind != "OPEN"):
			bad_debris.append(path.get_file())
	_check("所有 layer_hint 合法（非法：%s）" % str(bad_hints), bad_hints.is_empty())
	_check("所有素材路径都存在（缺 %d）" % bad_paths.size(), bad_paths.is_empty())
	_check("地基层：36 张，32×32 或 P0 高清 256×256（逻辑 1×1），OPEN / DEEP_WATER / BLOCKER（异常 %s）" % str(bad_ground), int(by_hint.get("ground", 0)) == 36 and bad_ground.is_empty())
	_check("地基层的 BLOCKER 都是镂空格（全透明贴图；异常 %s）" % str(bad_void), bad_void.is_empty())
	_check("草层：32×32 或 P2 高清 256×256，OPEN（异常 %s）" % str(bad_grass), int(by_hint.get("grass", 0)) > 0 and bad_grass.is_empty())
	_check("树层：64×64 或 P2 高清 512×512，全身掩体（异常 %s）" % str(bad_tree), int(by_hint.get("tree", 0)) > 0 and bad_tree.is_empty())
	_check("碎石：3 张，32×32 或 P2 高清 256×256，OPEN（异常 %s）" % str(bad_debris), int(by_hint.get("debris", 0)) == 3 and bad_debris.is_empty())
	# 2026-12-31 第一批 P0 回填：14 张地基层为 256 LOD；其余 22 张旧地基层仍 32。
	var hd_ground: int = 0
	var old_ground: int = 0
	for entry2: Dictionary in assets:
		if str(entry2.get("layer_hint", "")) != "ground":
			continue
		if int((entry2.get("size", [0, 0]) as Array)[0]) == 256:
			hd_ground += 1
		else:
			old_ground += 1
	_check("地基层 HD 256 = 14 / 旧 32 = 22（实际 %d / %d）" % [hd_ground, old_ground], hd_ground == 14 and old_ground == 22)
	# 高清导入契约：Lossless + mipmaps + 不自动缩图 + 不切 VRAM 压缩。
	var hd_names: Array[String] = ["soil", "mud", "marsh", "woodfloor", "tilestone", "watershallowramp",
		"waterdeepramp", "ocean", "mossy", "soilrich", "packeddirt", "pavedtile", "carpet", "gravel"]
	var bad_import: Array[String] = []
	for hd_name: String in hd_names:
		var imp_path: String = "res://assets/tiles/%s.png.import" % hd_name
		if not FileAccess.file_exists(imp_path):
			bad_import.append(hd_name + ":missing")
			continue
		var imp_text: String = FileAccess.get_file_as_string(imp_path)
		if not (imp_text.contains("compress/mode=0") and imp_text.contains("mipmaps/generate=true")
				and imp_text.contains("process/size_limit=0") and imp_text.contains("detect_3d/compress_to=0")):
			bad_import.append(hd_name)
	_check("P0 高清导入设置：Lossless + mipmaps + size_limit=0 + detect_3d=0（异常 %s）" % str(bad_import), bad_import.is_empty())
	# 2026-12-31 P2 植被波（B2 15 + B3 20 + B4 17）：草 35 张 256、树 14 张 512、碎石 3 张 256；旧 32/64 进 rollback。
	var hd_grass: int = 0
	var old_grass: int = 0
	var hd_tree: int = 0
	var old_tree: int = 0
	var hd_debris: int = 0
	var old_debris: int = 0
	for entry3: Dictionary in assets:
		var h3: String = str(entry3.get("layer_hint", ""))
		var s3: int = int((entry3.get("size", [0, 0]) as Array)[0])
		if h3 == "grass":
			if s3 == 256:
				hd_grass += 1
			else:
				old_grass += 1
		elif h3 == "tree":
			if s3 == 512:
				hd_tree += 1
			else:
				old_tree += 1
		elif h3 == "debris":
			if s3 == 256:
				hd_debris += 1
			else:
				old_debris += 1
	_check("P2 草层 HD 256 = 35 / 旧 32 = 6（实际 %d / %d；B2 15 + B3 20 已 HD，剩 6 张未上场）" % [hd_grass, old_grass], hd_grass == 35 and old_grass == 6)
	_check("P2 树层 HD 512 = 14 / 旧 64 = 0（实际 %d / %d）" % [hd_tree, old_tree], hd_tree == 14 and old_tree == 0)
	_check("P2 碎石 HD 256 = 3 / 旧 32 = 0（实际 %d / %d）" % [hd_debris, old_debris], hd_debris == 3 and old_debris == 0)
	var p2_manifest_path: String = "res://tools/map_assets/p2_manifest.json"
	_check("P2 清单存在", FileAccess.file_exists(p2_manifest_path))
	if FileAccess.file_exists(p2_manifest_path):
		var p2m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p2_manifest_path))
		var p2_assets: Dictionary = p2m.get("assets", {})
		var bad_p2: Array[String] = []
		for path2: String in p2_assets.keys():
			var rec: Dictionary = p2_assets[path2]
			var rt: int = int((rec.get("runtime_size", [0, 0]) as Array)[0])
			var imp2: String = str(path2) + ".import"
			var txt2: String = FileAccess.get_file_as_string(imp2) if FileAccess.file_exists(imp2) else ""
			if not (txt2.contains("compress/mode=0") and txt2.contains("mipmaps/generate=true")
					and txt2.contains("process/size_limit=0") and txt2.contains("detect_3d/compress_to=0")):
				bad_p2.append(path2.get_file() + ":import")
			if not FileAccess.file_exists("res://assets_map_rollback/" + str(rec.get("rollback_rel", ""))):
				bad_p2.append(path2.get_file() + ":rollback")
			if not FileAccess.file_exists("res://assets_map_master/" + str(rec.get("master_rel", ""))):
				bad_p2.append(path2.get_file() + ":master")
			var abs_rt: String = ProjectSettings.globalize_path(path2)
			if not FileAccess.file_exists(abs_rt):
				bad_p2.append(path2.get_file() + ":runtime")
			else:
				var img2: Image = Image.load_from_file(abs_rt)
				if img2 == null or img2.get_width() != rt or img2.get_height() != rt:
					bad_p2.append(path2.get_file() + ":size")
		_check("P2 清单 52 张齐全、导入/母版/回滚/运行时尺寸一致（异常 %s）" % str(bad_p2), p2_assets.size() == 52 and bad_p2.is_empty())
	var debris_names: Array[String] = []
	for entry: Dictionary in assets:
		if str(entry.get("layer_hint", "")) == "debris":
			debris_names.append(str(entry["path"]).get_file().get_basename())
	debris_names.sort()
	_check("碎石命名 = debrisstone_a/b/c（实际 %s）" % str(debris_names),
		debris_names == ["debrisstone_a", "debrisstone_b", "debrisstone_c"])
	# 颜色表
	if FileAccess.file_exists(COLORS_PATH):
		var cf: FileAccess = FileAccess.open(COLORS_PATH, FileAccess.READ)
		var colors: Dictionary = JSON.parse_string(cf.get_as_text())
		cf.close()
		var table: Dictionary = colors.get("colors", {})
		_check("颜色表覆盖全部 36 张地基层（实际 %d）" % table.size(), table.size() == 36)
		var bad_rgb: int = 0
		for key: String in table.keys():
			var rgb: Array = table[key]
			if rgb.size() != 3 or int(rgb[0]) < 0 or int(rgb[0]) > 255:
				bad_rgb += 1
		_check("颜色值合法（异常 %d）" % bad_rgb, bad_rgb == 0)
	else:
		_check("颜色表存在", false)
	_finish()


## 镂空地形格的口径：BLOCKER 地表格 = 无地基 → 贴图必须全透明（alpha 全 0）。
func _all_transparent(res_path: String) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return false
	var image: Image = Image.load_from_file(abs_path)
	if image == null:
		return false
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				return false
	return true


func _finish() -> void:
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
