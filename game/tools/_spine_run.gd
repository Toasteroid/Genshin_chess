extends SceneTree
func _initialize() -> void:
	var paths := [
		"res://assets/ui/char_skill_assets/Vodyanitsa/Vodyanitsa_skill1/action.spine",
		"res://assets/ui/char_skill_assets/Vodyanitsa/Vodyanitsa_skill1/action.json",
		"res://assets/ui/char_skill_assets/Vodyanitsa/Vodyanitsa_skill1/action.atlas",
	]
	for p in paths:
		var res = load(p)
		print(p, " -> ", res, " class=", res.get_class() if res != null else "null")
	var atlas = load("res://assets/ui/char_skill_assets/Vodyanitsa/Vodyanitsa_skill1/action.atlas")
	var skel = load("res://assets/ui/char_skill_assets/Vodyanitsa/Vodyanitsa_skill1/action.spine")
	print("atlas=", atlas, " skel=", skel)
	if atlas != null and skel != null:
		var data = SpineSkeletonDataResource.new()
		data.set_atlas_res(atlas)
		data.set_skeleton_file_res(skel)
		data.update_skeleton_data()
		print("loaded=", data.is_skeleton_data_loaded(), " anims=", data.get_animations().size())
		if data.get_animations().size() > 0:
			print("anim0=", data.get_animations()[0].get_animation_name() if data.get_animations()[0].has_method("get_animation_name") else data.get_animations()[0])
	quit(0)
