class_name BattleFx
extends Node2D
## 表现层：战斗反馈（UI-12）—— 只消费 `BattleEvent`，不读战斗状态、不改任何东西。
##
## 依据 R-05：**0 伤害不算受伤事件**，所以 `DAMAGE_DEALT` 的 amount <= 0 时**不发飘字**。
## 依据 A-05：逻辑层不 await；本类也不 await —— 飘字用 `tick(delta)` 推进，
## 场景每帧调一次即可，没有异步链路。

## 颜色约定：伤害红 / 破甲橙 / 破盾蓝 / 倒地灰 / 阵亡暗红 / 未命中浅灰
const DAMAGE_COLOR: Color = Color(1.0, 0.42, 0.35, 1.0)
const ARMOR_COLOR: Color = Color(0.95, 0.65, 0.25, 1.0)
const SHIELD_COLOR: Color = Color(0.45, 0.75, 1.0, 1.0)
const DOWNED_COLOR: Color = Color(0.72, 0.68, 0.66, 1.0)
const DIED_COLOR: Color = Color(0.75, 0.25, 0.25, 1.0)
const MISS_COLOR: Color = Color(0.78, 0.80, 0.85, 1.0)

## 最多同时存在的飘字数量（多余的直接丢弃，避免刷屏卡顿）
const MAX_POPUPS: int = 24

var _popups: Array[DamagePopup] = []


## 处理一个战斗事件。返回 true 表示这次事件产生了可见反馈。
## `world_pos` 由调用方提供（一般是受影响单位的世界坐标）。
func handle_event(kind: int, amount: float, world_pos: Vector2) -> bool:
	match kind:
		BattleEvent.Kind.DAMAGE_DEALT:
			# R-05：0 伤害不算受伤事件 -> 不发飘字
			if amount <= 0.0:
				return false
			_spawn("-%d" % int(round(amount)), DAMAGE_COLOR, world_pos)
			return true
		BattleEvent.Kind.ARMOR_PIERCED:
			if amount <= 0.0:
				return false
			_spawn("破甲 -%d" % int(round(amount)), ARMOR_COLOR, world_pos)
			return true
		BattleEvent.Kind.SHIELD_BROKEN:
			_spawn("破盾", SHIELD_COLOR, world_pos)
			return true
		BattleEvent.Kind.UNIT_DOWNED:
			_spawn("倒地", DOWNED_COLOR, world_pos)
			return true
		BattleEvent.Kind.UNIT_DIED:
			_spawn("阵亡", DIED_COLOR, world_pos)
			return true
		_:
			return false


## 明确打空（本次开火没有任何命中）。
func spawn_miss(world_pos: Vector2) -> void:
	_spawn("MISS", MISS_COLOR, world_pos)


## 推进所有飘字一帧。
func tick(delta: float) -> void:
	var alive: Array[DamagePopup] = []
	for popup: DamagePopup in _popups:
		if not is_instance_valid(popup):
			continue
		if popup.tick(delta):
			popup.queue_free()
		else:
			alive.append(popup)
	_popups = alive


func _process(delta: float) -> void:
	tick(delta)


func popup_count() -> int:
	return _popups.size()


func last_popup_text() -> String:
	if _popups.is_empty():
		return ""
	return _popups[_popups.size() - 1].text


## 最新一条仍然有效的飘字（测试用；已被 queue_free 的旧节点不算）。
func newest_popup() -> DamagePopup:
	for index: int in range(_popups.size() - 1, -1, -1):
		var popup: DamagePopup = _popups[index]
		if is_instance_valid(popup):
			return popup
	return null


func popup_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for popup: DamagePopup in _popups:
		out.append(popup.text)
	return out


func _spawn(text: String, color: Color, world_pos: Vector2) -> void:
	if _popups.size() >= MAX_POPUPS:
		return
	var popup: DamagePopup = DamagePopup.new()
	popup.setup(text, color)
	popup.position = world_pos + Vector2(0.0, -14.0)
	add_child(popup)
	_popups.append(popup)