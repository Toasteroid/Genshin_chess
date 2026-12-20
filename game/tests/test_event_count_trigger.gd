extends SceneTree
## T6 vol3 公用机制：剧本需求判定触发器 —— 通用 event_count（战斗事件账本）+ 目标销毁归属 tag / melee 槽位。
## 用途：vol3 训练场 10 条【要求】都靠「某单位用过某技能 / 打碎某靶标 / 击倒 N 个假人 / 撤退 5 个假人 /
## 反击命中 4 次」这类条件推进；不写任何角色/关卡专用分支。
## 运行：godot --headless --path game -s res://tests/test_event_count_trigger.gd

const ScriptDefinition = preload("res://scripts/systems/script/script_definition.gd")
const StoryRunner = preload("res://scripts/systems/script/story_runner.gd")
const StoryDigest = preload("res://scripts/systems/script/story_digest.gd")
const StoryWorldAdapter = preload("res://scripts/ui/battle/story_world_adapter.gd")
const ScriptWorld = preload("res://scripts/systems/script/script_world.gd")
const BattleScenario = preload("res://scripts/core/battle_scenario.gd")
const WeaponRegistry = preload("res://scripts/systems/combat/weapon_registry.gd")
const CombatBalance = preload("res://scripts/systems/combat/combat_balance.gd")
const TargetShotAction = preload("res://scripts/core/target_shot_action.gd")
const ApEconomy = preload("res://scripts/core/ap_economy.gd")
const BattleEvent = preload("res://scripts/core/battle_event.gd")
const UnitState = preload("res://scripts/core/unit_state.gd")

class FakeWorld extends ScriptWorld:
	var count: int = 0
	func event_count(_filters: Dictionary) -> int:
		return count

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 剧本需求判定触发器 event_count ===")
	_test_validation()
	_test_runner_gate()
	_test_story_digest_stub()
	_test_adapter_and_target_tag()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _script_with_wait(wait: Dictionary) -> Dictionary:
	return {"version": 1, "chapters": [{"id": "c1", "steps": [{"wait": wait}, {"op": "chapter_done"}]}]}


func _test_validation() -> void:
	var bad_field: ScriptDefinition = ScriptDefinition.from_dict(_script_with_wait(
		{"type": "event_count", "count": 1, "bogus": true}))
	_check("event_count 未知字段被校验器拒绝", not bad_field.is_valid())
	var bad_count: ScriptDefinition = ScriptDefinition.from_dict(_script_with_wait(
		{"type": "event_count", "kind": "SKILL", "count": 0}))
	_check("event_count count<=0 被校验器拒绝", not bad_count.is_valid())
	var ok_def: ScriptDefinition = ScriptDefinition.from_dict(_script_with_wait(
		{"type": "event_count", "kind": "SKILL", "unit": 1, "text": "skill_a", "count": 2}))
	_check("合法 event_count 通过校验", ok_def.is_valid())


func _test_runner_gate() -> void:
	var ok_def: ScriptDefinition = ScriptDefinition.from_dict(_script_with_wait(
		{"type": "event_count", "kind": "SKILL", "unit": 1, "text": "skill_a", "count": 2}))
	var world: FakeWorld = FakeWorld.new()
	var runner: StoryRunner = StoryRunner.new()
	_check("runner.setup", runner.setup(ok_def, world))
	runner.start()
	runner.tick(0.1)
	_check("未达 count 时仍在等待", runner.is_running())
	world.count = 1
	runner.tick(0.1)
	_check("count=1 仍不满足 count=2", runner.is_running())
	world.count = 2
	runner.tick(0.1)
	_check("count=2 满足 wait → 剧本完成", not runner.is_running() and runner.finished_once)


func _test_story_digest_stub() -> void:
	var level: Dictionary = {"script": _script_with_wait(
		{"type": "event_count", "kind": "SKILL", "unit": 1, "text": "skill_a", "count": 2})}
	var digest: Dictionary = StoryDigest.of_level(level)
	_check("StoryDigest 桩支持 event_count 且不卡住（stuck=%s）" % str(digest.get("stuck", true)),
		not bool(digest.get("stuck", true)) and int(digest.get("log_size", 0)) > 0)


func _test_adapter_and_target_tag() -> void:
	var balance: CombatBalance = CombatBalance.load_from()
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	var scenario: BattleScenario = BattleScenario.from_dict({
		"id": "t6_event_count", "grid_size": [12, 8], "seed": 7,
		"units": [
			{"unit_id": 1, "config": "alyosha", "side": "PLAYER", "cell": [2, 2], "main_weapon": "sword_01"},
		],
		"targets": [{"cell": [3, 2], "hp": 1}],
	}, balance, registry)
	_check("场景装配干净（%s）" % str(scenario.errors), not scenario.has_errors())
	var session = scenario.make_session()
	session.set_victory_enabled(false)
	session.begin()
	session.advance()
	var actor: UnitState = session.current_unit()
	_check("轮到我方", actor != null and actor.side == UnitState.Side.PLAYER)
	var adapter: StoryWorldAdapter = StoryWorldAdapter.new()
	_check("适配器 setup", adapter.setup(session, scenario, scenario.grid, null))
	adapter.reset_chapter()
	var shot: TargetShotAction = TargetShotAction.new(actor, Vector2i(3, 2), scenario.targets, session.event_sink(),
		ApEconomy.all_remaining(), "melee", scenario.main_weapon_of(actor.unit_id),
		scenario.grid.get_cell_of(actor.unit_id), Callable(scenario.grid, "cell_kind_at"))
	_check("TargetShotAction 保留 melee 槽位（%s）" % shot.slot, shot.slot == "melee")
	session.submit(shot)
	session.advance()
	_check("近战开火打碎靶标", shot.destroyed_now and scenario.targets.remaining() == 0)
	session.drain_events()
	_check("事件账本统计 TARGET_DESTROYED tag=melee（近战开火打碎）",
		adapter.event_count({"kind": "TARGET_DESTROYED", "unit": actor.unit_id, "tag": "melee"}) == 1)
	_check("没有用过的 tag 不会误计", adapter.event_count({"kind": "TARGET_DESTROYED", "tag": "main"}) == 0)
	adapter.reset_chapter()
	_check("reset_chapter 后本章事件归零", adapter.event_count({"kind": "TARGET_DESTROYED"}) == 0)
	# 模拟多条事件进账本，验证过滤字段组合（kind/unit/other/text/text_prefix/tag）
	session.event_sink().append(BattleEvent.make(BattleEvent.Kind.SKILL_USED, 1, -1, 0.0, "skill_a"))
	session.event_sink().append(BattleEvent.make(BattleEvent.Kind.SKILL_USED, 1, -1, 0.0, "skill_a"))
	session.event_sink().append(BattleEvent.make(BattleEvent.Kind.TARGET_DESTROYED, 1, -1, 0.0, "target@9,9", [], "melee"))
	session.drain_events()
	_check("kind+unit+text 精确计数 2", adapter.event_count({"kind": "SKILL", "unit": 1, "text": "skill_a"}) == 2)
	_check("kind 数组 + unit 合计 3", adapter.event_count({"kind": ["SKILL", "TARGET_DESTROYED"], "unit": 1}) == 3)
	_check("text_prefix 匹配 target@", adapter.event_count({"text_prefix": "target@"}) == 1)
	_check("tag 过滤", adapter.event_count({"kind": "TARGET_DESTROYED", "tag": "melee"}) == 1)
	_check("other=-1 匹配", adapter.event_count({"kind": "SKILL", "other": -1}) == 2)
	_check("无匹配返回 0", adapter.event_count({"kind": "UNIT_DIED"}) == 0)
	# 换章时还没 drain 的事件属于上一章：reset_chapter 之后才入账也不得算进新章
	session.event_sink().append(BattleEvent.make(BattleEvent.Kind.SKILL_USED, 1, -1, 0.0, "pending_before_reset"))
	adapter.reset_chapter()
	session.drain_events()
	_check("换章前尚未 drain 的事件不算进新章", adapter.event_count({"text": "pending_before_reset"}) == 0)
