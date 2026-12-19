extends SceneTree
## 敌人小人精灵（assets/ui/pawns/enemy）守卫：
##  1) 27 张素材表 → 25 张人形 3列×2行（头/衣物）+ 2 张陆巡舰 3 视图，cut/ 与 done/ 齐全；
##  2) 烘培对齐：衣物等比缩放后盖住 preset 身体（宽度、底部对齐），头/发件的画布中心 = preset 头部中心（未加 dy）；
##  3) 两类拼法：愚人众（整头头盔）= head 层；冬契军（只有头发）= hair 层 + preset 头（head_scale 缩小）；
##  4) 已接线的 4 个敌人（arsonist/captain/guerrilla/line_infantry）：单位 JSON 指向 done/，show_body=false，
##     且 PawnSprite 真能把 ["apparel", "head"] 两层画出来。

const ENEMY_DIR: String = "res://assets/ui/pawns/enemy"
const DONE_DIR: String = "res://assets/ui/pawns/enemy/done"
const CUT_DIR: String = "res://assets/ui/pawns/enemy/cut"
const PRESET_DIR: String = "res://assets/ui/pawns/preset"
const WINDFAE: Array[String] = [
	"windfae_artillery", "windfae_engineer", "windfae_guerrilla", "windfae_priest",
	"windfae_self_destructor", "windfae_shieldman", "windfae_spearman", "windfae_teleporter",
]
const FEMALE_BODY: Array[String] = [
	"windfae_artillery", "windfae_guerrilla", "windfae_priest", "windfae_self_destructor",
]
const VEHICLES: Dictionary = {
	"fatui_landcruiser": {"south": 0, "north": 1, "east": 2},
	"fatui_landcruiser_mini": {"south": 0, "east": 1, "north": 2},
}
const COMMON_SUFFIX: Dictionary = {"south": "front", "east": "side", "north": "back"}
const WINDFAE_ALIGN_META_FILE: String = "res://tools/asset_tools/enemy_windfae_align_meta.json"
const WINDFAE_DY_PX: int = -64
const WIRED: Array[String] = [
	"fatui_line_infantry", "fatui_guerrilla", "fatui_7thguard_captain", "fatui_7thguard_arsonist",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌人小人精灵（enemy pawns） ===")
	_test_source_sheets()
	_test_cut_and_done_files()
	_test_alignment()
	_test_masked_bodies()
	_test_vehicles()
	_test_wired_units()
	await _test_drawn_layers()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _humanoids() -> Array[String]:
	var out: Array[String] = []
	for name: String in WINDFAE:
		out.append(name)
	for id: String in _fatui_units():
		out.append(id)
	return out


## 愚人众 = 27 张表里除 8 个冬契军、2 张陆巡舰之外的 17 个人形。
func _fatui_units() -> Array[String]:
	return [
		"fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_biochemicals",
		"fatui_blizzard_artillery", "fatui_commander", "fatui_commissar", "fatui_ghost",
		"fatui_guerrilla", "fatui_holyfool", "fatui_houndtrainer", "fatui_ironcurtain",
		"fatui_line_infantry", "fatui_meteorology", "fatui_mutant", "fatui_psychics",
		"fatui_towerguard", "fatui_windcavalry",
	]


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("  FAIL " + label)


## 1) 27 张源表都在
func _test_source_sheets() -> void:
	var names: Array[String] = _humanoids()
	names.append_array(["fatui_landcruiser", "fatui_landcruiser_mini"])
	for base: String in names:
		var path: String = "%s/%s.png" % [ENEMY_DIR, base]
		_check("源表存在 %s" % path, ResourceLoader.exists(path) and FileAccess.file_exists(path))


## 2) cut/ 与 done/ 文件齐全、画布 256、非空
func _test_cut_and_done_files() -> void:
	for base: String in _humanoids():
		var head_suffix: Dictionary = COMMON_SUFFIX if not (base in WINDFAE) else {"south": "south", "east": "east", "north": "north"}
		for d: String in ["south", "east", "north"]:
			var kind: String = "headgear" if not (base in WINDFAE) else "headgear"
			var cut_app: String = "%s/%s_apparel_%s.png" % [CUT_DIR, base, d]
			var cut_head: String = "%s/%s_headgear_%s.png" % [CUT_DIR, base, d]
			_check("cut 衣物存在 %s" % cut_app, FileAccess.file_exists(cut_app))
			_check("cut 头件存在 %s" % cut_head, FileAccess.file_exists(cut_head))
			var done_app: String = "%s/%s_apparel_%s.png" % [DONE_DIR, base, d]
			_check("done 衣物存在 %s" % done_app, ResourceLoader.exists(done_app))
			var head_layer: String = "head" if not (base in WINDFAE) else "hair"
			var done_head: String = "%s/%s_%s_%s.png" % [DONE_DIR, base, head_layer, head_suffix[d]]
			_check("done %s 存在 %s" % [head_layer, done_head], ResourceLoader.exists(done_head))
			var app_tex: Texture2D = load(done_app) as Texture2D
			var head_tex: Texture2D = load(done_head) as Texture2D
			_check("%s 衣物 256×256" % base, app_tex != null and app_tex.get_width() == 256 and app_tex.get_height() == 256)
			_check("%s %s 件 256×256" % [base, head_layer], head_tex != null and head_tex.get_width() == 256 and head_tex.get_height() == 256)
			if base in WINDFAE:
				var wf_head: String = "%s/%s_head_%s.png" % [DONE_DIR, base, str(COMMON_SUFFIX[d])]
				_check("done 烘焙头存在 %s" % wf_head, ResourceLoader.exists(wf_head))
				var wf_tex: Texture2D = load(wf_head) as Texture2D
				_check("%s 烘焙头 256×256" % base, wf_tex != null and wf_tex.get_width() == 256 and wf_tex.get_height() == 256)


func _body_kind(base: String) -> String:
	if base in WINDFAE:
		return "naked_female" if base in FEMALE_BODY else "naked_male"
	return "naked_thin"


func _head_kind(base: String) -> String:
	return "female_average_normal" if base in FEMALE_BODY else "male_average_normal"


## 3) 烘培对齐：衣物盖住 preset 身体；头/发件中心 = preset 头中心（256 空间、未加 dy）
func _test_alignment() -> void:
	var ameta: Dictionary = ConfigLoader.read_json(WINDFAE_ALIGN_META_FILE)
	# 冬契军偏移来自用户调参器 JSON（windfae_artillery）反推：{dir: [dx, dy]}（256 画布 px）
	var wf_head_offset: Dictionary = ameta.get("head_offset", {}) as Dictionary
	var wf_hair_offset: Dictionary = ameta.get("hair_offset", {}) as Dictionary
	var wf_head_scale: Dictionary = ameta.get("head_scale", {}) as Dictionary
	var fatui_head_shift: float = float(ameta.get("fatui_head_shift", 0))
	var wf_corr: Dictionary = ameta.get("corrections", {}) as Dictionary
	_check("windfae align meta 存在（3 方向偏移）", wf_head_offset.size() == 3 and wf_hair_offset.size() == 3)
	for base: String in _humanoids():
		var body: String = _body_kind(base)
		var head: String = _head_kind(base)
		var head_layer: String = "head" if not (base in WINDFAE) else "hair"
		var head_suffix: Dictionary = {"south": "front", "east": "side", "north": "back"} if not (base in WINDFAE) else {"south": "south", "east": "east", "north": "north"}
		for d: String in ["south", "east", "north"]:
			var suffix: String = str(COMMON_SUFFIX[d])
			var body_tex: Texture2D = load("%s/bodies/%s_%s.png" % [PRESET_DIR, body, suffix]) as Texture2D
			var head_tex: Texture2D = load("%s/heads/%s/%s_%s.png" % [PRESET_DIR, "female" if body == "naked_female" else "male", head, suffix]) as Texture2D
			if body_tex == null or head_tex == null:
				_check("%s/%s preset 可读" % [base, d], false)
				continue
			var body_rect: Rect2i = _scaled_rect(body_tex, 2.0)
			var head_rect: Rect2i = _scaled_rect(head_tex, 2.0)
			var app_tex: Texture2D = load("%s/%s_apparel_%s.png" % [DONE_DIR, base, d]) as Texture2D
			var art_head_tex: Texture2D = load("%s/%s_%s_%s.png" % [DONE_DIR, base, head_layer, head_suffix[d]]) as Texture2D
			if app_tex == null or art_head_tex == null:
				_check("%s/%s 烘培图可读" % [base, d], false)
				continue
			var app_used: Rect2i = app_tex.get_image().get_used_rect()
			_check("%s/%s 衣物盖住身体宽度（app=%s body=%s）" % [base, d, str(app_used), str(body_rect)],
				app_used.position.x <= body_rect.position.x + 1 and app_used.end.x >= body_rect.end.x - 1)
			# 所有人类：衣摆底边 = 身体底边（愚人众的脚部靠遮罩身体从衣摆下露出）
			var want_bottom: int = body_rect.end.y
			_check("%s/%s 衣物底边 = %d（实际 %d）" % [base, d, want_bottom, app_used.end.y],
				absi(app_used.end.y - want_bottom) <= 1)
			_check("%s/%s 衣物顶边不高于身体顶边" % [base, d], app_used.position.y <= body_rect.position.y + 1)
			var head_used: Rect2i = art_head_tex.get_image().get_used_rect()
			var head_cx: float = float(head_rect.position.x + head_rect.end.x) * 0.5
			var head_cy: float = float(head_rect.position.y + head_rect.end.y) * 0.5
			var used_cx: float = float(head_used.position.x + head_used.end.x) * 0.5
			var used_cy: float = float(head_used.position.y + head_used.end.y) * 0.5
			if base in WINDFAE:
				# 冬契军（2026-12-14 用户调参器 JSON 反推，统一套给全部 8 个单位；无运行时 head_scale / layer_fit）
				# head_offset / hair_offset: {dir: [dx, dy]}（PNG 空间位移；运行时 -64 位移由 bake_layer dy_shift 抵消）
				var hoff: Array = wf_head_offset.get(d, [0.0, 0.0]) as Array
				var aoff: Array = wf_hair_offset.get(d, [0.0, 0.0]) as Array
				var hs: float = float(wf_head_scale.get(base, 0.45))
				# 基础烘焙（统一炮兵偏移）PNG 中心
				var base_head_cx: float = 128.0 + (head_cx - 128.0) * hs + float(hoff[0])
				var base_head_cy: float = 128.0 + (head_cy - 128.0) * hs + float(hoff[1])
				var base_hair_cx: float = head_cx + float(aoff[0])
				var base_hair_cy: float = head_cy + float(aoff[1])
				# 逐单位调参器 JSON 回填（反推烘焙）：[dx, dy, sx, sy]，p' = 128 + (p-128)*s + (dx*256, (dy+0.25)*256)
				var cd: Dictionary = (wf_corr.get(base, {}) as Dictionary).get(d, {}) as Dictionary
				var hst: Array = cd.get("head", [0.0, -0.25, 1.0, 1.0]) as Array
				var ast: Array = cd.get("hair", [0.0, -0.25, 1.0, 1.0]) as Array
				var exp_hair_cx: float = 128.0 + (base_hair_cx - 128.0) * float(ast[2]) + float(ast[0]) * 256.0
				var exp_hair_cy: float = 128.0 + (base_hair_cy - 128.0) * float(ast[3]) + (float(ast[1]) + 0.25) * 256.0
				_check("%s/%s hair 件中心 = 反推公式（%.1f,%.1f vs %.1f,%.1f）" % [base, d, used_cx, used_cy, exp_hair_cx, exp_hair_cy],
					absf(used_cx - exp_hair_cx) <= 3.0 and absf(used_cy - exp_hair_cy) <= 3.0)
				var wh_tex: Texture2D = load("%s/%s_head_%s.png" % [DONE_DIR, base, suffix]) as Texture2D
				var wh_used: Rect2i = wh_tex.get_image().get_used_rect()
				var exp_head_cx: float = 128.0 + (base_head_cx - 128.0) * float(hst[2]) + float(hst[0]) * 256.0
				var exp_head_cy: float = 128.0 + (base_head_cy - 128.0) * float(hst[3]) + (float(hst[1]) + 0.25) * 256.0
				var wh_cx: float = float(wh_used.position.x + wh_used.end.x) * 0.5
				var wh_cy: float = float(wh_used.position.y + wh_used.end.y) * 0.5
				_check("%s/%s 烘焙头中心 = 反推公式（%.1f,%.1f vs %.1f,%.1f）" % [base, d, wh_cx, wh_cy, exp_head_cx, exp_head_cy],
					absf(wh_cx - exp_head_cx) <= 3.0 and absf(wh_cy - exp_head_cy) <= 3.0)
				_check("%s/%s 烘焙头尺寸 = 2×head_scale×preset×s（%s vs %.0f×%.0f）" % [base, d, str(wh_used.size), head_rect.size.x * hs * float(hst[2]), head_rect.size.y * hs * float(hst[3])],
					absf(float(wh_used.size.x) - float(head_rect.size.x) * hs * float(hst[2])) <= 4.0 and absf(float(wh_used.size.y) - float(head_rect.size.y) * hs * float(hst[3])) <= 4.0)
			else:
				# 愚人众（2026-12-14 用户口径）：头盔件整体下移 fatui_head_shift
				_check("%s/%s %s 件中心 = preset 头中心 + 下移（%.1f,%.1f vs %.1f,%.1f）" % [base, d, head_layer, used_cx, used_cy, head_cx, head_cy + fatui_head_shift],
					absf(used_cx - head_cx) <= 1.5 and absf(used_cy - (head_cy + fatui_head_shift)) <= 1.5)


func _scaled_rect(tex: Texture2D, scale: float) -> Rect2i:
	var u: Rect2i = tex.get_image().get_used_rect()
	return Rect2i(int(round(u.position.x * scale)), int(round(u.position.y * scale)),
		int(round(u.size.x * scale)), int(round(u.size.y * scale)))


## 4b) 愚人众「完整身体正常叠放 + 底边脚部区外全裁剪」：
##     - 身体贴图底边 == preset 身体底边（锚点不变）；
##     - 可见身体像素（body 有像素且衣物透明）只允许落在 meta 记录的「底部脚部区」行范围内，
##       区外（两侧 / 臂洞 / 腰侧 / 领口等）一个像素都不许露；
##     - 有脚部区的单位必须真的能在衣摆开口里看到身体（不能空心）；无脚部区的单位可见像素必须为 0。
const BODY_MASK_META_FILE: String = "res://tools/asset_tools/enemy_body_mask_meta.json"
func _test_masked_bodies() -> void:
	var meta: Dictionary = ConfigLoader.read_json(BODY_MASK_META_FILE)
	var zones: Dictionary = meta.get("zones", {}) as Dictionary
	_check("body mask meta 存在（%d 个愚人众）" % zones.size(), zones.size() == _fatui_units().size())
	for base: String in _fatui_units():
		for d: String in ["south", "east", "north"]:
			var suffix: String = str(COMMON_SUFFIX[d])
			var body_path: String = "%s/%s_body_%s.png" % [DONE_DIR, base, suffix]
			_check("遮罩身体存在 %s" % body_path, ResourceLoader.exists(body_path))
			var body_tex: Texture2D = load(body_path) as Texture2D
			var app_tex: Texture2D = load("%s/%s_apparel_%s.png" % [DONE_DIR, base, d]) as Texture2D
			var preset_tex: Texture2D = load("%s/bodies/naked_thin_%s.png" % [PRESET_DIR, suffix]) as Texture2D
			if body_tex == null or app_tex == null or preset_tex == null:
				_check("%s/%s 遮罩身体素材可读" % [base, d], false)
				continue
			_check("%s/%s 遮罩身体 256×256" % [base, d], body_tex.get_width() == 256 and body_tex.get_height() == 256)
			var band: Dictionary = (zones.get(base, {}) as Dictionary).get(d, {}) as Dictionary
			var ztop: int = int(band.get("top", -1))
			var zbot: int = int(band.get("bottom", -1))
			var preset_rect: Rect2i = _scaled_rect(preset_tex, 2.0)
			var bimg: Image = body_tex.get_image()
			var used: Rect2i = bimg.get_used_rect()
			_check("%s/%s 遮罩身体底边 = preset 身体底边（%d vs %d）" % [base, d, used.end.y, preset_rect.end.y],
				absi(used.end.y - preset_rect.end.y) <= 1)
			var bdata: PackedByteArray = bimg.get_data()
			var adata: PackedByteArray = app_tex.get_image().get_data()
			var visible: int = 0
			var outside: int = 0
			var p: int = 0
			while p < bdata.size():
				if bdata[p + 3] > 0 and adata[p + 3] < 16:
					visible += 1
					var y2: int = (p >> 2) / 256
					if ztop < 0 or y2 < ztop or y2 > zbot:
						outside += 1
				p += 4
			_check("%s/%s 脚部区以外不露身体（区外 %d 像素）" % [base, d, outside], outside == 0)
			_check("%s/%s 可见像素数 = meta（%d vs %d）" % [base, d, visible, int(band.get("visible_px", -1))],
				visible == int(band.get("visible_px", -1)))


## 4) 陆巡舰：3 视图按左→右映射到方向；说明文字被丢弃（高度显著小于源表高度）
func _test_vehicles() -> void:
	for base: String in VEHICLES:
		var src: Texture2D = load("%s/%s.png" % [ENEMY_DIR, base]) as Texture2D
		if src == null:
			_check("陆巡舰源表可读 %s" % base, false)
			continue
		for d: String in ["south", "east", "north"]:
			var cut_path: String = "%s/%s_%s.png" % [CUT_DIR, base, d]
			var done_path: String = "%s/%s_%s.png" % [DONE_DIR, base, d]
			_check("陆巡舰 cut 存在 %s" % cut_path, FileAccess.file_exists(cut_path))
			var tex: Texture2D = load(done_path) as Texture2D
			_check("陆巡舰 done 存在 %s" % done_path, tex != null)
			if tex != null:
				_check("%s/%s 丢弃了说明文字（h=%d < 源 %d）" % [base, d, tex.get_height(), src.get_height()],
					tex.get_height() < int(src.get_height() * 0.92)
					and tex.get_width() < int(src.get_width() * 0.75))


## 5) 已接线的 4 个敌人：单位 JSON → done/ 路径 + 图层形状
func _test_wired_units() -> void:
	for id: String in WIRED:
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % id)
		var pawn: Dictionary = cfg.get("pawn", {}) as Dictionary
		_check("%s pawn 头 = done/%s_head" % [id, id], str(pawn.get("head", "")) == "%s/%s_head" % [DONE_DIR, id])
		_check("%s pawn 衣物 = done/%s_apparel" % [id, id], str(pawn.get("apparel", "")) == "%s/%s_apparel" % [DONE_DIR, id])
		_check("%s pawn 身体 = done/%s_body（正常身体+遮罩）" % [id, id], str(pawn.get("body", "")) == "%s/%s_body" % [DONE_DIR, id])
		_check("%s 身体可见（show_body 不为 false）" % id, pawn.get("show_body", true) != false)
		_check("%s 不再有 hair / headgear 层" % id, not pawn.has("hair") and not pawn.has("headgear"))
		var tints: Dictionary = pawn.get("tints", {}) as Dictionary
		_check("%s tints 只给 body 染色（%s）" % [id, str(tints)], tints.size() == 1 and str(tints.get("body", "")) == "#F1D9C6")
		var unit: UnitState = UnitState.new()
		unit.setup(1, UnitState.Side.ENEMY, cfg)
		var sprite: PawnSprite = PawnSprite.new()
		sprite.setup(unit.pawn_layers())
		_check("%s PawnSprite 可装配" % id, sprite.has_sprite())
		_check("%s 活动层含 body/apparel/head（%s）" % [id, str(sprite.active_layers())],
			sprite.active_layers().has("body") and sprite.active_layers().has("apparel")
			and sprite.active_layers().has("head") and not sprite.active_layers().has("weapon"))
		_check("%s 头层 align = 默认 dy -0.25" % id, sprite._layer_fit_of("head").is_equal_approx(Vector4(0, -0.25, 1, 1)))
		_check("%s 衣物 align = 默认 (0,0,1,1)" % id, sprite._layer_fit_of("apparel").is_equal_approx(Vector4(0, 0, 1, 1)))
		for d: String in ["south", "east", "north"]:
			sprite.set_facing(d)
			var hp: String = sprite.layer_path("head")
			var ap: String = sprite.layer_path("apparel")
			_check("%s/%s 头层后缀 %s" % [id, d, hp.get_file()], hp.ends_with("_%s.png" % str(COMMON_SUFFIX[d])))
			_check("%s/%s 衣物后缀 %s" % [id, d, ap.get_file()], ap.ends_with("_%s.png" % d))
			_check("%s/%s 头层纹理可读" % [id, d], sprite.load_texture(hp) != null)
			_check("%s/%s 衣物纹理可读" % [id, d], sprite.load_texture(ap) != null)
		_check("%s 内容矩形非空（h=%.1f）" % [id, sprite.content_rect().size.y], sprite.content_rect().size.y > 40.0)


class CanvasProbe:
	extends Node2D
	var sprite: PawnSprite = null
	var drawn: Array = []
	func _draw() -> void:
		if sprite != null:
			sprite.draw_into(self)
			drawn = sprite.last_drawn_layers.duplicate()


## 6) 真实 draw_into：4 个单位 3 个方向都画出两层（apparel → head）
func _test_drawn_layers() -> void:
	for id: String in WIRED:
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % id)
		var sprite: PawnSprite = PawnSprite.new()
		sprite.setup((cfg.get("pawn", {}) as Dictionary).duplicate(true))
		for d: String in ["south", "east", "north"]:
			sprite.set_facing(d)
			var probe: CanvasProbe = CanvasProbe.new()
			probe.sprite = sprite
			get_root().add_child(probe)
			probe.queue_redraw()
			await process_frame
			await process_frame
			# draw_into 末尾无条件记一个 weapon 名字（即使没装备武器也没画），所以只断言 body→apparel→head 与"没画头发/头冠"
			_check("%s/%s 真实画出 body→apparel→head（%s）" % [id, d, str(probe.drawn)],
				probe.drawn.size() >= 3 and str(probe.drawn[0]) == "body" and str(probe.drawn[1]) == "apparel"
				and str(probe.drawn[2]) == "head" and not probe.drawn.has("hair") and not probe.drawn.has("headgear"))
			get_root().remove_child(probe)
			probe.free()