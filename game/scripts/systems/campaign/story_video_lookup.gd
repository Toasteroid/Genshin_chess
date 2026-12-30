class_name StoryVideoLookup
extends RefCounted
## 从关卡地图 JSON 的剧本 chapters[].steps[] 中读取第一个 video 动作的播放数据（唯一数据源）。
## 用途：vol4 通关后选关页「重放CG」复用同一份 path / skippable / subtitles / ending（不另存一份视频配置）。
## 返回 {path, skippable, subtitles, ending, bgm}；bgm = 同一章中 video 之前最近一个 bgm 步骤的原始配置
## （vol4 结局 MV 没有内嵌音轨，声音来自紧邻的 bgm: metal_and_steel.ogg loop=false，重放必须一起复用）。
## 找不到返回 {}（调用方必须留痕，不静默）。
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")


static func find_video_step(level_path: String) -> Dictionary:
	if level_path.is_empty():
		return {}
	var data: Dictionary = ConfigLoader.read_json(level_path)
	var script: Dictionary = data.get("script", {}) as Dictionary
	var preceding_bgm: Dictionary = {}
	for chapter_raw: Variant in (script.get("chapters", []) as Array):
		var chapter: Dictionary = chapter_raw as Dictionary
		for step_raw: Variant in (chapter.get("steps", []) as Array):
			var step: Dictionary = step_raw as Dictionary
			var op: String = str(step.get("op", ""))
			if op == "bgm":
				preceding_bgm = step.duplicate(true)
				continue
			if op != "video":
				continue
			var path: String = str(step.get("path", ""))
			if path.is_empty():
				continue
			return {
				"path": path,
				"skippable": bool(step.get("skippable", true)),
				"subtitles": (step.get("subtitles", []) as Array).duplicate(true),
				"ending": (step.get("ending", {}) as Dictionary).duplicate(true),
				"bgm": preceding_bgm.duplicate(true),
			}
	return {}
