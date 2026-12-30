extends SceneTree
## 头像自动裁切守卫（2026-12-27 用户报障：部分敌人/NPC/角色头像裁歪、切头；图鉴/行动轴/一切应用）。
## 数据面：game/data/ui/avatar_heads.json（由 game/tools/avatar_head_crop.py 生成，含检测方法与归一化头部框）。
## 断言：
##   ① 元数据完整：23 avatar_pic + 25 avatar_circle，源立绘存在，检测方法在白名单；
##      （vol4 补：3 名新民兵 Jeremia/Semion/Yevgeniya + 假人/靶子头像键 Alyosha / Alyosha-strike）
##   ② avatar_pic 头部构图：水平居中（cx 0.44–0.56）、顶部 4–14%、底部 48–62%、宽 ≤0.62，
##      且完整落在行动轴顶部 62% 头部裁切（TurnOrderBar.HEAD_CROP_HEIGHT_RATIO）内；
##   ③ avatar_circle：文件尺寸符合契约、四角透明/中心不透明、头部落在圆内安全区。

const META_PATH: String = "res://data/ui/avatar_heads.json"
const PIC_DIR: String = "res://assets/ui/avatar/avatar_pic/"
const CIRCLE_DIR: String = "res://assets/ui/avatar/avatar_circle/"
const REQUIRED_PIC_KEYS: Array[String] = [
	"Alyosha", "Alyosha-strike", "Anisya", "Jeremia", "Layla-shield", "Linnea-support", "Maxim",
	"Nicole-shield", "Prasatige-shield", "Sandrone-strike", "Semion", "Vesna-strike", "Vesna_Alter",
	"Visage-strike", "Vodyanitsa-support", "Yevgeniya",
	"fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_blizzard_artillery",
	"fatui_ghost", "fatui_guerrilla", "fatui_line_infantry", "fatui_mutant", "fatui_towerguard",
]
const REQUIRED_CIRCLE_KEYS: Array[String] = [
	"Alyosha", "Alyosha-strike", "Anisya", "Jeremia", "Maxim", "Prasatige", "Semion", "Visage", "Yevgeniya",
	"Layla-shield", "Linnea-support", "Nicole-shield", "Prasatige-shield",
	"Sandrone-strike", "Vesna-strike", "Vesna_Alter", "Visage-strike", "Vodyanitsa-support",
	"fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_blizzard_artillery",
	"fatui_ghost", "fatui_guerrilla", "fatui_line_infantry", "fatui_mutant", "fatui_towerguard",
]
const ALLOWED_METHODS: Array[String] = ["yolo_head", "yunet_face_expand", "yolo_head_low_conf", "anime_cascade_expand", "alpha_silhouette", "manual_override_reviewed"]
const ACTION_AXIS_CROP_RATIO: float = 0.62

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 头像自动裁切（头部检测构图 / 行动轴 62% 安全区 / 圆形头像）===")
	var meta: Dictionary = {}
	if FileAccess.file_exists(META_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if parsed is Dictionary:
			meta = parsed as Dictionary
	_check("元数据存在、schema_version=1、64 个输出（31 pic + 33 circle；含第五章 7 个新敌人头像与 BOSS 薇斯纳 Alter）",
		meta.get("schema_version", 0) == 1 and (meta.get("outputs", {}) as Dictionary).size() == 64
		and outputs_has_pic(meta, "fatui_commander") and outputs_has_pic(meta, "fatui_psychics")
		and outputs_has_pic(meta, "fatui_husky") and outputs_has_pic(meta, "Vesna_Alter"))
	var outputs: Dictionary = meta.get("outputs", {}) as Dictionary
	var missing_keys: Array[String] = []
	for key: String in REQUIRED_PIC_KEYS:
		if not outputs.has("avatar_pic/%s.png" % key):
			missing_keys.append("pic:" + key)
	for key: String in REQUIRED_CIRCLE_KEYS:
		if not outputs.has("avatar_circle/%s.png" % key):
			missing_keys.append("circle:" + key)
	_check("23 个 avatar_pic 与 25 个 avatar_circle 输出均有元数据（缺 %s）" % str(missing_keys), missing_keys.is_empty())

	var bad_pic: Array[String] = []
	var bad_size_pic: Array[String] = []
	var bad_missing_src: Array[String] = []
	for key: String in REQUIRED_PIC_KEYS:
		var entry: Dictionary = outputs.get("avatar_pic/%s.png" % key, {}) as Dictionary
		var path: String = PIC_DIR + key + ".png"
		if not FileAccess.file_exists(path) or not ResourceLoader.exists(path):
			bad_pic.append(key + ":missing")
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			bad_pic.append(key + ":load")
			continue
		var want: Array = entry.get("size", [0, 0]) as Array
		if tex.get_width() != int(want[0]) or tex.get_height() != int(want[1]):
			bad_size_pic.append("%s:%dx%d!=%s" % [key, tex.get_width(), tex.get_height(), str(want)])
		var src: String = str(entry.get("source", ""))
		if not src.begins_with("res://") or not ResourceLoader.exists(src):
			bad_missing_src.append(key + ":" + src)
	_check("23 个 avatar_pic 文件存在且尺寸与元数据一致（异常 %s）" % str(bad_size_pic), bad_pic.is_empty() and bad_size_pic.is_empty())
	_check("avatar_pic 源立绘全部存在（异常 %s）" % str(bad_missing_src), bad_missing_src.is_empty())

	var bad_cx: Array[String] = []
	var bad_vert: Array[String] = []
	var bad_axis: Array[String] = []
	var bad_method: Array[String] = []
	for key: String in REQUIRED_PIC_KEYS:
		var entry: Dictionary = outputs.get("avatar_pic/%s.png" % key, {}) as Dictionary
		var oh: Dictionary = entry.get("output_head", {}) as Dictionary
		var cx: float = float(oh.get("cx", -1.0))
		var top: float = float(oh.get("y", -1.0))
		var bottom: float = float(oh.get("y", -1.0)) + float(oh.get("h", 0.0))
		var hw: float = float(oh.get("w", 1.0))
		if not (cx >= 0.44 and cx <= 0.56 and hw <= 0.62):
			bad_cx.append("%s:cx=%.2f,w=%.2f" % [key, cx, hw])
		if not (top >= 0.04 and top <= 0.14 and bottom >= 0.48 and bottom <= 0.62):
			bad_vert.append("%s:top=%.2f,bottom=%.2f" % [key, top, bottom])
		if bottom > ACTION_AXIS_CROP_RATIO + 0.0001:
			bad_axis.append("%s:bottom=%.3f" % [key, bottom])
		var method: String = str(entry.get("method", ""))
		if not ALLOWED_METHODS.has(method):
			bad_method.append("%s:%s" % [key, method])
	_check("avatar_pic 头部水平居中（cx 0.44–0.56、宽 ≤0.62；异常 %s）" % str(bad_cx), bad_cx.is_empty())
	_check("avatar_pic 头部纵向构图统一（顶 4–14%%、底 48–62%%；异常 %s）" % str(bad_vert), bad_vert.is_empty())
	_check("avatar_pic 头部完整落在行动轴顶部 62%% 裁切内（异常 %s）" % str(bad_axis), bad_axis.is_empty())
	_check("全部使用白名单检测方法（异常 %s）" % str(bad_method), bad_method.is_empty())

	# 人工复核覆盖（MANUAL_OVERRIDES）：只允许作为最后手段，必须带 reviewed=true 与非空复核备注
	var override_bad: Array[String] = []
	var override_keys: Array[String] = []
	for name: String in outputs.keys():
		var entry: Dictionary = outputs[name] as Dictionary
		if str(entry.get("method", "")) != "manual_override_reviewed":
			continue
		override_keys.append(name)
		if entry.get("reviewed", false) != true or str(entry.get("note", "")).strip_edges().is_empty():
			override_bad.append(name)
	_check("人工复核覆盖均带 reviewed/note（%s；异常 %s）" % [str(override_keys), str(override_bad)],
		override_bad.is_empty() and override_keys.has("avatar_pic/fatui_mutant.png") and override_keys.has("avatar_circle/fatui_mutant.png"))

	var bad_circle: Array[String] = []
	var bad_circle_alpha: Array[String] = []
	var bad_circle_head: Array[String] = []
	for key: String in REQUIRED_CIRCLE_KEYS:
		var path: String = CIRCLE_DIR + key + ".png"
		if not FileAccess.file_exists(path) or not ResourceLoader.exists(path):
			bad_circle.append(key + ":missing")
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			bad_circle.append(key + ":load")
			continue
		var img: Image = tex.get_image()
		if img == null:
			bad_circle.append(key + ":no_image")
			continue
		var w: int = img.get_width()
		var h: int = img.get_height()
		if w != h or (w != 256 and w != 512):
			bad_circle.append("%s:%dx%d" % [key, w, h])
			continue
		if img.get_pixel(0, 0).a >= 0.05 or img.get_pixel(w - 1, h - 1).a >= 0.05 \
				or img.get_pixel(w / 2, h / 2).a <= 0.5:
			bad_circle_alpha.append(key)
		var entry: Dictionary = outputs.get("avatar_circle/%s.png" % key, {}) as Dictionary
		var oh: Dictionary = entry.get("output_head", {}) as Dictionary
		var cx: float = float(oh.get("cx", -1.0))
		var top: float = float(oh.get("y", -1.0))
		var bottom: float = float(oh.get("y", -1.0)) + float(oh.get("h", 0.0))
		if not (cx >= 0.44 and cx <= 0.56 and top >= 0.06 and bottom <= 0.92):
			bad_circle_head.append("%s:cx=%.2f,top=%.2f,bottom=%.2f" % [key, cx, top, bottom])
	_check("25 个 avatar_circle 文件存在且为 256/512 正方形（异常 %s）" % str(bad_circle), bad_circle.is_empty())
	_check("avatar_circle 四角透明、中心不透明（异常 %s）" % str(bad_circle_alpha), bad_circle_alpha.is_empty())
	_check("avatar_circle 头部落在圆内安全区（cx 0.44–0.56、0.06≤top、bottom≤0.92；异常 %s）" % str(bad_circle_head), bad_circle_head.is_empty())

	# 行动轴头部裁切常量与裁切元数据一致
	var TurnOrderBarClass = load("res://scripts/ui/battle/turn_order_bar.gd")
	var ratio: float = 0.0
	if TurnOrderBarClass != null:
		ratio = float(TurnOrderBarClass.HEAD_CROP_HEIGHT_RATIO)
	_check("行动轴裁剪比与裁切安全区一致（TurnOrderBar=%.2f / meta=%.2f）" % [ratio, float(meta.get("composition", {}).get("action_axis_crop_ratio", 0.0))],
		absf(ratio - ACTION_AXIS_CROP_RATIO) < 0.001 \
		and absf(float(meta.get("composition", {}).get("action_axis_crop_ratio", 0.0)) - ACTION_AXIS_CROP_RATIO) < 0.001)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func outputs_has_pic(meta: Dictionary, key: String) -> bool:
	return (meta.get("outputs", {}) as Dictionary).has("avatar_pic/%s.png" % key)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
