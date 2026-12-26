extends SceneTree
## UI-12 验收：战斗反馈。
##
## 飘字（一过性文字）已归 **FloatTextLayer**（`float_text_layer.gd`），本套件断言三件事：
##   ① 文案与旧实现逐条一致（行为清单 golden）；
##   ② 生命周期（上飘 / 淡出 / 到期清理 / 上限 / 同点错开）；
##   ③ 准星与弹道仍在 BattleFx（本文件后半段，未受改造影响）。
## 关键约束 R-05：**0 伤害不算受伤事件**，amount<=0 不发数字。
## T-106/T11：开火伤害数字来源是 SHOT_RESOLVED（每发一条）；DAMAGE_DEALT 的逐发开火汇总文本
## （attack/rocket_burst/opportunist）不重复出字，其余技能/近战/区域/反击伤害走 DAMAGE_DEALT 飘字。
## A-05：逻辑层不 await；这里也用 tick 手动推进，不等真实帧。

const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0
var _fx: BattleFx = null
var _layer: FloatTextLayer = null


func _initialize() -> void:
	print("=== 战斗反馈（UI-12）===")
	_fx = BattleFx.new()
	get_root().add_child(_fx)
	_layer = FloatTextLayer.new()
	get_root().add_child(_layer)
	_test_damage()
	_test_zero_damage_no_popup()
	_test_status_popups()
	_test_miss()
	_test_lifetime()
	_test_cap()
	_test_enemy_aim()
	_test_projectile()
	_fx.queue_free()
	_layer.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_damage() -> void:
	_check("初始没有飘字", _layer.text_count() == 0)
	var shown: bool = _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 12.0, Vector2(100, 100), "hit")
	_check("受伤事件产生反馈", shown)
	_check("飘字数量 = 1", _layer.text_count() == 1)
	_check("飘字内容是伤害数值（%s）" % _layer.last_text(),
		_layer.last_text() == "-12")
	_check("最近显示账本记下了这条", _layer.recent_texts().has("-12"))
	_layer.tick(2.0)   # 清掉，避免影响后续计数
	_check("超时后飘字被清掉", _layer.text_count() == 0)


func _test_zero_damage_no_popup() -> void:
	# R-05：0 伤害不算受伤事件 -> 不许发飘字（假绿最容易出在这里）
	var shown_zero: bool = _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 0.0, Vector2.ZERO, "hit")
	_check("0 伤害不产生反馈（整发被盾吃干净）", not shown_zero)
	_check("0 伤害后飘字数量仍为 0", _layer.text_count() == 0)
	var shown_negative: bool = _layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, -5.0, Vector2.ZERO, "hit")
	_check("负伤害也不产生反馈", not shown_negative)
	var total_popup: bool = _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 9.0, Vector2.ZERO, "attack")
	_check("整次开火的总伤害（attack 汇总）不再出数字（避免与逐发重复）", not total_popup)
	_check("开火汇总伤害事件后仍然没有飘字", _layer.text_count() == 0)
	var skill_popup: bool = _layer.on_event(BattleEvent.Kind.DAMAGE_DEALT, 6.0, Vector2.ZERO, "slam")
	_check("技能伤害 DAMAGE_DEALT 出数字（T11 飘字收口，%s）" % _layer.last_text(),
		skill_popup and _layer.last_text() == "-6")
	_layer.tick(2.0)
	var hediff_ok: bool = _layer.on_event(BattleEvent.Kind.HEDIFF_DAMAGE, 2.0, Vector2.ZERO, "hediff")
	_check("持续伤害（燃烧）仍然出数字", hediff_ok)
	_layer.tick(2.0)
	var shown_armor_zero: bool = _layer.on_event(BattleEvent.Kind.ARMOR_PIERCED, 0.0, Vector2.ZERO)
	_check("0 破甲不产生反馈", not shown_armor_zero)


func _test_status_popups() -> void:
	_check("破甲有反馈", _layer.on_event(BattleEvent.Kind.ARMOR_PIERCED, 3.0, Vector2.ZERO))
	_check("破甲内容带数值（%s）" % _layer.last_text(),
		_layer.last_text().contains("破甲") and _layer.last_text().contains("3"))
	_check("破盾有反馈", _layer.on_event(BattleEvent.Kind.SHIELD_BROKEN, 0.0, Vector2.ZERO))
	_check("倒地有反馈", _layer.on_event(BattleEvent.Kind.UNIT_DOWNED, 0.0, Vector2.ZERO))
	_check("阵亡有反馈", _layer.on_event(BattleEvent.Kind.UNIT_DIED, 0.0, Vector2.ZERO))
	_check("无关事件不产生反馈（如 MOVED）",
		not _layer.on_event(BattleEvent.Kind.MOVED, 0.0, Vector2.ZERO))
	_check("事件记账仍在（MOVED 也被记下，说明没被静默丢弃）",
		_layer.handled_kinds.has(BattleEvent.Kind.MOVED))
	_layer.tick(2.0)


func _test_miss() -> void:
	_layer.on_miss(Vector2(50, 50))
	_check("打空也能给出反馈（MISS）", _layer.text_count() == 1)
	_check("打空文字是 MISS", _layer.last_text() == "MISS")
	_layer.tick(2.0)

	# T-106：逐发事件里的「打空」也要跳 MISS（三连发中间那一发没中时同样看得见）
	var miss_by_event: bool = _layer.on_event(
		BattleEvent.Kind.SHOT_RESOLVED, 0.0, Vector2(60, 60), "miss")
	_check("逐发事件里的 miss 也跳 MISS", miss_by_event and _layer.last_text() == "MISS")
	_layer.tick(2.0)

	# 三连发：三条逐发事件 -> 三个飘字，内容各自独立（-4 / MISS / -6）
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 4.0, Vector2(10, 10), "hit")
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 0.0, Vector2(10, 10), "miss")
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 6.0, Vector2(10, 10), "hit")
	var texts: PackedStringArray = _layer.texts()
	_check("三连发产生三条飘字（实际 %d）" % texts.size(), texts.size() == 3)
	_check("三条内容依次是 -4 / MISS / -6（实际 %s）" % str(texts),
		Array(texts) == ["-4", "MISS", "-6"])
	_layer.tick(2.0)


func _test_lifetime() -> void:
	_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 7.0, Vector2.ZERO, "hit")
	var entries: Array[Dictionary] = _layer.entries()
	_check("飘字条目已入层", entries.size() == 1)
	if entries.is_empty():
		return
	var start_y: float = float((entries[0]["pos"] as Vector2).y)
	_check("出生偏移在锚点上方 14px（%.1f）" % start_y, is_equal_approx(start_y, -14.0))
	_layer.tick(0.1)
	entries = _layer.entries()
	_check("未到期时仍然在屏", entries.size() == 1)
	_check("飘字向上浮（%.1f < %.1f）" % [(entries[0]["pos"] as Vector2).y, start_y],
		(entries[0]["pos"] as Vector2).y < start_y)
	_check("淡出中透明度下降（%.2f）" % float(entries[0]["alpha"]), float(entries[0]["alpha"]) < 1.0)
	_layer.tick(2.0)
	_check("到期后被清掉", _layer.text_count() == 0)


func _test_cap() -> void:
	for i: int in (FloatTextLayer.MAX_TEXTS + 10):
		_layer.on_event(BattleEvent.Kind.SHOT_RESOLVED, 1.0, Vector2(i, 0), "hit")
	_check("同时存在的飘字数量有上限（%d）" % FloatTextLayer.MAX_TEXTS,
		_layer.text_count() == FloatTextLayer.MAX_TEXTS)
	_layer.tick(3.0)
	_check("tick 之后上限集合被清空", _layer.text_count() == 0)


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
		and _fx.last_aim_path() == BattleStyleClass.aim_path(true))
	_check("我方准星用 overwatch.png", _fx.show_player_aim(Vector2.ZERO)
		and _fx.last_aim_path() == BattleStyleClass.aim_path(false))
	_check("棋盘上的准星边长 = 31（48 × 0.65）", is_equal_approx(BattleFx.ENEMY_AIM_SIZE, 31.0))
	_check("我方准星路径确实指向 overwatch 素材",
		BattleStyleClass.aim_path(false).contains("overwatch"))
	var player_markers: int = 0
	for child: Node in _fx.get_children():
		if child is BattleFx.EnemyAim:
			player_markers += 1
	_check("换成我方准星时旧的敌方准星已被清掉（实际 %d 个）" % player_markers,
		player_markers == 1)
	_fx.clear_enemy_aim()
	_check("再清一次也不残留", not _fx.has_enemy_aim())


## UI-18：子弹贴图。要点是「三层降级」与「飞完自动清理」，以及尺寸/时长常量。
func _test_projectile() -> void:
	_fx.clear_projectiles()
	_check("初始没有在飞的子弹", _fx.projectile_count() == 0)
	# ---- 降级 1：近战/无弹道（路径为空）
	_check("路径为空不发射（近战）",
		not _fx.spawn_projectile(Vector2.ZERO, Vector2(100, 0), ""))
	# ---- 降级 2：素材不存在
	_check("素材不存在不发射",
		not _fx.spawn_projectile(Vector2.ZERO, Vector2(100, 0),
			"res://assets/projectile/__does_not_exist__.png"))
	_check("降级时不留残余子弹", _fx.projectile_count() == 0)

	# ---- 正常发射
	var arrow: String = "res://assets/projectile/arrow_small.png"
	_check("弹道素材存在（%s）" % arrow, ResourceLoader.exists(arrow))
	_check("发射成功", _fx.spawn_projectile(Vector2(0, 0), Vector2(200, 0), arrow))
	_check("在飞子弹数 = 1", _fx.projectile_count() == 1)
	_check("记住最近一次素材", _fx.last_projectile_path() == arrow)
	var flying: BattleFx.Projectile = null
	for child: Node in _fx.get_children():
		if child is BattleFx.Projectile:
			flying = child
	_check("子弹节点挂在 Fx 层", flying != null)
	if flying == null:
		return
	_check("起点就是发射点", flying.position.distance_to(Vector2(0, 0)) < 0.5)

	# ---- 飞到一半：位置在两端之间（tick 驱动，不 await）
	_fx.tick(BattleFx.PROJECTILE_MAX_DURATION * 0.5)
	_check("飞到一半时 x 在 0~200 之间（%.1f）" % flying.position.x,
		flying.position.x > 0.0 and flying.position.x < 200.0)
	# 素材朝上画：右飞时旋转必须是 +90°（旧实现写成 angle()=0，结果子弹竖着平移 —— 用户报的 bug）
	_check("右飞时弹头朝右（heading=%.1f°，应为 90）" % flying.heading_degrees(),
		_same_angle(flying.heading_degrees(), 90.0))

	# ---- 飞完自动清理
	_fx.tick(1.0)
	_check("飞完后自动清理", _fx.projectile_count() == 0)

	# ---- 常量（源素材 32×32、格子 32；显示 18 才不会盖住整格）
	_check("子弹显示尺寸 = 22（源 32，约 0.69×，不盖满格子）",
		is_equal_approx(BattleFx.PROJECTILE_SIZE, 22.0))
	_check("飞行时长夹在 [0.06, 0.20]",
		is_equal_approx(BattleFx.PROJECTILE_MIN_DURATION, 0.06)
		and is_equal_approx(BattleFx.PROJECTILE_MAX_DURATION, 0.20))

	# ---- 远距离也不许飞太久（时长上限生效）
	_fx.spawn_projectile(Vector2.ZERO, Vector2(2000, 0), arrow)
	var far: BattleFx.Projectile = null
	for child: Node in _fx.get_children():
		if child is BattleFx.Projectile:
			far = child
	_check("远射时长被夹到上限",
		far != null and is_equal_approx(far.duration, BattleFx.PROJECTILE_MAX_DURATION))
	_fx.clear_projectiles()
	_check("clear_projectiles 清干净", _fx.projectile_count() == 0)

	# ---- 朝向：四个方向逐一钉住（素材朝上 => 右=+90 / 下=180 / 左=-90（270）/ 上=0）
	var cases: Array = [
		[Vector2(100, 0), 90.0, "右"],
		[Vector2(0, 100), 180.0, "下"],
		[Vector2(-100, 0), -90.0, "左"],
		[Vector2(0, -100), 0.0, "上"],
	]
	for case: Array in cases:
		_fx.clear_projectiles()
		_fx.spawn_projectile(Vector2.ZERO, case[0], arrow)
		var bullet: BattleFx.Projectile = null
		for child: Node in _fx.get_children():
			if child is BattleFx.Projectile:
				bullet = child
		_check("朝%s飞时弹头指向飞行方向（heading=%.1f°）" % [case[2],
			bullet.heading_degrees() if bullet != null else -999.0],
			bullet != null and _same_angle(bullet.heading_degrees(), float(case[1])))
	# 斜向：右下 45° -> heading = 135°
	_fx.clear_projectiles()
	_fx.spawn_projectile(Vector2.ZERO, Vector2(100, 100), arrow)
	var diagonal: BattleFx.Projectile = null
	for child: Node in _fx.get_children():
		if child is BattleFx.Projectile:
			diagonal = child
	_check("右下斜飞时 heading=135°（实际 %.1f°）" % (diagonal.heading_degrees() if diagonal != null else -999.0),
		diagonal != null and _same_angle(diagonal.heading_degrees(), 135.0))
	# 零长度不抖（原地发射不应该出现 NaN/无意义朝向）
	_check("零长度方向不产生 NaN 朝向", not is_nan(
		BattleFx.Projectile._heading_to_rotation(Vector2.ZERO)))
	_fx.clear_projectiles()


## 角度相等（按 360 取模比较：270° 与 -90° 是同一个朝向）。
func _same_angle(a_deg: float, b_deg: float) -> bool:
	return absf(angle_difference(deg_to_rad(a_deg), deg_to_rad(b_deg))) < 0.01


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
