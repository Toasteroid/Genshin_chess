extends SceneTree
## 妖精村剧本内容守卫：教学一/二/三关键台词、去训练场、靶数、wave_3 去重、尾声收尾。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	var chapters: Array = (level.get("script", {}) as Dictionary).get("chapters", []) as Array
	var by_id: Dictionary = {}
	for chapter: Dictionary in chapters:
		by_id[str(chapter.get("id", ""))] = chapter
	var t1: Array = (by_id.get("tutorial_1", {}) as Dictionary).get("steps", []) as Array
	var t2: Array = (by_id.get("tutorial_2", {}) as Dictionary).get("steps", []) as Array
	var t3: Array = (by_id.get("tutorial_3", {}) as Dictionary).get("steps", []) as Array
	var w2: Array = (by_id.get("wave_2", {}) as Dictionary).get("steps", []) as Array
	var w3: Array = (by_id.get("wave_3", {}) as Dictionary).get("steps", []) as Array

	# 教学一：拜师对白 + 训练场
	_check("教学一含林德贝克四世", _has_text(t1, "say", "孩子，薇斯纳大人"))
	_check("教学一含妖精起源", _has_text(t1, "narrate", "妖精起源于亥珀玻瑞亚"))
	_check("教学一含「好欸」", _has_text(t1, "say", "好欸！跟着姐姐一起练习"))
	_check("教学一有去训练场目标", _has_wait(t1, "cell_reached", [54, 47]))

	# 教学二：四个靶子横向间隔 3
	var t2_targets: Array = []
	for entry: Dictionary in (level.get("targets", []) as Array):
		var cell: Array = entry.get("cell", []) as Array
		if cell.size() == 2 and int(cell[1]) == 47 and int(cell[0]) >= 44 and int(cell[0]) <= 53:
			t2_targets.append(int(cell[0]))
	t2_targets.sort()
	_check("教学二四个靶子（%s）" % str(t2_targets), t2_targets == [44, 47, 50, 53])
	var t3_targets: Array = []
	for entry: Dictionary in (level.get("targets", []) as Array):
		var cell: Array = entry.get("cell", []) as Array
		if cell.size() == 2 and int(cell[1]) >= 70:
			t3_targets.append(Vector2i(int(cell[0]), int(cell[1])))
	_check("教学二四个靶子拉到左下（%s）" % str(t3_targets),
		t3_targets.size() == 4)
	if t3_targets.size() == 4:
		var gaps: Array[int] = []
		for i: int in range(1, 4):
			gaps.append(maxi(absi(t3_targets[i].x - t3_targets[i - 1].x),
				absi(t3_targets[i].y - t3_targets[i - 1].y)))
		_check("靶子间距 4-5 格（%s）" % str(gaps),
			gaps.all(func(g: int) -> bool: return g >= 4 and g <= 5))

	# 教学二：补全的台词 + 先主武器后副武器
	_check("教学二含手枪台词", _has_text(t2, "say", "手枪，小小的，也能打中吗"))
	_check("教学二含再来一次", _has_text(t2, "say", "再来一次"))
	_check("教学二含「好厉害小小」", _has_text(t2, "say", "好厉害！这么小小的"))
	_check("教学二先要求主武器瞄准", _has_wait_type(t2, "aim_armed", "main"))
	_check("教学二再要求副武器瞄准", _has_wait_type(t2, "aim_armed", "secondary"))
	_check("教学二恰好两次开火（实际 %d）" % _count_wait(t2, "weapon_fired"),
		_count_wait(t2, "weapon_fired") == 2)
	var main_at: int = _wait_index(t2, "weapon_fired", "main")
	var second_at: int = _wait_index(t2, "weapon_fired", "secondary")
	_check("教学二先主武器后副武器（%d < %d）" % [main_at, second_at], main_at >= 0 and second_at > main_at)

	# 教学三：补台词 + 靶数对齐
	_check("教学三含「然后，打！」", _has_text(t3, "say", "然后，打！"))
	_check("教学三含「好。打」", _has_text(t3, "say", "好。打"))
	_check("教学三按 AP=1 主武器开火的等待", _has_wait_ap(t3, "weapon_fired", 1, "main"))
	_check("教学三第二目标后剩 2 个靶子的等待", _has_wait_count(t3, "targets_remaining", 2))
	_check("教学三最后一发后剩 1 个靶子的等待", _has_wait_count(t3, "targets_remaining", 1))

	# wave 3 去重（wave 2 仍保留）
	_check("wave_2 保留「快跑」", _has_text(w2, "say", "快跑！这玩意可不能硬扛"))
	_check("wave_3 已删除重复「快跑」", not _has_text(w3, "say", "快跑！这玩意可不能硬扛"))

	# 尾声收尾
	var epilogue: Dictionary = ConfigLoader.read_json("res://data/story/fairy_village_epilogue.json")
	var ep_chapters: Array = epilogue.get("chapters", []) as Array
	var ep_steps: Array = (ep_chapters[0] as Dictionary).get("steps", []) as Array
	_check("尾声有「完」", _has_text(ep_steps, "narrate", "——完——"))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _has_text(steps: Array, op: String, needle: String) -> bool:
	for step: Dictionary in steps:
		if str(step.get("op", "")) == op and str(step.get("text", "")).contains(needle):
			return true
	return false


func _has_wait_type(steps: Array, kind: String, slot: String) -> bool:
	return _wait_index(steps, kind, slot) >= 0


func _count_wait(steps: Array, kind: String) -> int:
	var n: int = 0
	for step: Dictionary in steps:
		var wait: Dictionary = step.get("wait", {}) as Dictionary
		if str(wait.get("type", "")) == kind:
			n += 1
	return n


func _wait_index(steps: Array, kind: String, slot: String) -> int:
	for i: int in steps.size():
		var step: Dictionary = steps[i]
		var wait: Dictionary = step.get("wait", {}) as Dictionary
		if str(wait.get("type", "")) == kind and str(wait.get("slot", "")) == slot:
			return i
	return -1


func _has_wait(steps: Array, kind: String, cell: Array) -> bool:
	for step: Dictionary in steps:
		var wait: Dictionary = step.get("wait", {}) as Dictionary
		if str(wait.get("type", "")) == kind:
			return true
	return false


func _has_wait_count(steps: Array, kind: String, count: int) -> bool:
	for step: Dictionary in steps:
		var wait: Dictionary = step.get("wait", {}) as Dictionary
		if str(wait.get("type", "")) == kind and int(wait.get("count", -1)) == count:
			return true
	return false


func _has_wait_ap(steps: Array, kind: String, ap: int, slot: String) -> bool:
	for step: Dictionary in steps:
		var wait: Dictionary = step.get("wait", {}) as Dictionary
		if str(wait.get("type", "")) == kind and int(wait.get("ap", -1)) == ap 				and str(wait.get("slot", "")) == slot:
			return true
	return false


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
