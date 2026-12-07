class_name DevMode
extends RefCounted
## 开发者模式（唯一所有者，静态配置层）：
##   只有它为真，才允许**非剧情中**用 SKIP 跳章节（跳过剩下的剧本=剧透+跳关，默认关闭）。
##   剧情对话里的 SKIP 不受它限制：那只跳过「当前连续对话段」。
## 持久化：user://developer.cfg（settings 层的既有做法，见 DisplaySettings）。

const SAVE_PATH: String = "user://developer.cfg"
const SECTION: String = "dev"
const KEY: String = "enabled"

static var _path: String = SAVE_PATH
static var _cached: int = -1


## 测试用：换存储路径（否则并行套件会互相看到对方的开关）。
static func use_storage_for_tests(path: String) -> void:
	_path = path
	_cached = -1


static func reset_storage_for_tests() -> void:
	_path = SAVE_PATH
	_cached = -1


static func is_enabled() -> bool:
	if _cached < 0:
		var config: ConfigFile = ConfigFile.new()
		_cached = 0
		if config.load(_path) == OK:
			_cached = 1 if bool(config.get_value(SECTION, KEY, false)) else 0
	return _cached == 1


static func set_enabled(value: bool) -> void:
	_cached = 1 if value else 0
	var config: ConfigFile = ConfigFile.new()
	config.load(_path)   # 不存在也没关系：会新建
	config.set_value(SECTION, KEY, value)
	var err: int = config.save(_path)
	if err != OK:
		push_error("DevMode: 开发者模式写入失败（%d）%s" % [err, _path])
	print("[开发] 开发者模式 = %s" % str(value))
