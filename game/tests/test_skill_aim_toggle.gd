extends SceneTree
## 技能栏点按语义（用户 2026-12-06 口径）：
##   · 操控当前单位时**无需先点选单位**，点技能即生效；
##   · 开火类（主武器/副武器/近战）第一次点 = 显示绿色射程 + 按钮上出现倒三角（尖端指图标）；
##     第二次点同一按钮 = 取消（绿框与三角同时消失）。
## 运行：godot --headless --path game -s res://tests/test_skill_aim_toggle.gd

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene = null
## 把敌人临时挪走后用来复原的原位
var _foe_home: Vector2i = Vector2i(-1, -1)


## 已锁定目标 id（旧代码没有这个字段 → null，红得干净）
func _locked() -> Variant:
	return _scene.intents.target_intents.get("locked_unit_id")


func _initialize() -> void:
	print("=== 技能栏点按：开/关瞄准 + 绿三角 ===")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _slot(id: StringName):
	if _scene == null or _scene.hud == null or _scene.hud.skill_bar == null:
		return null
	return _scene.hud.skill_bar.slot_of(id)


## 按钮的「已瞄准」状态（用 get 避免旧代码上因缺属性而崩，红得更干净）
func _slot_armed(id: StringName) -> bool:
	var slot = _slot(id)
	if slot == null:
		return false
	var value: Variant = slot.get("armed")
	return value is bool and bool(value)


## 按钮上的锁定文字（旧代码没有这个 API 时返回空串，红得干净）
func _slot_label(id: StringName) -> String:
	var slot = _slot(id)
	if slot == null or not slot.has_method("armed_label_text"):
		return ""
	return str(slot.call("armed_label_text"))


func _slot_triangle_points(id: StringName) -> int:
	var slot = _slot(id)
	if slot == null or not slot.has_method("armed_triangle_points"):
		return -1
	return (slot.call("armed_triangle_points") as PackedVector2Array).size()


func _run() -> void:
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.auto_advance = false
	_scene.enemy_aim_seconds = 0.0
	get_root().add_child(_scene)
	await _frames(6)
	if not _scene.session.is_over():
		await _scene._advance_until_player_turn()
	await _frames(4)
	var actor: UnitState = _scene.session.current_unit()
	_check("进入我方回合（u%s）" % (str(actor.unit_id) if actor != null else "-"), actor != null)
	if actor == null:
		_finish()
		return
	_check("回合开始时当前单位已被选中（无需玩家点选，selected=%d）" % _scene.selection.selected_unit_id,
		_scene.selection.selected_unit_id == actor.unit_id)

	# ---- ① 不点选单位，直接按主武器 → 进入瞄准（armed=main + 绿框 + 三角）
	_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(4)
	_check("不点选单位也能进瞄准（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "main")
	_check("瞄准时棋盘显示绿色射程", _scene.board_view.has_weapon_range())
	_check("主武器按钮出现「已瞄准」标记", _slot_armed(SkillCatalog.MAIN_FIRE))
	_check("倒三角是三顶点几何（%d）" % _slot_triangle_points(SkillCatalog.MAIN_FIRE),
		_slot_triangle_points(SkillCatalog.MAIN_FIRE) == 3)
	var tri: PackedVector2Array = (_slot(SkillCatalog.MAIN_FIRE).call("armed_triangle_points") as PackedVector2Array) if _slot_triangle_points(SkillCatalog.MAIN_FIRE) == 3 else PackedVector2Array()
	if tri.size() == 3:
		var tip_y: float = tri[0].y
		var all_below: bool = true
		for i: int in range(1, 3):
			if tri[i].y >= tip_y:
				all_below = false
		_check("三角是倒着的（尖端在最下方，tip_y=%.1f）" % tip_y, all_below)
		var slot_size: Vector2 = _slot(SkillCatalog.MAIN_FIRE).size
		_check("尖端水平对齐图标中心（%.1f vs %.1f）" % [tri[0].x, slot_size.x * 0.5],
			absf(tri[0].x - slot_size.x * 0.5) <= 1.0)

	# ---- ② 再点一次同一按钮 → 取消（绿框与三角同时消失）
	_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(4)
	_check("再点一次取消瞄准（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "")
	_check("取消后绿色射程收起", not _scene.board_view.has_weapon_range())
	_check("取消后三角消失", not _slot_armed(SkillCatalog.MAIN_FIRE))

	# ---- ②b 锁定语义（用户 2026-12-06）：瞄准后第一次点敌人 = 只锁定 + 显示 [LOCK ON]，
	#      再点同一个才开火；「先锁敌、后按开火按钮」也不能一点就走火。
	var foe_in_range: UnitState = _place_enemy_in_range(actor)
	_check("夹具：敌人已放到射程内（u%s）" % (str(foe_in_range.unit_id) if foe_in_range != null else "-"),
		foe_in_range != null)
	if foe_in_range != null:
		var foe_cell: Vector2i = _scene.grid.get_cell_of(foe_in_range.unit_id)
		# 先不按开火：点一次敌人（未瞄准）→ 只是锁定/预判
		_scene.intents.on_click(foe_cell)
		await _frames(3)
		_check("未瞄准时点敌人 → 进入锁定（mode=%d）" % _scene.selection.mode,
			_scene.selection.mode == SelectionState.Mode.ATTACK_TARGET)
		# 再按开火按钮：armed 且**没有**锁定（必须重新点一次敌人）
		_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
		await _frames(3)
		_check("按开火后进入瞄准（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
			_scene.intents.target_intents.armed_slot == "main")
		_check("刚按开火时还没有锁定（locked=%d）" % _locked(),
			_locked() == -1)
		_check("刚按开火时标记上没有 LOCK ON（%s）" % _slot_label(SkillCatalog.MAIN_FIRE),
			_slot_label(SkillCatalog.MAIN_FIRE) == "")
		var ap_before: int = actor.get_ap()
		var hp_before: int = foe_in_range.get_hp()
		# 第一次点同一个敌人：**只锁定，不能开火**（这是用户报的误触 bug）
		_scene.intents.on_click(foe_cell)
		await _frames(6)
		_check("第一次点敌人不开火（AP %d→%d，HP %d→%d）" % [ap_before, actor.get_ap(), hp_before, foe_in_range.get_hp()],
			actor.get_ap() == ap_before and foe_in_range.get_hp() == hp_before)
		_check("第一次点敌人 = 锁定（locked=%d）" % _locked(),
			_locked() == foe_in_range.unit_id)
		_check("锁定后三角显示 [LOCK ON]（%s）" % _slot_label(SkillCatalog.MAIN_FIRE),
			_slot_label(SkillCatalog.MAIN_FIRE) == "[LOCK ON]")
		_check("锁定后绿色射程仍在（armed ⇔ 绿框+三角）", _scene.board_view.has_weapon_range())
		_check("锁定后信息栏有预判（%s）" % ("有" if _scene.hud.info_panel._preview != null else "无"),
			_scene.hud.info_panel._preview != null)
		_check("锁定后信息栏显示命中/公式",
			not _scene.hud.info_panel.formula_text().is_empty())
		# 第二次点同一个敌人：真正开火
		_scene.intents.on_click(foe_cell)
		await _frames(14)
		var fired: bool = actor.get_ap() < ap_before or foe_in_range.get_hp() < hp_before \
			or str(_scene.hud_label.text).contains("打空") \
			or str(_scene.hud_label.text).contains("未造成伤害") \
			or str(_scene.hud_label.text).contains("造成")
		_check("第二次点同一个敌人真的开火（AP %d→%d，HP %d→%d）" % [ap_before, actor.get_ap(), hp_before, foe_in_range.get_hp()], fired)
		_check("开火后瞄准与锁定都被清空（armed=%s locked=%d）" % [str(_scene.intents.target_intents.armed_slot), _locked()],
			_scene.intents.target_intents.armed_slot == "" and _locked() == -1)
		_check("开火后三角消失", not _slot_armed(SkillCatalog.MAIN_FIRE))
		_check("开火后射程收起", not _scene.board_view.has_weapon_range())
		# 复原：把敌人放回原位，后面的用例还要用
		_scene.grid.place_unit(foe_in_range.unit_id, _foe_home)
		_scene.pathfinder.sync_cells([foe_cell, _foe_home])
		await _frames(2)

	# ---- ③ 换人（回合切换）必须清掉瞄准态	_scene.intents.on_skill_pressed(SkillCatalog.MAIN_FIRE)
	await _frames(3)
	_scene._begin_player_turn(actor)
	await _frames(3)
	_check("换人/重新开始回合后瞄准态被清空（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
		_scene.intents.target_intents.armed_slot == "")
	_check("换人后没有按钮处于已瞄准", not _slot_armed(SkillCatalog.MAIN_FIRE))

	# ---- ④ 近战单位：点近战按钮也走同样的开/关
	var melee_actor: UnitState = await _goto_melee_unit()
	_check("找到持近战武器的我方单位（u%s）" % (str(melee_actor.unit_id) if melee_actor != null else "-"),
		melee_actor != null)
	if melee_actor != null:
		_scene.intents.on_skill_pressed(SkillCatalog.MELEE_FIRE)
		await _frames(4)
		_check("近战点一次进瞄准（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
			_scene.intents.target_intents.armed_slot == "melee")
		_check("近战瞄准也显示绿色射程", _scene.board_view.has_weapon_range())
		_check("近战按钮出现已瞄准标记", _slot_armed(SkillCatalog.MELEE_FIRE))
		_scene.intents.on_skill_pressed(SkillCatalog.MELEE_FIRE)
		await _frames(4)
		_check("近战再点一次取消（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
			_scene.intents.target_intents.armed_slot == "")
		_check("近战取消后射程收起", not _scene.board_view.has_weapon_range())
		# 近战瞄准后点敌人 = 用近战武器开火（真实入口，验证 armed 被消费、界面不残留）
		var foe: UnitState = null
		for unit: UnitState in _scene.scenario.units:
			if unit.side != UnitState.Side.PLAYER and unit.is_active():
				foe = unit
				break
		_check("有可攻击的敌人（前置）", foe != null)
		if foe != null:
			var melee_cell: Vector2i = _scene.grid.get_cell_of(melee_actor.unit_id)
			var foe_cell: Vector2i = _scene.grid.get_cell_of(foe.unit_id)
			var spot: Vector2i = Vector2i(-1, -1)
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c: Vector2i = foe_cell + d
				if _scene.grid.is_inside(c) and _scene.grid.is_terrain_walkable(c) \
						and _scene.grid.get_occupant(c) < 0:
					spot = c
					break
			if spot.x >= 0:
				_scene.grid.place_unit(melee_actor.unit_id, spot)
				_scene.pathfinder.sync_cells([melee_cell, spot])
				_scene.intents.on_skill_pressed(SkillCatalog.MELEE_FIRE)
				await _frames(3)
				var ap_before: int = melee_actor.get_ap()
				_scene.intents.on_click(foe_cell)
				await _frames(3)
				_scene.intents.on_click(foe_cell)
				await _frames(12)
				var settled: bool = melee_actor.get_ap() < ap_before \
					or str(_scene.hud_label.text).contains("打空") \
					or str(_scene.hud_label.text).contains("未造成伤害") \
					or str(_scene.hud_label.text).contains("造成")
				_check("近战瞄准后点敌人真的开火了（AP %d→%d）" % [ap_before, melee_actor.get_ap()], settled)
				_check("开火后瞄准态被消费（armed=%s）" % str(_scene.intents.target_intents.armed_slot),
					_scene.intents.target_intents.armed_slot == "")
				_check("开火后绿三角消失", not _slot_armed(SkillCatalog.MELEE_FIRE))
				_check("开火后射程收起", not _scene.board_view.has_weapon_range())
	_finish()


## 把一个敌人放到 actor 的射程内（先算合法再落格），返回那个敌人。
func _place_enemy_in_range(actor: UnitState) -> UnitState:
	var foe: UnitState = null
	for unit: UnitState in _scene.scenario.units:
		if unit.side != UnitState.Side.PLAYER and unit.is_active():
			foe = unit
			break
	if foe == null or actor == null:
		return null
	_foe_home = _scene.grid.get_cell_of(foe.unit_id)
	var from_cell: Vector2i = _scene.grid.get_cell_of(actor.unit_id)
	var weapon: WeaponState = _scene.scenario.main_weapon_of(actor.unit_id)
	for d: int in range(1, 7):
		for dy: int in range(-d, d + 1):
			for dx: int in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) != d:
					continue
				var c: Vector2i = from_cell + Vector2i(dx, dy)
				if not _scene.grid.is_inside(c) or not _scene.grid.is_terrain_walkable(c):
					continue
				if _scene.grid.get_occupant(c) >= 0:
					continue
				_scene.grid.place_unit(foe.unit_id, c)
				_scene.pathfinder.sync_cells([_foe_home, c])
				var preview: AttackPreview = AttackPreview.compute(
					actor, foe, weapon, _scene.grid, _scene.balance)
				if preview.legal:
					return foe
				_scene.grid.place_unit(foe.unit_id, _foe_home)
				_scene.pathfinder.sync_cells([c, _foe_home])
	return null


## 把回合推进到一个「主武器是近战」的我方单位身上。
func _goto_melee_unit() -> UnitState:
	for attempt: int in 8:
		var actor: UnitState = _scene.session.current_unit()
		if actor != null and actor.side == UnitState.Side.PLAYER:
			var weapon: WeaponState = _scene.scenario.main_weapon_of(actor.unit_id)
			var melee: WeaponState = null
			for w: WeaponState in [_scene.scenario.main_weapon_of(actor.unit_id), _scene.scenario.side_weapon_of(actor.unit_id)]:
				if w != null and w.definition != null and w.definition.is_melee():
					melee = w
					break
			if melee != null and weapon != null:
				return actor
		_scene.intents.request_end_turn()
		await _frames(6)
		await _scene._advance_until_player_turn()
		await _frames(4)
	return null


func _finish() -> void:
	if _scene != null:
		_scene.queue_free()
	await _frames(1)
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
