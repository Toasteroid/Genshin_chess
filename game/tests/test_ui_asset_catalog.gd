extends SceneTree
## 集中 UI 素材清单守卫（2026-12-25）：
##   - 清单可加载且 validate() 无错误；
##   - assets/ui/kit、assets/ui/geo、assets/ui/button 的全部 PNG 与 assets/ui 根目录四张图片都登记了；
##   - 同一文件不被两个 key 重复登记；
##   - 路线按钮是 game_material 图片管线整图生成（登记 job id、通过候选、sha256），不是手拼/手改图；
##   - 页面统一入口 UiStyle.ui_texture 能从清单取图，样式边距来自清单。

const CatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const TOP_LEVEL_IMAGES: Array[String] = [
	"res://assets/ui/index_bg.png",
	"res://assets/ui/welcome_bg.jpg",
	"res://assets/ui/home_bg.jpg",
	"res://assets/ui/snow_overlay.png",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 集中 UI 素材清单（keys / 九宫格 / 复用标签 / AI 来源） ===")
	CatalogClass.reload()
	var load_errors: Array[String] = CatalogClass.load_errors()
	var validation: Array[String] = CatalogClass.validate()
	_check("清单可加载且无加载错误", load_errors.is_empty())
	_check("清单 validate() 通过（%s）" % ("; ".join(validation) if not validation.is_empty() else "0 错误"),
		validation.is_empty())

	var registered: Dictionary = {}
	var duplicate_paths: Array[String] = []
	for key: String in CatalogClass.keys():
		var entry: Dictionary = CatalogClass.describe(key)
		var paths: Array[String] = []
		if entry.get("path", "") != "":
			paths.append(str(entry.get("path", "")))
		var raw_states: Variant = entry.get("states", null)
		if raw_states is Dictionary:
			for state: Variant in (raw_states as Dictionary).keys():
				paths.append(str((raw_states as Dictionary)[state]))
		for asset_path: String in paths:
			if registered.has(asset_path):
				duplicate_paths.append(asset_path)
			registered[asset_path] = key
	var missing_files: Array[String] = []
	for dir_path: String in [
		"res://assets/ui/kit", "res://assets/ui/geo", "res://assets/ui/button",
	]:
		for png_path: String in _png_paths(dir_path):
			if not registered.has(png_path):
				missing_files.append(png_path)
	var top_unregistered: Array[String] = []
	for top_path: String in TOP_LEVEL_IMAGES:
		if not registered.has(top_path):
			top_unregistered.append(top_path)
	_check("kit/geo/button 全部 PNG 已登记（未登记 %s）" %
		(str(missing_files) if not missing_files.is_empty() else "0"), missing_files.is_empty())
	_check("assets/ui 根目录四张背景/叠图已登记（未登记 %s）" %
		(str(top_unregistered) if not top_unregistered.is_empty() else "0"), top_unregistered.is_empty())
	_check("同一文件不被两个 key 重复登记（重复 %s）" % str(duplicate_paths), duplicate_paths.is_empty())
	_check("清单登记文件数 %d（应 119）、key 数 %d（应 97）" % [registered.size(), CatalogClass.keys().size()],
		registered.size() == 119 and CatalogClass.keys().size() == 97)

	# 路线按钮：AI 整图生成（normal/hover），active/focus 尚未生成；完整登记来源。
	var route_entry: Dictionary = CatalogClass.describe("geo.route_button")
	var route_states: Array[String] = CatalogClass.states("geo.route_button")
	var route_slice: Dictionary = CatalogClass.nine_slice("geo.route_button")
	var route_tags: Array[String] = CatalogClass.tags("geo.route_button")
	_check("geo.route_button 当前只登记已通过的 normal/hover（%s）" % str(route_states),
		route_states.size() == 2 and route_states.has("normal") and route_states.has("hover"))
	_check("geo.route_button 是 4:1 整图，不九宫格、不拆件（九宫格=%s）" % str(route_slice),
		float(route_slice.get("left", 0.0)) == 0.0 and float(route_slice.get("right", 0.0)) == 0.0
		and float(route_slice.get("top", 0.0)) == 0.0 and float(route_slice.get("bottom", 0.0)) == 0.0)
	_check("geo.route_button 带路线/复用/AI 生成标签（%s）" % str(route_tags),
		route_tags.has("reusable") and route_tags.has("route") and route_tags.has("shared")
		and route_tags.has("ai_generated"))
	var provenance: Dictionary = route_entry.get("provenance", {}) as Dictionary
	var provenance_states: Dictionary = provenance.get("states", {}) as Dictionary
	var reserved: Array = provenance.get("reserved", []) as Array
	var prov_ok: bool = str(provenance.get("pipeline", "")) == "game_material.image" \
		and str(provenance.get("size", "")) == "2048x512" \
		and provenance.get("keying", true) == false \
		and str(provenance.get("selection", "")) == "manual"
	for state_name: String in ["normal", "hover"]:
		var info: Dictionary = provenance_states.get(state_name, {}) as Dictionary
		prov_ok = prov_ok and bool(info.get("approved", false)) and int(info.get("index", -1)) == 0 \
			and not str(info.get("job_id", "")).is_empty()
	var reserved_ok: bool = reserved.size() == 1
	if reserved_ok:
		var reserve_info: Dictionary = reserved[0] as Dictionary
		reserved_ok = str(reserve_info.get("job_id", "")) == "imy30hlot8854c0" \
			and int(reserve_info.get("index", -1)) == 1 and reserve_info.get("approved", true) == false
	_check("路线按钮 provenance：game_material.image / manual / 2048x512 / 无抠像", prov_ok)
	_check("反向 normal 候选（job imy30hlot8854c0 #1）登记为保留且未通过", reserved_ok)

	# sha256 守卫：入库文件必须与用户通过的生图候选逐字节一致（换回手拼/手改图会红）。
	var hash_ok: bool = true
	for state_name: String in ["normal", "hover"]:
		var info: Dictionary = provenance_states.get(state_name, {}) as Dictionary
		var asset_path: String = CatalogClass.path("geo.route_button", state_name)
		var want_hash: String = str(info.get("sha256", ""))
		if want_hash.is_empty() or FileAccess.get_sha256(asset_path) != want_hash:
			hash_ok = false
	_check("入库 normal/hover 与已通过 AI 候选的 sha256 一致", hash_ok)
	var normal_tex: Texture2D = UiStyleClass.ui_texture("geo.route_button", "normal")
	var hover_tex: Texture2D = UiStyleClass.ui_texture("geo.route_button", "hover")
	_check("normal/hover 是 2048×512 透明整图且互不相同",
		normal_tex != null and hover_tex != null
		and normal_tex.get_size() == Vector2(2048, 512) and hover_tex.get_size() == Vector2(2048, 512)
		and normal_tex.resource_path != hover_tex.resource_path)
	_check("清单不再保留已废弃的手拼独立雪花/曲线素材",
		not CatalogClass.has_asset("geo.snowflake_hex") and not CatalogClass.has_asset("geo.route_button_vines"))
	_check("选关页引用的 kit/geo key 均可取到贴图",
		UiStyleClass.ui_texture("kit.background.level_select") != null
		and UiStyleClass.ui_texture("kit.icon.back") != null
		and UiStyleClass.ui_texture("geo.sheet") != null
		and normal_tex != null and hover_tex != null)
	_check("UiStyle 边距来自清单（书页 48 / 整图路线按钮无九宫格、内容边距 16 / kit 按钮 46）",
		UiStyleClass.geo_sheet_style().texture_margin_left == 48.0
		and UiStyleClass.geo_route_button_style("normal").texture_margin_left == 0.0
		and UiStyleClass.geo_route_button_style("normal").content_margin_left == 16.0
		and UiStyleClass.kit_button_style("primary", "normal").texture_margin_left == 46.0)
	_check("战斗 HUD 的 button 素材已登记但不改引用（registered_only）",
		CatalogClass.has_asset("button.chat_frame")
		and CatalogClass.tags("button.HPBar").has("registered_only")
		and float(CatalogClass.nine_slice("button.chat_frame").get("left", 0.0)) == 36.0)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 只列指定目录的直接子级 PNG（不递归；UI 素材库的这些目录是平铺的）。
func _png_paths(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".png"):
			out.append(dir_path + "/" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
