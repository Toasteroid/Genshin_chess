extends SceneTree
## 特效瘦身与图标白线风格守卫（2026-12-28 用户口径）：
## 单位燃烧 = 1 个小火苗、单位中毒 = 2 个小绿泡泡（小尺寸循环）；地块燃烧保持原整格火焰；
## 两件小道具图标为 36×36 透明底白线线稿；旧大图文件保留但不再被 skill_effects 引用。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 小尺寸单位特效与白线道具图标 ===")
	_test()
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


func _img(rel: String) -> Image:
	var img: Image = Image.new()
	var abs_path: String = ProjectSettings.globalize_path(rel)
	var err: int = img.load(abs_path)
	if err != OK:
		return null
	return img


func _pixel_stats(img: Image) -> Dictionary:
	var opaque: int = 0
	var light: int = 0
	var colored: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.5:
				continue
			opaque += 1
			if c.r >= 0.86 and c.g >= 0.86 and c.b >= 0.86:
				light += 1
			if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.08:
				colored += 1
	return {"opaque": opaque, "light": light, "colored": colored}


func _test() -> void:
	var mapping: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skill_effects.json")) as Dictionary
	var burn_unit: String = str(((mapping.get("burning_iii", {}) as Dictionary).get("persistent", {}) as Dictionary).get("image", {}).get("path", ""))
	var burn_old: String = str(((mapping.get("burning", {}) as Dictionary).get("persistent", {}) as Dictionary).get("image", {}).get("path", ""))
	var poison_unit: String = str(((mapping.get("poison_iii", {}) as Dictionary).get("persistent", {}) as Dictionary).get("image", {}).get("path", ""))
	_check("单位燃烧/中毒改用小图：燃烧=%s（旧 burning 同图）、中毒=%s" % [burn_unit.get_file(), poison_unit.get_file()],
		burn_unit.ends_with("/fx_small_flame.png") and burn_old.ends_with("/fx_small_flame.png")
		and poison_unit.ends_with("/fx_small_bubbles.png"))
	var scales_ok: bool = true
	var scales: Array[String] = []
	for key: String in ["burning", "burning_iii", "poison_iii"]:
		var img_cfg: Dictionary = (mapping.get(key, {}) as Dictionary).get("persistent", {}).get("image", {})
		var sc: float = float(img_cfg.get("scale", 1.0))
		scales.append("%s=%.2f" % [key, sc])
		if sc > 0.2:
			scales_ok = false
	_check("单位特效尺寸收敛（%s；均 ≤0.2，约 18–21px）" % ", ".join(scales), scales_ok)
	_check("地块燃烧特效保持原整格火焰（%s）" % str((mapping.get("burn_ground_fx", {}) as Dictionary).get("image", {}).get("path", "")),
		str((mapping.get("burn_ground_fx", {}) as Dictionary).get("image", {}).get("path", "")).ends_with("/fx_burn_ground.png"))
	_check("旧大图文件保留备用（fx_burn_unit.png / fx_poison_unit.png 存在且未被引用）",
		FileAccess.file_exists("res://assets/ui/char_skill_assets/shared/fx_burn_unit.png")
		and FileAccess.file_exists("res://assets/ui/char_skill_assets/shared/fx_poison_unit.png")
		and not burn_unit.contains("fx_burn_unit") and not poison_unit.contains("fx_poison_unit"))

	# 小图存在且 128×128 透明底、非空
	for rel: String in ["res://assets/ui/char_skill_assets/shared/fx_small_flame.png", "res://assets/ui/char_skill_assets/shared/fx_small_bubbles.png"]:
		var img: Image = _img(rel)
		var st: Dictionary = _pixel_stats(img) if img != null else {}
		_check("小单位特效图 %s：128×128、透明底、有内容（alive=%d/%d）" % [
			rel.get_file(), int(st.get("opaque", 0)), 128 * 128],
			img != null and img.get_width() == 128 and img.get_height() == 128
			and int(st.get("opaque", 0)) > 300 and int(st.get("opaque", 0)) < 128 * 128 * 0.7)

	# 两件小道具图标：36×36 透明底、冷白线稿、无彩色填充
	for rel: String in ["res://assets/ui/button/poison_gas_bomb.png", "res://assets/ui/button/incendiary_bomb.png"]:
		var img: Image = _img(rel)
		var st: Dictionary = _pixel_stats(img) if img != null else {}
		var opaque: int = int(st.get("opaque", 0))
		var light: int = int(st.get("light", 0))
		var colored: int = int(st.get("colored", 0))
		_check("图标 %s：36×36、透明底、白线（不透明 %d px，其中冷白 %d px、彩色 %d px）" % [
			rel.get_file(), opaque, light, colored],
			img != null and img.get_width() == 36 and img.get_height() == 36
			and opaque >= 120 and opaque < 36 * 36 * 0.6
			and light >= int(opaque * 0.95) and colored == 0)
