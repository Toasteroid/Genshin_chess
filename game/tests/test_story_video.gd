extends SceneTree
## vol4 共享机制：剧本 video 动作 + 唯一视频播放层 StoryVideoPlayer（不静默、恰好发一次 finished）。

const StoryActions = preload("res://scripts/systems/script/story_actions.gd")
const StorySkipPlanner = preload("res://scripts/systems/script/story_skip_planner.gd")
const ScriptDefinition = preload("res://scripts/systems/script/script_definition.gd")
const StoryVideoPlayer = preload("res://scripts/ui/battle/story_video_player.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 剧本 video 动作 / StoryVideoPlayer ===")
	_check("StoryActions 词表包含 video", StoryActions.ALL.has("video"))
	_check("video 由战斗场景处理（SCENE_HANDLED）", StoryActions.SCENE_HANDLED.has("video"))
	_check("StorySkipPlanner 已分类 video（DROP 纯表现）",
		StorySkipPlanner.is_classified("video") and StorySkipPlanner.policy_of("video") == StorySkipPlanner.Policy.DROP)
	_check("StorySkipPlanner 覆盖全部动作（无未分类）",
		StorySkipPlanner.unclassified_ops(ScriptDefinition.ACTIONS).is_empty())
	var def: ScriptDefinition = ScriptDefinition.from_dict({
		"version": 1, "retry": "chapter", "chapters": [{
			"id": "mv_test", "steps": [
				{"op": "video", "path": "res://assets/video/vol4_mv.ogv", "skippable": true, "flag": "mv_done"},
				{"wait": {"type": "flag", "name": "mv_done"}},
				{"op": "chapter_done"},
			],
		}],
	})
	_check("ScriptDefinition 接受 video 动作（%s）" % str(def.errors), def.is_valid())
	_test_player_missing()
	_test_player_headless()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _test_player_missing() -> void:
	var layer: StoryVideoPlayer = StoryVideoPlayer.new()
	root.add_child(layer)
	var results: Array = []
	layer.finished.connect(func(skipped: bool) -> void: results.append(skipped))
	var ok: bool = layer.play("res://assets/video/__missing_video__.ogv", true)
	_check("缺失视频：play 返回 false 并记录 load_failed", ok == false and layer.last_error == "load_failed")
	await process_frame
	await process_frame
	_check("缺失视频：恰好发一次 finished(true)（不静默死等）", results == [true])
	layer.queue_free()
	await process_frame


func _test_player_headless() -> void:
	var path: String = "res://assets/video/vol4_mv.ogv"
	# C4 修：原来这里是一条永远为真的占位断言（true），守不住任何东西。
	# 改成「MV 资源必须存在」的真断言：资源缺失时这条会红（不是跳过）。
	_check("MV 资源存在：%s（缺了这条就红）" % path, ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var layer: StoryVideoPlayer = StoryVideoPlayer.new()
	root.add_child(layer)
	var results: Array = []
	layer.finished.connect(func(skipped: bool) -> void: results.append(skipped))
	var ok: bool = layer.play(path, true)
	_check("headless 环境：识别视频但显式跳过（headless_skip，不静默）",
		ok == true and DisplayServer.get_name() == "headless")
	await process_frame
	await process_frame
	_check("headless 环境：恰好发一次 finished(true)", results == [true] and layer.last_error == "headless_skip")
	layer.queue_free()
	await process_frame
