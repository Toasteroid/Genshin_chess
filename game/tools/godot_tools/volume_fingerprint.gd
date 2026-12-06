extends SceneTree
## 每章内容指纹：保存/对比（DEVELOPMENT.md §8）。
##   godot --headless --path game -s res://tools/godot_tools/volume_fingerprint.gd -- save   res://tests/fixtures/volume_fingerprints.json
##   godot --headless --path game -s res://tools/godot_tools/volume_fingerprint.gd -- compare res://tests/fixtures/volume_fingerprints.json
const Fingerprint = preload("res://scripts/systems/assembly/volume_fingerprint.gd")
const DEFAULT_PATH: String = "res://tests/fixtures/volume_fingerprints.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "compare"
	var path: String = args[1] if args.size() > 1 else DEFAULT_PATH
	var current: Dictionary = Fingerprint.build()
	if mode == "save":
		var payload: Dictionary = {"schema_version": 1, "volumes": current}
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(payload, "  "))
		file.close()
		print("指纹基线已保存：%s（%d 卷）" % [path, current.size()])
	elif mode == "compare":
		_compare(current, path)
	else:
		_fail("未知模式：" + mode)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _compare(current: Dictionary, path: String) -> void:
	if not FileAccess.file_exists(path):
		_fail("基线不存在：%s（先跑 save）" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		_fail("基线损坏：%s" % path)
		return
	var expected: Dictionary = (parsed as Dictionary).get("volumes", {}) as Dictionary
	for volume: String in current:
		if not expected.has(volume):
			_fail("基线缺卷：%s（新增了章节就要更新基线）" % volume)
			continue
		_ok(volume, str(current[volume]) == str(expected[volume]))
	for volume: String in expected:
		if not current.has(volume):
			_fail("基线多出卷：%s（卷被删了？先确认再更新基线）" % volume)


func _ok(volume: String, same: bool) -> void:
	_checks += 1
	if same:
		print("  OK   %s 指纹一致" % volume)
	else:
		_failures += 1
		print("  FAIL %s 指纹变了（改了这一卷的内容，或改了它引用的 shared 内容）" % volume)


func _fail(message: String) -> void:
	_checks += 1
	_failures += 1
	print("  FAIL " + message)
