extends Control
## 工具场景（不进内容指纹）：录一段字幕特效预览，验证 shader 的入场金线/燃尽在实际渲染下成立。
const MvSubtitleOverlayClass = preload("res://scripts/ui/battle/mv_subtitle_overlay.gd")
const MAP_PATH: String = "res://data/maps/fairy_village_trainground_2.json"
var _overlay = null
var _frame: int = 0

func _ready() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.055, 0.038, 0.035, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var lines: Array = []
	var map: Dictionary = ConfigLoader.read_json(MAP_PATH)
	for ch_raw: Variant in (map.get("script", {}) as Dictionary).get("chapters", []) as Array:
		for st_raw: Variant in (ch_raw as Dictionary).get("steps", []) as Array:
			var st: Dictionary = st_raw as Dictionary
			if str(st.get("op", "")) == "video":
				lines = st.get("subtitles", []) as Array
	_overlay = MvSubtitleOverlayClass.new()
	add_child(_overlay)
	_overlay.setup(lines)

func _process(_delta: float) -> void:
	var t: float = 20.0
	if _frame < 12:
		t = 16.652 + _frame * 0.055
	elif _frame < 18:
		t = 20.0
	elif _frame < 30:
		t = 23.828 + (_frame - 18) * 0.055
	else:
		t = 24.378 + (_frame - 30) * 0.05
	_overlay.update_time(t)
	_frame += 1
