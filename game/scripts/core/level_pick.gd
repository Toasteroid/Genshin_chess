class_name LevelPick
extends RefCounted
## 主页选关 → 选人界面之间的一次性选择（进程内静态，保留供重开）。
static var level_path: String = ""
static var id: String = ""


static func set_pick(p_id: String, p_path: String) -> void:
	id = p_id
	level_path = p_path


static func has_pick() -> bool:
	return not level_path.is_empty()

