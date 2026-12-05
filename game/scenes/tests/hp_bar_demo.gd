extends Node2D
## 血条美术预览（真机截图用）：圆点单位，放大排两排，专看血条/护盾/护甲。
## 启动：project_run(mode="custom", scene="res://scenes/tests/hp_bar_demo.tscn")

const UnitViewClass = preload("res://scripts/ui/battle/unit_view.gd")

const SHOWCASE: Array = [
	{"rank": "Normal", "side": 0, "hp": 9, "armor": 0, "shield": 0.0, "label": "我方 满血"},
	{"rank": "Normal", "side": 0, "hp": 4, "armor": 2, "shield": 0.0, "label": "我方 掉血(4/9)+护甲2"},
	{"rank": "Normal", "side": 1, "hp": 9, "armor": 0, "shield": 0.0, "label": "敌方 满血"},
	{"rank": "Elite", "side": 1, "hp": 5, "armor": 0, "shield": 0.0, "label": "敌方精英 掉血(5/9)"},
	{"rank": "Inscribe", "side": 1, "hp": 9, "armor": 3, "shield": 0.0, "label": "敌方 铭记框"},
	{"rank": "Boss", "side": 1, "hp": 9, "armor": 0, "shield": 0.0, "label": "敌方 BOSS 框"},
	{"rank": "Normal", "side": 0, "hp": 7, "armor": 5, "shield": 15.0, "label": "我方 护盾15+护甲5"},
	{"rank": "Normal", "side": 1, "hp": 3, "armor": 1, "shield": 6.0, "label": "敌方 护盾6+护甲1"},
	{"rank": "Normal", "side": 0, "hp": 2, "armor": 2, "shield": 0.0, "label": "我方 掉血(2/9)+护甲2"},
	{"rank": "Elite", "side": 1, "hp": 4, "armor": 2, "shield": 0.0, "label": "敌方精英 掉血(4/9)+护甲2"},
]


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.14, 0.17, 0.13))
	var holder: Node2D = Node2D.new()
	holder.scale = Vector2(8.0, 8.0)
	add_child(holder)
	for index: int in SHOWCASE.size():
		if not (index in [0, 6, 8, 9]):
			continue
		var entry: Dictionary = SHOWCASE[index]
		var order: int = [0, 6, 8, 9].find(index)
		var col: int = order % 2
		var row: int = order / 2
		var unit: UnitState = _make_unit(index + 1, int(entry["side"]), str(entry["rank"]),
			9, int(entry["hp"]), int(entry["armor"]))
		if unit == null:
			continue
		if float(entry["shield"]) > 0.0:
			unit.add_shield_skill_cap(float(entry["shield"]))
			unit.apply_skill_shield(float(entry["shield"]))
		var view: UnitViewClass = UnitViewClass.new()
		view.position = Vector2(20.0 + 66.0 * float(col), 18.0 + 26.0 * float(row))
		holder.add_child(view)
		view.configure(unit, Color(0.42, 0.72, 1.0) if int(entry["side"]) == 0
			else Color(0.92, 0.36, 0.3))
		var label: Label = Label.new()
		label.text = str(entry["label"])
		label.position = Vector2(view.position.x * 8.0 - 60.0, view.position.y * 8.0 + 20.0)
		label.add_theme_font_size_override("font_size", 13)
		add_child(label)


func _make_unit(unit_id: int, side: int, rank: String, max_hp: int, hp: int,
		armor: int) -> UnitState:
	var config: Dictionary = {
		"id": "hp_demo_%d" % unit_id,
		"rank": rank,
		"level1": {"HP": max_hp, "SPEED": 4, "MOTIVE": 100.0},
		"level2": {"ARMOR": armor},
	}
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, config)
	if hp < max_hp:
		unit.apply_direct_hp_loss(max_hp - hp)
	return unit
