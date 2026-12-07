extends SceneTree
## SKIP 契约（2026-12-06 回滚版）：
##   ① 未勾选开发者模式：SKIP **不显示**，且即便被强行触发也不跳章节（Reject + HUD 留痕）；
##   ② 勾选开发者模式：SKIP 显示，语义 = 跳到下一个章节节点（剧情对话中也一样）；
## 运行：godot --headless --path game -s res://tests/test_story_skip_dialogue.gd

const SCENE_PACKED = preload("res://scenes/tests/battle_3v3.tscn")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	print("=== SKIP：仅开发者模式，语义 = 跳下一章节 ===")
	DevModeClass.use_storage_for_tests("user://dev_mode_skip_%d.cfg" % OS.get_process_id())
	DevModeClass.set_enabled(false)

	var scene = SCENE_PACKED.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(10)
	var skip_button: Button = scene.story_view.get_node_or_null("SkipButton")
	_check("SKIP 按钮存在", skip_button != null)
	var chapter_before: String = scene.story_runner.current_chapter()
	_check("开场在 tutorial_1（%s）" % chapter_before, not chapter_before.is_empty())

	# ① 未勾选：按钮不可见；强行触发也不跳章节、要留痕
	_check("未勾选开发者模式：SKIP 不显示（%s）" % str(skip_button.visible), not skip_button.visible)
	RejectClass.clear()
	skip_button.pressed.emit()
	await _frames(6)
	_check("未勾选时强行触发也不跳章节（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == chapter_before)
	_check("拒绝进了 Reject（%s）" % str(RejectClass.recent()), RejectClass.contains("开发者模式"))
	_check("HUD 给了可见提示（%s）" % str(scene.hud_label.text),
		str(scene.hud_label.text).contains("开发者模式"))

	# ② 勾选：按钮出现；点一下 = 跳到下一章节（剧情对话中也一样）
	DevModeClass.set_enabled(true)
	scene.story_view.refresh_skip_visibility()
	await _frames(2)
	_check("勾选后 SKIP 可见（%s）" % str(skip_button.visible), skip_button.visible)
	var chapter_now: String = scene.story_runner.current_chapter()
	skip_button.pressed.emit()
	await _frames(8)
	_check("勾选后 SKIP 跳到下一章节（%s -> %s）" % [chapter_now, scene.story_runner.current_chapter()],
		scene.story_runner.current_chapter() != chapter_now)

	scene.queue_free()
	await _frames(2)
	DevModeClass.set_enabled(false)
	DevModeClass.reset_storage_for_tests()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://dev_mode_skip_%d.cfg" % OS.get_process_id()))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
