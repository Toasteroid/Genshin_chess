class_name StorySkipPlanner
extends RefCounted
## 逻辑层：章节「SKIP」规划器 —— 可复用机制，不是逐章手写。
##
## 语义固定为：**丢掉表现，补上世界副作用**。
## 每章是一串 op；SKIP 时对每个 op 查一次分类表：
##   REPLAY —— 补跑（改世界状态，后续章节依赖它）
##   DERIVE —— 由 wait 推导出的补跑动作（例如在等「第 N 波清空」的章节，跳过时要补 force clear）
##   DROP   —— 丢弃（对白 / 目标文案 / 镜头 / 演出 / 输入锁等表现层状态）
##
## 为什么做成表：以后会有很多章节和剧本。新增一个 op 时，如果忘了登记，
## 守卫测试（test_story_skip_planner）会直接红 —— 不允许"悄悄不补跑"。
##
## 纯函数、只读章节数据，不发任何信号（由 runner 按 plan 顺序 emit）。

enum Policy { DROP, REPLAY, DERIVE }

## op -> 策略。必须覆盖 ScriptDefinition.ACTIONS 的全部条目（守卫测试检查）。
const _POLICY: Dictionary = {
	# ---- 补跑：世界状态 ----
	"spawn_unit": Policy.REPLAY,
	"remove_unit": Policy.REPLAY,
	"spawn_targets": Policy.REPLAY,
	"remove_targets": Policy.REPLAY,
	"control_units": Policy.REPLAY,
	"enemies_leave": Policy.REPLAY,
	"battle_start": Policy.REPLAY,
	"refill_ammo": Policy.REPLAY,
	"move_unit": Policy.REPLAY,
	"psionic_teleport": Policy.REPLAY,  # 世界副作用：不在中央区域的我方传送到广场中心（BOSS 战前站位）
	"scene_change": Policy.REPLAY,      # 跳过最后一章也不能把"进下一阶段"吞掉
	"bgm": Policy.REPLAY,               # 音乐是幂等状态：跳过章节后也必须和当前阶段一致
	# 通关也要补跑：level_clear 是**进度副作用**（记存档 + 解锁 + 回选关），不是表现。
	# 以前它是 DROP —— 在最后一章按 SKIP 就永远不记通关，玩家被丢回战斗画面（2026-12-13 真机报障）。
	"level_clear": Policy.REPLAY,
	# ---- 丢弃：表现 / 流程 / 输入 ----
	"say": Policy.DROP,
	"narrate": Policy.DROP,
	"objective_set": Policy.DROP,
	"objective_clear": Policy.DROP,
	"camera": Policy.DROP,
	"lead_unit": Policy.DROP,
	"beacon": Policy.DROP,
	"input_lock": Policy.DROP,
	"cine": Policy.DROP,
	"set_background": Policy.DROP,
	"sfx": Policy.DROP,
	"gate": Policy.DROP,
	"chapter_done": Policy.DROP,
	"chapter_restart": Policy.DROP,
	"wait": Policy.DROP,                # 纯等待步骤：不会补跑；它等的东西由 _derive_from_wait 推导
	"wave_force_clear": Policy.DROP,    # 自己不会出现在剧本章节里
	"title_card": Policy.DROP,          # 开场红框：纯表现（跳过时丢弃）
	"title_card_hide": Policy.DROP,
	"scripted_shot": Policy.DROP,       # 训练假人脚本射击：纯训练演示，不补跑
	"video": Policy.DROP,              # 结尾 MV：纯表现（跳过章节不补播；flag 的等待在跳过时不需要满足）
	"psionic_vortex": Policy.DROP,      # 灵能漩涡贴图：纯表现（跳过章节不播）
}


static func policy_of(op: String) -> int:
	return int(_POLICY.get(op, Policy.DROP))


## 表里没有的 op（新增动作忘了登记）——由守卫测试和 plan() 一起兜住。
static func is_classified(op: String) -> bool:
	return _POLICY.has(op)


static func classified_ops() -> Array:
	return _POLICY.keys()


## 新动作（ScriptDefinition.ACTIONS）里没被分类的，返回给守卫测试报红。
static func unclassified_ops(actions: Array) -> Array:
	var out: Array = []
	for raw: Variant in actions:
		var op: String = str(raw)
		if not _POLICY.has(op):
			out.append(op)
	return out


## 规划一章的补跑序列（按原顺序；每个动作都带 world_skip=true，供表现层降级告警）。
static func plan(chapter: Dictionary) -> Array:
	var out: Array = []
	if chapter.is_empty():
		return out
	for raw_step: Variant in (chapter.get("steps", []) as Array):
		var step: Dictionary = raw_step as Dictionary
		# ① 世界副作用：补跑
		var op: String = str(step.get("op", ""))
		if op.is_empty():
			# 只带 wait 的步骤：从 wait 推导补跑动作
			var derived: Array = _derive_from_wait(step.get("wait", null))
			out.append_array(derived)
			continue
		if not _POLICY.has(op):
			push_error("StorySkipPlanner: 动作未分类，跳过补跑会漏副作用：%s" % op)
			continue
		if policy_of(op) == Policy.REPLAY:
			var replay: Dictionary = step.duplicate(true)
			replay["world_skip"] = true
			out.append(replay)
	return out


## 跳过时由 wait 推导出来的补跑动作。
## 目前只有一条规则：在等「第 N 波清空」-> 补一个 wave_force_clear（否则下一波永不刷）。
static func _derive_from_wait(wait: Variant) -> Array:
	var out: Array = []
	if not (wait is Dictionary):
		return out
	var data: Dictionary = wait as Dictionary
	var kind: String = str(data.get("type", ""))
	if kind == "wave_cleared":
		var wave: int = int(data.get("wave", 0))
		if wave > 0:
			out.append({"op": "wave_force_clear", "wave": wave, "world_skip": true})
	return out


## 摘要（日志 / HUD / 测试用）：补跑了什么、丢了什么、推导了什么。
static func report(chapter: Dictionary) -> Dictionary:
	var replayed: Array = []
	var dropped: Array = []
	var derived: Array = []
	for raw_step: Variant in (chapter.get("steps", []) as Array):
		var step: Dictionary = raw_step as Dictionary
		var op: String = str(step.get("op", ""))
		if op.is_empty():
			for raw: Variant in _derive_from_wait(step.get("wait", null)):
				derived.append(str((raw as Dictionary).get("op", "")))
			continue
		if policy_of(op) == Policy.REPLAY:
			replayed.append(op)
		else:
			dropped.append(op)
	return {"replayed": replayed, "dropped": dropped, "derived": derived}
