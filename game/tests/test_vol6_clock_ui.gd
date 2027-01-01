extends SceneTree
## 第六章作乱：顶部时钟计量槽（V2 红/铁锈/金，无生图刻度）守卫：
##   · 样式文件 data/ui/riot_clock_style.json / 蒙版 / 素材清单 key 与 provenance（由 test_ui_asset_catalog 深查，这里查可运行）
##   · RiotClockBar 真节点：非作乱关隐藏；作乱关显示；下方数字 X/12；填充比例 = 剩余/总回合，每回合 1/12 收缩
##   · 唯一来源 = clear_rule.rounds - (round_number - 1)；12 回合走完归零（与 LevelClearRule.RIOT 强制结算同源）
##   · BossBarFrameView 蒙版/填充接线：hp_frac 同步、mask_tex 可加载、颜色红/铁锈/金

const RiotClockBarClass = preload("res://scripts/ui/battle/riot_clock_bar.gd")
const LEVEL_PATH: String = "res://data/maps/winter_palace_plaza.json"
const STYLE_PATH: String = "res://data/ui/riot_clock_style.json"
const MASK_PATH: String = "res://data/ui/riot_clock_masks/riot_clock_window.png"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _run() -> void:
	print("=== 第六章作乱：时钟计量槽 V2 守卫 ===")
	var style_doc: Dictionary = ConfigLoader.read_json(STYLE_PATH)
	var style: Dictionary = style_doc.get("style", {}) as Dictionary
	_check("样式文件存在且 schema_version=1 / style 齐全", int(style_doc.get("schema_version", 0)) == 1 and not style.is_empty())
	_check("外框 key=riot.clock_frame / 蒙版路径正确 / 900 宽 / 参考宽 520",
		str(style.get("frame_texture_key", "")) == "riot.clock_frame"
		and str(style.get("window_mask_path", "")) == MASK_PATH
		and is_equal_approx(float(style.get("frame_width", 0.0)), 900.0)
		and is_equal_approx(float(style.get("reference_width", 0.0)), 520.0))
	var bar_rect: Dictionary = style.get("bar_rect", {}) as Dictionary
	_check("bar_rect 有效（x=%.2f y=%.2f w=%.2f h=%.2f）" % [
		float(bar_rect.get("x", 0.0)), float(bar_rect.get("y", 0.0)),
		float(bar_rect.get("w", 0.0)), float(bar_rect.get("h", 0.0))],
		float(bar_rect.get("w", 0.0)) > 200.0 and float(bar_rect.get("h", 0.0)) > 10.0)
	var hp_fill: Array = style.get("hp_fill", []) as Array
	var lost_fill: Array = style.get("lost_fill", []) as Array
	_check("填充=革命红渐变 #D2352C→#7E1D1A；已损失=暗铁黑 #1E1412→#120C0A（红/铁锈/金，无紫）",
		hp_fill.size() == 2 and str(hp_fill[0]).to_upper() == "#D2352C" and str(hp_fill[1]).to_upper() == "#7E1D1A"
		and lost_fill.size() == 2 and str(lost_fill[0]).to_upper() == "#1E1412" and str(lost_fill[1]).to_upper() == "#120C0A")
	var frame_tex: Texture2D = load("res://assets/ui/riot/clock_frame.png") as Texture2D
	var mask_tex: Texture2D = load(MASK_PATH) as Texture2D
	_check("外框 2100×400 / 窗口蒙版 2100×400 可加载", frame_tex != null and frame_tex.get_size() == Vector2(2100, 400)
		and mask_tex != null and mask_tex.get_size() == Vector2(2100, 400))
	# 蒙版包围盒与 bar_rect 对应（reference_width=520 坐标系）
	var mask_img: Image = mask_tex.get_image() if mask_tex != null else null
	var used: Rect2i = mask_img.get_used_rect() if mask_img != null else Rect2i()
	var f: float = 520.0 / 2100.0
	_check("蒙版包围盒换算后与 style.bar_rect 一致（%s vs %s）" % [str(used), str(bar_rect)],
		used.size.x > 0 and absf(float(used.position.x) * f - float(bar_rect.get("x", -99.0))) <= 0.6
		and absf(float(used.position.y) * f - float(bar_rect.get("y", -99.0))) <= 0.6
		and absf(float(used.size.x) * f - float(bar_rect.get("w", -99.0))) <= 0.6
		and absf(float(used.size.y) * f - float(bar_rect.get("h", -99.0))) <= 0.6)

	# 真实装配
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(LEVEL_PATH, balance, registry)
	_check("关卡装配无错", not scenario.has_errors())
	if scenario.has_errors():
		_quit()
		return
	var session: BattleSession = scenario.make_session()
	var level: Dictionary = ConfigLoader.read_json(LEVEL_PATH)
	var rule: LevelClearRule = LevelClearRule.from_level(level)
	session.set_clear(rule)

	# 非作乱关 → 隐藏（用 annihilation 临时替换验证）
	var saved_rule: LevelClearRule = session.clear_rule
	session.set_clear(LevelClearRule.from_data({"type": "annihilation"}))
	var bar_hidden: RiotClockBar = RiotClockBarClass.new()
	root.add_child(bar_hidden)
	bar_hidden.setup(session)
	_check("非作乱关（annihilation）计量槽隐藏且不报错", not bar_hidden.visible and bar_hidden.errors.is_empty())
	bar_hidden.queue_free()
	session.set_clear(saved_rule)

	# 作乱关：真节点 + 样式 + 蒙版 + 文字
	var bar: RiotClockBar = RiotClockBarClass.new()
	root.add_child(bar)
	bar.setup(session)
	_check("作乱关：计量槽可见、样式读取无错误、帧视图与蒙版就位",
		bar.visible and bar.errors.is_empty() and bar.frame_view != null and bar.tick_label != null and bar.score_label != null)
	_check("初始第 1 回合：数字刻度 12/12，填充 1.0，已砸价值 0 / 150（%s / %s）" % [bar.tick_text(), bar.score_text()],
		bar.tick_text() == "12/12" and is_equal_approx(bar.fill_fraction(), 1.0)
		and bar.score_text() == "已砸价值 0 / 150" and is_equal_approx(bar.remaining_ticks() / 12.0, 1.0))
	var mask_info: Dictionary = bar.frame_view.mask_info() if bar.frame_view != null else {}
	var fill_ok: bool = str(mask_info.get("mask_path", "")) == MASK_PATH 		and mask_info.get("mask_tex", null) != null 		and is_equal_approx(float(mask_info.get("hp_frac", -1.0)), 1.0) 		and bar.frame_view.progress().x == 1.0
	_check("BossBarFrameView 接线：蒙版贴图已加载 + hp_frac=1.0 + 填充在整图之下", fill_ok and bool(mask_info.get("show_behind_parent", false)))
	var plan: Dictionary = bar.frame_view.render_plan() if bar.frame_view != null else {}
	var frame_rect: Rect2 = plan.get("frame_rect", Rect2()) as Rect2
	var hp_rect: Rect2 = plan.get("hp_rect", Rect2()) as Rect2
	_check("渲染计划：900×171.43 等比不拉伸（%.2f×%.2f），满格填充=窗口宽度（%.2f）" % [
		frame_rect.size.x, frame_rect.size.y, hp_rect.size.x],
		is_equal_approx(frame_rect.size.x, 900.0) and absf(frame_rect.size.y - 900.0 * 400.0 / 2100.0) < 0.05
		and absf(hp_rect.size.x - float(bar_rect.get("w", 0.0)) * 900.0 / 520.0) < 0.2)

	# 逐大回合推进：11/12 … 1/12，第 12 回合结束到 0/12；填充同步 1/12 步进
	var step_ok: bool = true
	var step_reports: Array[String] = []
	var final_state: int = -1
	for r: int in range(2, 14):
		session._start_new_round()
		if r == 13:
			# 真实流程：新回合后 advance 循环开头会走 _check_battle_over（作乱回合耗尽强制结算）
			final_state = session.advance()
		bar.refresh()
		var remaining: int = maxi(0, 12 - (r - 1))
		var want_text: String = "%d/12" % remaining
		if bar.tick_text() != want_text or not is_equal_approx(bar.fill_fraction(), float(remaining) / 12.0):
			step_ok = false
		if bar.frame_view != null and not is_equal_approx(float(bar.frame_view.progress().x), float(remaining) / 12.0):
			step_ok = false
		step_reports.append("%d→%s(%.3f)" % [r, bar.tick_text(), bar.fill_fraction()])
	_check("大回合 2..13 数字与填充同步：11/12→…→1/12→0/12（%s）" % " ".join(step_reports.slice(0, 4)) + " … " + step_reports[step_reports.size() - 1],
		step_ok and bar.tick_text() == "0/12" and is_equal_approx(bar.fill_fraction(), 0.0))
	_check("第 13 回合（12 回耗尽）：advance 触发强制结算，作乱判定为失败（state=%d over=%s outcome=%s）" % [
		final_state, str(session.is_over()), str(rule.outcome(session.clear_context()))],
		final_state == BattleSession.State.BATTLE_OVER and session.is_over()
		and rule.outcome(session.clear_context()) == "defeat"
		and session.clear_context().get("score", 0) == 0)
	# 读档/重试同源：单独新 session 在第 5 回合时显示 8/12（不依赖旧 bar 的缓存）
	var session2: BattleSession = scenario.make_session()
	session2.set_clear(rule)
	for r2: int in range(2, 6):
		session2._start_new_round()
	var bar2: RiotClockBar = RiotClockBarClass.new()
	root.add_child(bar2)
	bar2.setup(session2)
	_check("新会话第 5 回合：显示 8/12 + 填充 8/12（同源计算，不依赖旧状态）",
		bar2.tick_text() == "8/12" and is_equal_approx(bar2.fill_fraction(), 8.0 / 12.0))
	bar2.queue_free()

	# 结算页通用文字（作乱复用同一份 BattleResultLayer）
	var result_layer: BattleResultLayer = BattleResultLayer.new()
	result_layer.setup(root)
	result_layer.build_ui()
	result_layer.show_custom_result("作乱成功", "砸毁价值 150 / 150 分", "用时 6 / 12 回合", true, true)
	_check("BattleResultLayer.show_custom_result：标题/分数/回合文字 + 胜利用『继续』可见",
		result_layer.shown and result_layer.layer != null and result_layer.layer.visible
		and result_layer.title_label != null and result_layer.title_label.text == "作乱成功"
		and result_layer.score_label != null and result_layer.score_label.text == "砸毁价值 150 / 150 分"
		and result_layer.tier_label != null and result_layer.tier_label.text == "用时 6 / 12 回合"
		and result_layer.continue_button != null and result_layer.continue_button.visible)
	result_layer.show_custom_result("作乱结束", "砸毁价值 89 / 150 分", "用时 12 / 12 回合", false, false)
	_check("作乱失败：标题『作乱结束』，『继续』隐藏（只留重玩）",
		result_layer.title_label.text == "作乱结束" and not result_layer.continue_button.visible)
	if result_layer.layer != null:
		result_layer.layer.queue_free()
	bar.queue_free()
	_quit()


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
