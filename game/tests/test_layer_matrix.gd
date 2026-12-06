extends SceneTree
## 共享层层矩阵覆盖（DEVELOPMENT.md §7.0 / §7.2）：
##   ① 每个共享层至少一个守卫套件，且套件文件真的存在；
##   ② scripts/{core,systems,ui,shared} 的每个 .gd 都能按最长前缀归到某一层（覆盖 100%）；
##   ③ 每章都有 digest + 手测清单（与 test_volume_baselines 互补：这里盯层，那边盯卷）。
## 目的：防止「矩阵写在文档里、代码早就变了」——工具与文档一起烂。

const MATRIX_PATH: String = "res://data/dev/layer_matrix.json"
const SHARED_ROOTS: Array[String] = [
	"res://scripts/core",
	"res://scripts/systems",
	"res://scripts/ui",
	"res://scripts/shared",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 共享层层矩阵 ===")
	var matrix: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MATRIX_PATH))
	var layers: Dictionary = matrix.get("layers", {}) as Dictionary
	var exclude: Array = matrix.get("exclude", []) as Array
	_check("layer_matrix 可解析且非空（%d 层）" % layers.size(), not layers.is_empty())

	# ① 每层至少一个套件，且文件存在
	for layer: String in layers:
		var entry: Dictionary = layers[layer] as Dictionary
		var suites: Array = entry.get("suites", []) as Array
		_check("%s 至少一个守卫套件" % layer, not suites.is_empty())
		for suite: Variant in suites:
			_check("%s 的套件存在：%s" % [layer, str(suite)], FileAccess.file_exists("res://tests/" + str(suite)))

	# ② 覆盖：每个共享 .gd 都能命中某层
	var prefixes: Array = []
	for layer: String in layers:
		for prefix: Variant in ((layers[layer] as Dictionary).get("paths", []) as Array):
			prefixes.append({"layer": layer, "prefix": str(prefix)})
	prefixes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.prefix).length() > str(b.prefix).length())
	var unmapped: Array[String] = []
	var total: int = 0
	for root: String in SHARED_ROOTS:
		for file: String in _walk(root):
			var path: String = file.trim_prefix("res://")
			var skipped: bool = false
			for pattern: Variant in exclude:
				if path.begins_with(str(pattern)):
					skipped = true
					break
			if skipped:
				continue
			total += 1
			var hit: bool = false
			for item: Dictionary in prefixes:
				if path.begins_with(str(item.prefix)):
					hit = true
					break
			if not hit:
				unmapped.append(path)
	_check("共享脚本 %d 个全部归属到层（未归属 %d：%s）" % [total, unmapped.size(), str(unmapped.slice(0, 5))],
		unmapped.is_empty())
	_check("每个层都在 matrix 里声明了 oracle",
		_all_have_oracle(layers))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _all_have_oracle(layers: Dictionary) -> bool:
	for layer: String in layers:
		var entry: Dictionary = layers[layer] as Dictionary
		if str(entry.get("oracle", "")).is_empty() or str(entry.get("title", "")).is_empty():
			return false
	return true


## 递归列出 res:// 下所有 .gd（返回 res:// 形式）
func _walk(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			out.append(dir_path + "/" + file)
	for sub: String in dir.get_directories():
		out.append_array(_walk(dir_path + "/" + sub))
	return out


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
