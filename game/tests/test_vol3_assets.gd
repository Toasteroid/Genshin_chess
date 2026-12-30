extends SceneTree
## T13：vol3 资源导入与资产归属（3 首 BGM ogg / settle_1-2 背景 / 4 新敌人头像 / 归属声明）。
## 运行：godot --headless --path game -s res://tests/test_vol3_assets.gd

const MAP_VOL3: String = "res://data/maps/fairy_village_trainground.json"
const A: String = "res://assets/"
const BGM: Array[String] = ["jovian_cycle", "close_the_gates", "ceta"]
const ENEMIES: Array[String] = ["fatui_mutant", "fatui_towerguard", "fatui_ghost", "fatui_blizzard_artillery"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T13 vol3 资源（BGM / 背景 / 敌人头像 / 归属） ===")
	_test_bgm()
	_test_backgrounds()
	_test_script_asset_refs()
	_test_enemy_avatars()
	_test_ownership()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _test_bgm() -> void:
	print("-- 3 首 BGM ogg 已导入可播放 --")
	for name: String in BGM:
		var path: String = "%saudio/%s.ogg" % [A, name]
		var exists: bool = FileAccess.file_exists(path) and ResourceLoader.exists(path)
		var stream: AudioStream = load(path) as AudioStream if exists else null
		var length: float = stream.get_length() if stream != null else -1.0
		_check("%s.ogg 存在且可加载（%.1fs）" % [name, length],
			exists and stream != null and stream is AudioStreamOggVorbis and length > 120.0)
		_check("%s.ogg 有导入 sidecar 且大小 > 1MB" % name,
			FileAccess.file_exists(path + ".import") and FileAccess.get_file_as_bytes(path).size() > 1024 * 1024)
		var src: String = "musics/%s.m4a" % name
		_check("%s.m4a 源文件未被修改/移动（外部源目录保留）" % name,
			FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../" + src))
			or FileAccess.file_exists("D:/Genshin_chess/" + src))


func _test_backgrounds() -> void:
	print("-- settle_1/2 背景已导入 --")
	for name: String in ["settle_1.jpg", "settle_2.jpg"]:
		var path: String = A + "ui/story/" + name
		var exists: bool = FileAccess.file_exists(path) and ResourceLoader.exists(path)
		var tex: Texture2D = load(path) as Texture2D if exists else null
		_check("%s 存在且为 2400×1792 贴图" % name,
			exists and tex != null and tex.get_width() == 2400 and tex.get_height() == 1792)
		_check("%s 有导入 sidecar" % name, FileAccess.file_exists(path + ".import"))
	_check("Vodyanitsa_novel.png 仍在（T10 已导入，未误删）", ResourceLoader.exists(A + "ui/story/Vodyanitsa_novel.png"))


func _collect_asset_refs(raw: Variant, out: Array[String]) -> void:
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			var val: Variant = (raw as Dictionary)[key]
			if val is String and str(val).begins_with("res://assets/"):
				if not out.has(str(val)):
					out.append(str(val))
			else:
				_collect_asset_refs(val, out)
	elif raw is Array:
		for item: Variant in raw:
			_collect_asset_refs(item, out)


func _test_script_asset_refs() -> void:
	print("-- vol3 剧本引用的音画资源全部存在 --")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_VOL3)) as Dictionary
	var refs: Array[String] = []
	_collect_asset_refs((data.get("script", {}) as Dictionary).get("chapters", []), refs)
	var missing: Array[String] = []
	for p: String in refs:
		if not ResourceLoader.exists(p):
			missing.append(p)
	_check("剧本引用的 %d 个资源全部存在（缺失 %s）" % [refs.size(), str(missing)],
		not refs.is_empty() and missing.is_empty())
	_check("剧本引用含 3 首 hq BGM + settle_1 + settle_2",
		refs.has(A + "audio/jovian_cycle.ogg") and refs.has(A + "audio/close_the_gates.ogg")
		and refs.has(A + "audio/ceta.ogg") and refs.has(A + "ui/story/settle_1.jpg")
		and refs.has(A + "ui/story/settle_2.jpg"))


func _test_enemy_avatars() -> void:
	print("-- 4 个新敌人头像（avatar_pic / avatar_circle） --")
	for name: String in ENEMIES:
		var unit_path: String = "res://data/units/%s.json" % name
		var unit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(unit_path)) as Dictionary
		var avatar: String = str(unit.get("avatar", ""))
		_check("%s 单位 avatar 字段 = %s" % [name, avatar], avatar == name)
		for sub: String in ["avatar_pic", "avatar_circle"]:
			var path: String = "%sui/avatar/%s/%s.png" % [A, sub, avatar]
			var exists: bool = FileAccess.file_exists(path) and ResourceLoader.exists(path)
			var tex: Texture2D = load(path) as Texture2D if exists else null
			_check("%s/%s.png 存在且 512×512" % [sub, avatar],
				exists and tex != null and tex.get_width() == 512 and tex.get_height() == 512)
			_check("%s/%s.png 有导入 sidecar" % [sub, avatar], FileAccess.file_exists(path + ".import"))
		var circle_path: String = "%sui/avatar/avatar_circle/%s.png" % [A, avatar]
		var tex2: Texture2D = load(circle_path) as Texture2D
		if tex2 != null:
			var img: Image = tex2.get_image()
			_check("%s 圆形头像角透明/中心不透明（%.2f / %.2f）" % [avatar,
				img.get_pixel(0, 0).a, img.get_pixel(256, 256).a],
				img.get_pixel(0, 0).a < 0.05 and img.get_pixel(256, 256).a > 0.5)
		_check("%s 全身立绘源在 enemy/ 目录" % avatar,
			ResourceLoader.exists("%sui/avatar/full_pic_in_scenerio/enemy/%s.png" % [A, avatar]))
	_check("vol3 全部 8 类敌人都有 avatar_pic 与 avatar_circle",
		_enemy_avatar_gaps().is_empty())
	var gaps: Array[String] = _enemy_avatar_gaps()
	for g: String in gaps:
		print("    gap: " + g)


func _enemy_avatar_gaps() -> Array[String]:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_VOL3)) as Dictionary
	var configs: Dictionary = {}
	for wave_raw: Variant in (raw.get("waves", []) as Array):
		for u: Variant in ((wave_raw as Dictionary).get("units", []) as Array):
			configs[str((u as Dictionary).get("config", ""))] = true
	var gaps: Array[String] = []
	for cfg: String in configs:
		var path: String = "res://data/units/%s.json" % cfg
		if not FileAccess.file_exists(path):
			gaps.append(cfg + ":unit-missing")
			continue
		var unit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
		var avatar: String = str(unit.get("avatar", ""))
		for sub: String in ["avatar_pic", "avatar_circle"]:
			var p: String = "%sui/avatar/%s/%s.png" % [A, sub, avatar]
			if avatar.is_empty() or not ResourceLoader.exists(p):
				gaps.append("%s:%s/%s" % [cfg, sub, avatar])
	return gaps


func _test_ownership() -> void:
	print("-- 资产归属声明（asset_ownership.json） --")
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/asset_ownership.json")) as Dictionary
	var shared: Array = table.get("shared", []) as Array
	var vol3: Array = ((table.get("volumes", {}) as Dictionary).get("vol3", [])) as Array
	_check("shared 声明 res://assets/ui/char_skill_assets/（共享技能特效素材）",
		shared.has("res://assets/ui/char_skill_assets/"))
	for name: String in BGM:
		# 2026-12-27 vol4 起三首 BGM 归 shared（vol3 / vol4 共用同一批音频；vol3 仍引用它们）
		_check("shared 声明 %s.ogg（三首 BGM 迁 shared，vol3/vol4 共用）" % name,
			shared.has("res://assets/audio/%s.ogg" % name) and not vol3.has("res://assets/audio/%s.ogg" % name))
	_check("vol3 声明 settle_1.jpg / settle_2.jpg",
		vol3.has("res://assets/ui/story/settle_1.jpg") and vol3.has("res://assets/ui/story/settle_2.jpg"))
	_check("Vodyanitsa_novel.png 仍是 shared（T10）", shared.has("res://assets/ui/story/Vodyanitsa_novel.png"))
	# 2026-12-30：Vesna_2.png 被 vol5 剧本引用 → 迁 shared（vol2 3 项），vol1 仍仅 Fairy_Village_1
	_check("vol1/vol2 归属：vol1 仍仅 Fairy_Village_1 / vol2 3 项（Vesna_2.png 已迁 shared）",
		((table.get("volumes", {}) as Dictionary).get("vol1", []) as Array).size() == 1
		and ((table.get("volumes", {}) as Dictionary).get("vol2", []) as Array).size() == 3
		and shared.has("res://assets/ui/story/Vesna_2.png"))
