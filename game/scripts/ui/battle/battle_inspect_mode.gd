extends RefCounted
## 战斗「查看单位」模式控制器（只读）：状态唯一所有者（BattleScene.inspect_mode）。
## 口径（用户 2026-12-27 确认）：
##   · 再点「查看单位」或按 Esc 退出；查看期间点击单位只做查看，不触发移动/攻击/正常选择，技能面板只读不可施放；
##   · 点击任意单位（我方/敌人/盟友/第三方/假人）→ 右侧 INFO 自动弹出该单位状态；
##   · 左侧「技能」面板打开时显示被查看单位的技能；无技能单位显示空态「该单位没有可查看的技能」并保留单位名；
##   · 退出时恢复进入前的 INFO 可见性、技能面板开关，以及当前行动角色的正常 INFO/技能内容。

var host: Node = null
var _active: bool = false
var _unit_id: int = -1
var _info_was_visible: bool = false
var _skill_was_open: bool = false


func setup(p_host: Node) -> void:
	host = p_host


func is_active() -> bool:
	return _active


func inspected_unit_id() -> int:
	return _unit_id if _active else -1


func inspected_unit() -> UnitState:
	if not _active or _unit_id < 0 or host == null or host.scenario == null:
		return null
	return host.scenario.unit_by_id(_unit_id)


func toggle() -> void:
	if _active:
		exit()
	else:
		enter()


func enter() -> void:
	if _active or host == null or host.hud == null:
		return
	_active = true
	_unit_id = -1
	_info_was_visible = host.hud.is_info_panel_visible()
	_skill_was_open = host.hud.is_character_skill_open()
	host.hud.set_inspect_active(true)
	if _skill_was_open:
		host.hud.show_inspect_skill_placeholder()
	print("[查看] 进入查看单位模式（只读；点击任意单位查看状态与技能，Esc 退出）")


func exit() -> void:
	if not _active:
		return
	_active = false
	_unit_id = -1
	if host != null and host.hud != null:
		host.hud.set_inspect_active(false)
		host.hud.leave_inspect_mode(_info_was_visible, _skill_was_open)
	print("[查看] 退出查看单位模式")


## 棋盘格点击：只命中单位（任意阵营/假人）；点空地不改变当前查看对象，也不退出查看模式。
func inspect_cell(cell: Vector2i) -> bool:
	if not _active or host == null or host.grid == null or host.scenario == null:
		return false
	var uid: int = host.grid.get_occupant(cell)
	if uid < 0:
		return false
	return inspect_unit(uid)


func inspect_unit(unit_id: int) -> bool:
	if not _active or host == null or host.scenario == null:
		return false
	var unit: UnitState = host.scenario.unit_by_id(unit_id)
	if unit == null:
		return false
	_unit_id = unit_id
	var hud = host.hud
	hud.show_inspect_unit(unit)
	if hud.is_character_skill_open():
		hud.show_inspect_skills(unit)
	print("[查看] 查看单位 u%d（%s，%s）" % [unit_id, host.scenario.name_of(unit_id), _side_text(unit)])
	return true


func _side_text(unit: UnitState) -> String:
	match unit.side:
		UnitState.Side.PLAYER:
			return "我方"
		UnitState.Side.ENEMY:
			return "敌方"
	return "其他"


## 查看模式下点左侧「技能」开关（HUD 发出开关变化后回调）：打开时填被查看单位的只读技能或占位空态。
func on_character_skill_toggled(open: bool) -> void:
	if not _active or host == null or host.hud == null or not open:
		return
	var unit: UnitState = inspected_unit()
	if unit == null:
		host.hud.show_inspect_skill_placeholder()
	else:
		host.hud.show_inspect_skills(unit)
