extends SceneTree
## 一次性素材处理：
##   ① 三张剧情背景裁掉烤死的黑边 → res://assets/ui/story/
##   ② 靶子 target.png 烘成 32×32（保持透明底）
## 原图都保留在 backgrounds/（外部源目录）
func _initialize() -> void:
	_run.call_deferred()

func _content_bounds(img: Image) -> Rect2i:
	img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var is_content = func(x: int, y: int) -> bool:
		var c: Color = img.get_pixel(x, y)
		if c.a < 0.02:
			return false
		return maxf(c.r, maxf(c.g, c.b)) > 0.06
	var top: int = 0
	while top < h and not _row_has(img, top, is_content):
		top += 1
	var bottom: int = h - 1
	while bottom > 0 and not _row_has(img, bottom, is_content):
		bottom -= 1
	var left: int = 0
	while left < w and not _col_has(img, left, top, bottom, is_content):
		left += 1
	var right: int = w - 1
	while right > 0 and not _col_has(img, right, top, bottom, is_content):
		right -= 1
	return Rect2i(left, top, maxi(1, right - left + 1), maxi(1, bottom - top + 1))


func _row_has(img: Image, y: int, test: Callable) -> bool:
	var w: int = img.get_width()
	var hits: int = 0
	for i: int in 64:
		var x: int = int(round(float(i) * float(w - 1) / 63.0))
		if test.call(x, y):
			hits += 1
	return hits > 6


func _col_has(img: Image, x: int, top: int, bottom: int, test: Callable) -> bool:
	var hits: int = 0
	for i: int in 64:
		var y: int = top + int(round(float(i) * float(bottom - top) / 63.0))
		if test.call(x, y):
			hits += 1
	return hits > 6


func _run() -> void:
	var root_dir: String = "D:/Genshin_chess/backgrounds/"
	var out_dir: String = "D:/Genshin_chess/game/assets/ui/story/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for name: String in ["Fairy_Village_1.png", "Fairy_Village_2.png", "Militia_brokein.png"]:
		var img: Image = Image.load_from_file(root_dir + name)
		if img == null:
			push_error("读不到 " + name)
			continue
		img.convert(Image.FORMAT_RGBA8)
		var bounds: Rect2i = _content_bounds(img)
		var out: Image = img.get_region(bounds)
		var err: int = out.save_png(out_dir + name)
		print("%s：%dx%d → 内容区 %s（%s）" % [name, img.get_width(), img.get_height(), str(bounds), "OK" if err == OK else str(err)])
	# 靶子：256×256 → 32×32 单格，保留 alpha
	var target_path: String = "D:/Genshin_chess/game/assets/ui/furniture/target.png"
	var target: Image = Image.load_from_file(target_path)
	if target != null:
		target.convert(Image.FORMAT_RGBA8)
		var transparent: int = 0
		for y: int in target.get_height():
			for x: int in target.get_width():
				if target.get_pixel(x, y).a < 0.02:
					transparent += 1
		var total: int = target.get_width() * target.get_height()
		target.resize(32, 32, Image.INTERPOLATE_BILINEAR)
		var err2: int = target.save_png(target_path)
		print("target：256×256 透明像素 %.1f%% → 32×32（%s）" % [float(transparent) * 100.0 / float(total), "OK" if err2 == OK else str(err2)])
	quit(0)
