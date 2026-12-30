class_name ScriptWorld
extends RefCounted
## 剧本运行时的**只读世界接口**（依赖方向：systems/script → 本接口 ← ui/battle 适配器）。
##
## 为什么要有这一层：剧本要知道「阿廖莎走到没走到沃雅妮莎身边 / 第 1 波清空没 / 靶子还剩几发」，
## 但不能反过来 import BattleScene / BattleSession（那会让 systems 依赖 ui，违反 AGENTS §8.1）。
## 所以剧本只认这组方法，场景在 ui/battle 里写一个适配器实现它。
##
## 约定：所有方法都不改战斗状态；返回 false/0 表示"还没发生"。

## 某单位是否在格 (cell) 附近 radius 内（radius=0 表示正好站上去）。
func unit_at(_unit_id: int, _cell: Vector2i, _radius: int = 0) -> bool:
	return false

## 某单位当前所在格（不存在/已离场返回 (-1,-1)）。剧本 wait cell_reached 支持相对锚点单位坐标。
func unit_cell(_unit_id: int) -> Vector2i:
	return Vector2i(-1, -1)

## 单位死活（离场的单位按死处理）。
func unit_alive(_unit_id: int) -> bool:
	return false

## 场上某个阵营还活着几个。
func alive_count(_side: int) -> int:
	return 0

## 第 N 波是否已清空（波次系统口径）。
func wave_cleared(_wave_id: int) -> bool:
	return false

## 剩余靶子数（可破坏道具）。
func targets_remaining() -> int:
	return 0

## 剧本标记（由剧本自己 / 表现层写，见 set_flag）。
func flag(_name: String) -> bool:
	return false


func set_flag(_name: String) -> void:
	pass


## 某个阵营累计击杀数（本波/本章口径由适配器决定）。
func kill_count(_side: int) -> int:
	return 0


## 本章内匹配 filters 的战斗事件条数（event_count 触发用）。
## filters 字段：kind（BattleEvent.kind_name 字符串或数组，如 "SKILL" / "TARGET_DESTROYED" /
## "ACTION" / "DAMAGE" / "EVACUATED"）、unit、other、text、text_prefix、tag。
func event_count(_filters: Dictionary) -> int:
	return 0


## 某单位配置（config id）是否存在已阵亡的单位（unit_dead 等待用；vol5 决战等元帅阵亡）。
func unit_dead(_config_id: String) -> bool:
	return false


## 本回合某单位已用 AP（ap_spent_at_least 触发用）。
func ap_spent(_unit_id: int) -> int:
	return 0


## 剧本开始后某单位是否用过某个槽位的武器（"main" / "secondary"）。
func weapon_fired(_unit_id: int, _slot: String) -> bool:
	return false


## 该次开火发生时的 AP 快照（-1 = 未记录；weapon_fired 可带 ap 条件）。
func weapon_fired_ap(_unit_id: int, _slot: String) -> int:
	return -1


## 玩家是否已「点选该单位 → 点按开火按钮」进入目标选择（靶场教学用）。
func aim_armed(_unit_id: int, _slot: String) -> bool:
	return false


## 本章内最近一次移动消耗的 AP（0 = 还没移动；moved 触发用）。
func moved_ap(_unit_id: int) -> int:
	return 0


## 本章内该单位是否换过弹（reloaded 触发用）。
## 演出撤退判定：给定单位里有没有人站在给定格子上（"走进框线之后"才算）。
## cells = [[x,y], ...]，units = [unit_id, ...]。
func region_entered(_cells: Array, _units: Array) -> bool:
	return false


func reloaded(_unit_id: int) -> bool:
	return false


## 玩家是否正停在「按 F 交互」上（靠近目标且按过 F）。
func interact_pressed(_unit_id: int, _target: String, _key: String = "F") -> bool:
	return false


## 表现层是否还在播台词（say 动作要等它播完再往下走）。
func dialogue_busy() -> bool:
	return false


## 自进入本章以来经过的秒数（time 触发器用）。
func chapter_seconds() -> float:
	return 0.0
