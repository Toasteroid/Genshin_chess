class_name MissionObjectives
extends RefCounted
## 关卡目标档位（救援关）：纯数据 + 查询，不含 UI / 节点 / 战斗状态。
##
## 数据在关卡 JSON 的 **clear 段**（结束条件与评价档位是同一份数据，不再单独一份 objectives）：
##   "clear": {
##     "type": "rescue",
##     "required": 3,
##     "tiers": [{"rescued": 3, "label": "通关"}, {"rescued": 6, "label": "优秀"}, {"rescued": 9, "label": "完美"}]
##   }
## 为什么是数据：3 / 6 / 9 是内容数值，不是规则（AGENTS §12）。UI 只渲染，结算只看这里。

const RESCUE: String = "rescue"


## 从关卡数据读目标块（不是救援关 → 返回空字典，调用方按"没有目标档位"处理）。
static func from_level(level_data: Dictionary) -> Dictionary:
	if level_data == null or level_data.is_empty():
		return {}
	var raw: Variant = level_data.get("clear", {})
	if not (raw is Dictionary):
		return {}
	var block: Dictionary = (raw as Dictionary).duplicate(true)
	if str(block.get("type", "")) != RESCUE:
		return {}
	block["kind"] = RESCUE
	var tiers: Array = []
	var seen: Dictionary = {}
	for entry: Variant in (block.get("tiers", []) as Array):
		if not (entry is Dictionary):
			continue
		var count: int = int((entry as Dictionary).get("rescued", 0))
		var label: String = str((entry as Dictionary).get("label", ""))
		# 非法档位直接丢弃（难度曲线写错不该让整关打不开），但要在日志里留痕
		if count <= 0 or label.is_empty():
			push_warning("MissionObjectives: 丢弃非法档位 %s" % str(entry))
			continue
		if seen.has(count):
			push_warning("MissionObjectives: 档位重复 %d，只保留第一个" % count)
			continue
		seen[count] = true
		tiers.append({"rescued": count, "label": label})
	tiers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["rescued"]) < int(b["rescued"]))
	block["tiers"] = tiers
	block["required"] = maxi(1, int(block.get("required", 0)))
	return block


static func tiers_of(objectives: Dictionary) -> Array:
	var tiers: Variant = objectives.get("tiers", [])
	return tiers if tiers is Array else []


static func required_of(objectives: Dictionary) -> int:
	return maxi(1, int(objectives.get("required", 1)))


## 最高档阈值（0 = 没有档位）。
static func max_tier(objectives: Dictionary) -> int:
	var out: int = 0
	for entry: Variant in tiers_of(objectives):
		out = maxi(out, int((entry as Dictionary).get("rescued", 0)))
	return out


## 已达到的最高档（0 名 → 空字典）。
static func tier_of(objectives: Dictionary, rescued: int) -> Dictionary:
	var best: Dictionary = {}
	for entry: Variant in tiers_of(objectives):
		var tier: Dictionary = entry as Dictionary
		if rescued >= int(tier.get("rescued", 0)):
			best = tier
	return best


static func passed(objectives: Dictionary, rescued: int) -> bool:
	if objectives.is_empty():
		return false
	return rescued >= required_of(objectives)


## 任务栏一行文字：已救 X，并把三档阈值列出来（达成的前面打勾）。
static func progress_text(objectives: Dictionary, rescued: int) -> String:
	if objectives.is_empty():
		return ""
	var text: String = "已救出 %d" % rescued
	var parts: Array[String] = []
	for entry: Variant in tiers_of(objectives):
		var tier: Dictionary = entry as Dictionary
		var count: int = int(tier.get("rescued", 0))
		var mark: String = "✓" if rescued >= count else "·"
		parts.append("%s%s %d" % [mark, str(tier.get("label", "")), count])
	if not parts.is_empty():
		text += "\n" + " ｜ ".join(parts)
	return text
