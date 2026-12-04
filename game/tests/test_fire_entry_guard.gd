extends SceneTree
## 架构守卫：开火入口必须走统一战斗链。
## 这是静态源码契约，防止未来新增「先播动画/直接 raw LoS」的第二个入口。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 开火入口架构守卫 ===")
	var intents: String = _read("res://scripts/ui/battle/battle_intents.gd")
	var target_intents: String = _read("res://scripts/ui/battle/battle_target_intents.gd")
	var target_plan: String = _read("res://scripts/ui/battle/target_shot_intent.gd")
	var target_action: String = _read("res://scripts/core/target_shot_action.gd")
	var fire_service: String = _read("res://scripts/core/combat_fire_service.gd")
	var board_presenter: String = _read("res://scripts/ui/battle/battle_board_presenter.gd")

	_check("单位开火使用 AttackPreview", intents.contains("AttackPreview.compute"))
	_check("靶场先 TargetShotIntent.plan，再 present",
		target_intents.contains("TargetShotIntent.plan")
		and target_intents.find("TargetShotIntent.plan") < target_intents.find("await present_target_shot"))
	_check("靶场计划统一走 TargetShotAction.validate", target_plan.contains("shot.validate()"))
	_check("TargetShotAction.validate 委托 CombatFireService", target_action.contains("CombatFireServiceClass.validate_prop"))
	_check("TargetShotAction.preview 委托 preview_prop", target_action.contains("CombatFireServiceClass.preview_prop"))
	_check("探身箭头有共用渲染入口", board_presenter.contains("func set_peek_arrow_cells"))
	_check("靶场预览使用共用探身入口", target_intents.contains("set_peek_arrow_cells"))
	_check("CombatFireService.validate_prop 使用 preview_prop", fire_service.contains("preview_prop("))
	_check("CombatFireService.resolve_prop 使用 AttackResolver.resolve_target",
		fire_service.contains("AttackResolver.resolve_target("))
	# 不允许在这几个开火入口里再写 raw LoS；只有 battle_target_intents 的射程高亮可读 CombatTargeting。
	for pair: Array in [
		["battle_intents", intents], ["target_shot_intent", target_plan],
		["target_shot_action", target_action], ["combat_fire_service", fire_service],
	]:
		_check("%s 不直接写 can_be_targeted raw LoS" % str(pair[0]),
			not str(pair[1]).contains("CombatTargeting.can_be_targeted"))
	_finish()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _finish() -> void:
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
