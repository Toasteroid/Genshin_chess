extends SceneTree
## 用户 2026-12-30 bug 8 守卫：黄区（2AP 冲刺）最边缘格点击移动「静默失败」（小人不动、AP 不扣、无任何反应）。
## 根因：MoveCommit/MoveAction 的拒绝路径没有 HUD / Reject 留痕 —— try_move 提交后不检查行动结果，
## MoveAction 第一步 _pay_move_cost 失败（冲刺要求满 2 AP，实际只剩 1 AP 等边界情况）→ 静默作废。
## 口径（§11 禁止静默失败）：先校验后提交；构造失败/AP 不足/提交后作废都必须 Reject.warn + HUD 文案 + 重算移动范围。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const BattleRequestClass = preload("res://scripts/systems/session/battle_request.gd")
const Reject = preload("res://scripts/ui/battle/reject.gd")
const LEVEL_ID: String = "fairy_village_trainground_2"
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"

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
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _wait_ready(battle: Node, unit_id: int, max_frames: int = 400) -> bool:
	for _i: int in max_frames:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id == unit_id:
			return true
	return false


func _run() -> void:
	print("=== 黄区边缘格点击移动：拒绝必须可见（bug 8）===")
	BattleRequestClass.set_pending(LEVEL_ID, MAP_PATH, [{
		"config": "jeremia", "main_weapon": "sword_01", "side_weapon": "standard_pistol",
		"armor": "", "gear": "",
	}], {})
	var battle = BattleScenePack.instantiate()
	battle.pacing_enabled = false
	battle.enemy_aim_seconds = 0.0
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	var driver = Driver.new()
	root.add_child(driver)
	driver.setup(battle, {"actor_id": 1})
	driver.running = true
	await _frames(2)
	battle.story_runner.skip_chapter()
	await _frames(8)
	await driver._advance_dialogue(150)
	await _frames(6)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	await _wait_ready(battle, 1)
	var actor: UnitState = battle.scenario.unit_by_id(1)
	var speed: int = actor.attributes.get_final_int(AttributeSet.SPEED)
	var mr: MoveRange = battle.move_range
	_check("轮到车尔尼且已算出移动范围（AP=%d / SPEED=%d / 可达=%d）" % [
		actor.get_ap(), speed, 0 if mr == null else mr.count()],
		battle.input_unit_id == 1 and mr != null and actor.get_ap() == 2)
	if mr == null:
		_finish()
		return
	# 找一格「黄区最边缘」：2AP 冲刺档（步数 > SPEED 且 ≤ 2×SPEED）
	var edge_cell: Vector2i = Vector2i(-1, -1)
	for raw_cell: Vector2i in mr.cells():
		if mr.tier_of(raw_cell) == MoveRange.Tier.ALL_AP and mr.steps_of(raw_cell) > speed:
			edge_cell = raw_cell
			break
	_check("找到黄区冲刺边缘格（%s，%d 步 / SPEED %d）" % [
		str(edge_cell), mr.steps_of(edge_cell) if edge_cell.x >= 0 else -1, speed], edge_cell.x >= 0)
	if edge_cell.x < 0:
		_finish()
		return
	# 边界情形：单位只剩 1 AP（冲刺要求满 2 AP），而范围还是按 2 AP 画的（如状态刚变化 / 重算前的边界帧）
	actor.set_ap(1)
	var before_cell: Vector2i = battle.grid.get_cell_of(1)
	var rejects_before: int = Reject.recent().size()
	await driver._click_world(edge_cell)
	await _frames(24)
	var recent_text: String = ""
	for i: int in range(Reject.recent().size() - 1, -1, -1):
		if Reject.recent().size() > rejects_before and str(Reject.recent()[i]).contains("移动"):
			recent_text = str(Reject.recent()[i])
			break
	var hud_text: String = str(battle.hud_label.text)
	_check("点击黄区边缘格（只剩 1 AP）：留下 Reject 日志「%s」" % recent_text,
		Reject.recent().size() > rejects_before and recent_text.contains("移动"))
	_check("HUD 有可见文案（「%s」）——旧代码静默无反应" % hud_text,
		hud_text.contains("AP 不足") or hud_text.contains("走不到"))
	_check("小人没有移动 / AP 没被扣（格 %s → %s，AP=%d）" % [
		str(before_cell), str(battle.grid.get_cell_of(1)), actor.get_ap()],
		battle.grid.get_cell_of(1) == before_cell and actor.get_ap() == 1)
	# 拒绝后移动范围已经重算/清空（_clear_selection 会清掉 move_range）——绝不能再留着按 2AP 画的旧黄区
	var mr_after: MoveRange = battle.move_range
	_check("拒绝后不再保留按 2AP 画的旧黄区（move_range=%s，该格可达=%s）" % [
		"null" if mr_after == null else "有值",
		str(mr_after.is_reachable(edge_cell)) if mr_after != null else "false"],
		mr_after == null or not mr_after.is_reachable(edge_cell))
	driver.running = false
	driver.queue_free()
	battle.queue_free()
	await _frames(2)
	_finish()


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
