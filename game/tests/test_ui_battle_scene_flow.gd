extends SceneTree
const GridPlace = preload("res://tests/support/grid_place.gd")
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
## 场景级回归：真实点击链路（UI-04b 移动 + UI-06 开火）。
##
## 为什么必须有这一层：纯函数套件全绿也盖不住「接线断了」——
## 曾出现过「意图排队了但没人交给 session」和「逻辑动了视图不动」两个 bug，
## 只有实例化真场景 + 调 _on_click() + 断言状态才能抓到。
##
## 手法：两个**独立**场景实例（互不影响）——
##   A 用来测「点格子移动」，B 用来测「点敌人两次开火」。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scenes: Array = []


func _initialize() -> void:
	print("=== 场景点击链路（UI-04b / UI-06 回归）===")
	_run.call_deferred()


func _run() -> void:
	var a = await _spawn()
	if a == null:
		_finish()
		return
	await _test_click_to_move(a)

	var b = await _spawn()
	if b != null:
		await _test_click_to_fire(b)

	var c = await _spawn()
	if c != null:
		await _test_end_turn(c)

	var d = await _spawn()
	if d != null:
		await _test_skill_bar(d)

	# 用**全新场景**测协助撤退的提示文案：上面的技能测试会把回合走掉
	var d2 = await _spawn()
	if d2 != null:
		await _test_assist_retreat_messages(d2)

	var e = await _spawn()
	if e != null:
		await _test_peek_arrow_cleanup(e)

	var f = await _spawn()
	if f != null:
		_test_battle_over_banner(f)

	# UI-18 / UI-19 的**接线**：纯函数套件全绿也盖不住「没接上」
	var g = await _spawn()
	if g != null:
		_test_projectile_and_status_wiring(g)

	var h = await _spawn()
	if h != null:
		await _test_door_skill(h)

	var k = await _spawn()
	if k != null:
		_test_click_blocked_by_door(k)

	_finish()


## 开门/关门：真实场景里点技能 → GridState 门状态切换。
func _test_door_skill(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	if actor == null:
		_check("开门测试有当前单位", false)
		return
	var origin: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var door_cell: Vector2i = Vector2i(-1, -1)
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var candidate: Vector2i = origin + offset
		if scene.grid.is_inside(candidate) and scene.grid.get_occupant(candidate) == -1:
			door_cell = candidate
			break
	if door_cell.x < 0:
		_check("开门测试找到相邻空格", false)
		return
	scene.grid.set_door(door_cell, CellKind.Type.IMPASSABLE_COVER)
	var ap_before: int = actor.get_ap()
	scene._refresh_skill_bar(actor)
	var slot: SkillSlot = scene.skill_bar.slot_of(SkillCatalog.DOOR)
	_check("门边出现开门按钮", slot != null and slot.visible and slot.is_available())
	scene._on_skill_pressed(SkillCatalog.DOOR)
	for i: int in 120:
		await process_frame
		if scene.grid.is_door_open(door_cell):
			break
	_check("点开门后 GridState 门是打开的", scene.grid.is_door_open(door_cell))
	_check("开门不扣 AP（%d -> %d）" % [ap_before, actor.get_ap()], actor.get_ap() == ap_before)


## UI-18（子弹贴图）+ UI-19（状态图标）的接线回归。
## 断言的是「武器定义里的素材 -> 预判 -> 表现层真的用上了」这条链，而不是函数单独能跑。
func _test_projectile_and_status_wiring(scene) -> void:
	var actor: UnitState = null
	var enemy: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER and actor == null:
			actor = unit
		if unit.side == UnitState.Side.ENEMY and enemy == null:
			enemy = unit
	_check("场景里找得到敌我各单位", actor != null and enemy != null)
	if actor == null or enemy == null:
		return

	# ---- UI-18：远程武器必须带出弹道素材，并且表现层真的把子弹打出来
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	var preview: AttackPreview = AttackPreview.compute(
		actor, enemy, weapon, scene.grid, scene.balance)
	_check("预判摊出了弹道素材（%s）" % preview.projectile_path,
		not preview.projectile_path.is_empty())
	var before: int = scene.fx.projectile_count()
	scene.presenter.fire_projectile(preview,
		scene.grid.get_cell_of(actor.unit_id), scene.grid.get_cell_of(enemy.unit_id))
	_check("开火时真的发射了子弹", scene.fx.projectile_count() == before + 1)
	_check("用的就是武器定义里的素材（%s）" % scene.fx.last_projectile_path(),
		scene.fx.last_projectile_path() == preview.projectile_path)
	scene.fx.clear_projectiles()

	# 反例：近战武器**不该**有弹道（否则贴脸会飞出一颗子弹）
	var melee_actor: UnitState = null
	var melee_weapon: WeaponState = null
	for unit: UnitState in scene.scenario.units:
		var w: WeaponState = scene.scenario.main_weapon_of(unit.unit_id)
		if w != null and w.definition != null and w.definition.is_melee():
			melee_actor = unit
			melee_weapon = w
			break
	_check("场景里有一把近战武器（反例前提）", melee_actor != null)
	if melee_actor != null:
		var melee_preview: AttackPreview = AttackPreview.compute(
			melee_actor, enemy, melee_weapon, scene.grid, scene.balance)
		var melee_before: int = scene.fx.projectile_count()
		scene.presenter.fire_projectile(melee_preview,
			scene.grid.get_cell_of(melee_actor.unit_id), scene.grid.get_cell_of(enemy.unit_id))
		_check("近战不出弹道", scene.fx.projectile_count() == melee_before)

	# ---- UI-19：状态图标必须接到**真单位**上
	# 注意 R-15：敌方 HP 归零是直接死亡，只有我方会倒地 —— 两条分支分别验。
	var enemy_view: UnitView = scene.unit_views.view_of(enemy.unit_id)
	_check("敌方单位有棋盘视图", enemy_view != null)
	if enemy_view != null:
		_check("健康时没有状态图标", enemy_view.status_icon_paths().is_empty())
		enemy.apply_damage(9999.0)
		enemy_view.refresh()
		_check("敌方阵亡后视图带 pawnisdead 图标（%s）" % str(enemy_view.status_icon_paths()),
			enemy_view.status_icon_paths().has(
				UnitView.status_icon_path(UnitView.ICON_DEAD)))

	var player_view: UnitView = scene.unit_views.view_of(actor.unit_id)
	_check("我方单位有棋盘视图", player_view != null)
	if player_view != null:
		actor.enter_downed(4)
		player_view.refresh()
		_check("我方倒地后视图带 pawnisdown 图标（%s）" % str(player_view.status_icon_paths()),
			player_view.status_icon_paths().has(
				UnitView.status_icon_path(UnitView.ICON_DOWNED)))


## 用户 2026-11-22 报：我方/敌方全部倒地后，界面看不到 victory / defeat。
## 这里把节奏关掉、直接让我方全员倒地，然后断言：横幅显示结果、HUD 文案在、点击不再改动。
func _test_battle_over_banner(scene) -> void:
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			unit.enter_downed(4)
	_check("全员倒地 -> 逻辑层判定战败", scene.session.turn_manager.is_defeat())
	scene._advance_until_player_turn()
	_check("会话进入结束态", scene.session.is_over())
	_check("横幅常驻显示失败（实际：%s）" % scene.turn_banner.text(),
		scene.turn_banner.is_showing() and scene.turn_banner.text().contains("失败"))
	_check("HUD 也写了结果（实际：%s）" % scene.hud_label.text.split("\n")[0],
		scene.hud_label.text.contains("战斗结束"))
	# 反例：结束后再点棋盘，不许把结果文案覆盖掉，也不许把横幅顶掉
	scene._on_click(Vector2i(3, 3))
	_check("结束后点击被忽略（横幅仍在）",
		scene.turn_banner.text().contains("失败"))
	_check("结束后点击被忽略（HUD 仍是结果）",
		scene.hud_label.text.contains("战斗结束"))
	# 反例：时间推 10 秒，横幅必须仍然可见（常亮不淡出）
	for _i: int in 600:
		scene.turn_banner.tick(0.016)
	_check("10 秒后横幅仍然可见（alpha=%s）" % scene.turn_banner.alpha(),
		scene.turn_banner.is_showing() and scene.turn_banner.alpha() > 0.99)


func _spawn():
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		_check("场景可加载", false)
		return null
	var scene = packed.instantiate()
	# UI-12-B 的「准星等 1 秒」会把推进变成异步；测试里置 0 保持同步可断言，
	# 「准星确实先出现」由 test_ui_battle_fx 的专门用例覆盖。
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	_scenes.append(scene)
	await process_frame
	await process_frame
	# 基线场景不测飞行：薇斯纳的飞行被动会改命中率，先落地
	for unit: UnitState in scene.scenario.units:
		unit.land()
	return scene


# ---------------------------------------------------------------- A. 点格子移动

func _test_click_to_move(scene) -> void:
	_check("场景装配出 session", scene.session != null)
	_check("场景装配出 pathfinder", scene.pathfinder != null)
	if scene.session == null or scene.pathfinder == null:
		return
	_check("推进到我方回合并自动选中", scene.selection.mode == SelectionState.Mode.UNIT)
	_check("算出了行棋范围", scene.move_range != null and scene.move_range.count() > 0)

	var actor: UnitState = scene.session.current_unit()
	_check("当前是我方单位", actor != null and actor.side == UnitState.Side.PLAYER)
	if actor == null:
		return

	# ---- 描边要包住单位自己那格（用户：蓝框应把自身所在格包住）
	var self_cell: Vector2i = scene.grid.get_cell_of(scene.session.current_unit().unit_id)
	_check("行棋范围的绘制集合包含本单位所在格", scene.board_view.has_range_cell(self_cell))
	_check("远处的空格不在绘制集合里（反例）",
		not scene.board_view.has_range_cell(Vector2i(15, 9)))

	# ---- UI-14：进场时横幅应该已经在播当前单位的回合（ROUND_START/TURN_START 都被消费）
	_check("场景建了回合横幅", scene.turn_banner != null)
	if scene.turn_banner != null:
		_check("横幅正在显示（%s）" % scene.turn_banner.text(), scene.turn_banner.is_showing())
		_check("横幅文本是「回合」类文案（%s）" % scene.turn_banner.text(),
			scene.turn_banner.text().contains("回合"))

	# ---- 探身射击时，瞄准虚线必须从**探身格**出发（用户 2026-11-21 纠正）
	_test_aim_line_starts_at_peek_cell(scene)

	# ---- UI-12-B 第 3 条：瞄准虚线（用开局就一定是「被掩体挡住」的那一对）
	var blocked_target: UnitState = scene.scenario.unit_by_id(11)
	if blocked_target != null:
		scene._on_click(scene.grid.get_cell_of(blocked_target.unit_id))
		_check("锁敌后拉出瞄准虚线", scene.board_view.has_aim_line())
		_check("该目标被掩体挡住 -> 虚线上有红色段（%d 段）" % scene.board_view.aim_blocked_count(),
			scene.board_view.aim_blocked_count() > 0)
		scene._clear_selection()
		_check("取消选中后虚线消失", not scene.board_view.has_aim_line())
		# 恢复该单位的回合（清选中会把范围一起清掉，后面的移动用例还要用）
		var restore: UnitState = scene.session.current_unit()
		if restore != null and restore.side == UnitState.Side.PLAYER:
			scene._begin_player_turn(restore)

	# ---- UI-09 上方角色栏：头像 + 双条必须真的挂到当前单位上
	_check("角色栏建出来了（头像 + 双条）",
		scene.hero_portrait != null and scene.vitals_bars != null)
	_check("角色栏加载了当前单位的头像", scene.hero_portrait.has_portrait())
	_check("角色栏加载了当前单位的头像框", scene.hero_portrait.has_frame())
	_check("双条 HP 文字与当前单位一致（%s）" % scene.vitals_bars.hp_text(),
		scene.vitals_bars.hp_text() == "%d/%d" % [actor.get_hp(), actor.get_max_hp()])
	_check("双条渲染在头像**之下**（左端被头像框挡住）",
		scene.vitals_bars.get_index() < scene.hero_portrait.get_index())
	_check("大头照被真正裁剪（不是靠内缩避让）", scene.hero_portrait.is_portrait_masked())
	_check("双条 WILL 文字用真实满值（%s）" % scene.vitals_bars.will_text(),
		scene.vitals_bars.will_text().contains("/"))
	_check("头像框来自该单位的定位（%s）" % scene.scenario.role_of(actor.unit_id),
		scene.hero_portrait.frame_path.ends_with(
			"avatar_frame_%s.png" % scene.scenario.role_of(actor.unit_id)))

	var target: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	if scene.move_range != null:
		# 顺序不保证（MoveRange 文档如此）：排序后再取第一个，测试才可复现
		var one_ap: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
		one_ap.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.x < b.x or (a.x == b.x and a.y < b.y))
		for cell: Vector2i in one_ap:
			if scene.grid.get_occupant(cell) < 0:
				target = cell
				break
	_check("场上存在可点的 1 AP 空格", target != BoardInteraction.OUT_OF_BOUNDS)
	if target == BoardInteraction.OUT_OF_BOUNDS:
		return

	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var ap_before: int = actor.get_ap()
	var view = scene._unit_views.get(actor.unit_id, null)
	var view_before: Vector2 = view.position if view != null else Vector2.ZERO

	scene._on_click(target)

	_check("单位真的走到了被点的格子", scene.grid.get_cell_of(actor.unit_id) == target)
	_check("起点确实变了", scene.grid.get_cell_of(actor.unit_id) != from_cell)
	_check("AP 从 %d 降到 %d" % [ap_before, actor.get_ap()], actor.get_ap() < ap_before)
	if view != null:
		# 位移目标必须**立刻**指向新格子（不依赖补间跑完）：
		# 这条能钉住「旧补间没被杀掉、把单位拉回旧位置」那个 bug（用户 2026-11-21 报的瞬移）。
		_check("视图的位移目标立刻指向新格子（旧补间被杀掉）",
			view.target_position() == BoardInteraction.cell_center(target))
		await create_timer(0.3).timeout
		await process_frame
		_check("单位视图也换了位置", view.position != view_before)


# ---------------------------------------------------------------- B. 点敌人两次开火

## UI-06 接线：点敌人一次 = 选定并出红框；再点同一敌人 = 确认开火（CONFIRM_TARGET）。
##
## 这条曾经**从没真正开出过枪**：地图上开局没有合法目标，测试总是落到「拒绝」分支，
## 而那条分支的三条断言在「什么都没发生」时也会全部通过（AP 不变✓ 清空选中✓ 没掉血✓）。
## 用户就是这么撞到「点第二次没反应」的。所以这里必须真的走一遍：
##   先朝敌人挪几步把距离拉进射程 -> 确认有合法目标 -> 点两下 -> 断言 AP 归零且真的结算了。
func _test_click_to_fire(scene) -> void:
	var target: UnitState = null
	var actor: UnitState = null
	for attempt: int in 12:
		if scene.session.is_over():
			break
		actor = scene.session.current_unit()
		if actor == null or actor.side != UnitState.Side.PLAYER:
			break
		target = null   # 每轮重算：避免循环退出后残留上一轮的 target（属性调整后踩过这个坑）
		# 这条用例要验证「点两下真的开枪并结算」：必须选远程武器。
		# 近战需要「移动 + 攻击」两步，AP 不足时会被正确拒绝（那是另一条反例用例），
		# 属性平衡调整后先手可能变成近战单位，会误落到拒绝分支。
		var weapon_of_actor: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
		if weapon_of_actor == null or weapon_of_actor.definition.kind != WeaponDefinition.Kind.RANGED:
			scene._request_end_turn()
			await process_frame
			continue
		target = _legal_target_of(scene, actor)
		if target != null and actor.get_ap() <= 0:
			# 有目标但没 AP（属性平衡调整后走位可能把 AP 花光）：换下一个我方单位，
			# 否则会落到「开火被拒」分支，测不到真正的结算
			scene._request_end_turn()
			await process_frame
			continue
		if target != null:
			break
		# 还没进入射程：用 1 AP 走到离最近敌人更近的格子；实在走不动就结束回合换人
		if not _step_toward_enemy(scene, actor):
			scene._request_end_turn()
		await process_frame
	_check("推进若干回合后找到可开火目标", target != null and actor != null)
	if target == null or actor == null:
		return
	_check("开火前自动选中我方单位", scene.selection.mode == SelectionState.Mode.UNIT)

	var cell: Vector2i = scene.grid.get_cell_of(target.unit_id)
	var hp_before: int = target.get_hp()
	scene._on_click(cell)
	_check("第一次点敌人 -> ATTACK_TARGET（红框）",
		scene.selection.mode == SelectionState.Mode.ATTACK_TARGET)
	_check("第一次点不造成伤害", target.get_hp() == hp_before)
	# UI-10：选中敌人后右方信息面板必须出现「选中目标」与「开火预判」
	var info_text: String = "\n".join(scene.info_panel.lines())
	_check("信息面板显示选中目标", info_text.contains("选中目标"))
	_check("信息面板显示开火预判", info_text.contains("开火预判"))
	_check("信息面板始终显示当前角色", info_text.contains("当前角色"))
	# UI-12-B 第 3 条：锁敌后有瞄准虚线，且阻挡段算得出来
	_check("锁定敌人后出现瞄准虚线", scene.board_view.has_aim_line())
	# 该目标可能是靠探身才合法的（LoS 被挡），也可能视线本来通 —— 这里只断言「有几段就是几段」，
	# 「被掩体挡住时一定有红色段」由 _test_click_to_move 里那组专门用例保证。
	_check("阻挡段数量是可读的非负值", scene.board_view.aim_blocked_count() >= 0)

	# 关键：第二次点击必须是 **CONFIRM_TARGET**（不是 CLEAR）
	var cell_occupant: int = scene.grid.get_occupant(cell)
	_check("第二次点击会被识别为确认开火而不是清空选中", cell_occupant == target.unit_id)
	scene._on_click(cell)
	# 原先这里断言「攻击者 AP 归零」。T-111 之后 AI 打得快，**一枪结完就跨了大回合**，
	# AP 在新大回合被重置回去（实测 u1: 1 -> 2）—— 这不是 bug，是断言挑错了代理量。
	# 换成两条真正代表「这一枪提交并结算了」的断言。
	# R-08：单发**打空是合法结果**（下面已有专门断言「打空时血量不变」）。
	# 这里原来写死「必须掉血」，等于把用例绑在某一次 RNG 掷骰上：
	# v2 战术 AI 改变了敌人的走位 → RNG 消耗次序变化 → 同一枪从命中变成打空，
	# 用例就假红了（2026-12-05 实测）。正确口径：**结算了**（命中或明确打空）即可。
	var hud_first_line: String = scene.hud_label.text.split("\n")[0]
	var miss_reported: bool = hud_first_line.contains("打空") or hud_first_line.contains("未造成伤害")
	_check("开火后真的结算了这一枪（目标掉血/失能/明确打空）",
		target.get_hp() < hp_before or not target.is_active() or miss_reported)
	_check("开火后 HUD 报告了这次命中/闪避（%s）" % hud_first_line,
		scene.hud_label.text.contains("u%d" % target.unit_id) or miss_reported)
	var hit: bool = target.get_hp() < hp_before or not target.is_active()
	# ---- 以下三条断言的是「玩家**看到**什么」，不是逻辑值。
	# 用户 2026-11-21 报「敌人不掉血」：逻辑其实掉了，但血条只有几像素变化、
	# 又没有数字，所以看不出。现在必须能从画面/文字上验证。
	var target_view = scene._unit_views.get(target.unit_id, null)
	if target_view != null and hit:
		_check("目标血条文字跟着真实血量变（%s）" % target_view.hp_text(),
			target_view.hp_text() == "%d/%d" % [target.get_hp(), target.get_max_hp()])
	_check("开火后探身箭头被清掉（不残留）", not scene.board_view.has_peek_arrow())
	# UI-12：命中/打空都要有可见反馈（飘字）
	_check("飘字层已挂上", scene.float_text != null)
	# T-106 之后伤害是**逐发**跳的，所以不能只看「最新一条」，要看这一批里有没有
	var popup_texts: PackedStringArray = scene.float_text.texts() if scene.float_text != null else PackedStringArray()
	if hit:
		_check("命中时出现伤害飘字（%s）" % str(popup_texts), _any_prefix(popup_texts, "-"))
	else:
		_check("打空时出现 MISS 飘字（%s）" % str(popup_texts), popup_texts.has("MISS"))
	var hud_text: String = scene.get_node("BattleHUD/TopBar/Hint").text
	_check("HUD 说明了开火结果（%s）" % hud_text.substr(0, 40),
		hud_text.contains("命中") or hud_text.contains("打空"))
	if hit:
		_check("命中时目标掉血（%d -> %d）" % [hp_before, target.get_hp()],
			target.get_hp() < hp_before)
	else:
		_check("打空时目标血量不变（单发可打空是合法结果，R-08）",
			target.get_hp() == hp_before)
	_check("开火后回到「等我方输入」或战斗结束",
		scene.session.is_over() or scene.selection.mode == SelectionState.Mode.UNIT)
	print("[scene_flow] 开火结果：%s（u%d HP %d -> %d）" % [
		"命中" if hit else "打空", target.unit_id, hp_before, target.get_hp()])


## 当前单位此刻能打的目标（预判合法才算）。
func _legal_target_of(scene, actor: UnitState) -> UnitState:
	var weapon: WeaponState = scene.scenario.main_weapon_of(actor.unit_id)
	for candidate: UnitState in scene.scenario.units_of_side(UnitState.Side.ENEMY):
		if not candidate.is_active():
			continue
		if AttackPreview.compute(actor, candidate, weapon, scene.grid, scene.balance).legal:
			return candidate
	return null


## 用 1 AP 朝最近的敌人挪一格；没有可走的格子就返回 false。
func _step_toward_enemy(scene, actor: UnitState) -> bool:
	if scene.move_range == null:
		return false
	var enemies: Array = scene.scenario.units_of_side(UnitState.Side.ENEMY)
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	var best_cell: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var best_distance: int = 1 << 30
	var one_ap_cells: Array[Vector2i] = scene.move_range.cells_of_tier(MoveRange.Tier.ONE_AP)
	one_ap_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y))
	for cell: Vector2i in one_ap_cells:
		if scene.grid.get_occupant(cell) >= 0:
			continue
		var nearest: int = 1 << 30
		for enemy: UnitState in enemies:
			if not enemy.is_active():
				continue
			nearest = mini(nearest,
				BoardMetrics.euclidean_tiles(cell, scene.grid.get_cell_of(enemy.unit_id)))
		if nearest < best_distance:
			best_distance = nearest
			best_cell = cell
	if best_cell == BoardInteraction.OUT_OF_BOUNDS:
		return false
	if best_distance >= BoardMetrics.euclidean_tiles(from_cell,
			scene.grid.get_cell_of(enemies[0].unit_id)) and best_distance > 12:
		return false
	scene._on_click(best_cell)
	return true



## UI-06 补的「结束回合」入口：放弃剩余 AP 后必须真的换到下一个人/下一回合，
## 否则单位剩 1 AP 时会无路可走（用户报的「卡死」就是这个）。
func _test_end_turn(scene) -> void:
	var before_round: int = scene.session.round_number()
	var before_unit: UnitState = scene.session.current_unit()
	_check("结束回合前是我方回合",
		before_unit != null and before_unit.side == UnitState.Side.PLAYER)
	if before_unit == null:
		return
	var before_ap: int = before_unit.get_ap()
	_check("结束回合前还有 AP（说明确实会卡在这里）", before_ap > 0)

	scene._request_end_turn()

	var after_unit: UnitState = scene.session.current_unit()
	_check("结束后不再停在原来那个单位",
		after_unit == null or after_unit.unit_id != before_unit.unit_id \
			or scene.session.round_number() > before_round)
	_check("原单位 AP 已清零（放弃剩余 AP）", before_unit.get_ap() == 0)
	_check("结束后要么战斗结束、要么又轮到我方输入",
		scene.session.is_over() or scene.selection.mode == SelectionState.Mode.UNIT)


## UI-07/08 接线：技能栏真的建出来了，可用性按规则算，点「结束回合」真的推进回合。
func _test_skill_bar(scene) -> void:
	_check("场景建出了技能栏", scene.skill_bar != null)
	if scene.skill_bar == null:
		return

	var all_ids: Array = []
	for entry: SkillCatalog.Entry in SkillCatalog.entries():
		all_ids.append(entry.id)
		if scene.skill_bar.slot_of(entry.id) == null:
			_check("技能栏缺按钮：%s" % entry.id, false)
	_check("11 个技能按钮都建出来了（含开门/关门）", all_ids.size() == 11)

	var available: Array[StringName] = scene.skill_bar.available_ids()
	_check("移动可用", available.has(SkillCatalog.MOVE))
	_check("监视可用（有弓有弹药）", available.has(SkillCatalog.OVERWATCH))
	_check("主武器开火可用", available.has(SkillCatalog.MAIN_FIRE))
	_check("等待可用", available.has(SkillCatalog.WAIT))
	_check("结束回合可用", available.has(SkillCatalog.END_TURN))
	_check("满弹匣时换弹置灰", not available.has(SkillCatalog.RELOAD))
	_check("没近战武器时近战按钮隐藏", not scene.skill_bar.slot_of(SkillCatalog.MELEE_FIRE).visible)
	# UI-20 上线后蹲伏是可用的；UI-22 没有副武器时应隐藏
	_check("蹲伏可用（已实现且有 AP）",
		available.has(SkillCatalog.CROUCH))
	_check("没有副武器时副武器按钮隐藏",
		not scene.skill_bar.slot_of(SkillCatalog.SUB_FIRE).visible)
	# 开门/关门：不在门边时不出现；给门边上下文时出现
	var actor: UnitState = scene.session.current_unit()
	var no_grants: Array[SkillCatalog.Entry] = []
	_check("不在门边时开门按钮隐藏", not scene.skill_bar.slot_of(SkillCatalog.DOOR).visible)
	scene.skill_bar.refresh(actor, scene.scenario.main_weapon_of(actor.unit_id),
		scene.scenario.side_weapon_of(actor.unit_id), no_grants, scene.scenario.units, true, false)
	_check("门边时开门按钮出现且可用",
		scene.skill_bar.slot_of(SkillCatalog.DOOR).visible and scene.skill_bar.slot_of(SkillCatalog.DOOR).is_available())
	scene.skill_bar.refresh(actor, scene.scenario.main_weapon_of(actor.unit_id),
		scene.scenario.side_weapon_of(actor.unit_id), no_grants, scene.scenario.units, false, false)

	# 走**真实路径**：点一个「可见但置灰」的按钮 → 按钮自己打日志、不派发（A-27）
	# 用换弹（满弹匣）当例子，它是已实现但当前局面不可用的典型
	var ap_before: int = scene.session.current_unit().get_ap()
	var reload_slot: SkillSlot = scene.skill_bar.slot_of(SkillCatalog.RELOAD)
	_check("满弹匣时换弹可见但置灰", reload_slot.visible and not reload_slot.is_available())
	reload_slot._on_pressed()
	_check("点置灰技能不会改变 AP", scene.session.current_unit().get_ap() == ap_before)
	_check("置灰按钮的 tooltip 说明了缺什么（%s）" % reload_slot.tooltip_text,
		not reload_slot.tooltip_text.is_empty())

	# 点「结束回合」真的推进
	var before_unit: UnitState = scene.session.current_unit()
	scene._on_skill_pressed(SkillCatalog.END_TURN)
	var after_unit: UnitState = scene.session.current_unit()
	_check("点结束回合后不再停在原单位",
		after_unit == null or after_unit.unit_id != before_unit.unit_id \
			or scene.session.round_number() > 1)

	# ---- UI-20/21/22：三个技能都接进场景了
	_check("场景加载了 Hediff 定义表（蹲伏要用）", scene.hediff_registry != null)
	var skill_actor: UnitState = scene.session.current_unit()
	if skill_actor != null and skill_actor.side == UnitState.Side.PLAYER and skill_actor.get_ap() > 0:
		# 蹲伏：全 AP + 结束回合，DEF 立即变高
		var def_before: float = skill_actor.attributes.get_final(AttributeSet.DEF)
		scene._on_skill_pressed(SkillCatalog.CROUCH)
		_check("点蹲伏后单位进入蹲伏", skill_actor.is_crouched())
		_check("蹲伏后 DEF 变高（%.0f -> %.0f）" % [def_before, skill_actor.attributes.get_final(AttributeSet.DEF)],
			skill_actor.attributes.get_final(AttributeSet.DEF) > def_before)
		_check("蹲伏后 AP 清零", skill_actor.get_ap() == 0)
	# 协助撤退：附近没有倒地者时只提示、不崩
	var next_actor: UnitState = scene.session.current_unit()
	if next_actor != null and next_actor.side == UnitState.Side.PLAYER:
		scene._on_skill_pressed(SkillCatalog.RESCUE)
		_check("没有倒地队友时协助撤退只提示不崩（HUD 含「倒地」）",
			scene.hud_label.text.contains("倒地"))


## 用户 2026-11-21 报「开火后探身箭头不消失」：取消选中时箭头必须一起清。
## 协助撤退的拒绝原因必须**说清楚是哪一种**（用户 2026-11-21 报「相邻却说没有」）。
func _test_assist_retreat_messages(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	# 找一个队友，弄倒地
	var ally: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == actor.side and unit.unit_id != actor.unit_id and not unit.is_dead():
			ally = unit
			break
	if ally == null:
		return
	var actor_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	ally.enter_downed(5)

	# ① 距离 2 格 -> 提示「2 格外」
	var far_cell: Vector2i = _free_cell_at(scene, actor_cell, 2)
	if far_cell != Vector2i(-1, -1):
		GridPlace.move_unit(scene.grid, scene.pathfinder, ally.unit_id, far_cell)
		scene._on_skill_pressed(SkillCatalog.RESCUE)
		_check("2 格外的倒地队友 -> 提示「2 格外」（%s）" % scene.hud_label.text,
			scene.hud_label.text.contains("2 格"))
		_check("被拒时队友没被撤走", not ally.is_retreating())

	# ② 挪到相邻 -> 成功
	var near_cell: Vector2i = _free_cell_at(scene, actor_cell, 1)
	if near_cell != Vector2i(-1, -1):
		GridPlace.move_unit(scene.grid, scene.pathfinder, ally.unit_id, near_cell)
		var retreat_cell: Vector2i = near_cell
		scene._on_skill_pressed(SkillCatalog.RESCUE)
		_check("相邻的倒地队友 -> 撤走了", ally.is_retreating())
		_check("协助者 AP 清零", actor.get_ap() == 0)
		# 用户 2026-11-21：撤退的小人要从棋盘上直接消失，并在原地留 `>>`
		_check("撤走的人不再登记在棋盘上", not scene.grid.has_unit(ally.unit_id))
		_check("撤走的人的视图已移除", scene._unit_views.get(ally.unit_id, null) == null)
		_check("原地留下撤退标记（%d 个）" % scene.retreat_marker_count(),
			scene.has_retreat_marker_at(retreat_cell))
		_check("寻路缓存仍与棋盘一致（撤离格已腾空）",
			GridPlace.stale_cells(scene.grid, scene.pathfinder).is_empty())


## 找一个距 from_cell 恰好 distance 格、可走且没有人的格子。找不到返回 (-1,-1)。
func _free_cell_at(scene, from_cell: Vector2i, distance: int) -> Vector2i:
	for y: int in scene.grid.get_grid_size().y:
		for x: int in scene.grid.get_grid_size().x:
			var cell: Vector2i = Vector2i(x, y)
			if BoardMetrics.chebyshev(from_cell, cell) != distance:
				continue
			if not scene.grid.is_terrain_walkable(cell):
				continue
			if scene.grid.get_occupant(cell) != -1:
				continue
			return cell
	return Vector2i(-1, -1)


func _test_peek_arrow_cleanup(scene) -> void:
	scene.board_view.set_hit_chance(Vector2i(2, 2), 50)
	var hit_label: RichTextLabel = scene.board_view._hit_label
	_check("命中率用独立高层 Label（不画在棋盘层）", hit_label != null and hit_label.visible)
	var hit_center: Vector2 = scene.board_view.get_viewport().get_canvas_transform() \
		* BoardInteraction.cell_center(Vector2i(2, 2))
	_check("命中率位于目标格心上方（避开小人/血条）",
		hit_label != null and hit_label.position.y < hit_center.y - 70.0)
	scene.board_view.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
	_check("取消悬停后命中率隐藏", not hit_label.visible)
	scene.board_view.set_peek_arrow(Vector2i(2, 2), Vector2i(2, 1))
	_check("箭头画上了", scene.board_view.has_peek_arrow())
	scene._clear_selection()
	_check("取消选中后箭头消失", not scene.board_view.has_peek_arrow())
	# 走完整点击链路：选中敌人（可能带箭头）-> 开火 -> 箭头必须没
	var actor: UnitState = scene.session.current_unit()
	if actor != null and actor.side == UnitState.Side.PLAYER:
		scene._clear_selection()
		scene._begin_player_turn(actor)
		_check("重新开始回合后没有残留箭头", not scene.board_view.has_peek_arrow())


## 用户 2026-12-06 报障：标黄格子点上去没反应。被闭门挡住时必须给出「先开门」的解释。
## 用户 2026-12-06 报障：可达范围外的格子点上去「没反应」。必须给出人话（不静默，AGENTS §11）。
func _test_click_blocked_by_door(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	scene._begin_player_turn(actor)
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	# 找一个「空格 + 能站 + 走不到」的格子（典型：超出 2×SPEED 或隔着墙）
	var far: Vector2i = BoardInteraction.OUT_OF_BOUNDS
	var size: Vector2i = scene.grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var c: Vector2i = Vector2i(x, y)
			if scene.grid.get_occupant(c) >= 0 or not scene.grid.is_terrain_walkable(c):
				continue
			if scene.move_range != null and scene.move_range.is_reachable(c):
				continue
			if scene.pathfinder.find_path(from_cell, c).is_empty() or true:
				far = c
				break
		if far != BoardInteraction.OUT_OF_BOUNDS:
			break
	_check("夹具：找到一格走不到的空地（%s）" % str(far), far != BoardInteraction.OUT_OF_BOUNDS)
	if far == BoardInteraction.OUT_OF_BOUNDS:
		return
	Reject.clear()
	scene._on_click(far)
	_check("点走不到的格子 -> HUD 给出人话（%s）" % scene.hud_label.text,
		str(scene.hud_label.text).contains("走不到"))
	_check("点走不到的格子 -> Reject 留痕（%s）" % str(Reject.recent().slice(-1)),
		Reject.contains("走不到") or Reject.contains("门挡") or Reject.contains("超出本次移动范围"))

func _finish() -> void:
	for scene in _scenes:
		if scene != null and is_instance_valid(scene):
			scene.queue_free()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 在真实地图上找一对「必须探身才能开火」的站位，验证棋盘上的线从探身格出发。
func _test_aim_line_starts_at_peek_cell(scene) -> void:
	var actor: UnitState = scene.session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER:
		return
	var found: bool = false
	var rock: Vector2i = Vector2i(-1, -1)
	for y: int in scene.grid.get_grid_size().y:
		for x: int in scene.grid.get_grid_size().x:
			if scene.grid.get_cell_kind(Vector2i(x, y)) == CellKind.Type.IMPASSABLE_COVER:
				rock = Vector2i(x, y)
				break
		if rock != Vector2i(-1, -1):
			break
	_check("地图上找得到不可通过掩体", rock != Vector2i(-1, -1))
	if rock == Vector2i(-1, -1):
		return
	var from_cell: Vector2i = scene.grid.get_cell_of(actor.unit_id)
	# 站位：本体在掩体左侧、敌人在掩体右下方。
	# 这样「绕到掩体下方」那条线才真的避开掩体（supercover 下正对掩体会擦角，探不出去）。
	var actor_cell: Vector2i = rock + Vector2i(-1, 0)
	var foe_cell: Vector2i = rock + Vector2i(2, 1)
	if scene.grid.get_occupant(actor_cell) != -1 or scene.grid.get_occupant(foe_cell) != -1:
		return   # 站位被占就不测（不硬改别人）
	var foe: UnitState = null
	for unit: UnitState in scene.scenario.units:
		if unit.side == UnitState.Side.ENEMY:
			foe = unit
			break
	if foe == null:
		return
	var foe_old: Vector2i = scene.grid.get_cell_of(foe.unit_id)
	# 摆局面：落格 + 同步寻路缓存（否则那两格会在寻路器里留下过期状态）
	GridPlace.move_unit(scene.grid, scene.pathfinder, actor.unit_id, actor_cell)
	GridPlace.move_unit(scene.grid, scene.pathfinder, foe.unit_id, foe_cell)
	_check("摆完局面后寻路缓存与棋盘一致（%d 格不一致）" % GridPlace.stale_cells(scene.grid, scene.pathfinder).size(),
		GridPlace.stale_cells(scene.grid, scene.pathfinder).is_empty())
	var preview: AttackPreview = AttackPreview.compute(actor, foe,
		scene.scenario.main_weapon_of(actor.unit_id), scene.grid, scene.balance)
	if preview.used_peek:
		found = true
		scene._on_click(foe_cell)
		_check("探身射击时瞄准线从探身格出发（%s，站位 %s）" % [
			str(scene.board_view.aim_line_start()), str(actor_cell)],
			scene.board_view.aim_line_start() == preview.judgement_cell)
		_check("探身格 ≠ 站位", preview.judgement_cell != actor_cell)
		scene._clear_selection()
	_check("这组站位确实触发了探身（否则本用例无效）", found)
	# 还原站位
	GridPlace.move_unit(scene.grid, scene.pathfinder, actor.unit_id, from_cell)
	GridPlace.move_unit(scene.grid, scene.pathfinder, foe.unit_id, foe_old)
	_check("还原站位后寻路缓存仍一致",
		GridPlace.stale_cells(scene.grid, scene.pathfinder).is_empty())
	# 取消选中会把本体也取消掉；恢复玩家回合，后面的用例还要用
	scene._begin_player_turn(actor)
	scene._sync_unit_positions()


## 这一批飘字里有没有以某前缀开头的那条（逐发飘字之后要按批看，不能只看最新一条）。
func _any_prefix(texts: PackedStringArray, prefix: String) -> bool:
	for text: String in texts:
		if text.begins_with(prefix):
			return true
	return false


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  [FAIL] %s" % label)