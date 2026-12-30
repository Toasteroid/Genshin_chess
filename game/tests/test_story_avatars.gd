extends SceneTree
## 剧情头像：新 NPC 头像文件存在，且说话人映射能真正加载到头像。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 剧情 NPC 头像 ===")
	var prefix: String = "res://assets/ui/avatar/avatar_circle/"
	var expected: Dictionary = {
		"沃雅妮莎": "Vodyanitsa-support",
		"薇斯纳": "Vesna-strike",
		"阿廖莎": "Alyosha",
		"维萨戈·彼得罗夫三世": "Visage",
		"帕拉萨提·诺维亚六世": "Prasatige",
		"马克西姆·科兹耶夫十世": "Maxim",
		"安妮西娅·戈布诺夫四世": "Anisya",
		# vol5 全称（用户 2026-12-31）：薇斯纳·丝翠维莎 / 阿廖莎·林德贝克五世 / 巴格拉米扬元帅全名
		"薇斯纳·丝翠维莎": "Vesna_Alter",
		"阿廖莎·林德贝克五世": "Alyosha",
		"伊万·赫里斯托福罗维奇·巴格拉米扬元帅": "fatui_psychics_marshal",
	}
	for speaker: String in expected.keys():
		var key: String = str(expected[speaker])
		_check("头像文件存在（%s）" % key, ResourceLoader.exists(prefix + key + ".png"))

	var view: StoryView = StoryView.new()
	get_root().add_child(view)
	await _frames(2)
	for speaker: String in expected.keys():
		view.show_line(speaker, "测试")
		await _frames(1)
		_check("显示头像（%s）" % speaker, view._portrait.visible and view._portrait.texture != null)

	# 透明立绘（去底）文件齐 8 张
	var cut_prefix: String = "res://assets/ui/avatar/full_pic_in_scenerio/npc/"
	for stem: String in ["npc_Alyosha_Lindbeck_V", "npc_Anisya_Gorbunov_IV", "npc_Jeremia_Chernienko_IV", "npc_Maxim_Kozyrev_X", "npc_Prasatige_Novia_VI", "npc_Semion_Eghove_XIII", "npc_Visage_Petrov_III", "npc_Yevgeniya_Shalaev_IX"]:
		_check("透明立绘存在（%s）" % stem, ResourceLoader.exists(cut_prefix + stem + ".png"))

	view.queue_free()
	await _frames(1)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
