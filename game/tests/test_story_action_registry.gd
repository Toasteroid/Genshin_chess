extends SceneTree
## 剧本动作词表唯一 + 覆盖完整（AGENTS §15.5 判例表「剧本动作词表」）。
## 以前词表散在 5 处，加一个 op 要改 5 个地方，漏一处就是「能过校验但没人执行」。
## 现在：StoryActions 是唯一词表，本套件机械断言「词表 = 各分发方的并集」。
const Host = preload("res://scripts/ui/battle/battle_story_host.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 剧本动作词表唯一 / 覆盖完整 ===")
	var all: Array[String] = StoryActions.ALL
	_check("词表非空（%d 个动作）" % all.size(), all.size() > 20)
	_check("词表无重复", all.size() == _unique(all).size())

	# ① 校验器用的 ACTIONS 就是注册表（不允许另抄一份）
	var definition_actions: Array[String] = ScriptDefinition.ACTIONS
	_check("ScriptDefinition.ACTIONS == StoryActions.ALL", definition_actions == all)

	# ② 战斗场景的分发必须覆盖 SCENE_HANDLED，且不多不少
	var host_ops: Array[String] = _host_ops()
	_check("战斗分发覆盖 SCENE_HANDLED（缺 %s）" % str(_missing(StoryActions.SCENE_HANDLED, host_ops)),
		_missing(StoryActions.SCENE_HANDLED, host_ops).is_empty())
	_check("战斗分发没有词表外的动作（多 %s）" % str(_missing(host_ops, all)),
		_missing(host_ops, all).is_empty())

	# ③ 三类归属互不重叠，且并集 == 词表
	var scene: Array[String] = StoryActions.SCENE_HANDLED
	var internal: Array[String] = StoryActions.RUNNER_INTERNAL
	var epi: Array[String] = StoryActions.EPILOGUE_HANDLED + StoryActions.EPILOGUE_IGNORED
	# 场景负责的与 runner 内部处理的必须互斥（同一个 op 不能两边都执行）
	_check("场景/runner 归属不重叠", _missing(scene, internal).size() == scene.size())
	# 尾声允许「显式忽略」runner 的内部动作（chapter_done 等），所以不与 runner 互斥
	var union: Array[String] = _unique(scene + internal + epi)
	_check("三类并集 == 词表（缺 %s）" % str(_missing(all, union)), _missing(all, union).is_empty())
	_check("并集没有词表外的动作（多 %s）" % str(_missing(union, all)), _missing(union, all).is_empty())
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 从战斗分发那里取它真正注册的 op 集合（唯一事实：代码里的字典）
func _host_ops() -> Array[String]:
	var ops: Array[String] = []
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_story_host.gd")
	# 只看 _build_handlers() 里那段字典，避免把其它字符串误当 op
	var start: int = source.find("func _build_handlers")
	if start < 0:
		return ops
	var block: String = source.substr(start, source.find("\n\n", start) - start if source.find("\n\n", start) > start else -1)
	for line: String in block.split("\n"):
		var trimmed: String = line.strip_edges()
		if trimmed.begins_with("\""):
			var parts: PackedStringArray = trimmed.split("\":")
			if parts.size() >= 2:
				var op: String = parts[0].replace("\"", "").strip_edges()
				if not op.is_empty() and not ops.has(op):
					ops.append(op)
	return ops


func _unique(items: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for item: String in items:
		if not out.has(item):
			out.append(item)
	return out


func _missing(need: Array[String], have: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for item: String in need:
		if not have.has(item):
			out.append(item)
	return out


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
