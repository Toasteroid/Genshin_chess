extends SceneTree
## UI-12 验收：战斗反馈（飘字）。
##
## 关键约束 R-05：**0 伤害不算受伤事件**，所以 `DAMAGE_DEALT` amount<=0 时不发飘字。
## A-05：逻辑层不 await；本类也不 await（用 tick 推进），测试可以手动推进时间。

var _checks: int = 0
var _failures: int = 0
var _fx: BattleFx = null


func _initialize() -> void:
	print("=== 战斗反馈（UI-12）===")
	_fx = BattleFx.new()
	get_root().add_child(_fx)
	_test_damage()
	_test_zero_damage_no_popup()
	_test_status_popups()
	_test_miss()
	_test_lifetime()
	_test_cap()
	_test_enemy_aim()
	_fx.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_damage() -> void:
	_check("初始没有飘字", _fx.popup_count() == 0)
	var shown: bool = _fx.handle_event(BattleEvent.Kind.DAMAGE_DEALT, 12.0, Vector2(100, 100))
	_check("受伤事件产生反馈", shown)
	_check("飘字数量 = 1", _fx.popup_count() == 1)
	_check("飘字内容是伤害数值（%s）" % _fx.last_popup_text(),
		_fx.last_popup_text() == "-12")
	_fx.tick(2.0)   # 清掉，避免影响后续计数
	_check("超时后飘字被清掉", _fx.popup_count() == 0)


func _test_zero_damage_no_popup() -> void:
	# R-05：0 伤害不算受伤事件 -> 不许发飘字（假绿最容易出在这里）
	var shown_zero: bool = _fx.handle_event(BattleEvent.Kind.DAMAGE_DEALT, 0.0, Vector2.ZERO)
	_check("0 伤害不产生反馈", not shown_zero)
	_check("0 伤害后飘字数量仍为 0", _fx.popup_count() == 0)
	var shown_negative: bool = _fx.handle_event(BattleEvent.Kind.DAMAGE_DEALT, -5.0, Vector2.ZERO)
	_check("负伤害也不产生反馈", not shown_negative)
	var shown_armor_zero: bool = _fx.handle_event(BattleEvent.Kind.ARMOR_PIERCED, 0.0, Vector2.ZERO)
	_check("0 破甲不产生反馈", not shown_armor_zero)


func _test_status_popups() -> void:
	_check("破甲有反馈", _fx.handle_event(BattleEvent.Kind.ARMOR_PIERCED, 3.0, Vector2.ZERO))
	_check("破甲内容带数值（%s）" % _fx.last_popup_text(),
		_fx.last_popup_text().contains("破甲") and _fx.last_popup_text().contains("3"))
	_check("破盾有反馈", _fx.handle_event(BattleEvent.Kind.SHIELD_BROKEN, 0.0, Vector2.ZERO))
	_check("倒地有反馈", _fx.handle_event(BattleEvent.Kind.UNIT_DOWNED, 0.0, Vector2.ZERO))
	_check("阵亡有反馈", _fx.handle_event(BattleEvent.Kind.UNIT_DIED, 0.0, Vector2.ZERO))
	_check("无关事件不产生反馈（如 MOVED）",
		not _fx.handle_event(BattleEvent.Kind.MOVED, 0.0, Vector2.ZERO))
	_fx.tick(2.0)


func _test_miss() -> void:
	_fx.spawn_miss(Vector2(50, 50))
	_check("打空也能给出反馈（MISS）", _fx.popup_count() == 1)
	_check("打空文字是 MISS", _fx.last_popup_text() == "MISS")
	_fx.tick(2.0)


func _test_lifetime() -> void:
	_fx.handle_event(BattleEvent.Kind.DAMAGE_DEALT, 7.0, Vector2.ZERO)
	# 只校验**最新那条**：旧节点已经 queue_free，但本帧还留在树上，不能拿来断言
	var popup: DamagePopup = _fx.newest_popup()
	_check("飘字节点已挂到 Fx 层", popup != null)
	if popup == null:
		return
	var start_y: float = popup.position.y
	_check("未到期时 tick 返回 false", not popup.tick(0.1))
	_check("飘字向上浮", popup.position.y < start_y)
	_check("淡出中透明度下降", popup.modulate.a < 1.0)
	_check("到期时 tick 返回 true", popup.tick(2.0))
	_fx.tick(2.0)


func _test_cap() -> void:
	for i: int in (BattleFx.MAX_POPUPS + 10):
		_fx.handle_event(BattleEvent.Kind.DAMAGE_DEALT, 1.0, Vector2.ZERO)
	_check("同时存在的飘字数量有上限（%d）" % BattleFx.MAX_POPUPS,
		_fx.popup_count() <= BattleFx.MAX_POPUPS)
	_fx.tick(3.0)


## UI-12-B 第 4 条：敌方开火准星（素材是浅白 44×44，带暗色阴影）
func _test_enemy_aim() -> void:
	_check("初始没有准星", not _fx.has_enemy_aim())
	var shown: bool = _fx.show_enemy_aim(Vector2(64, 64))
	_check("能显示准星（素材存在）", shown)
	_check("显示后 has_enemy_aim 为真", _fx.has_enemy_aim())
	_fx.show_enemy_aim(Vector2(32, 32))
	var markers: int = 0
	for child: Node in _fx.get_children():
		if child is BattleFx.EnemyAim:
			markers += 1
	_check("同一时刻只保留一个准星（实际 %d）" % markers, markers <= 1)
	_fx.clear_enemy_aim()
	_check("清除后 has_enemy_aim 为假", not _fx.has_enemy_aim())

	# 我方准星用 overwatch 图标（用户指定），敌方用 enemy_aim —— 两者不能混淆
	_check("敌方准星用 enemy_aim.png", _fx.show_enemy_aim(Vector2.ZERO)
		and _fx.last_aim_path() == BattleFx.ENEMY_AIM_PATH)
	_check("我方准星用 overwatch.png", _fx.show_player_aim(Vector2.ZERO)
		and _fx.last_aim_path() == BattleFx.PLAYER_AIM_PATH)
	_check("棋盘上的准星边长 = 31（48 × 0.65）", is_equal_approx(BattleFx.ENEMY_AIM_SIZE, 31.0))
	_check("我方准星路径确实指向 overwatch 素材",
		BattleFx.PLAYER_AIM_PATH.contains("overwatch"))
	var player_markers: int = 0
	for child: Node in _fx.get_children():
		if child is BattleFx.EnemyAim:
			player_markers += 1
	_check("换成我方准星时旧的敌方准星已被清掉（实际 %d 个）" % player_markers,
		player_markers == 1)
	_fx.clear_enemy_aim()
	_check("再清一次也不残留", not _fx.has_enemy_aim())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
