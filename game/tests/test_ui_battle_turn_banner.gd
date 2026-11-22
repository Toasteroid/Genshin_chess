extends SceneTree
## UI-14 验收：回合/阶段横幅（BattleTurnBanner）。
##
## 横幅是**表现层**：消费 ROUND_START / TURN_START，自己用 tick(delta) 走时间轴，
## 不 await、不阻塞推进（A-05）；这里手动推进时间做确定性断言。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 回合/阶段横幅（UI-14）===")
	var banner: BattleTurnBanner = BattleTurnBanner.new()
	banner.size = Vector2(1920, 1080)
	_test_empty(banner)
	_test_round(banner)
	_test_turn(banner)
	_test_timeline(banner)
	_test_restart(banner)
	_test_result(banner)
	banner.free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 用户 2026-11-22：全部倒地后界面看不到 victory / defeat。胜负横幅必须**常亮不淡出**。
func _test_result(banner: BattleTurnBanner) -> void:
	banner.show_result("victory")
	_check("胜利横幅文案（实际 %s）" % banner.text(), banner.text().contains("VICTORY"))
	_check("胜利横幅显示中", banner.is_showing())
	# 时间推很久也不许淡出、不许自己消失
	for _i: int in 1200:
		banner.tick(0.016)
	_check("20 秒后胜利横幅仍常亮（alpha=%s）" % banner.alpha(),
		banner.is_showing() and banner.alpha() > 0.99)

	banner.show_result("defeat")
	_check("失败横幅文案（实际 %s）" % banner.text(), banner.text().contains("DEFEAT"))
	for _i: int in 1200:
		banner.tick(0.016)
	_check("20 秒后失败横幅仍常亮（alpha=%s）" % banner.alpha(),
		banner.is_showing() and banner.alpha() > 0.99)

	banner.hide_result()
	_check("hide_result 后不再显示", not banner.is_showing() and banner.text().is_empty())
	# 收起之后，普通回合横幅仍是「淡出」语义（回归：别把 _persist 漏在外面）
	banner.show_round(2)
	for _i: int in 200:
		banner.tick(0.016)
	_check("收起结果后，回合横幅照旧会淡出", not banner.is_showing())


func _test_empty(banner: BattleTurnBanner) -> void:
	_check("初始没有文本", banner.text().is_empty())
	_check("初始不显示", not banner.is_showing())


func _test_round(banner: BattleTurnBanner) -> void:
	banner.show_round(3)
	_check("大回合横幅文本 = 「第 3 大回合」（实际 %s）" % banner.text(),
		banner.text() == "第 3 大回合")
	_check("显示后 is_showing 为真", banner.is_showing())


func _test_turn(banner: BattleTurnBanner) -> void:
	banner.show_turn("Linnea", UnitState.Side.PLAYER)
	_check("我方回合横幅（实际 %s）" % banner.text(),
		banner.text() == "我方 · Linnea 的回合")
	banner.show_turn("Vesna", UnitState.Side.ENEMY)
	_check("敌方回合横幅（实际 %s）" % banner.text(),
		banner.text() == "敌方 · Vesna 的回合")


func _test_timeline(banner: BattleTurnBanner) -> void:
	banner.show_turn("Layla", UnitState.Side.PLAYER)
	_check("刚出现时是淡入起点（alpha < 0.2）", banner.alpha() < 0.2)
	banner.tick(BattleTurnBanner.FADE_IN)
	_check("淡入结束后完全不透明", is_equal_approx(banner.alpha(), 1.0))
	banner.tick(BattleTurnBanner.HOLD)
	_check("停留期间仍然可见", banner.is_showing() and banner.alpha() > 0.9)
	var finished: bool = banner.tick(BattleTurnBanner.FADE_OUT)
	_check("淡出结束后 tick 返回 true", finished)
	_check("结束后不再显示", not banner.is_showing())
	_check("结束后文本清空（不留残影）", banner.text().is_empty())
	_check("结束后透明", is_equal_approx(banner.alpha(), 0.0))


func _test_restart(banner: BattleTurnBanner) -> void:
	banner.show_round(1)
	banner.tick(BattleTurnBanner.FADE_IN + 0.1)
	banner.show_round(2)
	_check("新横幅会重置计时（alpha 回到淡入起点）", banner.alpha() < 0.2)
	_check("新横幅文本生效", banner.text() == "第 2 大回合")


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
