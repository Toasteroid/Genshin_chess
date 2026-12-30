extends SceneTree
## 分辨率/宽高比守卫（2026-11-28）：4:3 与超宽下，UI 不能越界、背景不能露黑边。
## 覆盖：
##   ① 设置里有 4:3 档位，且能查到；未知档位被拒并留下原因（不静默）
##   ② 背景组件「覆盖式铺满」：1024×768 / 1920×1080 / 2560×1080 都不露边
##   ③ 各 UI 页面在 4:3 与 16:9 视口下：页面铺满、可见按钮全部在视口内

const PAGES: Array[String] = [
	"res://scenes/ui/studio_splash.tscn",
	"res://scenes/ui/opening_poem.tscn",
	"res://scenes/ui/home.tscn",
	"res://scenes/ui/settings.tscn",
	"res://scenes/ui/level_select.tscn",
	"res://scenes/ui/codex.tscn",
	"res://scenes/ui/party_select.tscn",
	"res://scenes/ui/saves.tscn",
]
## 战斗内 HUD（2026-12-27 解耦轮补齐：此前 PAGES 不含战斗内画面）
const BATTLE_SCENE: String = "res://scenes/tests/battle_3v3.tscn"
## 设计基准（project.godot: canvas_items + expand）
const BASE: Vector2i = Vector2i(1920, 1080)
## 真实窗口尺寸：16:9 / 4:3 / 5:4 / 超宽
const WINDOWS: Array[Vector2i] = [
	Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(1280, 1024), Vector2i(2560, 1080),
]
const UiStyleClass = preload("res://scripts/ui/ui_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 分辨率 / 宽高比 ===")
	_test_resolution_config()
	_test_stretch_math()
	_test_background_cover()
	await _test_pages_fit()
	await _test_battle_hud_fit()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- ① 配置
func _test_resolution_config() -> void:
	var entries: Array = DisplaySettings.get_resolutions()
	_check("设置里有分辨率档位（%d）" % entries.size(), entries.size() >= 5)
	var four_three: int = 0
	for entry: Dictionary in entries:
		var w: int = int(entry.get("width", 0))
		var h: int = int(entry.get("height", 0))
		if w > 0 and h > 0 and w * 3 == h * 4:
			four_three += 1
	_check("至少 2 个 4:3 档位（实际 %d）" % four_three, four_three >= 2)
	_check("默认档位在列表里（%s）" % DisplaySettings.get_default_id(),
		not DisplaySettings.find_resolution(DisplaySettings.get_default_id()).is_empty())
	var target: Dictionary = DisplaySettings.find_resolution("1024x768")
	_check("能查到 1024×768（%s）" % str(target),
		int(target.get("width", 0)) == 1024 and int(target.get("height", 0)) == 768)

	var ok_unknown: bool = DisplaySettings.apply(root.get_window(), "不存在的档位")
	_check("未知档位应用失败（返回 %s）" % str(ok_unknown), ok_unknown == false)
	_check("失败原因写进 last_error（%s）" % DisplaySettings.last_error, not DisplaySettings.last_error.is_empty())
	_check("未知档位不写坏偏好（仍是合法档位）",
		not DisplaySettings.find_resolution(DisplaySettings.get_saved_id()).is_empty())


## canvas_items + expand 的真实行为：设计视口 = 窗口 / min(宽比, 高比)，
## 所以 4:3 窗口会「多看到上下」（1920×1440），UI 永远拿到不小于设计基准的空间。
func design_viewport(window_size: Vector2i) -> Vector2i:
	var scale: float = minf(float(window_size.x) / float(BASE.x), float(window_size.y) / float(BASE.y))
	if scale <= 0.0:
		return Vector2i.ZERO
	return Vector2i(roundi(float(window_size.x) / scale), roundi(float(window_size.y) / scale))


func _test_stretch_math() -> void:
	_check("16:9 窗口 1920×1080 → 设计视口 1920×1080（%s）" % str(design_viewport(Vector2i(1920, 1080))),
		design_viewport(Vector2i(1920, 1080)) == Vector2i(1920, 1080))
	_check("4:3 窗口 1024×768 → 设计视口 1920×1440（%s）" % str(design_viewport(Vector2i(1024, 768))),
		design_viewport(Vector2i(1024, 768)) == Vector2i(1920, 1440))
	_check("5:4 窗口 1280×1024 → 设计视口 1920×1536（%s）" % str(design_viewport(Vector2i(1280, 1024))),
		design_viewport(Vector2i(1280, 1024)) == Vector2i(1920, 1536))
	_check("超宽 2560×1080 → 设计视口 2560×1080（%s）" % str(design_viewport(Vector2i(2560, 1080))),
		design_viewport(Vector2i(2560, 1080)) == Vector2i(2560, 1080))
	for window_size: Vector2i in WINDOWS:
		var vp: Vector2i = design_viewport(window_size)
		_check("窗口 %d×%d 的设计视口不小于设计基准（%s）" % [window_size.x, window_size.y, str(vp)],
			vp.x >= BASE.x and vp.y >= BASE.y)


# ---------------------------------------------------------------- ② 背景铺满
func _test_background_cover() -> void:
	var script = load("res://scripts/ui/scrolling_background.gd")
	# 旧欢迎页与 BGM 已退役；这里只验仍在使用滚动背景的主页。
	var home_config: Dictionary = ConfigLoader.read_json("res://data/ui/home.json")
	var home_key: String = str(home_config.get("background_key", ""))
	var home_tex: Texture2D = UiStyleClass.ui_texture(home_key)
	_check("首页背景可加载（%s）" % home_key, home_tex != null)
	if home_tex == null:
		return
	for window_size: Vector2i in WINDOWS:
		var size: Vector2i = design_viewport(window_size)
		var viewport: SubViewport = SubViewport.new()
		viewport.size = size
		root.add_child(viewport)
		var bg: TextureRect = script.new()
		bg.texture = home_tex
		viewport.add_child(bg)
		await process_frame
		bg.play("", 24.0)
		await process_frame
		_check("首页背景在 %d×%d 铺满（size=%s）" % [size.x, size.y, str(bg.size)],
			bg.covers_viewport() and bg.size.x >= float(size.x) - 1.0 and bg.size.y >= float(size.y) - 1.0)
		viewport.queue_free()


# ---------------------------------------------------------------- ③ 页面不越界
func _test_pages_fit() -> void:
	for scene_path: String in PAGES:
		var packed: PackedScene = load(scene_path)
		_check("页面可加载：%s" % scene_path.get_file(), packed != null)
		if packed == null:
			continue
		for window_size: Vector2i in WINDOWS:
			var size: Vector2i = design_viewport(window_size)
			var viewport: SubViewport = SubViewport.new()
			viewport.size = size
			root.add_child(viewport)
			var page: Control = packed.instantiate() as Control
			viewport.add_child(page)
			await process_frame
			await process_frame
			var page_size: Vector2 = page.size
			_check("%s 在 %d×%d 铺满（%s）" % [scene_path.get_file(), size.x, size.y, str(page_size)],
				page_size.x >= float(size.x) - 2.0 and page_size.y >= float(size.y) - 2.0)
			var outside: Array[String] = []
			# 选关页是斜向滚动列表（4 关超过一屏）：按钮允许在视口下方，但必须横向在页内、纵向在滚动内容内（可滚到）。
			var scroll_content: Control = null
			if scene_path.ends_with("level_select.tscn"):
				scroll_content = page.get("scroll_content") as Control
			for node: Node in page.find_children("*", "Button", true, false):
				var button: Button = node as Button
				if button == null or not button.is_visible_in_tree():
					continue
				var rect: Rect2 = button.get_global_rect()
				var limit_y: float = float(size.y) + 2.0
				if scroll_content != null:
					limit_y = scroll_content.get_global_rect().end.y + 2.0
				if rect.position.x < -2.0 or rect.position.y < -2.0 \
						or rect.end.x > float(size.x) + 2.0 or rect.end.y > limit_y:
					outside.append("%s%s" % [button.name, str(rect)])
			_check("%s 在 %d×%d 的按钮都在视口内（越界 %d：%s）" % [
				scene_path.get_file(), size.x, size.y, outside.size(), str(outside.slice(0, 3))],
				outside.is_empty())
			viewport.queue_free()


# ---------------------------------------------------------------- ④ 战斗内 HUD 不越界
## 2026-12-27：战斗内 HUD 在 16:9 / 4:3 / 5:4 / 超宽 设计视口下：HUD 建得出来、
## 可见按钮都在视口内（换皮/改布局前先钉住这条；旧 PAGES 只有局外页面）。
func _test_battle_hud_fit() -> void:
	for window_size: Vector2i in WINDOWS:
		var size: Vector2i = design_viewport(window_size)
		var viewport: SubViewport = SubViewport.new()
		viewport.size = size
		root.add_child(viewport)
		var battle = load(BATTLE_SCENE).instantiate()
		viewport.add_child(battle)
		for _i: int in 4:
			await process_frame
		var hud = battle.hud
		_check("战斗场景在 %d×%d 建出 HUD" % [size.x, size.y], hud != null and hud.host != null)
		if hud != null and hud.host != null:
			var outside: Array[String] = []
			for node: Node in hud.host.find_children("*", "Button", true, false):
				var button: Button = node as Button
				if button == null or not button.is_visible_in_tree():
					continue
				var rect: Rect2 = button.get_global_rect()
				if rect.size.x <= 0.0 or rect.size.y <= 0.0:
					continue
				if rect.position.x < -2.0 or rect.position.y < -2.0 \
						or rect.end.x > float(size.x) + 2.0 or rect.end.y > float(size.y) + 2.0:
					outside.append("%s%s" % [button.name, str(rect)])
			_check("战斗 HUD 可见按钮在 %d×%d 视口内（越界 %d：%s）" % [
				size.x, size.y, outside.size(), str(outside.slice(0, 3))],
				outside.is_empty())
			var panels: Array = [hud.top_bar, hud.wave_bar, hud.turn_order_bar, hud.skill_panel,
				hud.round_label, hud.character_skill_toggle, hud.info_toggle, hud.cover_button]
			var panel_out: Array[String] = []
			for node_obj: Variant in panels:
				var ctl: Control = node_obj as Control
				if ctl == null or not ctl.is_visible_in_tree():
					continue
				var rect: Rect2 = ctl.get_global_rect()
				if rect.position.x < -2.0 or rect.position.y < -2.0 \
						or rect.end.x > float(size.x) + 2.0 or rect.end.y > float(size.y) + 2.0:
					panel_out.append("%s%s" % [ctl.name, str(rect)])
			_check("战斗 HUD 关键面板在 %d×%d 视口内（越界 %d：%s）" % [
				size.x, size.y, panel_out.size(), str(panel_out.slice(0, 3))],
				panel_out.is_empty())
		viewport.queue_free()
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
