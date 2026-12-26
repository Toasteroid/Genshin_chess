extends SceneTree
## 剧本表现层守卫（headless Control）：台词显隐、推进、SKIP、要求提示、剧情背景。
## 2026-12-27：皮肤层解耦——真实 StoryView 的目标面板/完成按钮/标题卡实际样式来自 BattleStyle。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 剧本表现层（StoryView）===")
	var view: StoryView = StoryView.new()
	get_root().add_child(view)
	await process_frame
	_check("初始不忙", not view.is_busy())
	_check("初始没有目标提示", not view.has_objective())
	_check("初始没有剧情背景", not view.has_background())
	var objective_style: StyleBoxFlat = view._objective_panel.get_theme_stylebox("panel") as StyleBoxFlat
	var want_objective: StyleBoxFlat = BattleStyleClass.story_objective_panel_style()
	_check("目标提示面板实际样式来自 BattleStyle 皮肤入口（bg/边/阴影/圆角）",
		objective_style != null and objective_style.bg_color.is_equal_approx(want_objective.bg_color)
		and objective_style.border_color.is_equal_approx(want_objective.border_color)
		and objective_style.shadow_color.is_equal_approx(want_objective.shadow_color)
		and objective_style.shadow_size == want_objective.shadow_size
		and objective_style.corner_radius_top_left == want_objective.corner_radius_top_left)
	var done_style: StyleBoxFlat = view._objective_done.get_theme_stylebox("normal") as StyleBoxFlat
	var want_done: StyleBoxFlat = BattleStyleClass.story_objective_button_style("normal")
	_check("「完成」按钮实际样式来自 BattleStyle 皮肤入口（bg/边/内边距）",
		done_style != null and done_style.bg_color.is_equal_approx(want_done.bg_color)
		and done_style.border_color.is_equal_approx(want_done.border_color)
		and is_equal_approx(done_style.content_margin_left, want_done.content_margin_left))
	var title_style: StyleBoxFlat = view._title_card_panel.get_theme_stylebox("panel") as StyleBoxFlat
	var want_title: StyleBoxFlat = BattleStyleClass.story_title_card_style()
	_check("开场标题卡实际样式来自 BattleStyle 皮肤入口（bg/红边/阴影）",
		title_style != null and title_style.bg_color.is_equal_approx(want_title.bg_color)
		and title_style.border_color.is_equal_approx(want_title.border_color)
		and title_style.shadow_color.is_equal_approx(want_title.shadow_color)
		and title_style.shadow_size == want_title.shadow_size)

	var advanced: Array = []
	var busy_log: Array = []
	view.advance_requested.connect(func() -> void: advanced.append(true))
	view.busy_changed.connect(func(busy: bool) -> void: busy_log.append(busy))

	view.show_line("沃雅妮莎", "你觉得，至冬有几个冬天？")
	_check("说话后变忙", view.is_busy())
	_check("说话人正确（%s）" % view.current_speaker(), view.current_speaker() == "沃雅妮莎")
	_check("台词正确", view.current_text().begins_with("你觉得"))
	view.advance()
	_check("推进后不忙", not view.is_busy())
	_check("推进后发过信号", advanced.size() == 1)
	_check("busy 变化被记录（%s）" % str(busy_log), busy_log == [true, false])

	# 旁白：没有说话人/头像
	view.show_line("", "已然是新基捷城的春日……")
	_check("旁白没有说话人", not view.has_objective() and view.current_speaker().is_empty())
	view.advance()

	# 要求提示
	view.show_objective("按 F：接过糖果")
	_check("显示要求提示", view.has_objective() and view.objective_text() == "按 F：接过糖果")
	view.hide_objective()
	_check("清掉要求提示", not view.has_objective())

	# 剧情背景
	view.show_background("res://assets/ui/story/Fairy_Village_1.png")
	_check("显示剧情背景", view.has_background())
	view.show_background("")
	_check("清掉剧情背景", not view.has_background())

	# SKIP（新契约 2026-12-06）：表现层只发请求，**不自己**清忙/关面板 ——
	# 由 host 判定语义（剧情中=跳连续对话段；非剧情=跳章节且需开发者模式）。
	var skipped: Array = []
	view.skip_requested.connect(func() -> void: skipped.append(true))
	view.show_line("阿廖莎", "……")
	view.skip()
	_check("SKIP 发出请求（%d 次）" % skipped.size(), skipped.size() == 1)
	_check("SKIP 后仍忙（状态由 host 决定，表现层不自作主张）", view.is_busy())
	_check("SKIP 后对话框还在（同上）", view.is_busy())

	# 表现层只发请求：状态由 host 决定（这里没有 host，所以保持原状）
	_check("SKIP 不会自己清忙（状态归 host）", view.is_busy())

	# 真正的"这句结束"走 advance：关面板 + 解除忙 + 发信号
	view.advance()
	_check("advance 后不忙", not view.is_busy())
	# 非忙碌时点击不推进（避免空点把后续台词吞掉）
	var before: int = advanced.size()
	view.advance()
	_check("不忙时 advance 无效", advanced.size() == before)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
