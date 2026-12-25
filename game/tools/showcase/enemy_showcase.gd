extends Node2D
## 实机验收：把所有敌人单位（25 人形 × 3 视角 + 2 载具 × 3 视角）用游戏里同一个 PawnSprite
## 渲染在一张空地图网格上，互不重叠；跑完把视口截图存到 doc/enemy_pawns_preview/enemy_showcase_ingame.png 并退出。
##
## 交互查看（打开后保持窗口，Esc 关闭）：编辑器 F6 / godot --path game res://tools/showcase/enemy_showcase.tscn
## 自动截图并退出（CI/验收）：追加用户参数 -- --capture [--out=相对doc路径]

const MANIFEST_PATH: String = "res://tools/asset_tools/enemy_showcase_manifest.json"
const OUT_REL: String = "../doc/enemy_pawns_preview/enemy_showcase_ingame.png"
const FONT_PATH: String = "res://assets/fonts/SourceHanSansCN-Regular.otf"
const CELL: float = 32.0
const VIEWS_PER_UNIT: int = 3
const UNITS_PER_ROW: int = 5
const GRID_X0: float = 288.0
const PITCH_X: float = 96.0
const GRID_Y0: float = 180.0
const PITCH_Y: float = 104.0
const VEHICLE_Y: float = 700.0
const PawnPreviewClass = preload("res://scripts/ui/pawn_preview.gd")

var _entries: Array = []
var _dirs: Array = []
var _dir_cn: Dictionary = {}
var _font: Font
var _labels: Array = []
var _slot_rects: Array = []
var _pawn_slots: int = 0
var _vehicle_slots: int = 0
var _failures: int = 0


func _ready() -> void:
	var ok: bool = _load_manifest()
	if ok:
		_build()
	queue_redraw()
	if _has_flag("--capture"):
		_capture.call_deferred()


func _has_flag(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	# 交互查看时按 Esc / 关闭窗口退出（只有 --capture 模式才自动截图并退出）
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit(0)


func _load_manifest() -> bool:
	var text: String = FileAccess.get_file_as_string(MANIFEST_PATH)
	if text.is_empty():
		push_error("showcase manifest missing: " + MANIFEST_PATH)
		return false
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("showcase manifest parse error")
		return false
	var data: Dictionary = parsed as Dictionary
	_entries = data.get("entries", []) as Array
	_dirs = data.get("dirs", ["south", "east", "north"]) as Array
	_dir_cn = data.get("dir_cn", {}) as Dictionary
	_font = load(FONT_PATH) as Font
	if _font == null:
		push_error("font missing: " + FONT_PATH)
		return false
	return not _entries.is_empty()


func _add_slot_rect(center: Vector2, whom: String) -> void:
	# 每个槽位按「1 格宽 × 1.6 格高，脚底 = center.y + 6」占位，用来机械断言互不重叠
	var r: Rect2 = Rect2(center.x - CELL * 0.5, center.y + 6.0 - CELL * 1.6, CELL, CELL * 1.6)
	_slot_rects.append({"rect": r, "who": whom})


func _label(text: String, cx: float, baseline_y: float, size: int, color: Color, width: float = 280.0) -> void:
	_labels.append({"text": text, "cx": cx, "y": baseline_y, "size": size, "color": color, "w": width})


func _build() -> void:
	var humanoids: Array = []
	var vehicles: Array = []
	for e: Variant in _entries:
		var entry: Dictionary = e as Dictionary
		if str(entry.get("kind", "")) == "humanoid":
			humanoids.append(entry)
		elif str(entry.get("kind", "")) == "vehicle":
			vehicles.append(entry)
	_label("敌人单位 · 实机渲染验收（空地图网格 32px 格，单位间距 96px，互不重叠）", 960.0, 52.0, 26, Color("#e8eaf0"), 1200.0)
	_label("人形 %d 个 × 3 视角（正面/右侧/背面）；载具 %d 辆 × 3 视角；渲染器 = 游戏 PawnSprite" % [humanoids.size(), vehicles.size()], 960.0, 88.0, 15, Color("#9aa4b5"), 1200.0)
	for i: int in range(humanoids.size()):
		var entry: Dictionary = humanoids[i] as Dictionary
		var row: int = i / UNITS_PER_ROW
		var col: int = i % UNITS_PER_ROW
		var y: float = GRID_Y0 + float(row) * PITCH_Y
		var mid_x: float = GRID_X0 + (float(col * VIEWS_PER_UNIT) + 1.0) * PITCH_X
		_label("%d  %s" % [i + 1, str(entry.get("cn", entry.get("id", "")))], mid_x, y - 60.0, 16, Color("#d7dbe6"))
		for k: int in range(_dirs.size()):
			var d: String = str(_dirs[k])
			var x: float = GRID_X0 + float(col * VIEWS_PER_UNIT + k) * PITCH_X
			var pv: Node2D = PawnPreviewClass.new()
			add_child(pv)
			pv.position = Vector2(x, y)
			pv.call("setup", entry.get("pawn", {}) as Dictionary)
			pv.call("set_facing", d)
			_label(str(_dir_cn.get(d, d)), x, y + 26.0, 12, Color("#7d8798"), 88.0)
			_add_slot_rect(Vector2(x, y), "%s/%s" % [str(entry.get("id", "")), d])
			_pawn_slots += 1
	if not vehicles.is_empty():
		_label("载具（未接单位配置，按 1.6 格高显示）", 960.0, VEHICLE_Y - 70.0, 16, Color("#d7dbe6"), 600.0)
		var vcols: int = vehicles.size() * _dirs.size()
		var vx0: float = 960.0 - float(vcols - 1) * PITCH_X * 0.5
		for vi: int in range(vehicles.size()):
			var ventry: Dictionary = vehicles[vi] as Dictionary
			_label(str(ventry.get("cn", "")), vx0 + float(vi * _dirs.size() + 1) * PITCH_X, VEHICLE_Y - 48.0, 14, Color("#c9cfdb"), 260.0)
			for k: int in range(_dirs.size()):
				var d: String = str(_dirs[k])
				var x: float = vx0 + float(vi * _dirs.size() + k) * PITCH_X
				var views: Dictionary = ventry.get("views", {}) as Dictionary
				var tex: Texture2D = load(str(views.get(d, ""))) as Texture2D
				if tex == null:
					push_error("vehicle texture missing: %s/%s" % [str(ventry.get("id", "")), d])
					_failures += 1
					continue
				var used: Rect2i = tex.get_image().get_used_rect()
				var s: float = (CELL * 1.6) / float(maxi(1, used.size.y))
				var sp: Sprite2D = Sprite2D.new()
				sp.texture = tex
				sp.centered = false
				sp.scale = Vector2(s, s)
				sp.position = Vector2(x - float(used.size.x) * s * 0.5, VEHICLE_Y + 6.0 - float(used.size.y) * s)
				add_child(sp)
				_label(str(_dir_cn.get(d, d)), x, VEHICLE_Y + 26.0, 12, Color("#7d8798"), 88.0)
				_add_slot_rect(Vector2(x, VEHICLE_Y), "%s/%s" % [str(ventry.get("id", "")), d])
				_vehicle_slots += 1


func _check_overlap() -> int:
	var n: int = _slot_rects.size()
	var bad: int = 0
	for i: int in range(n):
		var a: Rect2 = (_slot_rects[i] as Dictionary)["rect"] as Rect2
		for j: int in range(i + 1, n):
			var b: Rect2 = (_slot_rects[j] as Dictionary)["rect"] as Rect2
			if a.intersects(b):
				bad += 1
				push_error("slot overlap: %s <-> %s" % [str((_slot_rects[i] as Dictionary)["who"]), str((_slot_rects[j] as Dictionary)["who"])])
	return bad


func _draw() -> void:
	var size: Vector2 = Vector2(1920.0, 1080.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#14171e"))
	# 「空地图」：整屏 32px 格子的棋盘底（无单位、无道具），只画地面格与格线
	var cols: int = int(ceil(size.x / CELL))
	var rows: int = int(ceil(size.y / CELL))
	for gy: int in range(rows):
		for gx: int in range(cols):
			var c: Color = Color("#1b212b") if (gx + gy) % 2 == 0 else Color("#181d26")
			draw_rect(Rect2(float(gx) * CELL, float(gy) * CELL, CELL, CELL), c)
	for gx2: int in range(cols + 1):
		draw_line(Vector2(float(gx2) * CELL, 0.0), Vector2(float(gx2) * CELL, size.y), Color(1, 1, 1, 0.045), 1.0)
	for gy2: int in range(rows + 1):
		draw_line(Vector2(0.0, float(gy2) * CELL), Vector2(size.x, float(gy2) * CELL), Color(1, 1, 1, 0.045), 1.0)
	if _font == null:
		return
	for lb: Variant in _labels:
		var l: Dictionary = lb as Dictionary
		var fs: int = int(l["size"])
		var w: float = float(l.get("w", 280.0))
		draw_string(_font, Vector2(float(l["cx"]) - w * 0.5, float(l["y"])), str(l["text"]),
			HORIZONTAL_ALIGNMENT_CENTER, w, fs, l["color"] as Color)


func _out_rel() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	return OUT_REL


func _capture() -> void:
	for _i: int in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var overlaps: int = _check_overlap()
	var img: Image = get_viewport().get_texture().get_image()
	var abs_path: String = ProjectSettings.globalize_path("res://").path_join(_out_rel()).simplify_path()
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err: int = img.save_png(abs_path)
	print("SHOWCASE_SCREENSHOT=", abs_path, " err=", err, " size=", img.get_size())
	print("SHOWCASE_SLOTS pawns=", _pawn_slots, " vehicles=", _vehicle_slots, " overlaps=", overlaps, " failures=", _failures)
	if err != OK or overlaps > 0 or _failures > 0 or _pawn_slots != 75 or _vehicle_slots != 6:
		push_error("showcase 验收失败: err=%d overlaps=%d failures=%d pawns=%d vehicles=%d" % [err, overlaps, _failures, _pawn_slots, _vehicle_slots])
		get_tree().quit(1)
		return
	get_tree().quit(0)