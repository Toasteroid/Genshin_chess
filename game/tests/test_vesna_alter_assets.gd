extends SceneTree
## 守卫（用户 2026-12-30）：薇斯纳 Alter（BOSS）专属素材接入：
##   · 新头像键 Vesna_Alter：avatar_pic（Boss 头像 + 行动轴）+ avatar_circle（图鉴/剧情气泡）+ enemy 立绘
##   · 剧情气泡说话人「薇斯纳·丝翠维莎」→ Vesna_Alter；玩家薇斯纳（vesna）仍 Vesna-strike 不变
##   · 小人黑金皮肤：Vesna_alter 的 pawn.apparel/hair 指向 vesna_alter_* 新贴图；玩家薇斯纳仍用原贴图
##   · 图鉴（enemies）与第五章决战波次条目里的 Vesna_alter 头像键同步为 Vesna_Alter
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")
const StoryViewClass = preload("res://scripts/ui/battle/story_view.gd")
const AVATAR_DIR: String = "res://assets/ui/avatar/"
const PAWN_DIR: String = "res://assets/ui/pawns/"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 薇斯纳 Alter 专属素材（头像 / 立绘 / 小人黑金皮肤 / 说话人映射）===")
	var boss: Dictionary = _unit("Vesna_alter")
	var player: Dictionary = _unit("vesna")
	_check("Vesna_alter.avatar = Vesna_Alter（玩家 vesna.avatar 仍 = Vesna-strike）",
		str(boss.get("avatar", "")) == "Vesna_Alter" and str(player.get("avatar", "")) == "Vesna-strike")
	_check("Vesna_Alter 头像键三件套存在：avatar_pic + avatar_circle + enemy 立绘（ResourceLoader 可加载）",
		ResourceLoader.exists(AVATAR_DIR + "avatar_pic/Vesna_Alter.png")
		and ResourceLoader.exists(AVATAR_DIR + "avatar_circle/Vesna_Alter.png")
		and ResourceLoader.exists(AVATAR_DIR + "full_pic_in_scenerio/enemy/Vesna_Alter.png"))
	# 2026-12-31 用户审核通过「黑金·第七近卫军的誓约」透明徽章背景（job imybda23w3a4632）：
	# 图鉴立绘整张替换为「原立绘 + 透明黑金徽章」合成版；原图另存备份；头像/Head 不动。
	var alter_art_path: String = AVATAR_DIR + "full_pic_in_scenerio/enemy/Vesna_Alter.png"
	var alter_art_texture: Texture2D = load(alter_art_path) as Texture2D
	var alter_art_image: Image = alter_art_texture.get_image() if alter_art_texture != null else null
	var alter_art_sha: String = FileAccess.get_sha256(alter_art_path)
	var alter_art_corners_transparent: bool = alter_art_image != null \
		and alter_art_image.get_pixel(0, 0).a < 0.02 and alter_art_image.get_pixel(1791, 0).a < 0.02 \
		and alter_art_image.get_pixel(0, 2399).a < 0.02 and alter_art_image.get_pixel(1791, 2399).a < 0.02
	_check("Vesna_Alter 图鉴立绘 = 已审核「黑金誓约」透明徽章合成版（1792×2400，四角透明；原立绘已备份）",
		alter_art_image != null and alter_art_image.get_size() == Vector2i(1792, 2400)
		and alter_art_corners_transparent
		and alter_art_sha == "2a5d2e11156371a6d864cfc3a74d6ead0c1003f33015a92e38bed359e16f82ce")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/avatar_heads.json")) as Dictionary
	var outputs: Dictionary = meta.get("outputs", {}) as Dictionary
	_check("avatar_heads.json 有 Vesna_Alter 的 pic/circle 条目（裁头来自头肩像 enemy/Vesna_Alter_head.png）",
		outputs.has("avatar_pic/Vesna_Alter.png") and outputs.has("avatar_circle/Vesna_Alter.png")
		and str((outputs.get("avatar_pic/Vesna_Alter.png", {}) as Dictionary).get("source", "")).ends_with("enemy/Vesna_Alter_head.png"))
	# 小人黑金皮肤
	var boss_pawn: Dictionary = boss.get("pawn", {}) as Dictionary
	var player_pawn: Dictionary = player.get("pawn", {}) as Dictionary
	_check("Vesna_alter 小人指向黑金新贴图（apparel=vesna_alter_Female / hair=vesna_alter）",
		str(boss_pawn.get("apparel", "")) == PAWN_DIR + "game_char_body/vesna_alter_Female"
		and str(boss_pawn.get("hair", "")) == PAWN_DIR + "game_char_hair/vesna_alter")
	_check("玩家薇斯纳小人未受影响（apparel=vesna_Female / hair=vesna）",
		str(player_pawn.get("apparel", "")) == PAWN_DIR + "game_char_body/vesna_Female"
		and str(player_pawn.get("hair", "")) == PAWN_DIR + "game_char_hair/vesna")
	var missing_layers: Array[String] = []
	for dir: String in ["south", "east", "north"]:
		for path: String in [
			PAWN_DIR + "game_char_body/vesna_alter_Female_%s.png" % dir,
			PAWN_DIR + "game_char_hair/vesna_alter_%s.png" % dir,
		]:
			if not ResourceLoader.exists(path):
				missing_layers.append(path)
	_check("黑金小人 6 张图层贴图（衣物/头发 × 3 方向）全部存在可加载（缺 %s）" % str(missing_layers),
		missing_layers.is_empty())
	_check("玩家薇斯纳的原小人贴图仍在（未被覆盖删除）",
		ResourceLoader.exists(PAWN_DIR + "game_char_body/vesna_Female_south.png")
		and ResourceLoader.exists(PAWN_DIR + "game_char_hair/vesna_south.png"))
	# 「回正」守卫（用户 2026-12-30：图鉴模型里小人歪了一点）：黑金每层都要与原图层轮廓对齐 —— 
	# 质心偏差 ≤ 2px、bbox 中心偏差 ≤ 3px、二值轮廓 IoU ≥ 0.90（按原图层逐层配准）
	var misaligned: Array[String] = []
	for dir: String in ["south", "east", "north"]:
		for pair: Array in [
			[PAWN_DIR + "game_char_body/vesna_alter_Female_%s.png" % dir, PAWN_DIR + "game_char_body/vesna_Female_%s.png" % dir],
			[PAWN_DIR + "game_char_hair/vesna_alter_%s.png" % dir, PAWN_DIR + "game_char_hair/vesna_%s.png" % dir],
		]:
			var report: String = _align_report(str(pair[0]), str(pair[1]))
			if not report.is_empty():
				misaligned.append(report)
	_check("黑金 6 层与原图层轮廓对齐（质心≤2px / bbox 中心≤3px / IoU≥0.90；异常 %s）" % str(misaligned),
		misaligned.is_empty())
	# 说话人映射
	var speaker_art: Dictionary = StoryViewClass.SPEAKER_ART as Dictionary
	_check("剧情气泡：「薇斯纳·丝翠维莎」→ Vesna_Alter；「薇斯纳」→ Vesna-strike（旧数据不动）",
		str(speaker_art.get("薇斯纳·丝翠维莎", "")) == "Vesna_Alter"
		and str(speaker_art.get("薇斯纳", "")) == "Vesna-strike")
	_check("Vesna_Alter 圆头像存在（剧情气泡/图鉴用）",
		ResourceLoader.exists(AVATAR_DIR + "avatar_circle/Vesna_Alter.png"))
	# 图鉴 / 波次条目
	var enemies: Array = (CodexCatalogClass.load_tabs() as Dictionary).get("enemies", []) as Array
	var boss_summary: Dictionary = {}
	for raw: Variant in enemies:
		if str((raw as Dictionary).get("id", "")) == "Vesna_alter":
			boss_summary = raw as Dictionary
	_check("图鉴 enemies 里 Vesna_alter 条目头像键 = Vesna_Alter", str(boss_summary.get("avatar", "")) == "Vesna_Alter" and not boss_summary.is_empty())
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/winter_palace_01.json")) as Dictionary
	var last_wave: Dictionary = (level.get("waves", []) as Array)[5] as Dictionary
	var wave_avatar: String = ""
	for raw_u: Variant in (last_wave.get("units", []) as Array):
		if str((raw_u as Dictionary).get("config", "")) == "Vesna_alter":
			wave_avatar = str((raw_u as Dictionary).get("avatar", ""))
	_check("第五章第 6 波（决战）Vesna_alter 条目头像键 = Vesna_Alter（实际 %s）" % wave_avatar, wave_avatar == "Vesna_Alter")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 比较新层与原始层的 alpha 轮廓：返回空串 = 对齐合格，否则返回原因。
func _align_report(new_path: String, orig_path: String) -> String:
	var new_tex: Texture2D = load(new_path) as Texture2D
	var orig_tex: Texture2D = load(orig_path) as Texture2D
	if new_tex == null or orig_tex == null:
		return new_path.get_file() + ":无法加载"
	var a: Image = new_tex.get_image()
	var b: Image = orig_tex.get_image()
	if a == null or b == null:
		return new_path.get_file() + ":无图像"
	if a.get_size() != Vector2i(256, 256) or b.get_size() != Vector2i(256, 256):
		return new_path.get_file() + ":尺寸非256（%s / %s）" % [str(a.get_size()), str(b.get_size())]
	var inter: int = 0
	var union: int = 0
	var ax: float = 0.0
	var ay: float = 0.0
	var an: float = 0.0
	var bx: float = 0.0
	var by: float = 0.0
	var bn: float = 0.0
	var amin: Vector2i = Vector2i(999, 999)
	var amax: Vector2i = Vector2i(-1, -1)
	var bmin: Vector2i = Vector2i(999, 999)
	var bmax: Vector2i = Vector2i(-1, -1)
	for y: int in 256:
		for x: int in 256:
			var in_a: bool = a.get_pixel(x, y).a > 0.06
			var in_b: bool = b.get_pixel(x, y).a > 0.06
			if in_a:
				ax += float(x)
				ay += float(y)
				an += 1.0
				amin = Vector2i(mini(amin.x, x), mini(amin.y, y))
				amax = Vector2i(maxi(amax.x, x), maxi(amax.y, y))
			if in_b:
				bx += float(x)
				by += float(y)
				bn += 1.0
				bmin = Vector2i(mini(bmin.x, x), mini(bmin.y, y))
				bmax = Vector2i(maxi(bmax.x, x), maxi(bmax.y, y))
			if in_a and in_b:
				inter += 1
			if in_a or in_b:
				union += 1
	if an <= 0.0 or bn <= 0.0 or union <= 0:
		return new_path.get_file() + ":空轮廓"
	var ac: Vector2 = Vector2(ax / an, ay / an)
	var bc: Vector2 = Vector2(bx / bn, by / bn)
	var abox: Vector2 = Vector2(float(amin.x + amax.x + 1) * 0.5, float(amin.y + amax.y + 1) * 0.5)
	var bbox_c: Vector2 = Vector2(float(bmin.x + bmax.x + 1) * 0.5, float(bmin.y + bmax.y + 1) * 0.5)
	var iou: float = float(inter) / float(union)
	var why: Array[String] = []
	if ac.distance_to(bc) > 2.0:
		why.append("质心偏 %.1fpx" % ac.distance_to(bc))
	if abox.distance_to(bbox_c) > 3.0:
		why.append("bbox 中心偏 %.1fpx" % abox.distance_to(bbox_c))
	if iou < 0.90:
		why.append("IoU %.3f" % iou)
	return "" if why.is_empty() else new_path.get_file() + ":" + ", ".join(why)


func _unit(id: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/units/%s.json" % id))
	return parsed as Dictionary if parsed is Dictionary else {}


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
