extends SceneTree
## 主页右下角「开发者模式」复选框（唯一所有者 = DevMode，持久化到 user://developer.cfg）：
##   ① 存在且锚在右下角；② 勾选后 DevMode 为真、文件落盘；③ 重开主页仍是勾选状态。
## 运行：godot --headless --path game -s res://tests/test_home_dev_mode.gd

const HomeScene = preload("res://scenes/ui/home.tscn")
const DevModeClass = preload("res://scripts/core/dev_mode.gd")

var _checks: int = 0
var _failures: int = 0
var _path: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	print("=== 主页：开发者模式复选框 ===")
	_path = "user://dev_mode_test_%d.cfg" % OS.get_process_id()
	DevModeClass.use_storage_for_tests(_path)
	DevModeClass.set_enabled(false)
	var home = HomeScene.instantiate()
	root.add_child(home)
	await _frames(3)
	var check: CheckBox = home.get_node_or_null("DevModeCheck")
	_check("右下角有开发者模式复选框", check != null)
	if check == null:
		_finish()
		return
	_check("复选框文案是「开发者模式」（%s）" % check.text, check.text == "开发者模式")
	_check("锚在右下角（anchor=%s）" % str(Vector2(check.anchor_left, check.anchor_top)),
		check.anchor_left == 1.0 and check.anchor_top == 1.0)
	_check("默认未勾选（%s）" % str(check.button_pressed), not check.button_pressed)
	_check("默认 DevMode 为假", not DevModeClass.is_enabled())

	# 真实交互：点复选框
	check.button_pressed = true
	await _frames(2)
	_check("勾选后 DevMode 为真（%s）" % str(DevModeClass.is_enabled()), DevModeClass.is_enabled())
	_check("开关真的落盘（%s）" % _path, FileAccess.file_exists(_path))
	home.queue_free()
	await _frames(2)

	# 重开主页：读回勾选状态
	var home2 = HomeScene.instantiate()
	root.add_child(home2)
	await _frames(3)
	var check2: CheckBox = home2.get_node_or_null("DevModeCheck")
	_check("重开主页仍是勾选（%s）" % str(check2.button_pressed if check2 != null else "null"),
		check2 != null and check2.button_pressed)
	check2.button_pressed = false
	await _frames(2)
	_check("取消勾选后 DevMode 为假", not DevModeClass.is_enabled())
	_check("关闭也落盘（文件里 enabled=false）",
		FileAccess.get_file_as_string(_path).contains("enabled=false"))
	home2.queue_free()
	await _frames(2)

	# 模拟「重开游戏」：清掉进程内缓存，只从磁盘读（= 新进程的启动路径）
	DevModeClass.reload()
	_check("关闭状态在「重开」后仍是关闭（%s）" % str(DevModeClass.is_enabled()), not DevModeClass.is_enabled())
	DevModeClass.set_enabled(true)
	DevModeClass.reload()
	_check("打开状态在「重开」后仍是打开（%s）" % str(DevModeClass.is_enabled()), DevModeClass.is_enabled())
	var raw_true: String = FileAccess.get_file_as_string(_path)
	_check("打开也落盘（文件=%s）" % raw_true.replace("\n", "|"), raw_true.contains("enabled=true"))
	# 回到关闭并再验一次「重开」
	DevModeClass.set_enabled(false)
	DevModeClass.reload()
	_check("再关闭后「重开」仍关闭", not DevModeClass.is_enabled())
	var home3 = HomeScene.instantiate()
	root.add_child(home3)
	await _frames(3)
	var check3: CheckBox = home3.get_node_or_null("DevModeCheck")
	_check("重开主页复选框显示为未勾选（磁盘 false）", check3 != null and not check3.button_pressed)
	home3.queue_free()
	await _frames(2)

	DevModeClass.reset_storage_for_tests()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	_finish()


func _finish() -> void:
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
