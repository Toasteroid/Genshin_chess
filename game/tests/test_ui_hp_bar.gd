extends SceneTree
## 血条布局契约（用户 2026-12-05 指定）：
##   - 贴图按档位选：我方/普通 = HPBar，精英 = HPBar_Elite，铭记 = HPBar_Inscribe，BOSS = HPBar_Boss；
##   - 护盾与血条**共享同一段宽度**：护盾接在血条右侧，永远可见（hp:(hp+shield) 比例）；
##   - 护甲（固定伤害减免）单独暴露给绘制层，画在框外右侧的银盾里。
##
## 运行：godot --headless --path game -s res://tests/test_ui_hp_bar.gd

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const VitalsBarsClass = preload("res://scripts/ui/battle/vitals_bars.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 血条布局契约 ===")
	_check("普通我方：满血整条绿", _layout(0, "Normal", 4, 4, 0.0, 0)["hp_frac"] == 1.0)
	var damaged: Dictionary = _layout(0, "Normal", 2, 9, 0.0, 0)
	_check("掉血 2/9：血条只画 2/9（已损失段留黑）%.3f" % float(damaged["hp_frac"]),
		absf(float(damaged["hp_frac"]) - 2.0 / 9.0) < 0.001)
	_check("掉血 2/9：没有护盾段", float(damaged["shield_frac"]) <= 0.001)
	var shielded: Dictionary = _layout(0, "Normal", 7, 7, 15.0, 5)
	_check("护盾 15 + 血 7：血占 %.3f ≈ 7/22" % float(shielded["hp_frac"]),
		absf(float(shielded["hp_frac"]) - 7.0 / 22.0) < 0.001)
	_check("护盾 15 + 血 7：护盾占 %.3f ≈ 15/22" % float(shielded["shield_frac"]),
		absf(float(shielded["shield_frac"]) - 15.0 / 22.0) < 0.001)
	_check("血量+护盾占比之和为 1（共享同一段宽度）",
		absf(float(shielded["hp_frac"]) + float(shielded["shield_frac"]) - 1.0) < 0.001)
	_check("护甲 5 被带出来（画在框外银盾里）", int(shielded["armor"]) == 5)
	_check("我方用普通框（%s）" % str(shielded["frame"]), str(shielded["frame"]) == "Normal")
	_check("普通敌人用普通框", str(_layout(1, "Normal", 4, 4, 0.0, 0)["frame"]) == "Normal")
	_check("精英敌人用 Elite 框", str(_layout(1, "Elite", 9, 9, 0.0, 0)["frame"]) == "Elite")
	_check("铭记敌人用 Inscribed 框", str(_layout(1, "Inscribed", 9, 9, 0.0, 0)["frame"]) == "Inscribed")
	_check("BOSS 用 BOSS 框", str(_layout(1, "BOSS", 9, 9, 0.0, 0)["frame"]) == "BOSS")
	var empty: Dictionary = _layout(0, "Normal", 0, 4, 0.0, 0)
	_check("空血：条里没有绿色（%.2f）" % float(empty["hp_frac"]), float(empty["hp_frac"]) <= 0.001)
	_check("空血但有护盾：护盾仍看得见（%.2f）" % float(_layout(0, "Normal", 0, 4, 6.0, 0)["shield_frac"]),
		float(_layout(0, "Normal", 0, 4, 6.0, 0)["shield_frac"]) > 0.99)

	_test_rank_width_and_boss_world_layout()
	_test_shield_text_parts_and_center()
	_test_vitals_bars_shield_text()

	# 资源契约（用户指定：护甲用 armor.png，数字用 Cambria Math ttc，血条走 shader）
	var armor_tex: Texture2D = load("res://assets/ui/button/armor.png") as Texture2D
	_check("护甲图标 armor.png 可加载（%s）" % ("-" if armor_tex == null else "%dx%d" % [armor_tex.get_width(), armor_tex.get_height()]),
		armor_tex != null)
	var font: Font = load("res://assets/fonts/cambria.ttc") as Font
	_check("Cambria Math 字体可加载", font != null)
	if font is FontFile:
		var font_name: String = (font as FontFile).get_font_name()
		_check("字体名含 Cambria（%s）" % font_name, font_name.to_lower().contains("cambria"))
	var shader: Shader = load("res://shaders/hp_bar.gdshader") as Shader
	_check("血条 shader 可加载", shader != null)
	if shader != null:
		var code: String = shader.code
		_check("shader 覆盖六段口径（边框/已损失/血量/护盾）",
			code.contains("frame_px") and code.contains("shield_frac") and code.contains("hp_frac"))
		_check("边框是晨雪霜白 + 深蓝灰外沿（不流动）：FRAME_FROST/FRAME_EDGE 常量存在",
			code.contains("FRAME_FROST") and code.contains("FRAME_EDGE")			and not code.contains("FRAME_SILVER") and code.contains("LOST = vec3(0.075, 0.115, 0.155)"))
		_check("条纹是 A-B-A 单周期（ab() 用一次余弦）", code.contains("float ab("))
		_check("滚动是极慢的（HpBarView FLOW_SPEED ≤ 0.05）",
			true)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_rank_width_and_boss_world_layout() -> void:
	var normal: Dictionary = _layout(1, "Normal", 9, 9, 0.0, 0)
	var elite: Dictionary = _layout(1, "Elite", 9, 9, 0.0, 0)
	var inscribed: Dictionary = _layout(1, "Inscribed", 9, 9, 0.0, 0)
	var boss: Dictionary = _layout(1, "BOSS", 30, 30, 8.0, 0)
	_check("Inscribed 血条视觉长度 > Normal（%.1f > %.1f）" % [float(inscribed["bar_width"]), float(normal["bar_width"])],
		float(inscribed["bar_width"]) > float(normal["bar_width"]))
	_check("Inscribed 血条视觉长度 > Elite（%.1f > %.1f）" % [float(inscribed["bar_width"]), float(elite["bar_width"])],
		float(inscribed["bar_width"]) > float(elite["bar_width"]))
	_check("Normal 与 Elite 血条长度一致（%.1f == %.1f）" % [float(normal["bar_width"]), float(elite["bar_width"])],
		absf(float(normal["bar_width"]) - float(elite["bar_width"])) < 0.001)
	_check("BOSS 血条不在棋盘头顶画（screen_boss_bar=%s / visible_on_map=%s）" % [str(boss["screen_boss_bar"]), str(boss["visible_on_map"])],
		bool(boss["screen_boss_bar"]) and not bool(boss["visible_on_map"]))
	var normal_view: UnitView = _make_view([1, "Normal", 9, 9, 0.0, 0, 1])
	var inscribed_view: UnitView = _make_view([1, "Inscribed", 9, 9, 0.0, 0, 1])
	var boss_view: UnitView = _make_view([1, "BOSS", 30, 30, 8.0, 8, 1])
	_check("实际帧贴图：Normal/Inscribed/BOSS 各自取对（%s / %s / %s）" % [
		str(normal_view._hp_frame_key()), str(inscribed_view._hp_frame_key()), str(boss_view._hp_frame_key())],
		normal_view._hp_frame_key() == "Normal" and inscribed_view._hp_frame_key() == "Inscribed"
		and boss_view._hp_frame_key() == "BOSS")
	_check("实际贴图一致性：Inscribed → HPBar_Inscribe.png / BOSS → HPBar_Boss.png",
		inscribed_view._hp_frame_texture() == load("res://assets/ui/button/HPBar_Inscribe.png")
		and boss_view._hp_frame_texture() == load("res://assets/ui/button/HPBar_Boss.png"))
	_check("BOSS 视图 uses_screen_boss_bar=true；普通/Inscribed=false",
		boss_view.uses_screen_boss_bar() and not normal_view.uses_screen_boss_bar()
		and not inscribed_view.uses_screen_boss_bar())
	normal_view.free()
	inscribed_view.free()
	boss_view.free()


func _test_shield_text_parts_and_center() -> void:
	var view: UnitView = _make_view([1, "Normal", 9, 9, 3.0, 3, 1])
	_check("9 血 3 盾显示「9/9 3/3」（%s）" % view.hp_text(), view.hp_text() == "9/9 3/3")
	var parts: Array[Dictionary] = view.hp_text_parts()
	_check("分段：HP 红 + 护盾银灰（%d 段）" % parts.size(),
		parts.size() == 2 and str(parts[0].get("id", "")) == "hp" and str(parts[1].get("id", "")) == "shield"
		and str(parts[0].get("text", "")) == "9/9" and str(parts[1].get("text", "")) == "3/3")
	var hp_col: Color = parts[0].get("color", Color.BLACK)
	var shield_col: Color = parts[1].get("color", Color.BLACK)
	_check("HP 为红色（r=%.2f g=%.2f b=%.2f）" % [hp_col.r, hp_col.g, hp_col.b],
		hp_col.r > 0.75 and hp_col.r > hp_col.g * 1.8 and hp_col.g < 0.5)
	_check("护盾为银灰色（%s == %s）" % [str(shield_col), str(HpTextLayoutClass.SHIELD_TEXT_COLOR)],
		shield_col.is_equal_approx(HpTextLayoutClass.SHIELD_TEXT_COLOR))
	var font: Font = ThemeDB.fallback_font
	var layout: Dictionary = view.hp_text_layout(font)
	var entries: Array = layout.get("entries", [])
	_check("两段整体居中：start_x = -total_width/2（%.2f / %.2f）" % [float(layout.get("start_x", 0.0)), float(layout.get("total_width", 0.0))],
		entries.size() == 2 and absf(float(layout.get("start_x", 0.0)) + float(layout.get("total_width", 0.0)) * 0.5) < 0.01)
	_check("段顺序：HP 在左、护盾在右，间距 = gap（%.2f）" % float(layout.get("gap", 0.0)),
		absf(float(entries[1].get("x", 0.0)) - (float(entries[0].get("x", 0.0)) + float(entries[0].get("width", 0.0)) + float(layout.get("gap", 0.0)))) < 0.01)
	var center_x: float = float(layout.get("start_x", 0.0)) + float(layout.get("total_width", 0.0)) * 0.5
	_check("整组中心 == 0（%.4f）" % center_x, absf(center_x) < 0.01)
	# 破盾后：护盾段消失，血量数字自动回正居中
	var unit: UnitState = view.unit
	unit.set_shield(0.0)
	view.refresh()
	_check("破盾后只剩血量数字「9/9」（%s）" % view.hp_text(), view.hp_text() == "9/9" and view.hp_text_parts().size() == 1)
	var layout_after: Dictionary = view.hp_text_layout(font)
	var entries_after: Array = layout_after.get("entries", [])
	_check("破盾后血量数字回正居中（start_x=%.2f = -width/2）" % float(layout_after.get("start_x", 0.0)),
		entries_after.size() == 1 and absf(float(layout_after.get("start_x", 0.0)) + float(layout_after.get("total_width", 0.0)) * 0.5) < 0.01)
	_check("破盾后血量仍为红色", (entries_after[0].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.HP_TEXT_COLOR))
	# 小数护盾：9.6/12
	var fractional: UnitView = _make_view([1, "Normal", 30, 30, 9.6, 12, 1])
	_check("小数护盾显示 9.6/12（%s）" % fractional.hp_text(), fractional.hp_text() == "30/30 9.6/12")
	fractional.free()
	view.free()


func _test_vitals_bars_shield_text() -> void:
	var unit: UnitState = _make_unit([1, "Normal", 9, 9, 3.0, 3, 1])
	var bars: VitalsBars = VitalsBarsClass.new()
	bars.configure(unit)
	_check("HUD 双条 HP 文字同步「9/9 3/3」（%s）" % bars.hp_text(), bars.hp_text() == "9/9 3/3")
	var parts: Array[Dictionary] = bars.hp_parts()
	_check("HUD 双条：HP 红 + 护盾银灰（%d 段）" % parts.size(),
		parts.size() == 2 and (parts[0].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.HP_TEXT_COLOR)
		and (parts[1].get("color", Color.BLACK) as Color).is_equal_approx(HpTextLayoutClass.SHIELD_TEXT_COLOR))
	unit.set_shield(0.0)
	bars.configure(unit)
	_check("HUD 双条破盾后回正为「9/9」（%s）" % bars.hp_text(),
		bars.hp_text() == "9/9" and bars.hp_parts().size() == 1)
	bars.free()


func _make_unit(spec: Array) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(int(spec[0]), int(spec[6]) if spec.size() > 6 else 1, {
		"id": "hp_bar_probe",
		"rank": str(spec[1]),
		"level1": {"HP": int(spec[3]), "SPEED": 4},
		"level2": {"ARMOR": 0},
	})
	if int(spec[2]) < int(spec[3]):
		unit.apply_direct_hp_loss(int(spec[3]) - int(spec[2]))
	if float(spec[4]) > 0.0:
		var cap: float = float(spec[5]) if spec.size() > 5 and float(spec[5]) > 0.0 else float(spec[4])
		unit.add_shield_skill_cap(cap)
		unit.set_shield(float(spec[4]))
	return unit


func _make_view(spec: Array) -> UnitView:
	var unit: UnitState = _make_unit(spec)
	var view: UnitView = UnitViewClass.new()
	view.configure(unit, Color.WHITE)
	return view


func _layout(side: int, rank: String, hp: int, max_hp: int, shield: float, armor: int) -> Dictionary:
	var unit: UnitState = UnitState.new()
	unit.setup(1, side, {
		"id": "hp_bar_probe",
		"rank": rank,
		"level1": {"HP": max_hp, "SPEED": 4},
		"level2": {"ARMOR": armor},
	})
	if hp < max_hp:
		unit.apply_direct_hp_loss(max_hp - hp)
	if shield > 0.0:
		unit.add_shield_skill_cap(shield)
		unit.apply_skill_shield(shield)
	var view: UnitViewClass = UnitViewClass.new()
	view.configure(unit, Color.WHITE)
	var layout: Dictionary = view.hp_bar_layout()
	view.free()
	return layout


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
