class_name DevMode
extends RefCounted
## 开发者模式（唯一所有者，静态配置层）：
##   只有它为真，才允许在**非剧情**（屏幕上没有蓝色对话框）时显示/使用 SKIP 跳章节。
##   剧情对话里的 SKIP 不受它限制（只跳过当前连续对话段）。
##
## 持久化：user://developer.cfg；测试用环境变量 GENSHIN_DEV_CFG 换路径
##（环境变量是进程级的，所以不同脚本 preload 到的 DevMode 看到的是同一份配置；
##  之前用静态 var 存路径时，home_page 与测试各自持有一份，导致"写进了 A 文件、读的是 B 文件"）。

const SAVE_PATH: String = "user://developer.cfg"
const SECTION: String = "dev"
const KEY: String = "enabled"
const PATH_ENV: String = "GENSHIN_DEV_CFG"

static var _cached_path: String = ""
static var _cached: int = -1


## 当前使用的配置文件路径（测试可用环境变量覆盖）。
static func config_path() -> String:
	var custom: String = OS.get_environment(PATH_ENV)
	return SAVE_PATH if custom.is_empty() else custom


## 测试用：换存储路径（进程级，所有 DevMode 引用看到同一份）。
static func use_storage_for_tests(path: String) -> void:
	OS.set_environment(PATH_ENV, path)
	_cached = -1


static func reset_storage_for_tests() -> void:
	OS.set_environment(PATH_ENV, "")
	_cached = -1


static func is_enabled() -> bool:
	if _cached < 0 or _cached_path != config_path():
		reload()
	return _cached == 1


## 丢掉内存缓存，以磁盘为准重读（进入主页/切换场景/测试"重开游戏"时调用）。
static func reload() -> bool:
	var path: String = config_path()
	_cached_path = path
	_cached = 0
	var config: ConfigFile = ConfigFile.new()
	if config.load(path) == OK:
		_cached = 1 if bool(config.get_value(SECTION, KEY, false)) else 0
	return _cached == 1


## 写开关：先落盘、再读回校验；写失败时缓存回到磁盘真值（不做"假保存"）。
static func set_enabled(value: bool) -> void:
	var path: String = config_path()
	var config: ConfigFile = ConfigFile.new()
	config.load(path)   # 不存在也没关系：会新建
	config.set_value(SECTION, KEY, value)
	var err: int = config.save(path)
	reload()            # 无论成败都以磁盘为准
	if err != OK:
		push_error("DevMode: 开发者模式写入失败（%d）%s（开关未生效）" % [err, path])
		return
	if is_enabled() != value:
		push_error("DevMode: 读回不一致（写入 %s，磁盘 %s）%s" % [str(value), str(is_enabled()), path])
		return
	print("[开发] 开发者模式 = %s（已落盘 %s）" % [str(value), path])
