extends SceneTree
## SKIP 的新语义（用户 2026-12-06）：
##   ① 剧情对话中：SKIP 只跳过「当前连续对话段」，**不**跳到下一个章节节点；
##   ② 非剧情中：SKIP 仍跳到下一个章节节点，但**必须**勾选开发者模式；
##   ③ 未勾选时非剧情 SKIP 必须拒绝并留痕（控制台 + HUD 文案），不能静默。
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
	print("=== SKIP：连续对话 vs 章节节点 ===")
	DevModeClass.use_storage_for_tests("user://dev_mode_skip_%d.cfg" % OS.get_process_id())
	DevModeClass.set_enabled(false)

	# ---- ① 剧情中：SKIP = 只跳连续对白
	var scene = SCENE_PACKED.instantiate()
	scene.pacing_enabled = false
	scene.enemy_aim_seconds = 0.0
	scene.auto_advance = false
	scene.level_id = "fairy_village_01"
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(10)
	var chapter_before: String = scene.story_runner.current_chapter()
	var busy_before: bool = scene.story_view.is_busy()
	_check("开场对话进行中（chapter=%s busy=%s）" % [chapter_before, str(busy_before)],
		not chapter_before.is_empty() and busy_before)
	_check("对话中已有台词（%s）" % scene.story_view.current_text().substr(0, 8),
		not scene.story_view.current_text().is_empty())
	var step_before: int = scene.story_runner.current_step()

	# 真实入口：按场景里的 SKIP 按钮
	var skip_button: Button = scene.story_view.get_node_or_null("SkipButton")
	_check("SKIP 按钮存在", skip_button != null)
	_check("剧情中（下方有对话框）SKIP 可见（未开开发者模式）", skip_button.visible)
	skip_button.pressed.emit()
	await _frames(6)
	_check("剧情中 SKIP 不换章节（%s -> %s）" % [chapter_before, scene.story_runner.current_chapter()],
		scene.story_runner.current_chapter() == chapter_before)
	_check("剧情中 SKIP 把对话面板关掉（busy=%s）" % str(scene.story_view.is_busy()),
		not scene.story_view.is_busy())
	_check("剧情中 SKIP 确实推进了剧本步骤（%d -> %d）" % [step_before, scene.story_runner.current_step()],
		scene.story_runner.current_step() > step_before)
	_check("跳完这段连续对白后对话段结束（busy=%s）" % str(scene.story_view.is_busy()),
		not scene.story_view.is_busy())
	# 用户口径 2026-12-06：非剧情（没有蓝色对话框，只剩技能栏/棋盘）+ 未勾选开发者模式 → SKIP **隐藏**，点都不给点
	_check("非剧情 + 未开开发者模式：SKIP 隐藏（%s）" % str(skip_button.visible), not skip_button.visible)

	# ---- ② 非剧情 + 未勾选开发者模式：必须拒绝
	for i: int in 60:
		if not scene.story_view.is_busy():
			break
		await process_frame
	RejectClass.clear()
	var chapter_now: String = scene.story_runner.current_chapter()
	skip_button.pressed.emit()
	await _frames(4)
	_check("未勾选开发者模式：非剧情 SKIP 不跳章节（%s）" % scene.story_runner.current_chapter(),
		scene.story_runner.current_chapter() == chapter_now)
	_check("拒绝进了 Reject（%s）" % str(RejectClass.recent()), RejectClass.contains("开发者模式"))
	_check("HUD 给了可见提示（%s）" % str(scene.hud_label.text),
		str(scene.hud_label.text).contains("开发者模式"))

	# ---- ③ 勾选开发者模式：非剧情 SKIP 重新出现，并按原语义跳下一章节节点
	DevModeClass.set_enabled(true)
	scene.story_view.refresh_skip_visibility()
	await _frames(2)
	_check("非剧情 + 已开开发者模式：SKIP 重新可见（%s）" % str(skip_button.visible), skip_button.visible)
	skip_button.pressed.emit()
	await _frames(6)
	_check("勾选后非剧情 SKIP 跳到下一章节（%s -> %s）" % [chapter_now, scene.story_runner.current_chapter()],
		scene.story_runner.current_chapter() != chapter_now)

	scene.queue_free()
	await _frames(2)
	DevModeClass.set_enabled(false)
	DevModeClass.reset_storage_for_tests()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://dev_mode_skip_%d.cfg" % OS.get_process_id()))
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## 当前步骤（含已推进到的那一步）的 op，用来断言"落点不是对白"
func _op_at(scene) -> String:
	var runner = scene.story_runner
	if runner == null or runner.definition == null:
		return ""
	var idx: int = runner.current_step()
	var chapter_index: int = 0
	for i: int in runner.definition.chapters.size():
		if str((runner.definition.chapters[i] as Dictionary).get("id", "")) == runner.current_chapter():
			chapter_index = i
			break
	var steps: Array = (runner.definition.chapters[chapter_index] as Dictionary).get("steps", [])
	if idx <= 0 or idx > steps.size():
		return ""
	var step: Dictionary = steps[idx - 1]
	if step.has("wait"):
		return "wait"
	return str(step.get("op", ""))


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
