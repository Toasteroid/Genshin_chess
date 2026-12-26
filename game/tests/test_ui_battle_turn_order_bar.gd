extends SceneTree
## UI-13 验收：行动轴（TurnOrderBar）。
##
## 用户 2026-11-21 校正后的规格：
##   · 条目是横向长方形、头像只截头部；
##   · 阵营用边框区分（我方蓝 / 敌方暗红）；
##   · UID 放在头像右侧（对应星铁的行动值位置）；
##   · 当前行动者置顶并突出；敌方也上轴。
##
## 最关键的一条：**渲染顺序必须等于 `TurnManager.action_axis()`**（顺序所有权在 TurnManager）。

const SCENARIO_PATH: String = "res://data/maps/skirmish_3v3_arena.json"
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 行动轴（UI-13）===")
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	registry.load_all()
	var scenario: BattleScenario = BattleScenario.from_json(SCENARIO_PATH, balance, registry)
	if scenario == null or scenario.has_errors():
		_check("场景装配成功", false)
		print("检查 %d 项，失败 %d 项" % [_checks, _failures])
		quit(1)
		return
	var session: BattleSession = BattleSession.new()
	session.setup(scenario.grid, scenario.units, balance, DeterministicRng.new(1))
	session.begin()   # 行动轴在 begin_round() 之后才有内容
	var bar: TurnOrderBar = TurnOrderBar.new()
	bar.configure(session, scenario)
	_test_order(bar, session)
	_test_sides(bar, session, scenario)
	_test_current(bar, session)
	_test_wait_moves_to_end(bar, session)
	_test_no_scenario()
	bar.free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 顺序必须逐项等于 action_axis()。
func _test_order(bar: TurnOrderBar, session: BattleSession) -> void:
	var axis: Array[int] = session.turn_manager.action_axis()
	var list: Array = bar.entries()
	_check("条目数量 = action_axis 长度（%d vs %d）" % [list.size(), axis.size()],
		list.size() == axis.size())
	var same: bool = true
	for index: int in mini(list.size(), axis.size()):
		if int((list[index] as Dictionary)["unit_id"]) != axis[index]:
			same = false
	_check("条目顺序逐项等于 action_axis()", same)
	_check("开局 6 个单位都在轴上", axis.size() == 6)


## 阵营边框：我方蓝、敌方暗红（不靠底色）。
func _test_sides(bar: TurnOrderBar, session: BattleSession, scenario: BattleScenario) -> void:
	var ally: UnitState = null
	var foe: UnitState = null
	for unit: UnitState in scenario.units:
		if unit.side == UnitState.Side.PLAYER and ally == null:
			ally = unit
		if unit.side == UnitState.Side.ENEMY and foe == null:
			foe = unit
	_check("我方单位取到", ally != null)
	_check("敌方单位取到", foe != null)
	if ally != null:
		_check("我方边框是蓝色", bar.border_color_for(ally.unit_id) == BattleStyleClass.ORDER_ALLY_BORDER)
	if foe != null:
		_check("敌方边框是暗红色", bar.border_color_for(foe.unit_id) == BattleStyleClass.ORDER_ENEMY_BORDER)
		_check("敌方也在行动轴上（用户要求）",
			_has_unit(bar.entries(), foe.unit_id))
	if ally != null:
		_check("我方头像能加载（截头部用）", bar.avatar_texture(ally.unit_id) != null)
		var texture: Texture2D = bar.avatar_texture(ally.unit_id)
		var crop: Rect2 = bar.head_crop(texture)
		_check("头像是横向长方形裁剪（高/宽 ≈ 0.62，实际 %.2f）" % (crop.size.y / maxf(1.0, crop.size.x)),
			absf(crop.size.y / maxf(1.0, crop.size.x) - 0.62) < 0.02)
		_check("裁剪从顶部开始（保留头部）", crop.position.y == 0.0)


## 当前行动者：索引 0 且被标记为 current，其余都不是。
func _test_current(bar: TurnOrderBar, session: BattleSession) -> void:
	var list: Array = bar.entries()
	_check("第一个条目是当前行动者",
		list.size() > 0 and bool((list[0] as Dictionary)["is_current"]))
	_check("当前行动者就是 TurnManager.current_id()",
		list.size() > 0 and int((list[0] as Dictionary)["unit_id"]) == session.turn_manager.current_id())
	var others_current: int = 0
	for index: int in range(1, list.size()):
		if bool((list[index] as Dictionary)["is_current"]):
			others_current += 1
	_check("只有第一个是高亮状态", others_current == 0)
	_check("UID 文本是 u<id>", bar.uid_text(11) == "u11")
	# 头像必须按「头部裁剪」画：整张图压进小框会把脸横向压扁（用户 2026-12-06 截图）
	var avatar_tex: Texture2D = bar.avatar_texture(11)
	if avatar_tex != null:
		var src: Rect2 = bar.portrait_src_rect(avatar_tex)
		var full: Rect2 = Rect2(Vector2.ZERO, avatar_tex.get_size())
		_check("头像源矩形是裁剪而不是整张图（%s vs %s）" % [str(src.size), str(full.size)],
			src.size != full.size and src.size.y <= full.size.y and src.size.x <= full.size.x)
		_check("头像源矩形是横条（%s）" % str(src.size), src.size.x >= src.size.y)
	else:
		_check("有头像素材可用于断言", false)


## wait() = 星铁的「推迟行动」：该单位应跑到轴末。
func _test_wait_moves_to_end(bar: TurnOrderBar, session: BattleSession) -> void:
	var current_id: int = session.turn_manager.current_id()
	var before: Array = bar.entries()
	if before.size() < 2:
		_check("至少两个单位才能测推迟", false)
		return
	# wait() 只登记意图，真正挪到轴末发生在 end_turn()（TurnManager 的既有语义）
	var moved: bool = session.turn_manager.wait()
	_check("wait() 成功", moved)
	session.turn_manager.end_turn()
	bar.configure(session, null)
	var after: Array = bar.entries()
	_check("推迟后顺序数量不变", after.size() == before.size())
	_check("被推迟的单位跑到了轴末（%d 应在最后）" % current_id,
		int((after[after.size() - 1] as Dictionary)["unit_id"]) == current_id)


## 没有 session 时必须安静降级（不能崩）。
func _test_no_scenario() -> void:
	var bar: TurnOrderBar = TurnOrderBar.new()
	_check("没有 session 时条目为空", bar.entries().is_empty())
	_check("没有 session 时条目数量为 0", bar.entry_count() == 0)
	_check("没有 session 时头像为 null", bar.avatar_texture(1) == null)
	bar.free()


func _has_unit(list: Array, unit_id: int) -> bool:
	for entry: Dictionary in list:
		if int(entry["unit_id"]) == unit_id:
			return true
	return false


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)
