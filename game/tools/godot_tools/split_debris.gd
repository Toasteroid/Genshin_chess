extends SceneTree
## M-11：把 assets/ui/debris/debrisstone.png 里的**每一块石头**识别出来，各自重新烘焙成 32×32 单格素材。
## 为什么不能直接 2×2 切：源图里的 3 块石头是跨象限排列的（切出来会得到半块石头）。
## 注意：源图背景是「暗色 + 极低 alpha」（在白色底上看是白的），石头本体 alpha≈0.82，
##      所以必须用 **alpha > 0.35** 判石头，不能用 RGB 距离（否则整张图连成一整块）。
## 做法：alpha 掩码 → 连通域（4 邻域）→ 过滤噪点 → 每块包围盒 → 等比缩到 ≤30px →
##       水平居中、底部贴齐 → 32×32；石头像素 alpha 归一为 1，其余透明。
const SRC: String = "res://assets/ui/debris/debrisstone.png"
const OUT_DIR: String = "res://assets/ui/debris/"
const CELL: int = 32
const PAD: int = 1              # 四周留 1px
const ALPHA_MIN: float = 0.35   # alpha 高于它算石头（源图背景 alpha 只有 0.02~0.10）
const MIN_AREA: int = 24       # 小于它的连通域当噪点丢弃


func _initialize() -> void:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(SRC))
	if image == null:
		push_error("读不到 " + SRC)
		quit(1)
		return
	var w: int = image.get_width()
	var h: int = image.get_height()
	print("源图 %d×%d" % [w, h])
	var mask: Array = []
	var alpha_map: Array = []
	for y: int in h:
		var row: Array = []
		var alpha_row: Array = []
		for x: int in w:
			var a: float = image.get_pixel(x, y).a
			alpha_row.append(a)
			row.append(a >= ALPHA_MIN)
		mask.append(row)
		alpha_map.append(alpha_row)
	var seen: Array = []
	for y: int in h:
		var row: Array = []
		for x: int in w:
			row.append(false)
		seen.append(row)
	var blobs: Array = []
	for y: int in h:
		for x: int in w:
			if not mask[y][x] or seen[y][x]:
				continue
			var box: Rect2i = _flood(mask, seen, x, y, w, h)
			if box.size.x * box.size.y >= MIN_AREA:
				blobs.append(box)
	print("识别出 %d 块石头" % blobs.size())
	if blobs.size() < 3:
		push_error("少于 3 块：检查源图或阈值")
		quit(1)
		return
	# 大的在前（保持稳定顺序，便于人工核对）
	blobs.sort_custom(func(a: Rect2i, b: Rect2i) -> bool:
		return a.size.x * a.size.y > b.size.x * b.size.y)
	var names: Array[String] = ["a", "b", "c", "d", "e", "f"]
	var saved: int = 0
	for box: Rect2i in blobs:
		if saved >= names.size():
			break
		var crop: Image = image.get_region(box)
		var alpha_crop: Array = []
		for y: int in box.size.y:
			var row: Array = []
			for x: int in box.size.x:
				row.append(alpha_map[box.position.y + y][box.position.x + x])
			alpha_crop.append(row)
		var baked: Image = _bake(crop, alpha_crop)
		var out_path: String = OUT_DIR + "debrisstone_%s.png" % names[saved]
		var err: int = baked.save_png(ProjectSettings.globalize_path(out_path))
		print("  石块 %s：原框 %s -> %s（err=%d）" % [names[saved], str(box), out_path, err])
		saved += 1
	print("共烘焙 %d 张 32×32" % saved)
	quit(0)


## 4 邻域洪水填充，返回该连通域的包围盒（同时标记 seen）。
func _flood(mask: Array, seen: Array, sx: int, sy: int, w: int, h: int) -> Rect2i:
	var queue: Array[Vector2i] = [Vector2i(sx, sy)]
	seen[sy][sx] = true
	var head: int = 0
	var min_x: int = sx
	var max_x: int = sx
	var min_y: int = sy
	var max_y: int = sy
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = cell.x + dir.x
			var ny: int = cell.y + dir.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if seen[ny][nx] or not mask[ny][nx]:
				continue
			seen[ny][nx] = true
			queue.append(Vector2i(nx, ny))
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


## 把一块石头的裁切图等比缩放并放到 32×32 画布：水平居中，底部贴齐（石头放在地上）。
## 白底（墨迹弱）的像素一律写成透明，避免游戏里出现白方块。
func _bake(crop: Image, alpha_crop: Array) -> Image:
	var canvas: Image = Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var max_side: int = CELL - PAD * 2
	var scale: float = minf(float(max_side) / float(crop.get_width()), float(max_side) / float(crop.get_height()))
	var new_w: int = maxi(1, int(round(crop.get_width() * scale)))
	var new_h: int = maxi(1, int(round(crop.get_height() * scale)))
	var scaled: Image = crop.duplicate()
	scaled.resize(new_w, new_h, Image.INTERPOLATE_NEAREST)
	# 白底转透明：按缩放后的坐标近似采样原墨迹强度（最近邻即可）
	for y: int in new_h:
		for x: int in new_w:
			var src_x: int = clampi(int(float(x) * float(crop.get_width()) / float(new_w)), 0, crop.get_width() - 1)
			var src_y: int = clampi(int(float(y) * float(crop.get_height()) / float(new_h)), 0, crop.get_height() - 1)
			var a: float = float(alpha_crop[src_y][src_x])
			if a < ALPHA_MIN:
				scaled.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var c: Color = scaled.get_pixel(x, y)
				# 石头本体 alpha 归一为 1（源图只有 0.82，游戏里会显得发灰/半透）
				scaled.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	var offset_x: int = (CELL - new_w) / 2
	var offset_y: int = CELL - PAD - new_h
	canvas.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), Vector2i(offset_x, offset_y))
	return canvas
