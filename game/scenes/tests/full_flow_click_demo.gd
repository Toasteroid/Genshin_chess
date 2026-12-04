extends Node
## 非 headless 全流程点击演示入口：真实运行 battle.tscn + 屏幕上的点击驱动。
## 启动方式：project_run(mode="custom", scene="res://scenes/tests/full_flow_click_demo.tscn")
## 不在生产关卡/Autoload 中启用。

const Driver = preload("res://scripts/testing/full_flow_click_driver.gd")


func _ready() -> void:
	var battle = load("res://scenes/battle/battle.tscn").instantiate()
	battle.level_id = "fairy_village_01"
	battle.story_scene_change_enabled = false
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame
	var flow: Dictionary = ConfigLoader.read_json("res://data/tests/full_flow_fairy_tutorial.json")
	var driver = Driver.new()
	add_child(driver)
	driver.setup(battle, flow)
	driver.start()
