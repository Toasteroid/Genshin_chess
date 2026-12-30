extends SceneTree
## vol5 技能特效接入管线守卫（技能素材 = game_material 生成 + 文档指定的既有帧）：
##  - data/skill_effects.json 有 vol5 各技能条目的映射（含 skip_cast 的显式声明）
##  - 引用的图片/帧目录存在且已导入（.import）
##  - AREA_STRIKE 事件规则按技能 id 分条 + 军法 ACTION 规则
##  - 运行时：play() 能建出节点；play_area() 对大片格子（视差 154 格）抽稀到 max_cells（翔风剑已改 line_sweep 逐行/列灵剑）

const A: String = "res://assets/ui/char_skill_assets/"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol5 技能特效接入（skill_effects.json → SkillEffectLayer）===")
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	root.add_child(layer)
	await process_frame
	var expected: Array[String] = [
		"vesna_alter_wind_sword", "vesna_alter_wind_sword_area", "vesna_alter_parallax",
		"vesna_alter_parallax_area", "vesna_alter_slash", "vesna_alter_slash_area",
		"vesna_alter_storm", "vesna_alter_warning_red", "fatui_commander_military_law",
		"fatui_psychics_mind_end", "fatui_psychics_mind_end_i",
	]
	var missing: Array[String] = []
	for id: String in expected:
		var e: Dictionary = layer.effect_of(id)
		if e.is_empty():
			missing.append(id)
	_check("skill_effects.json 含 vol5 特效映射（缺 %s）" % str(missing), missing.is_empty())
	# 生成的新图 + 文档指定的帧目录
	var paths: Array[String] = [
		A + "Vesna_Alter/skill1/jianqi.png",
		A + "Vesna_Alter/skill2/warning_red.png",
		A + "Vesna_Alter/skill2/explosion/frame_000.png",
		A + "Vesna_Alter/skill3/jianqi_diag.png",
		A + "Vesna_Alter/skill4/storm_lines.png",
		A + "fatui_commander/judgment_sword.png",
		A + "fatui_psychics/control/bq_000.png",
	]
	var no_file: Array[String] = []
	for p: String in paths:
		if not FileAccess.file_exists(ProjectSettings.globalize_path(p)):
			no_file.append(p)
	_check("特效素材文件存在（缺 %s）" % str(no_file), no_file.is_empty())
	var no_import: Array[String] = []
	for p2: String in paths:
		if not FileAccess.file_exists(ProjectSettings.globalize_path(p2 + ".import")):
			no_import.append(p2)
	_check("特效素材已导入（缺 .import：%s）" % str(no_import), no_import.is_empty())
	# 规则：AREA_STRIKE 按技能分条 + 军法
	var keys: Dictionary = {}
	for raw: Variant in layer.event_rules():
		if raw is Dictionary:
			keys["%s|%s|%s" % [str((raw as Dictionary).get("kind", "")), str((raw as Dictionary).get("text", "")),
				str((raw as Dictionary).get("effect", ""))]] = true
	_check("AREA_STRIKE 规则覆盖 4 个 vol5 技能（翔风剑/视差/刀光/火力支援）",
		keys.has("AREA_STRIKE|vesna_alter_wind_sword|vesna_alter_wind_sword_area")
		and keys.has("AREA_STRIKE|vesna_alter_parallax|vesna_alter_parallax_area")
		and keys.has("AREA_STRIKE|vesna_alter_slash|vesna_alter_slash_area")
		and keys.has("AREA_STRIKE|fatui_meteorology_fire_support|fatui_artillery_burning_wings"))
	_check("军法 ACTION 规则：military_law_execute → fatui_commander_military_law",
		keys.has("ACTION|military_law_execute|fatui_commander_military_law"))
	# 运行时
	var played: bool = layer.play("vesna_alter_wind_sword", Vector2i(3, 3))
	_check("play(翔风剑) 建出节点（true）", played)
	# 用户 2026-12-30：翔风剑落弹不再是 play_area 抽稀 12 格，而是每道横/纵剑气一道灵剑（line_sweep / play_lines）
	var wind_area: Dictionary = layer.effect_of("vesna_alter_wind_sword_area")
	var line_conf: Dictionary = wind_area.get("line", {}) as Dictionary
	_check("翔风剑落弹改 line 配置（灵剑 Vesna_Alter/skill4/lingjian.png，不再 max_cells 抽稀）",
		not line_conf.is_empty() and not wind_area.has("max_cells")
		and str((line_conf.get("image", {}) as Dictionary).get("path", "")).ends_with("Vesna_Alter/skill4/lingjian.png"))
	var made_par: int = layer.play_area("vesna_alter_parallax_area", _cells(154))
	_check("视差 154 格 → 抽稀到 max_cells 16（实际 %d）" % made_par, made_par == 16)
	var ctrl_ok: bool = layer.play("fatui_psychics_mind_end", Vector2i(4, 4))
	_check("play(心灵的终结) 心理控制帧建出节点", ctrl_ok)
	_test_warning_styles()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 预警层：BOSS 技能半透明红色 layer 标识 + 翔风剑上下/左右箭头（样式来自 skill_effects.json 的 warning_style）
func _test_warning_styles() -> void:
	var warning: AreaWarningLayer = AreaWarningLayer.new()
	root.add_child(warning)
	# 翔风剑：两整行 + 一整列（>= 8 格才算带）
	var band_cells: Array = []
	for x: int in range(12):
		band_cells.append(Vector2i(x, 0))
		band_cells.append(Vector2i(x, 1))
	for y: int in range(12):
		band_cells.append(Vector2i(5, y))
	var boss: UnitState = UnitState.new()
	boss.setup(1, UnitState.Side.ENEMY, {
		"id": "test_warning_boss",
		"level1": {"HP": 42, "MOTIVE": 164, "WILL": 999, "SHOOT": 0.85, "STRIKE": 0.85},
		"level2": {"DEF": 8, "ARMOR": 1, "SHIELD": 7, "SHOOT_DIM": 0.15, "STRIKE_DIM": 0.15, "DMGMUL": 0, "DMGPLUS": 0},
		"level3": {}, "equipment": {"main": "standard_pistol", "side": "", "armor": null, "gear": null},
	})
	boss.add_area_strike(Vector2i(0, 0), band_cells, 24.0, "vesna_alter_wind_sword")
	warning.setup([boss])
	var styles: Array = warning.zone_styles()
	_check("翔风剑预警 = 红色 layer 标识 + 箭头（%s）" % str(styles),
		styles.size() == 1 and str((styles[0] as Dictionary).get("tint", "")) == "red"
		and bool((styles[0] as Dictionary).get("arrows", false)))
	var specs: Array = warning.arrow_specs()
	var has_right: bool = false
	var has_down: bool = false
	for raw: Variant in specs:
		var spec: Dictionary = raw as Dictionary
		if spec.get("dir", Vector2i.ZERO) == Vector2i.RIGHT and spec.get("cell", Vector2i(-1, -1)) == Vector2i(0, 0):
			has_right = true
		if spec.get("dir", Vector2i.ZERO) == Vector2i.DOWN and spec.get("cell", Vector2i(-1, -1)) == Vector2i(5, 0):
			has_down = true
	_check("翔风剑箭头：整行从左到右 + 整列从上到下（%d 条）" % specs.size(), has_right and has_down)
	# 视差 = 红色无箭头；普通技能 = 默认青色
	boss.clear_area_strikes()
	boss.add_area_strike(Vector2i(5, 5), [Vector2i(5, 5), Vector2i(6, 5)], 60.0, "vesna_alter_parallax")
	warning.refresh()
	var styles2: Array = warning.zone_styles()
	_check("视差预警 = 红色 layer 标识、无箭头",
		styles2.size() == 1 and str((styles2[0] as Dictionary).get("tint", "")) == "red"
		and not bool((styles2[0] as Dictionary).get("arrows", true)))
	boss.clear_area_strikes()
	boss.add_area_strike(Vector2i(3, 3), [Vector2i(3, 3)], 12.0, "fatui_artillery_burning_wings")
	warning.refresh()
	var styles3: Array = warning.zone_styles()
	_check("普通区域轰炸仍是默认青色（不受 BOSS 样式影响）",
		styles3.size() == 1 and str((styles3[0] as Dictionary).get("tint", "")) == "cyan")


func _cells(n: int) -> Array:
	var out: Array = []
	for i: int in n:
		out.append(Vector2i(i % 50, i / 50))
	return out


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
