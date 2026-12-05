extends SceneTree
## 血条布局契约（用户 2026-12-05 指定）：
##   - 贴图按档位选：我方/普通 = HPBar，精英 = HPBar_Elite，铭记 = HPBar_Inscribe，BOSS = HPBar_Boss；
##   - 护盾与血条**共享同一段宽度**：护盾接在血条右侧，永远可见（hp:(hp+shield) 比例）；
##   - 护甲（固定伤害减免）单独暴露给绘制层，画在框外右侧的银盾里。
##
## 运行：godot --headless --path game -s res://tests/test_ui_hp_bar.gd

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 血条布局契约 ===")
	_check("普通我方：满血整条绿", _layout(0, "Normal", 4, 4, 0.0, 0)["hp_frac"] == 1.0)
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
	_check("铭记敌人用 Inscribe 框", str(_layout(1, "Inscribe", 9, 9, 0.0, 0)["frame"]) == "Inscribe")
	_check("BOSS 用 Boss 框", str(_layout(1, "Boss", 9, 9, 0.0, 0)["frame"]) == "Boss")
	var empty: Dictionary = _layout(0, "Normal", 0, 4, 0.0, 0)
	_check("空血：条里没有绿色（%.2f）" % float(empty["hp_frac"]), float(empty["hp_frac"]) <= 0.001)
	_check("空血但有护盾：护盾仍看得见（%.2f）" % float(_layout(0, "Normal", 0, 4, 6.0, 0)["shield_frac"]),
		float(_layout(0, "Normal", 0, 4, 6.0, 0)["shield_frac"]) > 0.99)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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
