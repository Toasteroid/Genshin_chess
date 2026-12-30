class_name LoadoutPresetStore
extends RefCounted
## 每单位装备套组预设（主武器/副武器/护甲/小道具）全局持久化：唯一所有者。
## 口径（用户 2026-12-27 确认）：
##   · 每个单位（config id）一份，跨关卡/重启/所有存档共用；
##   · 进入选人页自动以预设为初始配装；临时改动本局出战有效，再次点「保存预设」才覆盖；
##   · 落盘失败必须报错，不静默（save_preset 返回 {ok, reason} 并 push_error）。
## 文件位置：正式游戏 user://loadout_presets.cfg；headless/测试进程走按 PID 隔离的
## user://loadout_presets_headless_<pid>.cfg（与 SaveStore 同一口径，不污染玩家真实预设）。

const SAVE_PATH: String = "user://loadout_presets.cfg"
const HEADLESS_PATH_FORMAT: String = "user://loadout_presets_headless_%d.cfg"
const SECTION: String = "presets"
const SLOTS: Array[String] = ["main", "side", "armor", "gear"]
const SaveStoreClass = preload("res://scripts/systems/save/save_store.gd")

## 实例级文件路径（默认按正式/headless 口径；测试可显式传入隔离路径）
var path: String = ""
var last_error: String = ""


static func default_path() -> String:
	if SaveStoreClass.is_headless_process():
		return HEADLESS_PATH_FORMAT % OS.get_process_id()
	return SAVE_PATH


static func clean_loadout(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for slot: String in SLOTS:
		var value: Variant = raw.get(slot, "")
		var id: String = "" if value == null else str(value)
		if id == "<null>":
			id = ""
		out[slot] = id
	return out


func _init(custom_path: String = "") -> void:
	path = custom_path if not custom_path.is_empty() else default_path()


## 读取全部预设；返回 {ok, presets, reason}。缺文件 = ok + 空字典；坏文件 = 报错但不崩。
func _read_all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true, "presets": {}, "reason": ""}
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(path)
	if err != OK:
		var reason: String = "读取装备预设文件失败（%s）：%s" % [path, error_string(err)]
		push_error("LoadoutPresetStore: " + reason)
		return {"ok": false, "presets": {}, "reason": reason}
	var presets: Dictionary = {}
	if not config.has_section(SECTION):
		# 我们用 ConfigFile 写出的文件必带 [presets] 段；没有该段说明文件被破坏/不是预设文件，
		# 不能静默当成空预设（否则下一次保存会覆盖掉原文件）。
		var bad_reason: String = "预设文件格式损坏（缺少 [%s] 段）：%s" % [SECTION, path]
		push_error("LoadoutPresetStore: " + bad_reason)
		return {"ok": false, "presets": {}, "reason": bad_reason}
	for unit_config: String in config.get_section_keys(SECTION):
		var raw: Variant = config.get_value(SECTION, unit_config, null)
		if not (raw is Dictionary):
			push_warning("LoadoutPresetStore: 忽略非法的预设条目 %s（不是对象）" % unit_config)
			continue
		presets[unit_config] = clean_loadout(raw as Dictionary)
	return {"ok": true, "presets": presets, "reason": ""}


## 全部预设（config -> {main, side, armor, gear}）。坏文件会 push_error 并返回空字典。
func load_all() -> Dictionary:
	var read: Dictionary = _read_all()
	if not bool(read.get("ok", false)):
		last_error = str(read.get("reason", ""))
		return {}
	last_error = ""
	return read.get("presets", {}) as Dictionary


func preset_of(unit_config: String) -> Dictionary:
	var all: Dictionary = load_all()
	var raw: Variant = all.get(unit_config, null)
	return clean_loadout(raw as Dictionary) if raw is Dictionary else {}


## 保存/覆盖某个单位的预设。成功 {ok: true, reason: "", path, loadout}；失败 push_error + reason。
func save_preset(unit_config: String, loadout: Dictionary) -> Dictionary:
	last_error = ""
	if unit_config.strip_edges().is_empty():
		return _fail("单位 config 为空，拒绝保存预设")
	var cleaned: Dictionary = clean_loadout(loadout)
	if str(cleaned.get("main", "")).is_empty():
		return _fail("单位 %s 没有主武器，不能保存为空预设" % unit_config)
	var read: Dictionary = _read_all()
	if not bool(read.get("ok", false)):
		return _fail(str(read.get("reason", "读取装备预设文件失败")))
	var presets: Dictionary = read.get("presets", {}) as Dictionary
	presets[unit_config] = cleaned
	# 写临时文件再替换，避免半截文件；失败时清理临时文件并保留旧文件不变。
	var config: ConfigFile = ConfigFile.new()
	for key: String in presets.keys():
		config.set_value(SECTION, key, clean_loadout(presets[key] as Dictionary))
	var tmp_path: String = "%s.%d.tmp" % [path, Time.get_ticks_usec()]
	var save_err: Error = config.save(tmp_path)
	if save_err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return _fail("写入临时预设文件失败（%s）：%s" % [tmp_path, error_string(save_err)])
	var final_abs: String = ProjectSettings.globalize_path(path)
	var tmp_abs: String = ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(path):
		var removed: Error = DirAccess.remove_absolute(final_abs)
		if removed != OK:
			DirAccess.remove_absolute(tmp_abs)
			return _fail("覆盖旧预设文件失败（%s）：%s" % [path, error_string(removed)])
	var renamed: Error = DirAccess.rename_absolute(tmp_abs, final_abs)
	if renamed != OK:
		DirAccess.remove_absolute(tmp_abs)
		return _fail("替换预设文件失败（%s）：%s" % [path, error_string(renamed)])
	return {"ok": true, "reason": "", "path": path, "loadout": cleaned}


func _fail(reason: String) -> Dictionary:
	last_error = reason
	push_error("LoadoutPresetStore: " + reason)
	return {"ok": false, "reason": reason}
