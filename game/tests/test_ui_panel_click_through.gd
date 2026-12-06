extends SceneTree
## 右侧信息栏（INFO）不得「一刀切」挡住它下面没画东西的棋盘格（用户 2026-12-06 报障）：
## 现象：右侧有一条 560×高 的透明地带，鼠标点不进去、悬停白框也进不去 ——
## 因为 InfoPanel 宿主的 Panel 与内部 ScrollContainer 都是 STOP，且铺满整条竖带。
##
## 本套件用**真实控件树的命中测试**断言（不是看代码猜）：
##   · 卡片实际覆盖的地方仍然挡住点击（面板照常可用）；
##   · 卡片下方（同一竖带内、但没有内容）不得有任何 STOP 控件；
##   · 滚轮守卫用的矩形也必须是「内容的实际矩形」，不是整条竖带。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"

var _checks: int = 0
var _failures: int = 0
var _scene = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 信息栏点击穿透（只有内容占的地方才挡） ===")
	_scene = load(SCENE_PATH).instantiate()
	_scene.pacing_enabled = false
	_scene.auto_advance = false
	_scene.level_id = "fairy_village_01"
	root.add_child(_scene)
	await _frames(6)
	for i: int in 3:
		_scene.story_runner.skip_chapter()
		await _frames(2)
	_scene._story_battle_start()
	await _frames(8)
	await _scene._advance_until_player_turn()
	var hud = _scene.hud
	_check("拿到 HUD", hud != null)
	if hud == null:
		_finish()
		return
	var host: Control = hud.info_panel_host
	var info: Control = hud.info_panel
	_check("拿到 InfoPanel 宿主与内容", host != null and info != null)
	if host == null or info == null:
		_finish()
		return
	# 面板打开（玩家点 INFO 的状态）
	host.visible = true
	await _frames(6)
	var host_rect: Rect2 = host.get_global_rect()
	_check("宿主竖带够高（%.0f px）" % host_rect.size.y, host_rect.size.y > 400.0)
	# ① 宿主本身是透明容器：不该自己吃点击
	_check("InfoPanel 宿主是透明容器（mouse_filter=IGNORE）", host.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	# ② 内容区必须远小于整条竖带（贴内容而不是铺满）
	_check("内容区方法存在（content_global_rect）", info.has_method("content_global_rect"))
	if info.has_method("content_global_rect"):
		var content: Rect2 = info.content_global_rect()
		_check("内容区高度贴内容（content=%.0f / host=%.0f）" % [content.size.y, host_rect.size.y],
			content.size.y > 40.0 and content.size.y < host_rect.size.y - 200.0)
	# ③ 命中测试：卡片上仍挡住、卡片下方不挡
	var card_point: Vector2 = _first_card_center(info, host_rect)
	var below_point: Vector2 = Vector2(host_rect.get_center().x, host_rect.end.y - 40.0)
	_check("找到一张卡片用于命中测试（%s）" % str(card_point), card_point.x > 0.0)
	if card_point.x > 0.0:
		_check("卡片上仍然有 STOP 控件（面板照常可用，命中 %d 个）" % _stops_at(card_point),
			_stops_at(card_point) > 0)
	_check("卡片下方没有 STOP 控件（命中 %d 个）" % _stops_at(below_point), _stops_at(below_point) == 0)
	# ④ 滚轮守卫也按内容矩形算
	if card_point.x > 0.0:
		_check("滚轮在卡片上归面板（%s）" % str(hud.is_point_over_scroll_panel(card_point)),
			hud.is_point_over_scroll_panel(card_point))
	_check("滚轮在卡片下方归地图（%s）" % str(hud.is_point_over_scroll_panel(below_point)),
		not hud.is_point_over_scroll_panel(below_point))
	_finish()


## 该屏幕坐标上有多少个「可见 + STOP」的 Control 会吃掉事件
func _stops_at(point: Vector2) -> int:
	var count: int = 0
	var root_node: Node = _scene.get_node_or_null("BattleHUD")
	if root_node != null:
		count += _count_stops(root_node, point)
	return count


func _count_stops(node: Node, point: Vector2) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is Control:
			var control: Control = child
			if control.is_visible_in_tree() and control.mouse_filter == Control.MOUSE_FILTER_STOP \
					and control.get_global_rect().has_point(point):
				count += 1
		count += _count_stops(child, point)
	return count


## 内容里第一张卡片的中心（世界/屏幕坐标 = 全局坐标）
func _first_card_center(info: Control, fallback: Rect2) -> Vector2:
	var found: Vector2 = Vector2(-1.0, -1.0)
	for child: Node in info.get_children():
		var hit: Vector2 = _find_card(child)
		if hit.x >= 0.0:
			return hit
	if found.x < 0.0:
		return fallback.position + Vector2(fallback.size.x * 0.5, 60.0)
	return found


func _find_card(node: Node) -> Vector2:
	for child: Node in node.get_children():
		if child is PanelContainer:
			var card: PanelContainer = child
			if card.is_visible_in_tree() and card.get_global_rect().size.y > 10.0:
				return card.get_global_rect().get_center()
		var deeper: Vector2 = _find_card(child)
		if deeper.x >= 0.0:
			return deeper
	return Vector2(-1.0, -1.0)


func _finish() -> void:
	_scene.queue_free()
	await _frames(2)
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
