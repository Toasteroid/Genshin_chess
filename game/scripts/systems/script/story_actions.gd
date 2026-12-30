class_name StoryActions
extends RefCounted
## 剧本动作词表的**单一注册表**（AGENTS §15.5 判例表「剧本动作词表」）。
##
## 以前同一份词表散在 5 处（校验器 / runner / 战斗分发 / 尾声分发 / 跳过策略），
## 加一个 op 要改 5 个地方，漏一处就是「能过校验但没人执行」——静默坑。
## 现在：词表只在这里；`script_definition` 用它做校验，战斗分发必须覆盖 SCENE_HANDLED，
## 覆盖关系由 test_story_action_registry.gd 机械断言（不靠人记）。

## 全部合法动作
const ALL: Array[String] = [
	"say", "narrate", "objective_set", "objective_clear", "wait", "camera", "move_unit",
	"spawn_unit", "remove_unit", "set_background", "scene_change", "gate", "bgm", "sfx",
	"chapter_done", "level_clear", "battle_start", "enemies_leave", "spawn_targets", "remove_targets", "beacon",
	"control_units",
	"lead_unit", "refill_ammo", "input_lock", "cine", "wave_force_clear",
	"title_card", "title_card_hide", "scripted_shot",
	# vol5 决战开场（用户 2026-12-31）：不在中央区域的人脚下灵能漩涡 → 传送到中央区域（BOSS 战前）
	"psionic_vortex", "psionic_teleport",
	# vol4：结尾 MV 视频（预渲染 Ogg Theora，全屏可跳过；播完/跳过写 flag 让剧本继续）
	"video",
	# 内部动作：重试本章 / 本章被跳过时由 runner 发出，场景据此回滚本章副作用
	"chapter_restart",
]

## 由**战斗场景**（BattleStoryHost._build_handlers）执行的动作
const SCENE_HANDLED: Array[String] = [
	"say", "narrate", "objective_set", "objective_clear", "set_background", "chapter_restart",
	"battle_start", "spawn_unit", "move_unit", "lead_unit", "remove_unit", "camera", "beacon",
	"input_lock", "cine", "wave_force_clear", "refill_ammo", "enemies_leave", "spawn_targets", "remove_targets",
	"control_units",
	"scene_change", "bgm", "title_card", "title_card_hide", "scripted_shot", "video",
	"psionic_vortex", "psionic_teleport",
]

## 由 runner 自己处理（不发给场景）
const RUNNER_INTERNAL: Array[String] = ["wait", "chapter_done", "level_clear", "gate", "sfx"]

## 尾声场景只播台词 / 换曲，其余动作显式忽略或拒绝
const EPILOGUE_HANDLED: Array[String] = ["say", "narrate", "bgm"]
const EPILOGUE_IGNORED: Array[String] = ["chapter_done", "level_clear", "battle_start", "objective_clear"]


static func has_action(op: String) -> bool:
	return ALL.has(op)
