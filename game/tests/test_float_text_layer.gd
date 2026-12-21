extends SceneTree
## 飘字层 FloatTextLayer 验收（新套件，2026-12-14）。
##
## 三层断言：
##   ① 组件目录：8 个组件（7 种飘字 + OVERWATCH 定时标签）都能造出来，id 与 TEXT_IDS 一一对应；
##   ② 行为清单 golden：每种战斗事件 → 显示什么字（含「0 伤害 / 总伤害事件不出字」），
##      以及生命周期（上飘 / 淡出 / 到期清理 / 上限 / 同点错开 / OVERWATCH 重置不叠加）；
##   ③ 退役守卫：旧入口（BattleFx.handle_event / spawn_miss / DamagePopup / UnitView 的 OVERWATCH 计时）
##      必须已经不存在，触发点必须挂在飘字层上 —— 防止「改到一半留下两套」。

const DIR: String = "res://scripts/ui/battle/"

var _checks: int = 0
var _failures: int = 0
var _layer: FloatTextLayer = null


func _initialize() -> void:
	print("=== 飘字层 FloatTextLayer ===")
	_layer = FloatTextLayer.new()
	get_root().add_child(_layer)
	_test_catalog()
	_test_event_texts()
	_test_ignored_events()
	_test_lifetime()
	_test_stagger()
	_test_cap()
	_test_overwatch()
	_test_wiring_and_retired()
	_layer.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_catalog() -> void:
	var samples: Array[FloatTextComponent] = FloatTextComponents.samples()
	_check("组件样本 11 个（实际 %d）" % samples.size(), samples.size() == 11)
	_check("TEXT_IDS 也是 11 个（实际 %d）" % FloatTextComponents.TEXT_IDS.size(),
		FloatTextComponents.TEXT_IDS.size() == 11)
	var ids: Array[StringName] = []
	var texts: Array[String] = []
	for component: FloatTextComponent in samples:
		ids.append(component.id)
		texts.append(component.text)
		_check("组件 %s 的文案非空" % component.id, not component.text.is_empty())
		_check("组件 %s 的寿命 > 0" % component.id, component.lifetime > 0.0)
	var unique_ids: Dictionary = {}
	for id: StringName in ids:
		unique_ids[id] = true
	_check("11 个组件 id 互不重复（实际 %d）" % unique_ids.size(), unique_ids.size() == 11)
	var unique_texts: Dictionary = {}
	for text: String in texts:
		unique_texts[text] = true
	_check("11 个组件文案互不重复（实际 %d）" % unique_texts.size(), unique_texts.size() == 11)
	var listed: Dictionary = {}
	for id: StringName in FloatTextComponents.TEXT_IDS:
		listed[id] = true
	var missing: Array[String] = []
	for id: StringName in unique_ids.keys():
		if not listed.has(id):
			missing.append(str(id))
	_check("每个组件都登记在 TEXT_IDS（漏登记：%s）" % str(missing), missing.is_empty())
	var ow: FloatTextComponent = FloatTextComponents.overwatch()
	_check("OVERWATCH 是定时标签（不飘）", is_zero_approx(ow.rise_speed))
	_check("OVERWATCH 文案 = OVERWATCH", ow.text == "OVERWATCH")
	_check("伤害与治疗的配色不同（不会看错）",
		FloatTextComponents.damage(1.0).color != FloatTextComponents.heal(1.0).color)


## 行为清单：事件 → 文案（逐条钉住，这就是旧 BattleFx 的行为 golden）
func _test_event_texts() -> void:
	_layer.clear_texts()
	_check("初始没有飘字", _layer.text_count() == 0)
	var cases: Array = [
		[BattleEvent.Kind.SHOT_RESOLVED, 12.0, "hit", "-12"],
		[BattleEvent.Kind.HEALED, 5.0, "", "+5"],
		[BattleEvent.Kind.HEDIFF_DAMAGE, 2.0, "hediff", "-2"],
		[BattleEvent.Kind.ARMOR_PIERCED, 3.0, "", "破甲 -3"],
		[BattleEvent.Kind.SHIELD_BROKEN, 0.0, "", "破盾"],
		[BattleEvent.Kind.SHIELD_DAMAGED, 4.0, "shield_damage", "-4"],
		[BattleEvent.Kind.ARMOR_BLOCKED, 0.0, "armor_block", "BLOCK"],
		[BattleEvent.Kind.UNIT_DOWNED, 0.0, "", "倒地"],
		[BattleEvent.Kind.UNIT_DIED, 0.0, "", "阵亡"],
	]
	for case: Array in cases:
		var ok: bool = _layer.on_event(int(case[0]), float(case[1]), Vector2(100, 100), str(case[2]))
		_check("事件 %d 出字「%s」（实际「%s」）" % [int(case[0]), str(case[3]), _layer.last_text()],
			ok and _layer.last_text() == str(case[3]))
		_layer.tick(2.0)
	_check("逐发 miss 出 MISS", _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 0.0, Vector2.ZERO, "miss")
		and _layer.last_text() == "MISS")
	# 护盾削减：银灰色 -X（与 HP 红色飘字区分；绝不能显示 MISS）
	_layer.clear_texts()
	var shield_ok: bool = _layer.on_event(BattleEvent.Kind.SHIELD_DAMAGED, 3.0, Vector2(100, 100), "shield_damage")
	var shield_color: Color = (_layer.entries()[0]["color"] as Color) if _layer.text_count() == 1 else Color.BLACK
	_check("护盾削减出银灰「-3」（实际「%s」，r=%.2f g=%.2f b=%.2f）" % [_layer.last_text(), shield_color.r, shield_color.g, shield_color.b],
		shield_ok and _layer.last_text() == "-3" and shield_color.r > 0.65 and shield_color.g > 0.65
		and shield_color.b > 0.70 and absf(shield_color.r - shield_color.g) < 0.08 and shield_color.b >= shield_color.r)
	_check("护盾削减不是 MISS", _layer.last_text() != "MISS")
	# 护甲完全吸收：银白色 BLOCK（走同一飘字层/组件目录，不是 MISS / 不是红字）
	_layer.clear_texts()
	var block_ok: bool = _layer.on_event(BattleEvent.Kind.ARMOR_BLOCKED, 0.0, Vector2(100, 100), "armor_block")
	var block_color: Color = (_layer.entries()[0]["color"] as Color) if _layer.text_count() == 1 else Color.BLACK
	_check("护甲格挡出银白色 BLOCK（实际「%s」，r=%.2f g=%.2f b=%.2f）" % [
		_layer.last_text(), block_color.r, block_color.g, block_color.b],
		block_ok and _layer.last_text() == "BLOCK" and block_color.r > 0.8 and block_color.g > 0.8
		and block_color.b > 0.85 and block_color.b >= block_color.r and block_color.b >= block_color.g)
	_layer.tick(2.0)
	_layer.tick(2.0)
	_layer.clear_texts()
	_check("0 护盾削减不出字", not _layer.on_event(BattleEvent.Kind.SHIELD_DAMAGED, 0.0, Vector2.ZERO, "shield_damage"))
	# T11 飘字收口：技能/近战/区域/反击等非逐发伤害的 DAMAGE_DEALT 走同一飘字模块
	for skill_text: String in ["slam", "slam_hit", "crowbar", "whirlwind", "terrain_push", "retaliate", "area_strike", "splitter:1", "flail:2"]:
		var skill_ok: bool = _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 6.0, Vector2(120, 90), skill_text)
		_check("技能伤害 DAMAGE_DEALT（%s）出字「-6」（实际「%s」）" % [skill_text, _layer.last_text()],
			skill_ok and _layer.last_text() == "-6")
		_layer.tick(2.0)
	_layer.clear_texts()
	_check("on_miss 与逐发 miss 同一条路", _layer.on_miss(Vector2.ZERO) and _layer.last_text() == "MISS")
	_layer.clear_texts()
	# 技能施放：蓝字「技能：【技能名】」
	var skill_ok: bool = _layer.on_event(BattleEvent.Kind.SKILL_USED, 0.0, Vector2(140, 90), "绷带")
	_check("SKILL_USED 出字（%s）" % _layer.last_text(),
		skill_ok and _layer.last_text() == "技能：【绷带】")
	_check("最近显示账本记下了技能飘字", _layer.recent_texts().has("技能：【绷带】"))
	var skill_color: Color = (_layer.entries()[0]["color"] as Color)
	_check("技能飘字是蓝字（r=%.2f g=%.2f b=%.2f）" % [skill_color.r, skill_color.g, skill_color.b],
		skill_color.b > skill_color.r and skill_color.b > 0.7)
	_layer.clear_texts()
	_check("技能名为空时不出字", not _layer.on_event(BattleEvent.Kind.SKILL_USED, 0.0, Vector2.ZERO, ""))
	_check("空技能名后仍然没有飘字", _layer.text_count() == 0)


## 不该出字的事件：0 伤害 / 负伤害 / 总伤害事件 / 0 破甲 / 0 治疗 / 无关事件
func _test_ignored_events() -> void:
	_layer.clear_texts()
	_check("0 伤害不出字", not _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 0.0, Vector2.ZERO, "hit"))
	_check("负伤害不出字", not _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, -5.0, Vector2.ZERO, "hit"))
	_check("开火汇总 DAMAGE_DEALT（attack）不重复出字", not _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 9.0, Vector2.ZERO, "attack"))
	_check("火箭汇总 DAMAGE_DEALT（rocket_burst）不重复出字", not _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 9.0, Vector2.ZERO, "rocket_burst"))
	_check("借机攻击汇总 DAMAGE_DEALT（opportunist）不重复出字", not _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 9.0, Vector2.ZERO, "opportunist"))
	_check("0 伤害的 DAMAGE_DEALT 不出字", not _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 0.0, Vector2.ZERO, "slam"))
	_check("0 破甲不出字", not _layer.on_event(BattleEvent.Kind.ARMOR_PIERCED, 0.0, Vector2.ZERO))
	_check("0 治疗不出字", not _layer.on_event(BattleEvent.Kind.HEALED, 0.0, Vector2.ZERO))
	_check("0 持续伤害不出字", not _layer.on_event(BattleEvent.Kind.HEDIFF_DAMAGE, 0.0, Vector2.ZERO))
	_check("无关事件 MOVED 不出字", not _layer.on_event(BattleEvent.Kind.MOVED, 0.0, Vector2.ZERO))
	_check("这些调用之后仍然没有飘字", _layer.text_count() == 0)
	_check("事件记账在（handled_kinds 非空）", not _layer.handled_kinds.is_empty())


func _test_lifetime() -> void:
	_layer.clear_texts()
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 7.0, Vector2(40, 40), "hit")
	var entries: Array[Dictionary] = _layer.entries()
	_check("入层 1 条", entries.size() == 1)
	if entries.is_empty():
		return
	var start: Vector2 = entries[0]["pos"]
	_check("出生偏移 = 锚点上方 14px（%.1f）" % start.y, is_equal_approx(start.y, 40.0 - 14.0))
	_layer.tick(0.1)
	entries = _layer.entries()
	_check("0.1s 后仍在屏（寿命 0.9s）", entries.size() == 1)
	_check("上飘了（%.1f < %.1f）" % [(entries[0]["pos"] as Vector2).y, start.y],
		(entries[0]["pos"] as Vector2).y < start.y)
	_check("淡出中 alpha < 1（%.2f）" % float(entries[0]["alpha"]), float(entries[0]["alpha"]) < 1.0)
	_layer.tick(2.0)
	_check("到期后清掉", _layer.text_count() == 0)


## 同一出生点叠字：第二条往上错开（同帧两发伤害不会糊成一团）
func _test_stagger() -> void:
	_layer.clear_texts()
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 4.0, Vector2(80, 80), "hit")
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 6.0, Vector2(80, 80), "hit")
	var entries: Array[Dictionary] = _layer.entries()
	_check("同点两条都在（%d）" % entries.size(), entries.size() == 2)
	if entries.size() == 2:
		var y0: float = (entries[0]["pos"] as Vector2).y
		var y1: float = (entries[1]["pos"] as Vector2).y
		_check("第二条比第一条高一个错开档（%.1f 差 %.1f）" % [y0, y0 - y1],
			y0 - y1 > 1.0)
	_layer.clear_texts()


func _test_cap() -> void:
	for i: int in (FloatTextLayer.MAX_TEXTS + 10):
		_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 1.0, Vector2(i, 0), "hit")
	_check("上限 %d 条（实际 %d）" % [FloatTextLayer.MAX_TEXTS, _layer.text_count()],
		_layer.text_count() == FloatTextLayer.MAX_TEXTS)
	_layer.tick(3.0)
	_check("tick 后清空", _layer.text_count() == 0)


## OVERWATCH：定时标签（不飘、不叠加、到时间消失）
func _test_overwatch() -> void:
	_layer.clear_texts()
	_check("先没有 OVERWATCH", not _layer.has_overwatch_callout())
	var ok: bool = _layer.on_overwatch(Vector2(300, 200), 1.4)
	_check("OVERWATCH 显示成功", ok)
	_check("文案是 OVERWATCH（实际「%s」）" % _layer.last_text(), _layer.last_text() == "OVERWATCH")
	_check("has_overwatch_callout = true", _layer.has_overwatch_callout())
	_check("剩余时间 ≈ 1.4（实际 %.2f）" % _layer.overwatch_remaining(),
		is_equal_approx(_layer.overwatch_remaining(), 1.4))
	var pos0: Vector2 = _layer.entries()[0]["pos"]
	_layer.tick(0.5)
	_check("0.5s 后剩余 ≈ 0.9（实际 %.2f）" % _layer.overwatch_remaining(),
		is_equal_approx(_layer.overwatch_remaining(), 0.9))
	_check("OVERWATCH 不飘（位置不变）",
		(_layer.entries()[0]["pos"] as Vector2).is_equal_approx(pos0))
	# 再点一次：重置寿命、不叠第二条
	_layer.on_overwatch(Vector2(300, 200), 1.4)
	_check("重复点亮不叠加（仍 1 条，实际 %d）" % _layer.text_count(), _layer.text_count() == 1)
	_check("重复点亮把寿命重置回 1.4（实际 %.2f）" % _layer.overwatch_remaining(),
		is_equal_approx(_layer.overwatch_remaining(), 1.4))
	_layer.tick(2.0)
	_check("到期后 OVERWATCH 消失", not _layer.has_overwatch_callout())
	_check("到期后屏上清空", _layer.text_count() == 0)


## 退役守卫 + 接线守卫（防「两套并存」和「没人调用」）
func _test_wiring_and_retired() -> void:
	var fx: String = _read(DIR + "battle_fx.gd")
	_check("BattleFx 不再处理飘字（handle_event 已退役）", not fx.contains("func handle_event"))
	_check("BattleFx 不再有 spawn_miss（已退役）", not fx.contains("func spawn_miss"))
	_check("BattleFx 仍然管准星与弹道", fx.contains("func show_enemy_aim") and fx.contains("class Projectile"))
	_check("DamagePopup 文件已删除", not FileAccess.file_exists(DIR + "damage_popup.gd"))
	var view_src: String = _read(DIR + "unit_view.gd")
	_check("UnitView 不再有 OVERWATCH 计时（已退役）", not view_src.contains("show_overwatch_callout"))
	_check("UnitView 不再画 OVERWATCH 字（已退役）", not view_src.contains("_draw_overwatch_callout"))
	_check("UnitView 仍保留常态文字（HP 数字 / 倒计时）——不在飘字层",
		view_src.contains("_draw_hp_bar") and view_src.contains("_draw_death_countdown"))
	var presenter: String = _read(DIR + "battle_presenter.gd")
	_check("battle_presenter 把事件交给飘字层", presenter.contains("float_text.on_event("))
	_check("battle_presenter 有 4 个触发点（3 处事件 + 技能施放；实际 %d）" % presenter.count("float_text.on_event("),
		presenter.count("float_text.on_event(") == 4)
	_check("battle_presenter 处理了 SKILL_USED", presenter.contains("BattleEvent.Kind.SKILL_USED"))
	_check("battle_presenter 会把技能 id 说成人话", presenter.contains("_skill_display_name("))
	# 「任何单位使用技能」的唯一留痕点与来源标记（玩家点击 / AI 决策同一入口）
	var session_src: String = _read("res://scripts/core/battle_session.gd")
	_check("BattleSession.submit 发 SKILL_USED（唯一触发者）",
		session_src.contains("BattleEvent.Kind.SKILL_USED") and session_src.contains("func submit("))
	var action_src: String = _read("res://scripts/core/battle_action.gd")
	_check("BattleAction 基类持有 skill_id", action_src.contains("var skill_id: StringName"))
	var caster_src: String = _read(DIR + "battle_skill_caster.gd")
	_check("玩家技能动作打上 skill_id（来源标记）", caster_src.contains("action.skill_id = skill.id"))
	var ai_src: String = _read("res://scripts/core/ai/ai_skill_actions.gd")
	_check("AI 技能动作也打上 skill_id（另一侧同一条路）", ai_src.contains("action.skill_id = skill.id"))
	var shot: String = _read(DIR + "shot_presentation.gd")
	_check("shot_presentation 发 OVERWATCH 给飘字层", shot.contains("float_text.on_overwatch("))
	_check("shot_presentation 的未命中走飘字层", shot.contains("float_text.on_miss("))
	var intents: String = _read(DIR + "battle_intents.gd")
	_check("battle_intents 不再兜底 on_miss（MISS 只由逐发 SHOT_RESOLVED 产生，防止双 MISS）",
		not intents.contains("float_text.on_miss("))
	var hud: String = _read(DIR + "battle_hud.gd")
	_check("BattleHud 装配飘字层", hud.contains("FloatTextLayer.new()"))
	var scene: String = _read(DIR + "battle_scene.gd")
	_check("BattleScene 暴露飘字层", scene.contains("float_text = hud.float_text"))
	# 所有画文字的地方只准在这两处（飘字层 + UnitView 常态）
	var offenders: Array[String] = []
	for file_name: String in ["battle_fx.gd", "board_view.gd", "battle_board_presenter.gd",
			"battle_wave_presenter.gd", "shot_presentation.gd", "battle_intents.gd",
			"battle_presenter.gd", "battle_unit_views.gd"]:
		if _read(DIR + file_name).contains("draw_string"):
			offenders.append(file_name)
	_check("除飘字层 / UnitView 外没有别处 draw_string 画小人文字（%s）" % str(offenders),
		offenders.is_empty())


func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
