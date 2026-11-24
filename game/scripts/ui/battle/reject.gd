class_name Reject
extends RefCounted
## 表现层：**拒绝/拦下事件的唯一出口**（AGENTS §11 严禁静默失败）。
##
## 为什么需要它：2026-11-24 一天内出现三次「玩家看不到任何信息」的事故 ——
## 监视静默开火、结束回合被静默忽略、绷带点击被静默拦下。
## 根因不是某一处写错，而是「失败可以不留痕迹」这个前提。
##
## 用法：任何被拒绝/被放弃的玩家意图，都调用 Reject.warn(scope, reason, detail)。
## 它会：① push_warning 到 Godot 控制台；② print 一行可 grep 的文本；③ 进环形缓冲供测试断言。
##
## 不做什么：不写 HUD（文案由调用方按场景决定）、不改任何状态。

const MAX_LOG: int = 200

static var _log: Array[String] = []


## 记录一次拒绝。scope = 谁/在哪（如「技能:使用绷带」），reason = 为什么，detail = 关键状态。
static func warn(scope: String, reason: String, detail: String = "") -> void:
	var line: String = "[拒绝] %s：%s" % [scope, reason]
	if not detail.is_empty():
		line += " | " + detail
	push_warning(line)
	print(line)
	_log.append(line)
	if _log.size() > MAX_LOG:
		_log.pop_front()


## 测试用：最近所有拒绝记录（副本）。
static func recent() -> Array[String]:
	return _log.duplicate()


static func count() -> int:
	return _log.size()


static func clear() -> void:
	_log.clear()


## 测试用：最近是否出现过包含某段文字的拒绝。
static func contains(needle: String) -> bool:
	for line: String in _log:
		if line.contains(needle):
			return true
	return false
