extends SceneTree
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var packed = load("res://scenes/battle/house.tscn")
	print("packed=", packed)
	var house = packed.instantiate() if packed != null else null
	print("house=", house, " script=", house.get_script() if house != null else null)
	get_root().add_child(house)
	await process_frame
	await process_frame
	print("view=", house.view, " runner=", house.runner, " world=", house.world, " def=", house.definition)
	if house.view != null:
		print("busy=", house.view.is_busy(), " text=", house.view.current_text())
	quit(0)
