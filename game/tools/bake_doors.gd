extends SceneTree
## 把 assets/ui/wall 下 6 张门/门牌图标（64×64、128×128）烘焙成 32×32 单格素材（用户 2026-11-24）。
## 做法：按 alpha 取内容包围盒 → 等比缩进 30px → 居中到 32×32 → 白底/透明保持透明。
const DIR: String = "res://assets/ui/wall/"
const NAMES: Array[String] = [
	"autodoor_menuicon", "doorsimple_menuicon", "sandbags_menuicon",
	"wallbricks_menuicon", "wallplanks_menuicon", "wallsmooth_menuicon",
]
const CELL: int = 32
const PAD: int = 1


func _initialize() -> void:
	for name: String in NAMES:
		var src: String = DIR + name + ".png"
		var image: Image = Image.load_from_file(ProjectSettings.globalize_path(src))
		if image == null:
			push_error("读不到 " + src)
			continue
		var box: Rect2i = _content_box(image)
		if box.size.x <= 0 or box.size.y <= 0:
			push_error("没有内容：" + name)
			continue
		var crop: Image = image.get_region(box)
		var baked: Image = _bake(crop)
		var out_path: String = DIR + "door_" + name.replace("_menuicon", "") + ".png"
		var err: int = baked.save_png(ProjectSettings.globalize_path(out_path))
		print("%s（%d×%d 内容 %s）-> %s err=%d" % [name, image.get_width(), image.get_height(), str(box), out_path, err])
	quit(0)


func _content_box(image: Image) -> Rect2i:
	var min_x: int = image.get_width()
	var min_y: int = image.get_height()
	var max_x: int = -1
	var max_y: int = -1
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a <= 0.08:
				continue
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
	if max_x < 0:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _bake(crop: Image) -> Image:
	var canvas: Image = Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var max_side: int = CELL - PAD * 2
	var scale: float = minf(float(max_side) / float(crop.get_width()), float(max_side) / float(crop.get_height()))
	var new_w: int = maxi(1, int(round(crop.get_width() * scale)))
	var new_h: int = maxi(1, int(round(crop.get_height() * scale)))
	var scaled: Image = crop.duplicate()
	scaled.resize(new_w, new_h, Image.INTERPOLATE_NEAREST)
	canvas.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), Vector2i((CELL - new_w) / 2, (CELL - new_h) / 2))
	return canvas
