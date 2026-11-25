extends SceneTree
## 探针：找出 debrisstone.png 的阈值 —— 打印若干采样点强度 + 不同阈值下的连通域数量/面积。
func _initialize() -> void:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/ui/debris/debrisstone.png"))
	var w: int = image.get_width()
	var h: int = image.get_height()
	for p: Vector2i in [Vector2i(1, 1), Vector2i(20, 10), Vector2i(50, 10), Vector2i(30, 20), Vector2i(8, 30), Vector2i(40, 40)]:
		var c: Color = image.get_pixel(p.x, p.y)
		print("像素 %s = (%.0f,%.0f,%.0f,%.2f) 强度 %.3f" % [str(p), c.r * 255, c.g * 255, c.b * 255, c.a, 1.0 - minf(c.r, minf(c.g, c.b))])
	for threshold: float in [0.05, 0.10, 0.15, 0.20, 0.25, 0.30, 0.40]:
		var blobs: Array = _count_blobs(image, w, h, threshold)
		print("阈值 %.2f -> %d 块，面积 %s" % [threshold, blobs.size(), str(blobs)])
	quit(0)


func _count_blobs(image: Image, w: int, h: int, threshold: float) -> Array:
	var seen: Array = []
	for y: int in h:
		var row: Array = []
		for x: int in w:
			row.append(false)
		seen.append(row)
	var areas: Array = []
	for y: int in h:
		for x: int in w:
			if seen[y][x]:
				continue
			var c: Color = image.get_pixel(x, y)
			if 1.0 - minf(c.r, minf(c.g, c.b)) < threshold:
				seen[y][x] = true
				continue
			var queue: Array[Vector2i] = [Vector2i(x, y)]
			seen[y][x] = true
			var head: int = 0
			var area: int = 0
			while head < queue.size():
				var cell: Vector2i = queue[head]
				head += 1
				area += 1
				for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = cell.x + dir.x
					var ny: int = cell.y + dir.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h or seen[ny][nx]:
						continue
					var cc: Color = image.get_pixel(nx, ny)
					if 1.0 - minf(cc.r, minf(cc.g, cc.b)) < threshold:
						seen[ny][nx] = true
						continue
					seen[ny][nx] = true
					queue.append(Vector2i(nx, ny))
			if area >= 20:
				areas.append(area)
	return areas
