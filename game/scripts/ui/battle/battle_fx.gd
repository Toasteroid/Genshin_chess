class_name BattleFx
extends Node2D
## 表现层：战斗反馈（UI-12）—— 只消费 `BattleEvent`，不读战斗状态、不改任何东西。
##
## 依据 R-05：**0 伤害不算受伤事件**，所以 amount <= 0 时**不发数字**。
## 伤害数字的来源是 `SHOT_RESOLVED`（**每发一条**，T-106）：三连发就跳三次，
## 其中打空的那一发跳 MISS。**整次开火的总伤害不再出数字** —— 否则「三发 + 一个 -4」会重复。
## `DAMAGE_DEALT` 仍由逻辑层发出（R-08 的「一次受伤事件」、统计与士气用），但本类不画它。
## 依据 A-05：逻辑层不 await；本类也不 await —— 飘字用 `tick(delta)` 推进，
## 场景每帧调一次即可，没有异步链路。

## 颜色约定：伤害红 / 破甲橙 / 破盾蓝 / 倒地灰 / 阵亡暗红 / 未命中浅灰
const DAMAGE_COLOR: Color = Color(1.0, 0.42, 0.35, 1.0)
const ARMOR_COLOR: Color = Color(0.95, 0.65, 0.25, 1.0)
const SHIELD_COLOR: Color = Color(0.45, 0.75, 1.0, 1.0)
const DOWNED_COLOR: Color = Color(0.72, 0.68, 0.66, 1.0)
const DIED_COLOR: Color = Color(0.75, 0.25, 0.25, 1.0)
const MISS_COLOR: Color = Color(0.78, 0.80, 0.85, 1.0)
## 治疗：绿色「+N」（T-108）
const HEAL_COLOR: Color = Color(0.45, 0.9, 0.5, 1.0)

## 最多同时存在的飘字数量（多余的直接丢弃，避免刷屏卡顿）
const MAX_POPUPS: int = 24

## 敌方开火准星（UI-12-B 第 4 条）：素材是浅白 44×44，必须带暗色阴影才在浅色地形上可见
const ENEMY_AIM_PATH: String = "res://assets/ui/button/enemy_aim.png"
## 我方瞄准图标（用户指定）：ui/button/overwatch.png（红色十字准星，36×36）
const PLAYER_AIM_PATH: String = "res://assets/ui/button/overwatch.png"
## 棋盘上的准星显示边长：48 × 0.65 ≈ 31（用户 2026-11-21 要求「长宽都 ×0.65」）。
## 注意：这是**棋盘上的表现尺寸**；`overwatch.png` 当技能按钮用时走 SkillSlot 自己的尺寸，不受影响。
const ENEMY_AIM_SIZE: float = 31.0
const ENEMY_AIM_SHADOW_OFFSET: Vector2 = Vector2(1.5, 1.5)
const ENEMY_AIM_SHADOW_COLOR: Color = Color(0.05, 0.05, 0.08, 0.85)

## UI-18 弹道：源素材 32×32，棋盘上一格是 32，子弹按 22 画（约 0.69×）——
## 画满 32 会把整个格子盖住、看着像地块；再小（18）在暗色地面上几乎看不出是子弹。
const PROJECTILE_SIZE: float = 22.0
## 飞行时长按距离算并夹在 [0.06, 0.20]：贴脸不要一闪而过，远射也不要飞半天。
const PROJECTILE_SPEED: float = 900.0
const PROJECTILE_MIN_DURATION: float = 0.06
const PROJECTILE_MAX_DURATION: float = 0.20

var _popups: Array[DamagePopup] = []
var _projectiles: Array = []
var _aim: Node2D = null
var _aim_path: String = ""
var _last_projectile_path: String = ""
## 最近处理过的事件种类（测试断言「事件没被丢弃」用；环形）
var handled_kinds: Array[int] = []


## 处理一个战斗事件。返回 true 表示这次事件产生了可见反馈。
## `world_pos` 由调用方提供（一般是受影响单位的世界坐标）。
func handle_event(kind: int, amount: float, world_pos: Vector2, text: String = "") -> bool:
	handled_kinds.append(kind)
	if handled_kinds.size() > 64:
		handled_kinds.pop_front()
	match kind:
		BattleEvent.Kind.SHOT_RESOLVED:
			# 每发一条（T-106）：命中跳数字、打空跳 MISS、整发被盾吃干净则不跳（R-05）
			if amount > 0.0:
				_spawn("-%d" % int(round(amount)), DAMAGE_COLOR, world_pos)
				return true
			if text == "miss":
				_spawn("MISS", MISS_COLOR, world_pos)
				return true
			return false
		BattleEvent.Kind.HEALED:
			# 治疗是「(+)」，与伤害的「(-)」在颜色和符号上都分开，免得看错
			if amount <= 0.0:
				return false
			_spawn("+%d" % int(round(amount)), HEAL_COLOR, world_pos)
			return true
		BattleEvent.Kind.HEDIFF_DAMAGE:
			# 持续伤害（燃烧等）：与武器伤害分开，避免和逐发数字抢同一个位置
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


## 在我方单位身上显示「被瞄准」准星（敌方开火前调用）。同一时刻只保留一个。
## 返回是否真的显示了（素材缺失时返回 false，方便测试与降级）。
func show_enemy_aim(world_pos: Vector2) -> bool:
	return _show_aim(world_pos, ENEMY_AIM_PATH)


## 我方开火时在**敌方**身上显示的准星（与敌方同款，图标用 overwatch）。
func show_player_aim(world_pos: Vector2) -> bool:
	return _show_aim(world_pos, PLAYER_AIM_PATH)


## 最近一次显示的准星图标路径（测试用：验证「我方用 overwatch、敌方用 enemy_aim」）。
func last_aim_path() -> String:
	return _aim_path


func _show_aim(world_pos: Vector2, path: String) -> bool:
	clear_enemy_aim()
	if not ResourceLoader.exists(path):
		return false
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return false
	_aim_path = path
	var marker: EnemyAim = EnemyAim.new()
	marker.texture = texture
	marker.size = ENEMY_AIM_SIZE
	marker.shadow_offset = ENEMY_AIM_SHADOW_OFFSET
	marker.shadow_color = ENEMY_AIM_SHADOW_COLOR
	marker.position = world_pos
	add_child(marker)
	_aim = marker
	return true


func clear_enemy_aim() -> void:
	if _aim != null and is_instance_valid(_aim):
		# 先摘下来再 queue_free：否则本帧里它仍算子节点，「同一时刻只有一个准星」就不成立
		remove_child(_aim)
		_aim.queue_free()
	_aim = null


func has_enemy_aim() -> bool:
	return _aim != null and is_instance_valid(_aim)


## UI-18：发射一枚子弹/箭矢，从 `from` 飞到 `to`（世界坐标）。
## 返回是否真的画了：路径为空（近战）、素材缺失都返回 false —— 表现层必须能优雅降级。
func spawn_projectile(from: Vector2, to: Vector2, path: String) -> bool:
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return false
	var projectile: Projectile = Projectile.new()
	var distance: float = from.distance_to(to)
	var duration: float = clampf(
		distance / PROJECTILE_SPEED, PROJECTILE_MIN_DURATION, PROJECTILE_MAX_DURATION)
	projectile.setup(texture, from, to, duration, PROJECTILE_SIZE)
	projectile.position = from
	add_child(projectile)
	_projectiles.append(projectile)
	_last_projectile_path = path
	return true


## 正在飞的子弹数量（测试用）。
func projectile_count() -> int:
	return _projectiles.size()


## 最近一次发射用的素材路径（测试用：确认武器定义里的 projectile 真的被用上）。
func last_projectile_path() -> String:
	return _last_projectile_path


## 清掉所有在飞的子弹（换场/中断时用）。
func clear_projectiles() -> void:
	for projectile: Projectile in _projectiles:
		if is_instance_valid(projectile):
			remove_child(projectile)
			projectile.queue_free()
	_projectiles.clear()


## 明确打空（本次开火没有任何命中）。
func spawn_miss(world_pos: Vector2) -> void:
	_spawn("MISS", MISS_COLOR, world_pos)


## UI-18：一枚在飞的子弹。自己按 `tick(delta)` 走位置，不 await（A-05）。
class Projectile extends Node2D:
	var texture: Texture2D = null
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	var duration: float = 0.12
	var size: float = 18.0
	var age: float = 0.0
	var _heading_deg: float = 0.0

	func setup(p_texture: Texture2D, p_from: Vector2, p_to: Vector2,
			p_duration: float, p_size: float) -> void:
		texture = p_texture
		from = p_from
		to = p_to
		duration = maxf(0.001, p_duration)
		size = p_size
		age = 0.0
		# 素材（arrow_small / bullet_small / bullet_big …）都是**朝上**画的，
		# 而 `Vector2.angle()` 是「朝右」为 0 —— 必须先 +90° 才能让弹头指向飞行方向。
		# 只写 angle() 的后果（用户 2026-11-22 报）：子弹整个竖着平移飞过去。
		rotation = _heading_to_rotation(to - from)
		_heading_deg = rad_to_deg(rotation)

	## 方向 -> 旋转：素材朝上，故 +PI/2。零向量时保持 0（不抖动）。
	static func _heading_to_rotation(direction: Vector2) -> float:
		if direction.length_squared() < 0.000001:
			return 0.0
		return direction.angle() + PI * 0.5

	## 当前朝向（度，测试用；朝右应为 90）
	func heading_degrees() -> float:
		return _heading_deg

	## 推进一帧。返回 true 表示已经飞到终点（调用方负责释放）。
	func tick(delta: float) -> bool:
		age += delta
		var t: float = clampf(age / duration, 0.0, 1.0)
		position = from.lerp(to, t)
		return t >= 1.0

	func _draw() -> void:
		if texture == null:
			return
		var half: float = size * 0.5
		draw_texture_rect(texture, Rect2(Vector2(-half, -half), Vector2(size, size)), false)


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

	var flying: Array = []
	for projectile: Projectile in _projectiles:
		if not is_instance_valid(projectile):
			continue
		if projectile.tick(delta):
			remove_child(projectile)
			projectile.queue_free()
		else:
			flying.append(projectile)
	_projectiles = flying


func _process(delta: float) -> void:
	tick(delta)


## 测试/切场用：清空现有飘字（不加日志，因为这不是失败）。
func clear_popups() -> void:
	for popup in _popups:
		if is_instance_valid(popup):
			popup.queue_free()
	_popups.clear()


func popup_count() -> int:
	return _popups.size()


func last_popup_text() -> String:
	_prune_popups()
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
	_prune_popups()
	var out: PackedStringArray = []
	for popup: DamagePopup in _popups:
		out.append(popup.text)
	return out


## 清掉已经 queue_free 的飘字引用（否则读 .text 会炸：previously freed；2026-11-25 实测）。
func _prune_popups() -> void:
	var alive: Array[DamagePopup] = []
	for popup: DamagePopup in _popups:
		if is_instance_valid(popup):
			alive.append(popup)
	_popups = alive


func _spawn(text: String, color: Color, world_pos: Vector2) -> void:
	if _popups.size() >= MAX_POPUPS:
		return
	var popup: DamagePopup = DamagePopup.new()
	popup.setup(text, color)
	popup.position = world_pos + Vector2(0.0, -14.0)
	add_child(popup)
	_popups.append(popup)

## 敌方准星：素材本身是浅白细线，先画一层暗色（放大一点点做阴影）再画原图，
## 保证在浅灰掩体/沙地这类浅色地形上也看得清。
class EnemyAim extends Node2D:
	var texture: Texture2D = null
	var size: float = 48.0
	var shadow_offset: Vector2 = Vector2(1.5, 1.5)
	var shadow_color: Color = Color(0.05, 0.05, 0.08, 0.85)
	const SHADOW_SCALE: float = 1.08

	func _draw() -> void:
		if texture == null:
			return
		var half: float = size * 0.5
		var shadow_size: float = size * SHADOW_SCALE
		var shadow_half: float = shadow_size * 0.5
		draw_texture_rect(texture,
			Rect2(Vector2(-shadow_half, -shadow_half) + shadow_offset, Vector2(shadow_size, shadow_size)),
			false, shadow_color)
		draw_texture_rect(texture, Rect2(Vector2(-half, -half), Vector2(size, size)), false)