extends Node
## 真机战斗点击演示（非 headless）：fairy_village_01，跳过剧本直接进战斗。
## 玩家侧 = v2 战术 AI 决策 + **真实像素点击**（InputEventMouseButton）；敌方 = 游戏 AI。
## 只为验证「战斗场景能不能被点完」，不验证叙事流程。
## 启动：project_run(mode="custom", scene="res://scenes/tests/combat_click_demo.tscn")

const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")
const FLOW: String = "res://data/tests/combat_click_fairy.json"

var battle: Node = null
var driver = null


func _ready() -> void:
	battle = load("res://scenes/battle/battle.tscn").instantiate()
	battle.level_id = "fairy_village_01"
	battle.story_scene_change_enabled = false
	add_child(battle)
	for i: int in 4:
		await get_tree().process_frame
	# 跳过剧本，直接开打（叙事另有专测；这里只测战斗场景 + 点击驱动）
	if battle.story_runner != null:
		battle.story_runner._running = false
	battle._story_battle_start()
	for i: int in 6:
		await get_tree().process_frame
	var flow: Dictionary = ConfigLoader.read_json(FLOW)
	if flow.is_empty():
		push_error("combat_click_demo: 流程文件读不到：%s" % FLOW)
		return
	driver = Driver.new()
	add_child(driver)
	driver.setup(battle, flow)
	driver.finished.connect(_on_finished)
	driver.start()


func _on_finished(ok: bool) -> void:
	print("[CombatClickDemo] finished ok=%s round=%s" % [
		str(ok), str(battle.session.round_number() if battle != null and battle.session != null else -1)])
