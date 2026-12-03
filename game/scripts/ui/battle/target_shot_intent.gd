class_name TargetShotIntent
extends RefCounted
## 表现层的**纯计划**：点一个靶子格该不该开火、为什么不能开、开火后说什么。
## 不做任何状态修改（状态由 TargetShotAction 改），也不碰场景/UI 节点 —— 便于单测。
## 依赖方向：ui/battle → core（只读查询），无反向边。

const SCOPE: String = "靶场"


## 返回 {ok: bool, action: TargetShotAction, hud: String, reason: String, detail: String}
## ok=false 时 reason/detail 供 Reject.warn 使用；hud 是玩家可见文案（可为空）。
static func plan(
	session: BattleSession,
	scenario: BattleScenario,
	selection: SelectionState,
	cell: Vector2i,
	events: Array,
	secondary: bool = false
) -> Dictionary:
	if session == null or scenario == null or scenario.targets == null:
		return {"ok": false, "action": null, "hud": "", "reason": "没有靶场配置", "detail": ""}
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or (selection != null and selection.selected_unit_id != actor.unit_id):
		return {"ok": false, "action": null, "hud": "没有选中我方单位", "reason": "没有选中我方单位", "detail": "cell=%s" % str(cell)}
	if not scenario.targets.has(cell):
		return {"ok": false, "action": null, "hud": "这一格没有靶子", "reason": "这一格没有靶子", "detail": str(cell)}
	# 不在这里做 LoS 判定：靶子射击的唯一战斗规则入口是 TargetShotAction。
	# 这里只做 UI 预检（目标存在/AP/弹药），真实开火由动作层统一拒绝。
	var slot: String = "main"
	var cost: ApEconomy.Cost = ApEconomy.all_remaining()
	if secondary:
		if scenario.side_weapon_of(actor.unit_id) == null:
			return {"ok": false, "action": null, "hud": "这把枪没有副武器", "reason": "没有副武器", "detail": "u%d" % actor.unit_id}
		slot = "secondary"
		cost = ApEconomy.fixed_cost(1, false)
	if not ApEconomy.can_purchase(actor.get_ap(), cost):
		return {"ok": false, "action": null,
			"hud": "AP 不足：%s（当前 %d）" % ["副武器射击要 1 AP" if secondary else "主武器射击要耗费全部 AP", actor.get_ap()],
			"reason": "AP 不足", "detail": "ap=%d" % actor.get_ap()}
	var weapon: WeaponState = scenario.side_weapon_of(actor.unit_id) 		if secondary else scenario.main_weapon_of(actor.unit_id)
	if weapon != null and not weapon.has_infinite_ammo() and weapon.ammo <= 0:
		return {"ok": false, "action": null, "hud": "弹匣已空，先换弹",
			"reason": "没有弹药", "detail": "u%d" % actor.unit_id}
	var attacker_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id) if scenario.grid != null else Vector2i(-1, -1)
	var cell_kind_of: Callable = Callable(scenario.grid, "cell_kind_at") if scenario.grid != null else Callable()
	var shot: TargetShotAction = TargetShotAction.new(
		actor, cell, scenario.targets, events, cost, slot, weapon, attacker_cell, cell_kind_of)
	# 规则预检交给动作层 validate()，避免 UI 和逻辑层各写一份 LoS 判定。
	var reject_reason: String = shot.validate()
	if not reject_reason.is_empty():
		return {"ok": false, "action": null,
			"hud": "无法开火：%s" % reject_reason, "reason": reject_reason,
			"detail": "%s -> %s" % [str(attacker_cell), str(cell)]}
	return {"ok": true, "action": shot,
		"hud": "副武器瞄准靶心（1 AP，不结束回合）……" if secondary else "瞄准靶心……",
		"reason": "", "detail": ""}


## 执行：成功则提交动作、等推进、写反馈；失败则 Reject + HUD（保持双通道）。
## ctx 需要：session / scenario / selection / hud / player_source / clear_selection / advance / events
func execute(ctx: Dictionary, cell: Vector2i) -> void:
	var session: BattleSession = ctx.get("session") as BattleSession
	var scenario: BattleScenario = ctx.get("scenario") as BattleScenario
	var selection: SelectionState = ctx.get("selection") as SelectionState
	var hud: BattleHud = ctx.get("hud") as BattleHud
	var clear_selection: Callable = ctx.get("clear_selection", Callable())
	var advance: Callable = ctx.get("advance", Callable())
	var secondary: bool = bool(ctx.get("secondary", false))
	var plan_result: Dictionary = plan(session, scenario, selection, cell, ctx.get("events", []) as Array, secondary)
	if not bool(plan_result["ok"]):
		Reject.warn(SCOPE, str(plan_result["reason"]), str(plan_result["detail"]))
		if on_reject_clear(clear_selection):
			pass
		if hud != null and not str(plan_result["hud"]).is_empty():
			hud.set_hud(str(plan_result["hud"]))
		return
	var shot: TargetShotAction = plan_result["action"] as TargetShotAction
	var player_source: PlayerActionSource = ctx.get("player_source") as PlayerActionSource
	if player_source == null:
		Reject.warn(SCOPE, "缺少玩家动作来源", "")
		return
	player_source.push_action(shot)
	var on_shot_fired: Callable = ctx.get("on_shot_fired", Callable())
	if on_shot_fired.is_valid():
		on_shot_fired.call(shot.attacker.unit_id, shot.slot)
	if clear_selection.is_valid():
		clear_selection.call()
	if hud != null:
		hud.set_hud(str(plan_result["hud"]))
	if advance.is_valid():
		await advance.call()
	if hud != null:
		hud.refresh_top_bar(session.current_unit() if session != null else null, shot.slot)
		var text: String = result_text(shot, scenario.targets if scenario != null else null)
		if not text.is_empty():
			hud.set_hud(text)
	if not shot.rejected_reason.is_empty():
		Reject.warn(SCOPE, "射击被拒：%s" % shot.rejected_reason, str(cell))


func on_reject_clear(clear_selection: Callable) -> bool:
	if clear_selection.is_valid():
		clear_selection.call()
	return true


## 开火结果文案（单一出口：玩家可见的靶场反馈只从这里来）
static func result_text(shot: TargetShotAction, targets: TargetState) -> String:
	if shot == null or targets == null:
		return ""
	if not shot.rejected_reason.is_empty():
		return "靶场射击被拒：%s" % shot.rejected_reason
	if shot.destroyed_now:
		return "打掉一个靶子（还剩 %d 个）" % targets.remaining()
	return "命中靶子（还剩 %d 个）" % targets.remaining()
