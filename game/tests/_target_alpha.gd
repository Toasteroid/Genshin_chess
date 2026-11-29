extends SceneTree
## 靶子转透明底：从四边泛洪，把与边缘同色的背景抠成 alpha=0（块状像素画，flood fill 不会伤到靶心）
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path: String = "D:/Genshin_chess/game/assets/ui/furniture/target.png"
	var img: Image = Image.load_from_file(path)
	if img == null:
		push_error("读不到 target.png")
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var corners := [img.get_pixel(0, 0), img.get_pixel(w - 1, 0), img.get_pixel(0, h - 1), img.get_pixel(w - 1, h - 1)]
	print("角点颜色：", str(corners))
	var bg: Color = corners[0]
	var is_bg = func(c: Color) -> bool:
		return c.a < 0.02 or (absf(c.r - bg.r) < 0.09 and absf(c.g - bg.g) < 0.09 and absf(c.b - bg.b) < 0.09)
	# 四边起点的泛洪
	var stack: Array[Vector2i] = []
	var seen: Dictionary = {}
	for x: int in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y: int in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	var cleared: int = 0
	while stack.size() > 0:
		var cell: Vector2i = stack.pop_back()
		if cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h:
			continue
		var key: int = cell.y * w + cell.x
		if seen.has(key):
			continue
		seen[key] = true
		if not is_bg.call(img.get_pixel(cell.x, cell.y)):
			continue
		img.set_pixel(cell.x, cell.y, Color(0, 0, 0, 0))
		cleared += 1
		stack.append(Vector2i(cell.x + 1, cell.y))
		stack.append(Vector2i(cell.x - 1, cell.y))
		stack.append(Vector2i(cell.x, cell.y + 1))
		stack.append(Vector2i(cell.x, cell.y - 1))
	var transparent: int = 0
	for y: int in h:
		for x: int in w:
			if img.get_pixel(x, y).a < 0.02:
				transparent += 1
	print("抠背景：%d 像素；透明占比 %.1f%%" % [cleared, float(transparent) * 100.0 / float(w * h)])
	var err: int = img.save_png(path)
	print("保存 32×32 透明靶子：", "OK" if err == OK else str(err))
	quit(0)
