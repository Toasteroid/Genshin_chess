extends SceneTree
func _initialize() -> void:
	for cls in ["SpineAnimationState", "SpineSkeletonDataResource", "SpineAtlasResource"]:
		var methods: Array = []
		for m in ClassDB.class_get_method_list(cls):
			methods.append(m["name"])
		print(cls, "=", methods)
	quit(0)
