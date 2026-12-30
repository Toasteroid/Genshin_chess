class_name BossBarStyles
extends RefCounted
## BOSS 专属血条/数字 UI 样式表（唯一数据面：data/ui/boss_bar_styles.json）。
## 每个 BOSS 在单位配置里声明 boss_bar_style = <style_id>；未声明/不存在的 BOSS 回退默认位阶条。
## 只做数据加载/校验/查询，不持有运行时状态。

const STYLES_PATH: String = "res://data/ui/boss_bar_styles.json"
const SCHEMA_VERSION: int = 1
const UiAssetCatalogClass = preload("res://scripts/ui/ui_asset_catalog.gd")

const REQUIRED_FIELDS: Array[String] = [
	"frame_texture_key", "window_mask_path", "frame_width", "reference_width", "fallback_frame_height", "bar_rect",
	"hp_fill", "shield_fill", "lost_fill",
	"hp_text_color", "shield_text_color", "text_outline_color",
	"font_path", "font_size", "text_outline_size", "text_gap", "text_baseline", "row_gap",
]

static var _loaded: bool = false
static var _styles: Dictionary = {}
static var _errors: Array[String] = []


static func reload() -> void:
	_loaded = false
	_styles.clear()
	_errors.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(STYLES_PATH):
		_errors.append("BOSS 血条样式表不存在：%s" % STYLES_PATH)
		push_error("BossBarStyles: " + _errors[_errors.size() - 1])
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STYLES_PATH))
	if not (parsed is Dictionary):
		_errors.append("BOSS 血条样式表 JSON 解析失败：%s" % STYLES_PATH)
		push_error("BossBarStyles: " + _errors[_errors.size() - 1])
		return
	var data: Dictionary = parsed as Dictionary
	if int(data.get("schema_version", 0)) != SCHEMA_VERSION:
		_errors.append("BOSS 血条样式表 schema_version 不是 %d" % SCHEMA_VERSION)
		push_error("BossBarStyles: " + _errors[_errors.size() - 1])
		return
	var raw_styles: Variant = data.get("styles", null)
	if not (raw_styles is Dictionary):
		_errors.append("BOSS 血条样式表缺少 styles 字典")
		push_error("BossBarStyles: " + _errors[_errors.size() - 1])
		return
	for raw_id: Variant in (raw_styles as Dictionary).keys():
		var style_id: String = str(raw_id)
		var raw_entry: Variant = (raw_styles as Dictionary)[raw_id]
		if not (raw_entry is Dictionary):
			_errors.append("样式 %s 不是对象" % style_id)
			continue
		_styles[style_id] = (raw_entry as Dictionary).duplicate(true)


static func style_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for raw_id: Variant in _styles.keys():
		ids.append(str(raw_id))
	ids.sort()
	return ids


static func has_style(style_id: String) -> bool:
	_ensure_loaded()
	return _styles.has(style_id)


## 单位专属样式；未配置返回 {}（调用方走默认 BOSS 条）。配置了不存在的 id 必须报错并回退默认。
static func style_for_unit(unit: UnitState) -> Dictionary:
	if unit == null:
		return {}
	var style_id: String = str(unit.boss_bar_style())
	if style_id.is_empty():
		return {}
	_ensure_loaded()
	if not _styles.has(style_id):
		push_error("BossBarStyles: 单位 %s（%s）的 boss_bar_style=%s 未登记，回退默认 BOSS 血条" % [
			str(unit.unit_id), str(unit.config_id), style_id])
		return {}
	return (_styles[style_id] as Dictionary).duplicate(true)


static func style_by_id(style_id: String) -> Dictionary:
	_ensure_loaded()
	if not _styles.has(style_id):
		return {}
	return (_styles[style_id] as Dictionary).duplicate(true)


## 结构/资源校验（测试与内容门禁共用）；空数组 = 全部样式合法。
static func validate() -> Array[String]:
	_ensure_loaded()
	var errors: Array[String] = []
	errors.append_array(_errors)
	for style_id: String in style_ids():
		var entry: Dictionary = _styles[style_id] as Dictionary
		for field: String in REQUIRED_FIELDS:
			if not entry.has(field):
				errors.append("%s 缺少字段 %s" % [style_id, field])
		var key: String = str(entry.get("frame_texture_key", ""))
		if key.is_empty():
			errors.append("%s 的 frame_texture_key 为空" % style_id)
		elif not UiAssetCatalogClass.has_asset(key):
			errors.append("%s 的 frame_texture_key=%s 未在 UI 清单登记" % [style_id, key])
		var mask_path: String = str(entry.get("window_mask_path", ""))
		if mask_path.is_empty() or not FileAccess.file_exists(mask_path):
			errors.append("%s 的内芯窗口遮罩不存在：%s" % [style_id, mask_path])
		for numeric_field: String in ["frame_width", "reference_width", "fallback_frame_height"]:
			if entry.has(numeric_field) and float(entry.get(numeric_field, 0.0)) <= 0.0:
				errors.append("%s 的 %s 必须 > 0" % [style_id, numeric_field])
		var rect: Variant = entry.get("bar_rect", null)
		if rect is Dictionary:
			for side: String in ["x", "y", "w", "h"]:
				if not (rect as Dictionary).has(side):
					errors.append("%s 的 bar_rect 缺少 %s" % [style_id, side])
			if float((rect as Dictionary).get("w", 0.0)) <= 0.0 or float((rect as Dictionary).get("h", 0.0)) <= 0.0:
				errors.append("%s 的 bar_rect 宽高必须 > 0" % style_id)
		else:
			errors.append("%s 的 bar_rect 不是对象" % style_id)
		for colors_field: String in ["hp_fill", "shield_fill", "lost_fill"]:
			var raw: Variant = entry.get(colors_field, null)
			if not (raw is Array) or (raw as Array).size() != 2:
				errors.append("%s 的 %s 必须是 2 个颜色" % [style_id, colors_field])
			else:
				for raw_color: Variant in (raw as Array):
					if not Color.html_is_valid(str(raw_color)):
						errors.append("%s 的 %s 含非法颜色：%s" % [style_id, colors_field, str(raw_color)])
		for color_field: String in ["hp_text_color", "shield_text_color", "text_outline_color"]:
			if not Color.html_is_valid(str(entry.get(color_field, ""))):
				errors.append("%s 的 %s 非法颜色：%s" % [style_id, color_field, str(entry.get(color_field, ""))])
		var font_path: String = str(entry.get("font_path", ""))
		if font_path.is_empty() or not FileAccess.file_exists(font_path):
			errors.append("%s 的字体不存在：%s" % [style_id, font_path])
		for int_field: String in ["font_size", "text_outline_size"]:
			if int(entry.get(int_field, 0)) <= 0:
				errors.append("%s 的 %s 必须 > 0" % [style_id, int_field])
		for float_field: String in ["text_gap", "text_baseline"]:
			if float(entry.get(float_field, 0.0)) < 0.0:
				errors.append("%s 的 %s 不能为负" % [style_id, float_field])
		if float(entry.get("row_gap", 0.0)) < 0.0:
			errors.append("%s 的 row_gap 不能为负" % style_id)
	return errors
