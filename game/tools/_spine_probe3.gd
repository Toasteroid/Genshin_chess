extends SceneTree
func _initialize() -> void:
	for cls in ["SpineSkeletonFileResource", "SpineAnimationState"]:
		var methods: Array = []
		for m in ClassDB.class_get_method_list(cls):
			if str(m["name"]).begins_with("set_") or str(m["name"]).begins_with("get_") or str(m["name"]) in ["load", "from_json", "update", "set_animation", "add_animation"]:
				methods.append(m["name"])
		print(cls, "=", methods)
	var m2 = ClassDB.class_get_method_list("SpineAnimationState")
	for m in m2:
		if m["name"] == "set_animation":
			print("set_animation_args=", m["args"])
	quit(0)
