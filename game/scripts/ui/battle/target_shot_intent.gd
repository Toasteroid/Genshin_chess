class_name TargetShotIntent
extends RefCounted
## 表现层的**纯计划**：点一个靶子格该不该开火、为什么不能开、开火后说什么。
## 不做任何状态修改（状态由 TargetShotAction 改），也不碰场景/UI 节点 —— 便于单测。
## 依赖方向：ui/battle → core（只读查询），无反向边。

const SCOPE: String = "靶场"


## 槽位 → 武器（唯一解析：main 主武器 / secondary 副武器 / melee 主或副里的近战武器）。
static func weapon_of_slot(scenario: BattleScenario, actor: UnitState, slot: String) -> WeaponState:
	if scenario == null or actor == null:
		return null
	match slot:
		"secondary":
			return scenario.side_weapon_of(actor.unit_id)
		"melee":
			for weapon: WeaponState in [
					scenario.main_weapon_of(actor.unit_id), scenario.side_weapon_of(actor.unit_id)]:
				if weapon != null and weapon.definition != null and weapon.definition.is_melee():
					return weapon
			return null
	return scenario.main_weapon_of(actor.unit_id)


## 返回 {ok: bool, action: TargetShotAction, hud: String, reason: String, detail: String}
## ok=false 时 reason/detail 供 Reject.warn 使用；hud 是玩家可见文案（可为空）。
## slot_override：显式槽位（"main" / "secondary" / "melee"）；空则按 secondary 推导（旧调用不变）。
static func plan(
	session: BattleSession,
	scenario: BattleScenario,
	selection: SelectionState,
	cell: Vector2i,
	events: Array,
	secondary: bool = false,
	slot_override: String = ""
) -> Dictionary:
	if session == null or scenario == null or scenario.targets == null:
		return {"ok": false, "action": null, "hud": "", "reason": "没有靶场配置", "detail": ""}
	var actor: UnitState = session.current_unit()
	if actor == null or actor.side != UnitState.Side.PLAYER \
			or (selection != null and selection.selected_unit_id != actor.unit_id):
		return {"ok": false, "action": null, "hud": "没有选中我方单位", "reason": "没有选中我方单位", "detail": "cell=%s" % str(cell)}
	if not scenario.targets.has(cell):
		return {"ok": false, "action": null, "hud": "这一格没有靶子", "reason": "这一格没有靶子", "detail": str(cell)}
	# UI 只选择槽位；AP/弹药/LoS 全部由 TargetShotAction.validate() 统一判定。
	var slot: String = slot_override if not slot_override.is_empty() else ("secondary" if secondary else "main")
	if slot != "main" and slot != "secondary" and slot != "melee":
		return {"ok": false, "action": null, "hud": "未知武器槽位", "reason": "bad_slot", "detail": slot}
	var cost: ApEconomy.Cost = ApEconomy.all_remaining()
	if slot == "secondary":
		if scenario.side_weapon_of(actor.unit_id) == null:
			return {"ok": false, "action": null, "hud": "这把枪没有副武器", "reason": "没有副武器", "detail": "u%d" % actor.unit_id}
		cost = ApEconomy.fixed_cost(1, false)
	var weapon: WeaponState = weapon_of_slot(scenario, actor, slot)
	if weapon == null:
		var hud_missing: String = "没有近战武器" if slot == "melee" else "没有可用武器"
		return {"ok": false, "action": null, "hud": hud_missing, "reason": "no_weapon", "detail": "slot=%s" % slot}
	var attacker_cell: Vector2i = scenario.grid.get_cell_of(actor.unit_id) if scenario.grid != null else Vector2i(-1, -1)
	var cell_kind_of: Callable = Callable(scenario.grid, "cell_kind_at") if scenario.grid != null else Callable()
	var shot: TargetShotAction = TargetShotAction.new(
		actor, cell, scenario.targets, events, cost, slot, weapon, attacker_cell, cell_kind_of)
	# 规则预检交给动作层 validate()，避免 UI 和逻辑层各写一份 LoS 判定。
	var reject_reason: String = shot.validate()
	if not reject_reason.is_empty():
		return {"ok": false, "action": null,
			"hud": _validation_hud(reject_reason, actor, secondary), "reason": reject_reason,
			"detail": "%s -> %s" % [str(attacker_cell), str(cell)]}
	return {"ok": true, "action": shot, "preview": shot.preview(),
		"hud": "副武器瞄准靶心（1 AP，不结束回合）……" if secondary else "瞄准靶心……",
		"reason": "", "detail": ""}


## 执行：成功则提交动作、等推进、写反馈；失败则 Reject + HUD（保持双通道）。
## ctx 需要：session / scenario / selection / hud / player_source / clear_selection / advance / events
func execute(ctx: Dictionary, cell: Vector2i) -> void:
	var session: BattleSession = ctx.get("session") as BattleSession
	var scenario: BattleScenario = ctx.get("scenario") as BattleScenario
	var selection: SelectionState = ctx.get("selection") as SelectionState
	var plan_result: Dictionary = plan(session, scenario, selection, cell,
		ctx.get("events", []) as Array, bool(ctx.get("secondary", false)), str(ctx.get("slot_override", "")))
	await execute_plan(ctx, cell, plan_result)


## 执行一份已经 validate 过的计划。调用方必须在播放任何开火动画之前先 plan()。
func execute_plan(ctx: Dictionary, cell: Vector2i, plan_result: Dictionary) -> void:
	var session: BattleSession = ctx.get("session") as BattleSession
	var scenario: BattleScenario = ctx.get("scenario") as BattleScenario
	var hud: BattleHud = ctx.get("hud") as BattleHud
	var clear_selection: Callable = ctx.get("clear_selection", Callable())
	var advance: Callable = ctx.get("advance", Callable())
	if not bool(plan_result.get("ok", false)):
		Reject.warn(SCOPE, str(plan_result.get("reason", "")), str(plan_result.get("detail", "")))
		if on_reject_clear(clear_selection):
			pass
		if hud != null and not str(plan_result.get("hud", "")).is_empty():
			hud.set_hud(str(plan_result["hud"]))
			hud.show_toast(str(plan_result["hud"]))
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


static func _validation_hud(reason: String, actor: UnitState, secondary: bool) -> String:
	match reason:
		"no_ap":
			return "AP 不足：%s（当前 %d）" % [
				"副武器射击要 1 AP" if secondary else "主武器射击要耗费全部 AP",
				actor.get_ap()]
		"no_ammo":
			return "弹匣已空，先换弹"
		"no_los_context":
			return "视线上下文缺失，无法开火"
		"没有视线":
			return "视线被遮挡，无法瞄准这个靶子"
		_:
			return "无法开火：%s" % reason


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
