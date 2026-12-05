extends Node2D
## 血条离线渲染：把放大后的 UnitView 画进 SubViewport，存成 PNG（供逐像素检查）。
## 启动：project_run(mode="custom", scene="res://scenes/tests/hp_bar_render.tscn")

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")
const OUT_PATH: String = "C:/Users/DELL/AppData/Local/Temp/hpbar_render.png"

const CASES: Array = [
	{"rank": "Normal", "side": 0, "hp": 9, "armor": 0, "shield": 0.0},
	{"rank": "Normal", "side": 0, "hp": 4, "armor": 2, "shield": 0.0},
	{"rank": "Normal", "side": 1, "hp": 9, "armor": 0, "shield": 0.0},
	{"rank": "Elite", "side": 1, "hp": 5, "armor": 2, "shield": 0.0},
	{"rank": "Normal", "side": 0, "hp": 7, "armor": 5, "shield": 15.0},
	{"rank": "Normal", "side": 1, "hp": 6, "armor": 1, "shield": 6.0},
]


func _ready() -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(960, 480)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var holder: Node2D = Node2D.new()
	holder.scale = Vector2(6.0, 6.0)
	vp.add_child(holder)
	for index: int in CASES.size():
		var entry: Dictionary = CASES[index]
		var unit: UnitState = _make_unit(index + 1, int(entry["side"]), str(entry["rank"]),
			9, int(entry["hp"]), int(entry["armor"]))
		if float(entry["shield"]) > 0.0:
			unit.add_shield_skill_cap(float(entry["shield"]))
			unit.apply_skill_shield(float(entry["shield"]))
		var view: UnitViewClass = UnitViewClass.new()
		view.position = Vector2(24.0 + 70.0 * float(index % 2), 22.0 + 26.0 * float(index / 2))
		holder.add_child(view)
		view.configure(unit, Color(0.42, 0.72, 1.0) if int(entry["side"]) == 0
			else Color(0.92, 0.36, 0.3))
	# HUD 头像旁的三条（HP / WILL / 弹匣）——用真实的 VitalsBars 本体
	var hud: Control = Control.new()
	hud.position = Vector2(10.0, 296.0)
	hud.scale = Vector2(2.3, 2.3)
	vp.add_child(hud)
	var vitals = VitalsBars.new()
	vitals.size = Vector2(360.0, 80.0)
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(vitals)
	var hero: UnitState = _make_unit(77, 0, "Normal", 90, 54, 2, 60.0, 42.0)
	vitals.configure(hero)
	vitals.configure_ammo(3, 5, false)

	for i: int in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	var err: int = img.save_png(OUT_PATH)
	print("[HpBarRender] saved=%s err=%d size=%s" % [OUT_PATH, err, str(img.get_size())])
	get_tree().quit(0)


func _make_unit(unit_id: int, side: int, rank: String, max_hp: int, hp: int,
		armor: int, will_max: float = 0.0, will_now: float = 0.0) -> UnitState:
	var level1: Dictionary = {"HP": max_hp, "SPEED": 4, "MOTIVE": 100.0}
	if will_max > 0.0:
		level1["WILL"] = will_max
	var config: Dictionary = {
		"id": "hp_demo_%d" % unit_id,
		"rank": rank,
		"level1": level1,
		"level2": {"ARMOR": armor},
	}
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, config)
	if hp < max_hp:
		unit.apply_direct_hp_loss(max_hp - hp)
	if will_max > 0.0 and will_now < will_max:
		unit.change_will(will_now - will_max)
	return unit
