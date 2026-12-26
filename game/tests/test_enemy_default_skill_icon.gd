extends SceneTree
## 敌人技能统一默认图标守卫（2026-12-27 用户要求：
##   「敌人技能目前的图标是空的，可以给敌人做一个统一的默认图标，也就是所有敌人的所有技能都使用这个图标。」）
## 真实数据入口：CodexCatalog.load_tabs() 的 enemies 条目 → CodexDossier.set_unit() 真实图鉴详情面板。

const UiStyleClass = preload("res://scripts/ui/ui_style.gd")
const CodexCatalogClass = preload("res://scripts/systems/campaign/codex_catalog.gd")
const CodexDossierClass = preload("res://scripts/ui/codex_dossier.gd")
const ICON_KEY: String = "kit.icon.enemy_skill_default"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 敌人技能统一默认图标 ===")
	var def_tex: Texture2D = UiStyleClass.ui_texture(ICON_KEY)
	_check("清单登记 %s 且可取图（%s）" % [ICON_KEY, str(def_tex != null)], def_tex != null)
	var ok_icon: bool = def_tex != null and def_tex.get_width() == 256 and def_tex.get_height() == 256
	_check("默认图标为 256×256 且四角透明（中心不透明）", ok_icon \
		and def_tex.get_image().get_pixel(0, 0).a < 0.05 \
		and def_tex.get_image().get_pixel(128, 128).a > 0.5)

	var tabs: Dictionary = CodexCatalogClass.load_tabs()
	var enemies: Array = tabs.get("enemies", []) as Array
	var enemy_skills: int = 0
	var enemy_bad: Array[String] = []
	var mutant_icon_override: bool = false
	for raw: Variant in enemies:
		var summary: Dictionary = raw as Dictionary
		for raw_skill: Variant in (summary.get("skills", []) as Array):
			var skill: Dictionary = raw_skill as Dictionary
			var row: CodexSkillRow = CodexSkillRow.new()
			row.setup(skill, false, true)
			enemy_skills += 1
			if not row.uses_enemy_default_icon() or row.icon_texture() != def_tex:
				enemy_bad.append("%s:%s" % [str(summary.get("id", "")), str(skill.get("id", ""))])
			if str(skill.get("id", "")) == "fatui_mutant_spring_rocket" and row.icon_texture() == def_tex:
				mutant_icon_override = true
			row.free()
	_check("图鉴全部敌人技能（%d 条）都使用统一默认图标（异常 %s）" % [enemy_skills, str(enemy_bad)],
		enemy_skills >= 12 and enemy_bad.is_empty())
	_check("敌人技能 JSON 里原有 icon（fatui_mutant_spring_rocket 的 bomber）也被统一默认图标覆盖",
		mutant_icon_override)

	# 真实 CodexDossier：敌人（含 3 个技能的 fatui_towerguard 与 mutant）
	var dossier_enemy: CodexDossier = CodexDossierClass.new()
	get_root().add_child(dossier_enemy)
	await process_frame
	var dossier_bad: Array[String] = []
	var dossier_rows: int = 0
	for enemy_id: String in ["fatui_towerguard", "fatui_mutant", "fatui_ghost"]:
		var summary: Dictionary = _summary_of(enemies, enemy_id)
		dossier_enemy.set_unit(summary)
		await _frames(1)
		for node: Node in dossier_enemy.find_children("SkillRow_*", "", true, false):
			var row: CodexSkillRow = node as CodexSkillRow
			if row == null:
				continue
			dossier_rows += 1
			var icon_child: TextureRect = row.find_child("SkillIcon", true, false) as TextureRect
			if icon_child == null or icon_child.texture != def_tex or not row.uses_enemy_default_icon():
				dossier_bad.append("%s:%s" % [enemy_id, row.skill_id()])
	_check("真实图鉴详情（敌人）技能条均显示默认图标（%d 行，异常 %s）" % [dossier_rows, str(dossier_bad)],
		dossier_rows >= 6 and dossier_bad.is_empty())
	dossier_enemy.queue_free()
	await _frames(1)

	# 非敌人：角色技能条不能误用敌人默认图标
	var characters: Array = tabs.get("characters", []) as Array
	var dossier_char: CodexDossier = CodexDossierClass.new()
	get_root().add_child(dossier_char)
	await process_frame
	var char_ok: bool = false
	var char_msg: String = ""
	for raw: Variant in characters:
		var summary: Dictionary = raw as Dictionary
		var skills: Array = summary.get("skills", []) as Array
		if skills.is_empty():
			continue
		dossier_char.set_unit(summary)
		await _frames(1)
		char_ok = true
		char_msg = str(summary.get("id", ""))
		for node: Node in dossier_char.find_children("SkillRow_*", "", true, false):
			var row: CodexSkillRow = node as CodexSkillRow
			if row == null:
				continue
			if row.uses_enemy_default_icon() or row.icon_texture() == def_tex:
				char_ok = false
				char_msg += " 误用默认图标:" + row.skill_id()
		break
	_check("角色技能条不误用敌人默认图标（%s）" % char_msg, char_ok)
	dossier_char.queue_free()
	await _frames(1)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _summary_of(entries: Array, id: String) -> Dictionary:
	for raw: Variant in entries:
		var d: Dictionary = raw as Dictionary
		if str(d.get("id", "")) == id:
			return d
	return {}


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
