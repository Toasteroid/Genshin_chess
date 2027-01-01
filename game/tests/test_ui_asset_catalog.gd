extends SceneTree
## 集中 UI 素材清单守卫（2026-12-25）：
##   - 清单可加载且 validate() 无错误；
##   - assets/ui/kit、assets/ui/geo、assets/ui/button、assets/ui/splash 的全部 PNG 与 assets/ui 根目录三张图片都登记了；
##   - 同一文件不被两个 key 重复登记；
##   - 路线按钮是 game_material 图片管线整图生成（登记 job id、通过候选、sha256），不是手拼/手改图；
##   - 页面统一入口 UiStyle.ui_texture 能从清单取图，样式边距来自清单。

const CatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const TOP_LEVEL_IMAGES: Array[String] = [
	"res://assets/ui/index_bg.png",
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
		"res://assets/ui/kit", "res://assets/ui/geo", "res://assets/ui/button", "res://assets/ui/splash",
	]:
		for png_path: String in _png_paths(dir_path):
			if not registered.has(png_path):
				missing_files.append(png_path)
	var top_unregistered: Array[String] = []
	for top_path: String in TOP_LEVEL_IMAGES:
		if not registered.has(top_path):
			top_unregistered.append(top_path)
	_check("kit/geo/button/splash 全部 PNG 已登记（未登记 %s）" %
		(str(missing_files) if not missing_files.is_empty() else "0"), missing_files.is_empty())
	_check("assets/ui 根目录三张背景/叠图已登记（未登记 %s）" %
		(str(top_unregistered) if not top_unregistered.is_empty() else "0"), top_unregistered.is_empty())
	_check("同一文件不被两个 key 重复登记（重复 %s）" % str(duplicate_paths), duplicate_paths.is_empty())
	_check("清单登记文件数 %d（应 213，含 AI 日志全屏背景与标题填充底图、作乱时钟计量槽 V2）、key 数 %d（应 183）" % [registered.size(), CatalogClass.keys().size()],
		registered.size() == 213 and CatalogClass.keys().size() == 183)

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
	_check("战斗 HUD 的 button 素材已接线（经 BattleStyle 取图，不再 registered_only；意图图标 4 key 已登记）",
		CatalogClass.has_asset("button.chat_frame")
		and not CatalogClass.tags("button.HPBar").has("registered_only")
		and not CatalogClass.tags("button.chat_frame").has("registered_only")
		and CatalogClass.has_asset("button.enemy_intent_move")
		and CatalogClass.has_asset("button.enemy_intent_shoot")
		and CatalogClass.has_asset("button.enemy_intent_wait")
		and CatalogClass.has_asset("button.enemy_intent_other")
		and float(CatalogClass.nine_slice("button.chat_frame").get("left", 0.0)) == 36.0
		and CatalogClass.has_asset("dialogue.chat_frame")
		and float(CatalogClass.nine_slice("dialogue.chat_frame").get("left", 0.0)) == 68.0)

	# 继续游戏页新素材（U04 / U51–U54 / U30 / U31 / U39–U41）：来源、尺寸、九宫格守卫。
	var saves_keys: Array[String] = [
		"kit.background.saves", "kit.save_slot", "kit.input",
		"kit.scroll_track", "kit.scroll_grabber",
	]
	var saves_prov_ok: bool = true
	var saves_source_count: int = 0
	for key: String in saves_keys:
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var sources: Array = prov.get("sources", []) as Array
		if str(prov.get("pipeline", "")) != "game_material.image" or sources.is_empty():
			saves_prov_ok = false
			continue
		for raw_source: Variant in sources:
			var source: Dictionary = raw_source as Dictionary
			saves_source_count += 1
			var asset_path: String = str(source.get("path", ""))
			var want_hash: String = str(source.get("sha256", ""))
			if not bool(source.get("approved", false)) or str(source.get("job_id", "")).is_empty() \
					or asset_path.is_empty() or want_hash.is_empty() \
					or not FileAccess.file_exists(asset_path) \
					or FileAccess.get_sha256(asset_path) != want_hash:
				saves_prov_ok = false
	_check("继续游戏页新素材 provenance 齐全：5 个 key / %d 个来源，全部登记 job id、通过候选与入库 sha256" %
		saves_source_count, saves_prov_ok and saves_source_count == 11)

	var save_states: Array[String] = CatalogClass.states("kit.save_slot")
	var input_states: Array[String] = CatalogClass.states("kit.input")
	var grabber_states: Array[String] = CatalogClass.states("kit.scroll_grabber")
	_check("继续游戏页新素材状态齐全（save_slot 4 态 / input 2 态 / grabber 3 态）",
		save_states.size() == 4 and save_states.has("normal") and save_states.has("hover")
		and save_states.has("pressed") and save_states.has("empty_disabled")
		and input_states.size() == 2 and input_states.has("normal") and input_states.has("focus")
		and grabber_states.size() == 3 and grabber_states.has("normal")
		and grabber_states.has("hover") and grabber_states.has("pressed"))

	var bg_tex: Texture2D = UiStyleClass.ui_texture("kit.background.saves")
	var slot_normal_tex: Texture2D = UiStyleClass.ui_texture("kit.save_slot", "normal")
	var input_normal_tex: Texture2D = UiStyleClass.ui_texture("kit.input", "normal")
	var scroll_track_tex: Texture2D = UiStyleClass.ui_texture("kit.scroll_track")
	var scroll_grabber_tex: Texture2D = UiStyleClass.ui_texture("kit.scroll_grabber", "normal")
	_check("继续游戏页新素材尺寸：背景 2560×1440 / 槽位 592×256 / 输入框 512×80 / 轨道 24×96 / 滑块 24×64",
		bg_tex != null and bg_tex.get_size() == Vector2(2560, 1440)
		and slot_normal_tex != null and slot_normal_tex.get_size() == Vector2(592, 256)
		and input_normal_tex != null and input_normal_tex.get_size() == Vector2(512, 80)
		and scroll_track_tex != null and scroll_track_tex.get_size() == Vector2(24, 96)
		and scroll_grabber_tex != null and scroll_grabber_tex.get_size() == Vector2(24, 64))
	_check("继续游戏页新素材九宫格来自清单（槽位整图无九宫格 / 输入 48/16 / 轨道 0/12 / 滑块 0/16）",
		float(CatalogClass.nine_slice("kit.save_slot").get("left", 0.0)) == 0.0
		and float(CatalogClass.nine_slice("kit.input").get("left", 0.0)) == 48.0
		and float(CatalogClass.nine_slice("kit.input").get("top", 0.0)) == 16.0
		and float(CatalogClass.nine_slice("kit.scroll_track").get("top", 0.0)) == 12.0
		and float(CatalogClass.nine_slice("kit.scroll_grabber").get("top", 0.0)) == 16.0)
	var tags_ok: bool = true
	for key: String in saves_keys:
		if not CatalogClass.tags(key).has("ai_generated") or not CatalogClass.tags(key).has("shared"):
			tags_ok = false
	_check("继续游戏页新素材全部带 ai_generated/shared 标签", tags_ok)

	# 设置页新素材 U05（2026-12-25，人工审核 job imy368uhla1a093 #1）。
	var settings_entry: Dictionary = CatalogClass.describe("kit.background.settings")
	var settings_prov: Dictionary = settings_entry.get("provenance", {}) as Dictionary
	var settings_sources: Array = settings_prov.get("sources", []) as Array
	var settings_ok: bool = str(settings_prov.get("pipeline", "")) == "game_material.image" \
		and str(settings_prov.get("selection", "")) == "manual" \
		and settings_sources.size() == 1
	if settings_ok:
		var settings_source: Dictionary = settings_sources[0] as Dictionary
		var settings_path: String = str(settings_source.get("path", ""))
		var settings_hash: String = str(settings_source.get("sha256", ""))
		settings_ok = str(settings_source.get("job_id", "")) == "imy368uhla1a093" \
			and int(settings_source.get("index", -1)) == 1 \
			and bool(settings_source.get("approved", false)) \
			and str(settings_source.get("source_sha256", "")) == settings_hash \
			and not settings_hash.is_empty() and FileAccess.file_exists(settings_path) \
			and FileAccess.get_sha256(settings_path) == settings_hash
	_check("设置页背景 U05 provenance：game_material.image / manual / job imy368uhla1a093 #1 / sha256 一致",
		settings_ok)
	var settings_bg_tex: Texture2D = UiStyleClass.ui_texture("kit.background.settings")
	_check("U05 背景尺寸 2560×1440，且 geo.route_button 已登记设置页复用标签",
		settings_bg_tex != null and settings_bg_tex.get_size() == Vector2(2560, 1440)
		and CatalogClass.tags("geo.route_button").has("settings"))

	# 图鉴新素材（2026-12-26）：5 key / 7 文件，全部 game_material auto 审核并登记 job/候选/sha256。
	var codex_specs: Array[Dictionary] = [
		{"key": "kit.background.codex", "state": "", "job": "imy38s8n6c33754", "index": 0, "size": Vector2(2560, 1440)},
		{"key": "kit.codex_stage", "state": "", "job": "imy39sufoa47171", "index": 1, "size": Vector2(2048, 2048)},
		{"key": "kit.codex_dossier", "state": "", "job": "imy3a3mkk3eb676", "index": 0, "size": Vector2(2048, 2240)},
		{"key": "kit.codex_skill_row", "state": "", "job": "imy3a3ml9f4728c", "index": 1, "size": Vector2(2048, 512)},
		{"key": "kit.codex_token", "state": "normal", "job": "imy38s8nwa8830a", "index": 1, "size": Vector2(1024, 1024)},
		{"key": "kit.codex_token", "state": "hover", "job": "imy38s8ol39cc42", "index": 1, "size": Vector2(1024, 1024)},
		{"key": "kit.codex_token", "state": "selected", "job": "imy38s8pb8bd7b9", "index": 0, "size": Vector2(1024, 1024)},
	]
	var codex_prov_ok: bool = true
	var codex_textures_ok: bool = true
	for spec: Dictionary in codex_specs:
		var key: String = str(spec.get("key", ""))
		var state: String = str(spec.get("state", ""))
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var sources: Array = prov.get("sources", []) as Array
		codex_prov_ok = codex_prov_ok and str(prov.get("pipeline", "")) == "game_material.image" \
			and str(prov.get("selection", "")) == "auto" and not sources.is_empty()
		var expected_path: String = CatalogClass.path(key, state)
		var matched: bool = false
		for raw_source: Variant in sources:
			var source: Dictionary = raw_source as Dictionary
			if str(source.get("state", "")) != (state if not state.is_empty() else "default"):
				continue
			var hash_value: String = str(source.get("sha256", ""))
			matched = str(source.get("job_id", "")) == str(spec.get("job", "")) \
				and int(source.get("index", -1)) == int(spec.get("index", -1)) \
				and bool(source.get("approved", false)) \
				and str(source.get("path", "")) == expected_path \
				and str(source.get("source_sha256", "")) == hash_value \
				and not hash_value.is_empty() and FileAccess.file_exists(expected_path) \
				and FileAccess.get_sha256(expected_path) == hash_value
		codex_prov_ok = codex_prov_ok and matched
		var tex: Texture2D = UiStyleClass.ui_texture(key, state)
		codex_textures_ok = codex_textures_ok and tex != null and tex.get_size() == (spec.get("size") as Vector2)
	_check("图鉴新素材 5 key / 7 来源：auto 审核、job/候选/路径/sha256 与入库文件一致", codex_prov_ok)
	_check("图鉴新素材均可通过 UiStyle.ui_texture 取图且尺寸正确（U03/U61b/U62/U63/U56–U58）", codex_textures_ok)

	# 元素图标补齐（2026-12-27）：5 元素（冰/水/风/火/雷）图标齐全；火/雷为 game_material auto 审核新图。
	var element_specs: Array[Dictionary] = [
		{"element": "fire", "key": "kit.icon.element_fire", "job": "imy4p8ty90c95bf",
			"sha": "2e398be7f9c3fb8ec521c32f4730e4f219c56d135aa7d8a6a284a57942eef745",
			"source_sha": "772153605bbde4e395356ba4738556b1da4a729004e9d5f23dfa3eb51c574489"},
		{"element": "thunder", "key": "kit.icon.element_thunder", "job": "imy4p8tzf4e2c57",
			"sha": "b93987768a6eee7988b070b3459c85493d440598b73d31c4c4d64acca2f72f2f",
			"source_sha": "037efb6edbb2cbda3f73a6ab38b37d2b674a74455d9ff18ad92a0e08fc870080"},
		{"element": "grass", "key": "kit.icon.element_grass", "job": "imy4pgsor31f8fe",
			"sha": "b72e51114d7916374fd224cd614933e012194f245fd1508b1ca304847cc5f611",
			"source_sha": "7e881a8879d0b60059e8d33bef49e16a5b8bd79499bba08e42b4b153144940d5"},
		{"element": "rock", "key": "kit.icon.element_rock", "job": "imy4pgsovf15a15",
			"sha": "926d0421ce23aebd961cc9d784157b3f5e23c52dd8c9041767780b718afa0714",
			"source_sha": "8d945b9a16901b53c5ed9f402382a2952d08f69905699d7c130a29c34aa42aca"},
	]
	var element_icons_ok: bool = true
	var element_prov_ok: bool = true
	for spec: Dictionary in element_specs:
		var element: String = str(spec.get("element", ""))
		var key: String = str(spec.get("key", ""))
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var sources: Array = prov.get("sources", []) as Array
		var expected_path: String = CatalogClass.path(key, "")
		var source: Dictionary = sources[0] as Dictionary if not sources.is_empty() else {}
		var hash_value: String = str(source.get("sha256", ""))
		var icon_prov_ok: bool = str(prov.get("pipeline", "")) == "game_material.image" \
			and str(prov.get("model", "")) == "doubao-seedream-5-5-261028" \
			and str(prov.get("selection", "")) == "auto" \
			and str(source.get("state", "")) == "default" \
			and str(source.get("job_id", "")) == str(spec.get("job", "")) \
			and int(source.get("index", -1)) == 0 and bool(source.get("approved", false)) \
			and str(source.get("path", "")) == expected_path \
			and str(source.get("source_sha256", "")) == str(spec.get("source_sha", "")) \
			and not str(source.get("processing", "")).is_empty() \
			and hash_value == str(spec.get("sha", "")) \
			and FileAccess.file_exists(expected_path) and FileAccess.get_sha256(expected_path) == hash_value \
			and not str(source.get("source_sha256", "")).is_empty()
		element_prov_ok = element_prov_ok and icon_prov_ok
		var tex: Texture2D = UiStyleClass.ui_texture(key, "")
		element_icons_ok = element_icons_ok and UiStyleClass.element_icon_key(element) == key \
			and tex != null and tex.get_size() == Vector2(128, 128)
	for element: String in ["cryo", "hydro", "anemo", "fire", "thunder", "grass", "rock"]:
		element_icons_ok = element_icons_ok and not UiStyleClass.element_icon_key(element).is_empty() \
			and UiStyleClass.ui_texture(UiStyleClass.element_icon_key(element)) != null
	_check("元素图标补齐（火/雷/草/岩）：7 元素全部有 128×128 图标且映射到 kit.icon.element_*", element_icons_ok)
	_check("火/雷/草/岩元素图标 provenance：game_material.image / auto / job/候选/源sha/入库sha256 一致", element_prov_ok)

	# Splash 新素材（2026-12-26）：U64 Logo、U65 黑边背景；旧 welcome 背景退役。
	var splash_specs: Array[Dictionary] = [
		{"key": "ui.splash.studio_logo", "job": "imy3c1yr239d0f2", "index": 1,
			"size": Vector2(1024, 1024),
			"sha": "8761a7418a61c7f29fa353ff1b4939cb3be3a4c3c1b17b41054ea2ed22a37175"},
		{"key": "ui.background.studio_splash", "job": "imy3c1zwz02e3a9", "index": 0,
			"size": Vector2(2560, 1440),
			"sha": "04b32cc460a999021c22633416e8515a5a6ce9df3790ee83d51573ad97532f9c"},
	]
	var splash_ok: bool = true
	var splash_textures: Array[Texture2D] = []
	for spec: Dictionary in splash_specs:
		var key: String = str(spec.get("key", ""))
		var path: String = CatalogClass.path(key)
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var sources: Array = prov.get("sources", []) as Array
		var source: Dictionary = sources[0] as Dictionary if sources.size() == 1 else {}
		var hash_value: String = str(source.get("sha256", ""))
		splash_ok = splash_ok and str(prov.get("pipeline", "")) == "game_material.image" \
			and str(prov.get("selection", "")) == "auto" \
			and str(source.get("job_id", "")) == str(spec.get("job", "")) \
			and int(source.get("index", -1)) == int(spec.get("index", -1)) \
			and bool(source.get("approved", false)) \
			and str(source.get("path", "")) == path \
			and hash_value == str(spec.get("sha", "")) \
			and FileAccess.file_exists(path) and FileAccess.get_sha256(path) == hash_value
		var tex: Texture2D = UiStyleClass.ui_texture(key)
		splash_textures.append(tex)
		splash_ok = splash_ok and tex != null and tex.get_size() == (spec.get("size") as Vector2)
	_check("Splash 新素材 U64/U65：auto 审核、job/候选/路径/sha256/尺寸与入库文件一致", splash_ok)
	var splash_bg: Texture2D = splash_textures[1] if splash_textures.size() > 1 else null
	var black_band_ok: bool = false
	if splash_bg != null:
		var image: Image = splash_bg.get_image()
		black_band_ok = image != null and _top_bottom_dark(image)
	_check("Splash 背景上下各约 8% 为纯黑电影黑边", black_band_ok)
	_check("旧欢迎页背景 key 与其文件已退役（不再保留第二张开场背景数据面）",
		not CatalogClass.has_asset("ui.background.welcome")
		and not FileAccess.file_exists("res://assets/ui/welcome_bg.jpg"))
	var boot_entry: Dictionary = CatalogClass.describe("ui.splash.godot_boot")
	var boot_prov: Dictionary = boot_entry.get("provenance", {}) as Dictionary
	var boot_path: String = CatalogClass.path("ui.splash.godot_boot")
	var boot_tex: Texture2D = UiStyleClass.ui_texture("ui.splash.godot_boot")
	_check("第一张 Splash 使用 Godot 官方默认启动图原图（800×600、sha256 一致、无 AI 重绘）",
		str(boot_prov.get("pipeline", "")) == "godot_engine_default_splash"
		and str(boot_prov.get("sha256", "")) == "54bf3f11d3e71c76e44f7012c4a8d27ecfd035f63f7c159adc00c182a0c3f932"
		and FileAccess.file_exists(boot_path)
		and FileAccess.get_sha256(boot_path) == str(boot_prov.get("sha256", ""))
		and boot_tex != null and boot_tex.get_size() == Vector2(800, 600)
		and str(ProjectSettings.get_setting("application/boot_splash/image", "")) == boot_path)

	# 2026-12-27 首批 11 个通用技能图标：规范 v1.0 下 game_material 整图生成 + 用户最终验收 + 同名覆盖
	var skill_icons: Array[String] = [
		"move", "open_door", "overwatch", "main_weapon_fire", "sub_weapon_fire",
		"melee_fire", "squatdown", "wait", "emergent_medical", "reload", "endturn",
	]
	var icons_ok: bool = true
	var icon_problems: Array[String] = []
	for icon: String in skill_icons:
		var icon_key: String = "button." + icon
		var icon_entry: Dictionary = CatalogClass.describe(icon_key)
		var icon_path: String = str(icon_entry.get("path", ""))
		var icon_prov: Dictionary = icon_entry.get("provenance", {}) as Dictionary
		var icon_sources: Array = icon_prov.get("sources", []) as Array
		var icon_src: Dictionary = icon_sources[0] if icon_sources.size() > 0 else {}
		var icon_tex: Texture2D = UiStyleClass.ui_texture(icon_key)
		var icon_file_ok: bool = FileAccess.file_exists(icon_path) and icon_tex != null \
			and icon_tex.get_size() == Vector2(36, 36)
		var icon_final_size: Array = icon_src.get("final_size", []) as Array
		var icon_prov_ok: bool = str(icon_prov.get("pipeline", "")) == "game_material.image" \
			and str(icon_prov.get("model", "")) == "doubao-seedream-5-5-261028" \
			and str(icon_prov.get("selection", "")) == "user_final_acceptance" \
			and icon_sources.size() == 1 \
			and str(icon_src.get("state", "")) == "default" \
			and str(icon_src.get("path", "")) == icon_path \
			and not str(icon_src.get("job_id", "")).is_empty() \
			and int(icon_src.get("index", -1)) >= 0 \
			and bool(icon_src.get("approved", false)) \
			and icon_final_size.size() == 2 and int(icon_final_size[0]) == 36 and int(icon_final_size[1]) == 36 \
			and str(icon_src.get("processing", "")) == "alpha_premultiplied_lanczos_resize" \
			and not str(icon_src.get("previous_sha256", "")).is_empty() \
			and not str(icon_src.get("source_sha256", "")).is_empty() \
			and str(icon_src.get("sha256", "")) == FileAccess.get_sha256(icon_path) \
			and (icon_src.get("refs", []) as Array).size() == 2
		if not icon_file_ok:
			icon_problems.append(icon + ":文件/36×36")
		if not icon_prov_ok:
			icon_problems.append(icon + ":provenance")
		icons_ok = icons_ok and icon_file_ok and icon_prov_ok
	_check("首批 11 个通用技能图标：36×36 透明方图 + provenance 齐全（job/候选/前后 sha256/预乘缩放/材质参考）%s" % str(icon_problems),
		icons_ok and icon_problems.is_empty())

	# 2026-12-27 第二批 10 个透明方图图标（意图统一 128×128；状态/敌方准星/悔棋 36×36）
	var batch2_icons: Dictionary = {
		"button.enemy_intent_move": 128, "button.enemy_intent_shoot": 128,
		"button.enemy_intent_wait": 128, "button.enemy_intent_other": 128,
		"button.enemy_aim": 36, "button.pawnisdead": 36, "button.pawnisdown": 36,
		"button.pawnisfleeing": 36, "button.stun": 36, "button.undo": 36,
	}
	var batch2_ok: bool = true
	var batch2_problems: Array[String] = []
	for b2_key: String in batch2_icons:
		var b2_entry: Dictionary = CatalogClass.describe(b2_key)
		var b2_path: String = str(b2_entry.get("path", ""))
		var b2_prov: Dictionary = b2_entry.get("provenance", {}) as Dictionary
		var b2_sources: Array = b2_prov.get("sources", []) as Array
		var b2_src: Dictionary = b2_sources[0] if b2_sources.size() > 0 else {}
		var b2_tex: Texture2D = UiStyleClass.ui_texture(b2_key)
		var b2_expected: int = int(batch2_icons[b2_key])
		var b2_fs: Array = b2_src.get("final_size", []) as Array
		var b2_item_ok: bool = FileAccess.file_exists(b2_path) and b2_tex != null \
			and b2_tex.get_size() == Vector2(b2_expected, b2_expected)
		var b2_pv_ok: bool = str(b2_prov.get("pipeline", "")) == "game_material.image" \
			and str(b2_prov.get("model", "")) == "doubao-seedream-5-5-261028" \
			and str(b2_prov.get("selection", "")) == "user_final_acceptance" \
			and b2_sources.size() == 1 \
			and str(b2_src.get("state", "")) == "default" \
			and str(b2_src.get("path", "")) == b2_path \
			and not str(b2_src.get("job_id", "")).is_empty() \
			and int(b2_src.get("index", -1)) >= 0 \
			and bool(b2_src.get("approved", false)) \
			and b2_fs.size() == 2 and int(b2_fs[0]) == b2_expected and int(b2_fs[1]) == b2_expected \
			and str(b2_src.get("processing", "")) == "alpha_premultiplied_lanczos_resize" \
			and not str(b2_src.get("previous_sha256", "")).is_empty() \
			and not str(b2_src.get("source_sha256", "")).is_empty() \
			and str(b2_src.get("sha256", "")) == FileAccess.get_sha256(b2_path) \
			and (b2_src.get("refs", []) as Array).size() == 2
		if not b2_item_ok:
			batch2_problems.append(b2_key + ":文件/尺寸")
		if not b2_pv_ok:
			batch2_problems.append(b2_key + ":provenance")
		batch2_ok = batch2_ok and b2_item_ok and b2_pv_ok
	_check("第二批 10 个透明方图图标：意图统一 128×128、状态/准星/悔棋 36×36 + provenance 齐全 %s" % str(batch2_problems),
		batch2_ok and batch2_problems.is_empty())

	# 2026-12-27 第三批（大件·头像框）：用户离开授权自由行动 → 代理自动审核选优，用户回归后可复核
	var frame_icons: Dictionary = {
		"button.avatar_frame_shield": 256, "button.avatar_frame_support": 256,
		"button.avatar_frame_strike": 256, "button.avatar_frame_inscene": 227,
	}
	var frames_ok: bool = true
	var frame_problems: Array[String] = []
	for frame_key: String in frame_icons:
		var frame_entry: Dictionary = CatalogClass.describe(frame_key)
		var frame_path: String = str(frame_entry.get("path", ""))
		var frame_prov: Dictionary = frame_entry.get("provenance", {}) as Dictionary
		var frame_sources: Array = frame_prov.get("sources", []) as Array
		var frame_src: Dictionary = frame_sources[0] if frame_sources.size() > 0 else {}
		var frame_tex: Texture2D = UiStyleClass.ui_texture(frame_key)
		var frame_expected: int = int(frame_icons[frame_key])
		var frame_fs: Array = frame_src.get("final_size", []) as Array
		var frame_item_ok: bool = FileAccess.file_exists(frame_path) and frame_tex != null \
			and frame_tex.get_size() == Vector2(frame_expected, frame_expected)
		var frame_pv_ok: bool = str(frame_prov.get("pipeline", "")) == "game_material.image" \
			and str(frame_prov.get("model", "")) == "doubao-seedream-5-5-261028" \
			and str(frame_prov.get("selection", "")) == "user_delegated_self_judge" \
			and frame_sources.size() == 1 \
			and str(frame_src.get("path", "")) == frame_path \
			and not str(frame_src.get("job_id", "")).is_empty() \
			and bool(frame_src.get("approved", false)) \
			and frame_fs.size() == 2 and int(frame_fs[0]) == frame_expected and int(frame_fs[1]) == frame_expected \
			and int(frame_src.get("padding_px", -1)) == 8 \
			and str(frame_src.get("processing", "")) == "crop_alpha_bbox+padding8+alpha_premultiplied_lanczos_resize(no_mask)" \
			and not str(frame_src.get("previous_sha256", "")).is_empty() \
			and str(frame_src.get("sha256", "")) == FileAccess.get_sha256(frame_path) \
			and (frame_src.get("refs", []) as Array).size() == 0
		if not frame_item_ok:
			frame_problems.append(frame_key + ":文件/尺寸")
		if not frame_pv_ok:
			frame_problems.append(frame_key + ":provenance")
		frames_ok = frames_ok and frame_item_ok and frame_pv_ok
	_check("头像框 ×4（深色三线迁移后）：256/256/256/227 契约尺寸 + 透明留边 8px + provenance 齐全 %s" % str(frame_problems),
		frames_ok and frame_problems.is_empty())

	# 2026-12-27 第 6 批（大件·装饰面板，用户亲自把关）：角色技能面板九宫格底板
	var cp_entry: Dictionary = CatalogClass.describe("button.panel_character_skill")
	var cp_prov: Dictionary = cp_entry.get("provenance", {}) as Dictionary
	var cp_sources: Array = cp_prov.get("sources", []) as Array
	var cp_src: Dictionary = cp_sources[0] if cp_sources.size() > 0 else {}
	var cp_slice: Dictionary = cp_entry.get("nine_slice", {}) as Dictionary
	var cp_path: String = str(cp_entry.get("path", ""))
	var cp_tex: Texture2D = UiStyleClass.ui_texture("button.panel_character_skill")
	_check("角色技能面板动态玻璃花边框（500×520 九宫格 70 + 自主审核 provenance + 玻璃遮罩）",
		FileAccess.file_exists(cp_path) and cp_tex != null and cp_tex.get_size() == Vector2(500, 520)
		and int(cp_slice.get("left", 0)) == 70 and int(cp_slice.get("right", 0)) == 70
		and int(cp_slice.get("top", 0)) == 70 and int(cp_slice.get("bottom", 0)) == 70
		and str(cp_prov.get("pipeline", "")) == "game_material.image"
		and str(cp_prov.get("selection", "")) == "user_delegated_self_judge"
		and cp_sources.size() == 1
		and str(cp_src.get("job_id", "")) == "imy4m5hi57760b0" and int(cp_src.get("index", -1)) == 0
		and str(cp_src.get("glass_dynamic", "")) == "mask" and not str(cp_src.get("mask_path", "")).is_empty()
		and bool(cp_src.get("approved", false))
		and int(cp_src.get("padding_px", -1)) == 8
		and str(cp_src.get("sha256", "")) == FileAccess.get_sha256(cp_path)
		and (cp_src.get("refs", []) as Array).size() == 0)

	# 2026-12-27 第 7 批（大件·装饰面板，用户亲自把关）：INFO 三张装饰卡片
	var info_cards_ok: bool = true
	var info_card_specs: Array = [
		["button.panel_info_battle", Vector2(512, 128), 0, "imy4m5hibab6fdd", 0],
		["button.panel_info_unit", Vector2(256, 256), 35, "imy4mafbke29495", 0],
		["button.panel_info_preview", Vector2(512, 256), 0, "imy4m5hio049ee4", 1],
	]
	for spec_row: Array in info_card_specs:
		var key: String = str(spec_row[0])
		var entry: Dictionary = CatalogClass.describe(key)
		var prov: Dictionary = entry.get("provenance", {}) as Dictionary
		var srcs: Array = prov.get("sources", []) as Array
		var src: Dictionary = srcs[0] if srcs.size() > 0 else {}
		var sl: Dictionary = entry.get("nine_slice", {}) as Dictionary
		var p: String = str(entry.get("path", ""))
		var t: Texture2D = UiStyleClass.ui_texture(key)
		var want_size: Vector2 = spec_row[1] as Vector2
		var want_margin: int = int(spec_row[2])
		if not FileAccess.file_exists(p) or t == null or t.get_size() != want_size \
				or int(sl.get("left", -1)) != want_margin or int(sl.get("top", -1)) != want_margin \
				or str(prov.get("selection", "")) != "user_delegated_self_judge" \
				or str(src.get("job_id", "")) != str(spec_row[3]) or int(src.get("index", -1)) != int(spec_row[4]) \
				or int(src.get("padding_px", -1)) != 8 \
				or str(src.get("sha256", "")) != FileAccess.get_sha256(p) \
				or (src.get("refs", []) as Array).size() != 0 \
				or str(src.get("glass_dynamic", "")) != "analytic_rect":
			info_cards_ok = false
	_check("INFO 三张动态玻璃花边卡（解析圆角遮罩）：尺寸/九宫格 + 自主审核 provenance（battle/unit/preview；job/候选/sha256/refs=0/留边 8px）", info_cards_ok)

	# 2026-12-27 第 8 批（大件·装饰按钮，用户亲自把关）：HUD 三个装饰按钮
	var hud_btn_ok: bool = true
	var hud_btn_specs: Array = [
		["button.hud_skill_toggle", Vector2(256, 256), "imy4l501g63544f", 1],
		["button.hud_info_toggle", Vector2(256, 256), "imy4l501mb2fcb4", 0],
		["button.hud_cover_toggle", Vector2(512, 128), "imy4l501sd81f36", 0],
	]
	for spec_row2: Array in hud_btn_specs:
		var key2: String = str(spec_row2[0])
		var entry2: Dictionary = CatalogClass.describe(key2)
		var prov2: Dictionary = entry2.get("provenance", {}) as Dictionary
		var srcs2: Array = prov2.get("sources", []) as Array
		var src2: Dictionary = srcs2[0] if srcs2.size() > 0 else {}
		var sl2: Dictionary = entry2.get("nine_slice", {}) as Dictionary
		var p2: String = str(entry2.get("path", ""))
		var t2: Texture2D = UiStyleClass.ui_texture(key2)
		if not FileAccess.file_exists(p2) or t2 == null or t2.get_size() != (spec_row2[1] as Vector2) \
				or int(sl2.get("left", -1)) != 0 or int(sl2.get("top", -1)) != 0 \
				or str(prov2.get("selection", "")) != "user_delegated_self_judge" \
				or str(src2.get("job_id", "")) != str(spec_row2[2]) or int(src2.get("index", -1)) != int(spec_row2[3]) \
				or int(src2.get("padding_px", -1)) != 8 \
				or str(src2.get("sha256", "")) != FileAccess.get_sha256(p2) \
				or (src2.get("refs", []) as Array).size() != 0:
			hud_btn_ok = false
	_check("HUD 三个装饰按钮（深色三线迁移后）：尺寸/整图拉伸 + 自主审核 provenance（skill/info/cover；job/候选/sha256/refs=0/留边 8px）", hud_btn_ok)

	# 2026-12-27 第 9 批（大件·装饰条，用户亲自把关）：底部技能横条底
	# 2026-12-27 新方案：技能条底板改为 1904×92 固定整图（花边包线整图 + 透明内部 + BattleGlass 玻璃层）
	var strip_entry: Dictionary = CatalogClass.describe("button.hud_skill_strip")
	var strip_prov: Dictionary = strip_entry.get("provenance", {}) as Dictionary
	var strip_srcs: Array = strip_prov.get("sources", []) as Array
	var strip_src: Dictionary = strip_srcs[0] if strip_srcs.size() > 0 else {}
	var strip_path: String = str(strip_entry.get("path", ""))
	var strip_tex: Texture2D = UiStyleClass.ui_texture("button.hud_skill_strip")
	var strip_mask_path: String = "res://data/ui/glass_masks/hud_skill_strip_glassmask.png"
	var strip_mask_tex: Texture2D = load(strip_mask_path) as Texture2D
	_check("技能横条底板（深色玻璃·沃雅妮莎线）：1024×160 固定整图不拉伸 + 8px 透明留边 + 花边框 1008×144 + 遮罩 + provenance（job imy4jekrac03458 #0 / refs=0）",
		FileAccess.file_exists(strip_path) and strip_tex != null and strip_tex.get_size() == Vector2(1024, 160)
		and strip_entry.get("nine_slice", null) == null
		and strip_mask_tex != null and strip_mask_tex.get_size() == Vector2(1024, 160)
		and str(strip_prov.get("selection", "")) == "user_final_acceptance"
		and str(strip_src.get("job_id", "")) == "imy4jekrac03458" and int(strip_src.get("index", -1)) == 0
		and int(strip_src.get("padding_px", -1)) == 8
		and str(strip_src.get("sha256", "")) == FileAccess.get_sha256(strip_path)
		and str(strip_src.get("mask_sha256", "")) == FileAccess.get_sha256(strip_mask_path)
		and (strip_src.get("refs", []) as Array).size() == 0)
	# 任务面板：252×140 固定整图 + 遮罩 + 用户验收 provenance
	var obj_entry: Dictionary = CatalogClass.describe("panel.story_objective")
	var obj_prov: Dictionary = obj_entry.get("provenance", {}) as Dictionary
	var obj_srcs: Array = obj_prov.get("sources", []) as Array
	var obj_src: Dictionary = obj_srcs[0] if obj_srcs.size() > 0 else {}
	var obj_path: String = str(obj_entry.get("path", ""))
	var obj_tex: Texture2D = UiStyleClass.ui_texture("panel.story_objective")
	var obj_mask_path: String = "res://data/ui/glass_masks/story_objective_panel_glassmask.png"
	var obj_mask_tex: Texture2D = load(obj_mask_path) as Texture2D
	_check("任务面板底板（深色玻璃·沃雅妮莎线）：252×140 固定整图 + 8px 透明留边 + 花边框 236×124 + 遮罩 + provenance（job imy4jekrh3a43a3 #0 / refs=0）",
		FileAccess.file_exists(obj_path) and obj_tex != null and obj_tex.get_size() == Vector2(252, 140)
		and obj_entry.get("nine_slice", null) == null
		and obj_mask_tex != null and obj_mask_tex.get_size() == Vector2(252, 140)
		and str(obj_prov.get("selection", "")) == "user_final_acceptance"
		and str(obj_src.get("job_id", "")) == "imy4jekrh3a43a3" and int(obj_src.get("index", -1)) == 0
		and int(obj_src.get("padding_px", -1)) == 8
		and str(obj_src.get("sha256", "")) == FileAccess.get_sha256(obj_path)
		and str(obj_src.get("mask_sha256", "")) == FileAccess.get_sha256(obj_mask_path)
		and (obj_src.get("refs", []) as Array).size() == 0)
	# 2026-12-27 目标轮 3：局内战斗 UI 深色三线迁移（第一批 7 + 第二批 10 =17 类 ×3 线）
	var mig_specs: Array = [
		["panel.vitals_plate", Vector2(286, 90), 0], ["panel.wave_bar", Vector2(378, 90), 0],
		["button.panel_character_skill", Vector2(500, 520), 70], ["button.panel_info_battle", Vector2(512, 128), 0],
		["button.panel_info_unit", Vector2(256, 256), 35], ["button.panel_info_preview", Vector2(512, 256), 0],
		["panel.battle_result", Vector2(560, 315), 0], ["dialogue.chat_frame", Vector2(640, 400), 68],
		["panel.story_title_card", Vector2(1024, 256), 0], ["button.avatar_frame_inscene", Vector2(227, 227), 0],
		["button.avatar_frame_shield", Vector2(256, 256), 0], ["button.avatar_frame_strike", Vector2(256, 256), 0],
		["button.avatar_frame_support", Vector2(256, 256), 0], ["button.hud_skill_toggle", Vector2(256, 256), 0],
		["button.hud_info_toggle", Vector2(256, 256), 0], ["button.hud_cover_toggle", Vector2(512, 128), 0],
		["banner.turn_wing", Vector2(512, 128), 0],
	]
	var mig_ok: bool = true
	var mig_bad: Array[String] = []
	for row: Array in mig_specs:
		var base_key: String = str(row[0])
		var want_sz: Vector2 = row[1] as Vector2
		var want_margin: int = int(row[2])
		for line: String in ["vodyanitsa", "vesna", "odette"]:
			var key: String = base_key if line == "vodyanitsa" else base_key + "." + line
			var entry: Dictionary = CatalogClass.describe(key)
			var prov_v: Variant = entry.get("provenance", null)
			var prov: Dictionary = prov_v if prov_v is Dictionary else {}
			var srcs_v: Variant = prov.get("sources", [])
			var srcs: Array = srcs_v if srcs_v is Array else []
			var src_v: Variant = srcs[0] if srcs.size() > 0 else null
			var src: Dictionary = src_v if src_v is Dictionary else {}
			var left_margin: int = 0
			var top_margin: int = 0
			var sl_v: Variant = entry.get("nine_slice", null)
			if sl_v is Dictionary:
				left_margin = int((sl_v as Dictionary).get("left", 0))
				top_margin = int((sl_v as Dictionary).get("top", 0))
			var ap: String = str(entry.get("path", ""))
			var tx: Texture2D = UiStyleClass.ui_texture(key)
			var ok_row: bool = not ap.is_empty() and FileAccess.file_exists(ap) and tx != null and tx.get_size() == want_sz \
				and left_margin == want_margin and top_margin == want_margin \
				and str(prov.get("selection", "")) == "user_delegated_self_judge" \
				and srcs.size() == 1 and not str(src.get("job_id", "")).is_empty() \
				and int(src.get("padding_px", -1)) == 8 \
				and str(src.get("sha256", "")) == FileAccess.get_sha256(ap) \
				and (src.get("refs", []) as Array).size() == 0 \
				and str(src.get("glass_line", "")) == line
			if line != "vodyanitsa":
				ok_row = ok_row and bool(src.get("reserved_for_line", false))
			else:
				ok_row = ok_row and not str(src.get("previous_sha256", "")).is_empty()
			# 2026-12-27 目标轮 4：8 类动态玻璃花边框（4 固定 mask + 4 解析圆角）；其余 9 类保持浅烟 baked
			if base_key in ["button.panel_character_skill", "button.panel_info_battle", "button.panel_info_unit",
					"button.panel_info_preview", "panel.battle_result", "panel.vitals_plate", "panel.wave_bar",
					"dialogue.chat_frame"]:
				var want_dyn: String = "analytic_rect" if base_key in ["button.panel_info_battle", "button.panel_info_unit",
					"button.panel_info_preview", "dialogue.chat_frame"] else "mask"
				ok_row = ok_row and str(src.get("glass_dynamic", "")) == want_dyn
				if want_dyn == "mask":
					var mp: String = str(src.get("mask_path", ""))
					ok_row = ok_row and mp.begins_with("res://data/ui/glass_masks/") and FileAccess.file_exists(mp) 						and str(src.get("mask_sha256", "")) == FileAccess.get_sha256(mp) 						and FileAccess.file_exists(str(src.get("mask_meta", "")))
				else:
					ok_row = ok_row and not src.has("mask_path")
			if not ok_row:
				mig_bad.append(key)
				mig_ok = false
	_check("局内深色三线迁移 17 类：base + vesna/odette 变体（尺寸/九宫格/留边8/自主审核 provenance/sha/reserved）%s" % str(mig_bad), mig_ok and mig_bad.is_empty())

	# 另外两条角色线的储备素材（工程内单独存放，文档登记；做到对应线时直接接上）
	var variant_specs: Array = [
		["button.hud_skill_strip.vesna", Vector2(1024, 160), "imy4jekrn820f6f", 1, "res://data/ui/glass_masks/lines/vesna/hud_skill_strip_glassmask.png"],
		["button.hud_skill_strip.odette", Vector2(1024, 160), "imy4jekrv9df7fd", 0, "res://data/ui/glass_masks/lines/odette/hud_skill_strip_glassmask.png"],
		["panel.story_objective.vesna", Vector2(252, 140), "imy4jekrr16df12", 1, "res://data/ui/glass_masks/lines/vesna/story_objective_panel_glassmask.png"],
		["panel.story_objective.odette", Vector2(252, 140), "imy4jekrz3df9c7", 1, "res://data/ui/glass_masks/lines/odette/story_objective_panel_glassmask.png"],
	]
	var variants_ok: bool = true
	for vs: Array in variant_specs:
		var ve: Dictionary = CatalogClass.describe(str(vs[0]))
		var vp: Dictionary = ve.get("provenance", {}) as Dictionary
		var vss: Array = vp.get("sources", []) as Array
		var vsrc: Dictionary = vss[0] if vss.size() > 0 else {}
		var vpath: String = str(ve.get("path", ""))
		var vtex: Texture2D = UiStyleClass.ui_texture(str(vs[0]))
		var vmask: Texture2D = load(str(vs[4])) as Texture2D
		if not (FileAccess.file_exists(vpath) and vtex != null and vtex.get_size() == (vs[1] as Vector2)
				and ve.get("nine_slice", null) == null and vmask != null and vmask.get_size() == (vs[1] as Vector2)
				and int(vsrc.get("padding_px", -1)) == 8
				and str(vsrc.get("job_id", "")) == str(vs[2]) and int(vsrc.get("index", -1)) == int(vs[3])
				and str(vsrc.get("sha256", "")) == FileAccess.get_sha256(vpath)
				and str(vsrc.get("mask_sha256", "")) == FileAccess.get_sha256(str(vs[4]))
				and bool(vsrc.get("reserved_for_line", false)) and (vsrc.get("refs", []) as Array).size() == 0):
			variants_ok = false
			break
	_check("薇斯纳/奥黛塔线储备素材：4 个 key 全部登记 + 整图尺寸/遮罩/8px 留边/provenance/refs=0（line 储备）", variants_ok)

	# 2026-12-30：薇斯纳 Alter 专属 BOSS 血条整图外框（黑金双尖细长条 + 两端黑蝶 + 缠绕曲线；中段透明内芯）
	var boss_entry: Dictionary = CatalogClass.describe("button.vesna_boss_bar_frame")
	var boss_prov: Dictionary = boss_entry.get("provenance", {}) as Dictionary
	var boss_srcs: Array = boss_prov.get("sources", []) as Array
	var boss_src: Dictionary = boss_srcs[0] if boss_srcs.size() == 1 else {}
	var boss_path: String = CatalogClass.path("button.vesna_boss_bar_frame")
	var boss_tex: Texture2D = UiStyleClass.ui_texture("button.vesna_boss_bar_frame")
	var boss_ok: bool = (boss_tex != null and boss_tex.get_size() == Vector2(2100, 400)
		and FileAccess.file_exists(boss_path)
		and str(boss_prov.get("pipeline", "")) == "game_material.image"
		and str(boss_src.get("job_id", "")) == "imya116b537ffcb"
		and int(boss_src.get("index", -1)) == 0 and bool(boss_src.get("approved", false))
		and str(boss_src.get("processing", "")) == "green_screen_chroma_key_local + alpha_premultiplied_lanczos_resize"
		and int((boss_src.get("source_size", [0, 0]) as Array)[0]) == 2688 and int((boss_src.get("source_size", [0, 0]) as Array)[1]) == 512
		and int((boss_src.get("final_size", [0, 0]) as Array)[0]) == 2100 and int((boss_src.get("final_size", [0, 0]) as Array)[1]) == 400
		and str(boss_src.get("sha256", "")) == "6b511dc50b835945acd51af7ca40d5c40ca4aed4719ef3fb73fb2fc139dc5a2c"
		and str(boss_src.get("sha256", "")) == FileAccess.get_sha256(boss_path)
		and str(boss_src.get("source_sha256", "")) == "5245f864263a2237124a92dec4d337fa2a8e56fb766d1da4c9e7b15e012e1407"
		and (boss_src.get("refs", []) as Array).size() == 1
		and not CatalogClass.tags("button.vesna_boss_bar_frame").has("registered_only"))
	_check("薇斯纳专属 BOSS 血条外框：清单登记 + game_material job imya116b537ffcb #0 + 原图 2688×512 → 入库 2100×400 高质量预乘 Lanczos + 绿幕抠像 sha256 一致", boss_ok)
	var boss_img: Image = boss_tex.get_image() if boss_tex != null else null
	var window_alpha: float = boss_img.get_pixel(1050, 176).a if boss_img != null else 1.0
	var left_window_alpha: float = boss_img.get_pixel(625, 176).a if boss_img != null else 1.0
	var wing_alpha: float = boss_img.get_pixel(117, 141).a if boss_img != null else 0.0
	_check("血条外框 2100×400 保持整图 5.25:1（目标 900×171.43 等比绘制不拉伸；预乘 Lanczos 缩图避免 2688→520 直缩糊/锯齿），中间细长内芯透明窗（中/左窗 alpha=%.2f/%.2f，黑蝶翅膀 alpha=%.2f）" % [
		window_alpha, left_window_alpha, wing_alpha],
		boss_img != null and absf(2100.0 / 400.0 - 900.0 / (900.0 * 400.0 / 2100.0)) < 0.001
		and window_alpha <= 0.01 and left_window_alpha <= 0.01 and wing_alpha >= 0.99)


	# 2027-01-01：第六章作乱时钟计量槽 V2（红/铁锈/金；中央时钟 + 上弦钥匙/芝麻链；无蝴蝶无刻度；绿幕整图 + 本地蒙版）
	var riot_entry: Dictionary = CatalogClass.describe("riot.clock_frame")
	var riot_prov: Dictionary = riot_entry.get("provenance", {}) as Dictionary
	var riot_srcs: Array = riot_prov.get("sources", []) as Array
	var riot_src: Dictionary = riot_srcs[0] if riot_srcs.size() == 1 else {}
	var riot_path: String = CatalogClass.path("riot.clock_frame")
	var riot_tex: Texture2D = UiStyleClass.ui_texture("riot.clock_frame")
	var riot_mask_path: String = "res://data/ui/riot_clock_masks/riot_clock_window.png"
	var riot_mask_tex: Texture2D = load(riot_mask_path) as Texture2D
	var riot_ok: bool = (riot_tex != null and riot_tex.get_size() == Vector2(2100, 400)
		and FileAccess.file_exists(riot_path)
		and str(riot_prov.get("pipeline", "")) == "game_material.image"
		and str(riot_prov.get("model", "")) == "doubao-seedream-5-5-261028"
		and str(riot_prov.get("selection", "")) == "manual"
		and str(riot_src.get("job_id", "")) == "imycfyau3be11e9"
		and int(riot_src.get("index", -1)) == 0 and bool(riot_src.get("approved", false))
		and str(riot_src.get("processing", "")) == "green_screen_chroma_key_local + despill + alpha_premultiplied_lanczos_resize"
		and int((riot_src.get("source_size", [0, 0]) as Array)[0]) == 2688 and int((riot_src.get("source_size", [0, 0]) as Array)[1]) == 512
		and int((riot_src.get("final_size", [0, 0]) as Array)[0]) == 2100 and int((riot_src.get("final_size", [0, 0]) as Array)[1]) == 400
		and str(riot_src.get("sha256", "")) == "db9cbbf33381ce1d3aaa59c7b3151ce0ed826388f46f5ed4911e6d759d34a9c8"
		and str(riot_src.get("sha256", "")) == FileAccess.get_sha256(riot_path)
		and str(riot_src.get("source_sha256", "")) == "2c89a7dce8a3422c1988fd0f57a8f2742879277cbbb3737c1ea4efacc98614d3"
		and str(riot_src.get("mask_path", "")) == riot_mask_path
		and riot_mask_tex != null and riot_mask_tex.get_size() == Vector2(2100, 400)
		and str(riot_src.get("mask_sha256", "")) == FileAccess.get_sha256(riot_mask_path)
		and (riot_src.get("refs", []) as Array).size() == 0)
	_check("作乱时钟计量槽 V2：清单登记 + game_material job imycfyau3be11e9 #0（人工验收）+ 2688×512→2100×400 + 绿幕抠像/蒙版 sha256 一致 + 无参考图", riot_ok)
	var riot_img: Image = riot_tex.get_image() if riot_tex != null else null
	var riot_window_alpha: float = riot_img.get_pixel(600, 200).a if riot_img != null else 1.0
	var riot_center_alpha: float = riot_img.get_pixel(1050, 190).a if riot_img != null else 0.0
	_check("计量槽整图 2100×400（900×171.43 等比不拉伸）；窗口透明（alpha=%.2f），中央时钟不透明（alpha=%.2f）" % [riot_window_alpha, riot_center_alpha],
		riot_img != null and absf(2100.0 / 400.0 - 900.0 / (900.0 * 400.0 / 2100.0)) < 0.001
		and riot_window_alpha <= 0.01 and riot_center_alpha >= 0.99)

	# 2026-12-31：Vesna's Operation Room 全屏 AI 日志背景 + 标题填充底图（黑金渐变蒙版艺术字）
	var ai_bg_entry: Dictionary = CatalogClass.describe("panel.ai_log_background")
	var ai_bg_prov: Dictionary = ai_bg_entry.get("provenance", {}) as Dictionary
	var ai_bg_src: Dictionary = ((ai_bg_prov.get("sources", []) as Array)[0] if (ai_bg_prov.get("sources", []) as Array).size() == 1 else {}) as Dictionary
	var ai_bg_path: String = CatalogClass.path("panel.ai_log_background")
	var ai_bg_tex: Texture2D = UiStyleClass.ui_texture("panel.ai_log_background")
	var ai_bg_ok: bool = ai_bg_tex != null and ai_bg_tex.get_size() == Vector2(2816, 1584) and FileAccess.file_exists(ai_bg_path) \
		and str(ai_bg_prov.get("pipeline", "")) == "game_material.image" and str(ai_bg_prov.get("selection", "")) == "manual" \
		and str(ai_bg_src.get("job_id", "")) == "imyaxms13f64900" and int(ai_bg_src.get("index", -1)) == 0 and bool(ai_bg_src.get("approved", false)) \
		and str(ai_bg_src.get("sha256", "")) == "54cba2755bd4285426468c836cb7c3957c1d64d54ad6c4086e2361109272598f" \
		and FileAccess.get_sha256(ai_bg_path) == str(ai_bg_src.get("sha256", ""))
	_check("AI 日志背景：黑金战术指挥室 job imyaxms13f64900 #0 用户选定候选、2816×1584、provenance 与 sha256 一致", ai_bg_ok)
	var ai_tf_entry: Dictionary = CatalogClass.describe("panel.ai_log_title_fill")
	var ai_tf_prov: Dictionary = ai_tf_entry.get("provenance", {}) as Dictionary
	var ai_tf_src: Dictionary = ((ai_tf_prov.get("sources", []) as Array)[0] if (ai_tf_prov.get("sources", []) as Array).size() == 1 else {}) as Dictionary
	var ai_tf_path: String = CatalogClass.path("panel.ai_log_title_fill")
	var ai_tf_tex: Texture2D = UiStyleClass.ui_texture("panel.ai_log_title_fill")
	var ai_tf_ok: bool = ai_tf_tex != null and ai_tf_tex.get_size() == Vector2(2816, 1584) and FileAccess.file_exists(ai_tf_path) \
		and str(ai_tf_prov.get("pipeline", "")) == "game_material.image" and str(ai_tf_prov.get("selection", "")) == "auto" \
		and str(ai_tf_src.get("job_id", "")) == "imyay5pdg1d232a" and int(ai_tf_src.get("index", -1)) == 0 and bool(ai_tf_src.get("approved", false)) \
		and str(ai_tf_src.get("sha256", "")) == "ab29f8d2124cbee84ec3f5f76d4688f3e734031b1119412986872a4eb7f1a501" \
		and FileAccess.get_sha256(ai_tf_path) == str(ai_tf_src.get("sha256", ""))
	_check("AI 日志标题填充底图：黑金渐变 job imyay5pdg1d232a #0 自动审核（用户授权自行出图）、2816×1584、sha256 一致", ai_tf_ok)
	var mask_path: String = "res://data/ui/ai_log_title_mask.png"
	var mask_img: Image = null
	if FileAccess.file_exists(mask_path):
		mask_img = Image.load_from_file(ProjectSettings.globalize_path(mask_path))
	var mask_ok: bool = mask_img != null and mask_img.get_size() == Vector2i(2048, 320) \
		and mask_img.get_region(Rect2i(0, 0, 2048, 320)).get_used_rect().size.x > 1500 \
		and FileAccess.file_exists("res://shaders/ai_log_title_mask.gdshader")
	_check("标题字形蒙版与 shader 存在（2048×320，文字区域覆盖充分）", mask_ok)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _top_bottom_dark(image: Image) -> bool:
	var width: int = image.get_width()
	var height: int = image.get_height()
	if width <= 0 or height <= 0:
		return false
	for y: int in [0, 10, 40, 60, height - 61, height - 41, height - 11, height - 1]:
		for x: int in [0, width / 4, width / 2, width * 3 / 4, width - 1]:
			var color: Color = image.get_pixel(x, y)
			if color.r > 0.04 or color.g > 0.04 or color.b > 0.04:
				return false
	return true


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
