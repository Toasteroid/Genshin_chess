extends SceneTree
## 关卡「怎么算结束」= 关卡类型的唯一判据（AGENTS §15.5 判例表「关卡结束条件」）。
## 用户口径（2026-12-13）：vol1 歼灭型（全灭敌人）；vol2 营救型（救够人数）；
## 以后还会有防御型 / 生存型 —— 规则在公用模块，新类型只加数据 + 一个策略。
##
## 本套件先守「当前真实的错误」：第二关那 6 名巡逻兵是 Side.ENEMY，
## 把他们全打死**不该**结束营救关（现在会判 victory，越过救援结算）。
const BATTLE: String = "res://scenes/battle/battle.tscn"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 关卡结束条件（只有一份判据）===")
	await _test_vol2_patrol_kill()
	_quit()


## vol2 营救型：敌人（巡逻兵）全灭 ≠ 关卡结束。
func _test_vol2_patrol_kill() -> void:
	var scene = (load(BATTLE) as PackedScene).instantiate()
	scene.level_id = "betegale_lake_01"
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.result_navigation_enabled = false
	scene.level_exit_enabled = false
	root.add_child(scene)
	await _frames(16)
	_check("第二关装配成功", scene.session != null and scene.scenario != null)
	if scene.session == null:
		scene.queue_free()
		return
	var clear: Dictionary = scene._level_meta.get("clear", {}) as Dictionary
	_check("关卡数据声明了 clear.type = rescue（%s）" % str(clear.get("type", "")),
		str(clear.get("type", "")) == "rescue")

	# 进入营救章（含 battle_start），此时才允许战斗结束判定
	scene.story_host.runner.start_at_chapter("betegale_5_rescue")
	await _frames(12)
	var enemies: Array = scene.scenario.units_of_side(UnitState.Side.ENEMY)
	_check("场上有巡逻兵（%d 名）" % enemies.size(), enemies.size() > 0)
	for unit: UnitState in enemies:
		unit.apply_damage(999999.0)
	scene.session.advance()
	_check("杀光巡逻兵**不**结束营救关（over=%s）" % scene.session.over_text(),
		not scene.session.is_over())

	var required: int = int(clear.get("required", 3))
	var finish_at: int = 0
	for entry: Variant in (clear.get("tiers", []) as Array):
		finish_at = maxi(finish_at, int((entry as Dictionary).get("rescued", 0)))
	finish_at = maxi(finish_at, required)
	var survivors: Array = []
	for unit: UnitState in scene.scenario.units_of_side(UnitState.Side.PLAYER):
		if unit.is_survivor():
			survivors.append(unit)
	_check("场上有幸存者（%d 名），required=%d / finish_at=%d" % [survivors.size(), required, finish_at],
		survivors.size() >= finish_at)

	# 只救到通关线（required）**不该**收摊：设计是「还能救就继续救，直到最高档/全解决」
	for i: int in mini(required, survivors.size()):
		(survivors[i] as UnitState).begin_retreat()
	scene.session.advance()
	_check("救到通关线 %d 人：关卡继续（over=%s）" % [required, scene.session.over_text()],
		not scene.session.is_over())

	# 救到最高档 → 结束
	for i: int in mini(finish_at, survivors.size()):
		(survivors[i] as UnitState).begin_retreat()
	scene.session.advance()
	_check("救到最高档 %d 人 → 关卡结束（over=%s）" % [finish_at, scene.session.over_text()],
		scene.session.is_over())
	scene.queue_free()
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
