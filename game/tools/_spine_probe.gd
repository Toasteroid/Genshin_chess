extends SceneTree
func _initialize() -> void:
	var names: Array = []
	for c in ClassDB.get_class_list():
		if str(c).to_lower().contains("spine"):
			names.append(c)
	print("SPINE_CLASSES=", names)
	for cls in names:
		if str(cls) == "SpineSprite":
			var methods: Array = []
			for m in ClassDB.class_get_method_list("SpineSprite"):
				methods.append(m["name"])
			print("METHODS=", methods)
			var props: Array = []
			for p in ClassDB.class_get_property_list("SpineSprite"):
				props.append(p["name"])
			print("PROPS=", props)
	quit(0)
