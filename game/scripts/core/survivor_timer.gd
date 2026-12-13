class_name SurvivorTimer
extends RefCounted
## 逻辑层：幸存者死亡倒计时的**唯一** tick 入口（第二关救援）。
##
## 为什么不能复用 DownedTimer：
##   DownedTimer 是「倒地后随机 4~8 个**自己的回合**」，而幸存者根本不排行动轴
##   （不占回合、不能被选中），永远轮不到"自己的回合"。地图.md 的口径是
##   「死亡回合计时从 8 回合到 16 回合不等」——按**大回合**递减，且每名幸存者独立。
##
## 数据：关卡 units 条目的 `dying_in`（生成地图时 roll 好写进 JSON，位置与计时都可复现）。
## 冻结：被抱在怀里时不递减（用户口径：抱起来就不再倒数）。

const SurvivorTimerClass = preload("res://scripts/core/survivor_timer.gd")


## 每大回合 tick 一次：返回本回合死掉的 unit_id（调用方负责留尸/日志）。
## 只做状态：不碰视图、不碰会话阶段（§8.1）。
static func tick(units: Array) -> Array[int]:
	var died: Array[int] = []
	for unit: UnitState in units:
		if not unit.is_survivor() or unit.is_gone():
			continue
		if unit.is_carried():
			# 抱在怀里：计时冻结（否则救到一半就死，玩法自相矛盾）
			continue
		if unit.tick_survivor():
			died.append(unit.unit_id)
			print("[幸存者] u%d 倒计时归零" % unit.unit_id)
	return died


## 场上还剩多少「还没被解决」的幸存者（既没死也没被救走）。
static func remaining(units: Array) -> int:
	var out: int = 0
	for unit: UnitState in units:
		if unit.is_survivor() and not unit.is_gone() and not unit.is_retreating():
			out += 1
	return out


## 所有幸存者都已解决（全死光 or 全被救走）——这是「自动结算」的条件之一。
static func all_resolved(units: Array) -> bool:
	var seen: bool = false
	for unit: UnitState in units:
		if not unit.is_survivor():
			continue
		seen = true
		if not unit.is_gone() and not unit.is_retreating():
			return false
	return seen


## 已被救走（撤离）的幸存者数量。
static func rescued(units: Array) -> int:
	var out: int = 0
	for unit: UnitState in units:
		if unit.is_survivor() and unit.is_retreating():
			out += 1
	return out
