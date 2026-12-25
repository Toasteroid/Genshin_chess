class_name UiAssetCatalog
extends RefCounted
## 集中 UI 素材清单（唯一数据面：data/ui/ui_asset_catalog.json）的加载器。
## 页面不直接拼文件路径：通过 UiStyle.ui_texture(key, state) 或 UiStyle 的样式辅助取图；
## 本类只负责读取清单、按 key/state 查路径与纹理、给出九宫格/标签元数据，不持有业务状态。
## 素材缺失、key/state 不存在、清单 JSON 损坏都会 push_error 并返回空值，调用方不静默。
## 新增素材时必须先登记到清单（见清单 _comment 与 test_ui_asset_catalog.gd）。

const CATALOG_PATH: String = "res://data/ui/ui_asset_catalog.json"
const SCHEMA_VERSION: int = 1

static var _loaded: bool = false
static var _assets: Dictionary = {}
static var _load_errors: Array[String] = []


static func reload() -> void:
	_loaded = false
	_assets.clear()
	_load_errors.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(CATALOG_PATH):
		_fail("清单不存在：%s" % CATALOG_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not (parsed is Dictionary):
		_fail("清单 JSON 解析失败：%s" % CATALOG_PATH)
		return
	var data: Dictionary = parsed as Dictionary
	if int(data.get("schema_version", 0)) != SCHEMA_VERSION:
		_fail("清单 schema_version 不是 %d：%s" % [SCHEMA_VERSION, CATALOG_PATH])
		return
	var entries: Variant = data.get("assets", null)
	if not (entries is Dictionary):
		_fail("清单缺少 assets 字典：%s" % CATALOG_PATH)
		return
	for raw_key: Variant in (entries as Dictionary).keys():
		var entry: Variant = (entries as Dictionary)[raw_key]
		if not (entry is Dictionary):
			_fail("条目不是对象：%s" % str(raw_key))
			continue
		_assets[str(raw_key)] = (entry as Dictionary).duplicate(true)
	if _assets.is_empty():
		_fail("清单没有任何素材：%s" % CATALOG_PATH)


static func _fail(message: String) -> void:
	_load_errors.append(message)
	push_error("UiAssetCatalog: " + message)


## 加载期错误（测试用于断言清单可加载、无损坏）。
static func load_errors() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	out.assign(_load_errors)
	return out


static func keys() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	for raw_key: Variant in _assets.keys():
		out.append(str(raw_key))
	out.sort()
	return out


static func has_asset(key: String) -> bool:
	_ensure_loaded()
	return _assets.has(key)


## 返回条目副本（供测试/文档工具读取元数据；运行期不用它改清单）。
static func describe(key: String) -> Dictionary:
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return {}
	return entry.duplicate(true)


static func states(key: String) -> Array[String]:
	var out: Array[String] = []
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return out
	var raw: Variant = entry.get("states", null)
	if raw is Dictionary:
		for state: Variant in (raw as Dictionary).keys():
			out.append(str(state))
	out.sort()
	return out


## 按 key/state 解析 res:// 路径。状态族如果不给 state，默认取 normal；单图不接受 state。
static func path(key: String, state: String = "") -> String:
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return ""
	var raw_states: Variant = entry.get("states", null)
	if raw_states is Dictionary and not (raw_states as Dictionary).is_empty():
		var states_dict: Dictionary = raw_states as Dictionary
		var use_state: String = state
		if use_state.is_empty():
			if states_dict.has("normal"):
				use_state = "normal"
			else:
				_fail("素材 %s 需要指定 state（可用：%s）" % [key, ", ".join(states(key))])
				return ""
		if not states_dict.has(use_state):
			_fail("素材 %s 没有状态 %s（可用：%s）" % [key, use_state, ", ".join(states(key))])
			return ""
		return str(states_dict[use_state])
	if not state.is_empty():
		_fail("素材 %s 是单图，不接受 state=%s" % [key, state])
		return ""
	return str(entry.get("path", ""))


static func texture(key: String, state: String = "") -> Texture2D:
	var resource_path: String = path(key, state)
	if resource_path.is_empty():
		return null
	if not ResourceLoader.exists(resource_path):
		_fail("素材文件不存在：%s（key=%s, state=%s）" % [resource_path, key, state])
		return null
	var loaded: Texture2D = load(resource_path) as Texture2D
	if loaded == null:
		_fail("不是可加载的 Texture2D：%s（key=%s, state=%s）" % [resource_path, key, state])
	return loaded


## 九宫格边距；没有九宫格的条目返回全 0（不会返回 null，调用方可直接用）。
static func nine_slice(key: String) -> Dictionary:
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	var raw: Variant = entry.get("nine_slice", null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}


static func tags(key: String) -> Array[String]:
	var out: Array[String] = []
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return out
	var raw: Variant = entry.get("tags", [])
	if raw is Array:
		for tag: Variant in (raw as Array):
			out.append(str(tag))
	return out


static func category(key: String) -> String:
	var entry: Dictionary = _entry(key)
	if entry.is_empty():
		return ""
	return str(entry.get("category", ""))


## 结构校验：返回人类可读错误列表（空 = 清单完整、所有路径可加载）。
## 与 load_errors() 不同，它检查每条记录的字段完整性与磁盘文件存在性，供测试门禁用。
static func validate() -> Array[String]:
	_ensure_loaded()
	var errors: Array[String] = []
	errors.append_array(load_errors())
	for key: String in keys():
		var entry: Dictionary = _assets[key] as Dictionary
		if str(entry.get("category", "")).is_empty():
			errors.append("%s 缺少 category" % key)
		if not (entry.get("tags", null) is Array) or (entry.get("tags", []) as Array).is_empty():
			errors.append("%s 缺少复用标签 tags" % key)
		if not entry.has("nine_slice"):
			errors.append("%s 缺少 nine_slice 字段（没有九宫格写 null）" % key)
		elif entry.get("nine_slice") != null:
			var slice: Variant = entry.get("nine_slice")
			if not (slice is Dictionary):
				errors.append("%s 的 nine_slice 不是对象/ null" % key)
			else:
				for side: String in ["left", "top", "right", "bottom"]:
					if not (slice as Dictionary).has(side):
						errors.append("%s 的 nine_slice 缺少 %s" % [key, side])
		var raw_states: Variant = entry.get("states", null)
		if raw_states is Dictionary and not (raw_states as Dictionary).is_empty():
			if entry.has("path"):
				errors.append("%s 同时声明了 path 与 states（只能二选一）" % key)
			for state: Variant in (raw_states as Dictionary).keys():
				var state_path: String = str((raw_states as Dictionary)[state])
				if not FileAccess.file_exists(state_path):
					errors.append("%s.%s 文件不存在：%s" % [key, str(state), state_path])
		else:
			var single_path: String = str(entry.get("path", ""))
			if single_path.is_empty():
				errors.append("%s 缺少 path 或 states" % key)
			elif not FileAccess.file_exists(single_path):
				errors.append("%s 文件不存在：%s" % [key, single_path])
	return errors


static func _entry(key: String) -> Dictionary:
	_ensure_loaded()
	if not _assets.has(key):
		_fail("未知素材键：%s" % key)
		return {}
	return _assets[key] as Dictionary
