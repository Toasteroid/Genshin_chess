extends SceneTree
## UI-10 验收：右方信息面板（BattleInfoPanel）。
##
## 覆盖：显示名/HP/WILL/AP、武器与弹药、装备、Hediff；武器/装备默认收缩，Hediff 默认展开；
## 选中敌人时额外显示开火预判。

const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3_arena.json"
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 右方信息面板（UI-10）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(SCENARIO_PATH, balance, registry)
	if scenario == null or scenario.has_errors():
		_check("场景装配成功", false)
		print("检查 %d 项，失败 %d 项" % [_checks, _failures])
		quit(1)
		return
	var panel: BattleInfoPanel = BattleInfoPanel.new()
	panel.configure(scenario)
	var ally: UnitState = scenario.unit_by_id(1)
	var foe: UnitState = scenario.unit_by_id(11)
	_test_empty(panel)
	_test_current(panel, scenario, ally)
	_test_sections(panel)
	_test_target_and_preview(panel, scenario, balance, ally, foe)
	_test_combo_line(panel, scenario)
	panel.free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)




## 连击提示（用户 2026-11-24 指定）：来自**武器效果 combo**（bow_01）。
## 有欠账时面板必须写「XX：可额外追击敌人 N 次」；打完后 / 切人后消失。
func _test_combo_line(panel: BattleInfoPanel, scenario: BattleScenario) -> void:
	var ally: UnitState = scenario.unit_by_id(1)
	var other: UnitState = scenario.unit_by_id(2)
	# 有欠账
	ally.grant_combo_shot()
	panel.set_current(ally)
	var text: String = "\n".join(panel.lines())
	_check("有连击欠账时，面板写明「可额外追击敌人 1 次」（实际含？%s）" % str(text.contains("可额外追击敌人 1 次")),
		text.contains("可额外追击敌人 1 次"))
	_check("连击行带上角色名（%s）" % panel.title_text(), text.contains(panel.title_text() + "：可额外追击"))
	# 用掉后消失
	ally.consume_combo_shot()
	panel.set_current(ally)
	_check("连击用掉后，面板不再显示追击提示",
		not "\n".join(panel.lines()).contains("：可额外追击敌人"))
	# 切人后消失（欠账在别人身上时不显示）
	ally.grant_combo_shot()
	panel.set_current(other)
	_check("切到没有欠账的单位，面板不显示追击提示",
		not "\n".join(panel.lines()).contains("可额外追击"))
	ally.clear_combo_shots()


func _test_empty(panel: BattleInfoPanel) -> void:
	var text: String = "\n".join(panel.lines())
	_check("没有单位时给出明确提示", text.contains("暂无单位"))
	_check("没有单位时标题为空", panel.title_text().is_empty())


func _test_current(panel: BattleInfoPanel, scenario: BattleScenario, ally: UnitState) -> void:
	panel.set_current(ally)
	var text: String = "\n".join(panel.lines())
	# 不写死中文名：用户随时会填/改角色名，断言只要求「标题里出现配置里的名字」
	_check("标题是单位名（%s）" % panel.title_text(),
		panel.title_text().contains(scenario.name_of(ally.unit_id)))
	_check("标题带单位 id（%s）" % panel.title_text(), panel.title_text().contains("u1"))
	_check("显示当前角色分段", text.contains("当前角色"))
	_check("HP 写成 当前/上限", text.contains("HP %d/%d" % [ally.get_hp(), ally.get_max_hp()]))
	_check("WILL 写成 当前/上限（用真实满值）",
		text.contains("WILL %d/%d" % [int(round(ally.get_will())), int(round(ally.get_will_max()))]))
	_check("显示 AP", text.contains("AP %d" % ally.get_ap()))
	# 2026-12-27 皮肤层接入：卡片实际样式来自 BattleStyle（值由样式金标对拍兜底）
	var seen_battle: bool = false
	var seen_unit: bool = false
	for node: Node in panel.find_children("*", "PanelContainer", true, false):
		var st: StyleBoxTexture = (node as PanelContainer).get_theme_stylebox("panel") as StyleBoxTexture
		if st == null or st.texture == null:
			continue
		var tex_path: String = st.texture.resource_path
		if tex_path.ends_with("panel_info_battle.png"):
			seen_battle = true
		elif tex_path.ends_with("panel_info_unit.png"):
			seen_unit = true
	var battle_st: StyleBoxTexture = BattleStyleClass.info_card_style(BattleStyleClass.INFO_CARD_BATTLE)
	var battle_ok: bool = battle_st != null and battle_st.texture != null \
		and battle_st.texture.resource_path.ends_with("panel_info_battle.png")
	_check("卡片样式来自 BattleStyle 装饰卡片入口（battle/unit 纹理）", seen_unit and (seen_battle or battle_ok))


func _test_sections(panel: BattleInfoPanel) -> void:
	_check("武器默认收缩", panel.is_collapsed(BattleInfoPanel.SECTION_WEAPON))
	_check("装备默认收缩", panel.is_collapsed(BattleInfoPanel.SECTION_EQUIP))
	_check("Hediff 默认展开（剩余回合可见）", not panel.is_collapsed(BattleInfoPanel.SECTION_HEDIFF))
	var collapsed_text: String = "\n".join(panel.lines())
	_check("收缩时显示 ▸ 且不展示内容",
		collapsed_text.contains("▸ 武器") and not collapsed_text.contains("主武器："))

	panel.toggle_section(BattleInfoPanel.SECTION_WEAPON)
	_check("点开后不再收缩", not panel.is_collapsed(BattleInfoPanel.SECTION_WEAPON))
	var opened: String = "\n".join(panel.lines())
	_check("展开后显示 ▾", opened.contains("▾ 武器"))
	_check("展开后列出主武器（含名称与弹药）",
		opened.contains("主武器：") and opened.contains("西风猎弓"))
	_check("展开后列出副武器槽位", opened.contains("副武器："))
	panel.toggle_section(BattleInfoPanel.SECTION_WEAPON)
	_check("再点一次收回去", panel.is_collapsed(BattleInfoPanel.SECTION_WEAPON))


func _test_target_and_preview(panel: BattleInfoPanel, scenario: BattleScenario,
		balance: CombatBalance, ally: UnitState, foe: UnitState) -> void:
	panel.set_target(foe)
	var text: String = "\n".join(panel.lines())
	_check("显示选中目标分段", text.contains("选中目标"))
	_check("目标块也显示它自己的 HP", text.contains("HP %d/%d" % [foe.get_hp(), foe.get_max_hp()]))

	var preview: AttackPreview = AttackPreview.compute(
		ally, foe, scenario.main_weapon_of(ally.unit_id), scenario.grid, balance)
	panel.set_preview(preview)
	var with_preview: String = "\n".join(panel.lines())
	_check("选中目标且有预判时显示「开火预判」", with_preview.contains("开火预判"))
	_check("预判块里出现「射程外」或「命中」字样",
		with_preview.contains("射程外") or with_preview.contains("命中"))
	_check("预判块写明了当前距离", with_preview.contains("当前 %d 格" % preview.grid_distance) or with_preview.contains("距离 %d 格" % preview.distance))

	# UI-11：逐项推导分段（默认收缩，点开才列每一项怎么算；2026-11-25 由「数值来源」改名）
	_check("有预判时出现「每一项怎么算」分段", with_preview.contains("每一项怎么算"))
	_check("默认收缩时不展示公式细节",
		not with_preview.contains("距离系数") and not with_preview.contains("每发伤害"))
	panel.toggle_section(BattleInfoPanel.SECTION_SOURCES)
	var opened_sources: String = "\n".join(panel.lines())
	_check("展开后列出闪避来源", opened_sources.contains("闪避"))
	_check("展开后列出距离系数与命中构成",
		opened_sources.contains("距离系数") and opened_sources.contains("每发伤害"))
	panel.toggle_section(BattleInfoPanel.SECTION_SOURCES)

	panel.set_target(null)
	var cleared: String = "\n".join(panel.lines())
	_check("取消目标后不再显示目标块", not cleared.contains("选中目标"))
	_check("取消目标后也清掉了预判", not cleared.contains("开火预判"))


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
