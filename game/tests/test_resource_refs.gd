extends SceneTree
## UI-00 资源引用守护：ext_resource 的「路径存在」与「uid 与磁盘一致」。
##
## 为什么需要它（TASKS_BATTLE UI-00）：
##   第三轮手写 `.tres` 时把 `uid://` 写死，用户重拷纹理后 uid 全变，
##   项目一次报出 156 个错。那类事故的本质是「文本里记的 uid」与「磁盘上的真相」漂移，
##   而漂移在运行时才炸、且一次炸一片。本套件把它变成测试阶段的单点失败。
##
## 两条检查：
##   1. 每个 `[ext_resource ... path="res://..."]` 指向的物理文件必须存在
##   2. 若该条目**声明了** uid，必须与磁盘真相一致：
##        · 被导入的资源（png/ogg/wav/font…）→ 取 `<path>.import` 里的 `uid=`
##        · 脚本 / shader → 取 `<path>.uid` sidecar
##        · .tres / .tscn → 取文件头部的 `uid=`
##      未声明 uid 的条目按「纯路径引用」处理，恒为合法（A-25 推荐写法）
##
## 不做什么：不修改任何资源，不检查 Godot 内部缓存（`.godot/`）。

const _EXT_RE: String = "\\[ext_resource\\s+([^\\]]*)\\]"
const _ATTR_RE: String = "(\\w+)=\"([^\"]*)\""
## 注意：Godot 的 RegEx 默认**不是** multiline，而 .import 里的 uid 不在首行。
## 少了 (?m) 本套件会「扫到全部资源、却一条都没真正校验」而假通过（踩过）。
const _IMPORT_UID_RE: String = "(?m)^uid=\"([^\"]+)\""
const _HEADER_UID_RE: String = "(?m)^\\[(?:gd_resource|gd_scene)[^\\]]*uid=\"([^\"]+)\""

var _checks: int = 0
var _failures: int = 0
var _files: int = 0
var _refs: int = 0
var _uid_checked: int = 0
var _path_only: int = 0


func _initialize() -> void:
	print("=== 资源引用守护（ext_resource 路径与 uid 一致性）===")
	var ext_re := RegEx.new()
	ext_re.compile(_EXT_RE)
	var attr_re := RegEx.new()
	attr_re.compile(_ATTR_RE)
	var import_uid_re := RegEx.new()
	import_uid_re.compile(_IMPORT_UID_RE)
	var header_uid_re := RegEx.new()
	header_uid_re.compile(_HEADER_UID_RE)
	_walk("res://", ext_re, attr_re, import_uid_re, header_uid_re)
	print("扫描 %d 个 .tscn/.tres，%d 条 ext_resource（uid 校验 %d 条 / 纯路径 %d 条）"
		% [_files, _refs, _uid_checked, _path_only])
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _walk(dir_path: String, ext_re: RegEx, attr_re: RegEx,
		import_uid_re: RegEx, header_uid_re: RegEx) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		# 跳过 .godot/ 等隐藏目录
		if not entry.begins_with("."):
			var full: String = dir_path + entry if dir_path.ends_with("/") else dir_path + "/" + entry
			if dir.current_is_dir():
				_walk(full, ext_re, attr_re, import_uid_re, header_uid_re)
			elif entry.ends_with(".tscn") or entry.ends_with(".tres"):
				_check_file(full, ext_re, attr_re, import_uid_re, header_uid_re)
		entry = dir.get_next()
	dir.list_dir_end()


func _check_file(path: String, ext_re: RegEx, attr_re: RegEx,
		import_uid_re: RegEx, header_uid_re: RegEx) -> void:
	_files += 1
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		_check("%s 可读且非空" % path, false)
		return
	for m: RegExMatch in ext_re.search_all(text):
		_refs += 1
		var attrs: Dictionary = {}
		for a: RegExMatch in attr_re.search_all(m.get_string(1)):
			attrs[a.get_string(1)] = a.get_string(2)
		var target: String = String(attrs.get("path", ""))
		if not target.begins_with("res://"):
			continue
		var exists: bool = FileAccess.file_exists(target)
		_check("%s 引用的文件存在：%s" % [path.get_file(), target], exists)
		if not exists:
			continue
		var ref_uid: String = String(attrs.get("uid", ""))
		if ref_uid.is_empty():
			_path_only += 1
			continue
		var expected: String = _expected_uid(target, import_uid_re, header_uid_re)
		if expected.is_empty():
			# 磁盘上找不到 uid 真相（例如某类资源没有 sidecar）时不武断判错
			_path_only += 1
			continue
		_uid_checked += 1
		_check("%s → %s 的 uid 与磁盘一致" % [path.get_file(), target.get_file()],
			ref_uid == expected, "文本 %s / 磁盘 %s" % [ref_uid, expected])


## 磁盘上该资源的「真实 uid」，取不到返回空串（调用方按纯路径处理）。
func _expected_uid(res_path: String, import_uid_re: RegEx, header_uid_re: RegEx) -> String:
	var import_sidecar: String = res_path + ".import"
	if FileAccess.file_exists(import_sidecar):
		var m: RegExMatch = import_uid_re.search(FileAccess.get_file_as_string(import_sidecar))
		return m.get_string(1) if m != null else ""
	var uid_sidecar: String = res_path + ".uid"
	if FileAccess.file_exists(uid_sidecar):
		return FileAccess.get_file_as_string(uid_sidecar).strip_edges()
	if res_path.ends_with(".tres") or res_path.ends_with(".tscn"):
		var m2: RegExMatch = header_uid_re.search(FileAccess.get_file_as_string(res_path))
		return m2.get_string(1) if m2 != null else ""
	return ""


func _check(label: String, condition: bool, detail: String = "") -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	if detail.is_empty():
		print("  [FAIL] %s" % label)
	else:
		print("  [FAIL] %s（%s）" % [label, detail])
