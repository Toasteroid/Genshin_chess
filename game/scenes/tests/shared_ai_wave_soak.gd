extends Node
## 真实妖精村三波战斗：双方共用同一套 AI，玩家 ARMOR=2，只做保护。
## 不移动敌人、不改地图、不伪造点击。

var battle: Node = null
var status: Label = null
var logs: RichTextLabel = null
var lines: Array[String] = []
var peak_round: int = 0
var done: bool = false

func _ready() -> void:
	battle = load("res://scenes/battle/battle.tscn").instantiate()
	battle.level_id = "fairy_village_01"
	battle.ai_controls_player = true
	battle.auto_advance = false
	battle.pacing_enabled = true
	battle.enemy_aim_seconds = 0.2
	battle.story_scene_change_enabled = false
	add_child(battle)
	await _frames(4)
	battle.story_runner._running = false
	for unit: UnitState in battle.scenario.units:
		if unit.side == UnitState.Side.PLAYER:
			unit.attributes.set_modifier("soak:armor2", {AttributeSet.ARMOR: 2.0}, {}, {})
	battle._story_battle_start()
	await _frames(4)
	_build_overlay()
	_log("shared AI wave soak start, ARMOR=2")
	await battle._advance_until_player_turn()
	while not done:
		peak_round = maxi(peak_round, battle.session.round_number())
		_update()
		if battle.wave_director.is_finished() or battle.session.is_over():
			done = true
			break
		if battle.driver != null and battle.driver.is_running():
			await _frames(2)
			continue
		await battle._advance_until_player_turn()
		await _frames(2)
	_update()
	_log("DONE round=%d cleared=%s over=%s" % [
		peak_round, str(battle.wave_director.cleared), str(battle.session.is_over())])

func _process(_delta: float) -> void:
	_update()

func _update() -> void:
	if battle == null or battle.session == null or status == null:
		return
	var cur: UnitState = battle.session.current_unit()
	status.text = "ROUND %d wave=%d current=%s over=%s driver=%s" % [
		battle.session.round_number(), battle.wave_director.current_wave_id(),
		("u%d(%s)" % [cur.unit_id, "P" if cur.side == UnitState.Side.PLAYER else "E"]) if cur != null else "-",
		str(battle.session.is_over()), str(battle.driver.is_running())]

func _build_overlay() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.size = Vector2(560, 110)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.035, 0.055, 0.88)
	style.border_color = Color(0.35, 0.7, 1.0, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	panel.add_child(box)
	var title: Label = Label.new()
	title.text = "SHARED AI WAVES  ARMOR=2"
	title.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	box.add_child(title)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 13)
	box.add_child(status)
	logs = RichTextLabel.new()
	logs.custom_minimum_size = Vector2(540, 50)
	logs.fit_content = false
	logs.add_theme_font_size_override("normal_font_size", 11)
	box.add_child(logs)

func _log(text: String) -> void:
	lines.append(text)
	if lines.size() > 6:
		lines.pop_front()
	print("[SharedAI] ", text)
	if logs != null:
		logs.text = "\n".join(lines)

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame
