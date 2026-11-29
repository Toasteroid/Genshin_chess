extends SceneTree
## 剧本数据守卫：单文件关卡里的 script 必须能被 ScriptDefinition 读通，
## 且引用的单位/格子/素材都存在（数据错要在加载时红，不要等演出时才炸）。

const Definition = preload("res://scripts/systems/script/script_definition.gd")
const LEVEL: String = "res://data/maps/fairy_village_01.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 剧本数据守卫 ===")
	var raw: Dictionary = ConfigLoader.read_json(LEVEL)
	_check("关卡里有 script", raw.has("script"))
	var definition: Definition = Definition.from_dict(raw.get("script", {}))
	_check("剧本校验通过（%s）" % str(definition.errors), definition.is_valid())
	_check("章节 id 唯一且非空", _unique_ids(definition))
	_check("至少一章", definition.chapters.size() >= 1)

	var units: Dictionary = {}
	for unit: Dictionary in (raw.get("units", []) as Array):
		units[int(unit.get("unit_id", 0))] = str(unit.get("config", ""))
	var grid_size: Array = raw.get("grid_size", [0, 0])
	var total_steps: int = 0
	var say_without_text: int = 0
	var bad_unit_refs: int = 0
	var bad_cells: int = 0
	var bad_backgrounds: int = 0
	for chapter: Dictionary in definition.chapters:
		for step: Dictionary in (chapter.get("steps", []) as Array):
			total_steps += 1
			if str(step.get("op", "")) == "say" and str(step.get("text", "")).is_empty():
				say_without_text += 1
			var wait: Variant = step.get("wait", null)
			if wait is Dictionary:
				var unit_id: Variant = (wait as Dictionary).get("unit", null)
				if unit_id != null and not units.has(int(unit_id)):
					bad_unit_refs += 1
				var cell: Variant = (wait as Dictionary).get("cell", null)
				if cell is Array and (cell as Array).size() == 2:
					var x: int = int((cell as Array)[0])
					var y: int = int((cell as Array)[1])
					if x < 0 or y < 0 or x >= int(grid_size[0]) or y >= int(grid_size[1]):
						bad_cells += 1
			if str(step.get("op", "")) == "set_background":
				var image: String = str(step.get("image", ""))
				if not image.is_empty() and not ResourceLoader.exists(image):
					bad_backgrounds += 1
	_check("步骤总数 > 0（%d）" % total_steps, total_steps > 0)
	_check("say 都有文本（缺 %d）" % say_without_text, say_without_text == 0)
	_check("wait.unit 都指向存在的单位（错 %d）" % bad_unit_refs, bad_unit_refs == 0)
	_check("wait.cell 都在棋盘内（错 %d）" % bad_cells, bad_cells == 0)
	_check("set_background 的素材都存在（错 %d）" % bad_backgrounds, bad_backgrounds == 0)
	# 第一个可玩章节必须给玩家一个目标（不能开场就卡住）
	var first_objective: bool = false
	if not definition.chapters.is_empty():
		for step: Dictionary in ((definition.chapters[0] as Dictionary).get("steps", []) as Array):
			if str(step.get("op", "")) == "objective_set":
				first_objective = true
	_check("第一章有 objective_set", first_objective)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _unique_ids(definition: Definition) -> bool:
	var seen: Dictionary = {}
	for chapter: Dictionary in definition.chapters:
		var id: String = str(chapter.get("id", ""))
		if id.is_empty() or seen.has(id):
			return false
		seen[id] = true
	return true


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
