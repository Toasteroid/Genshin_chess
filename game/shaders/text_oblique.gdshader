shader_type canvas_item;

// 字形斜切：模拟电影字幕式的右斜体。
// 只改顶点、不改采样，因此不影响字形纹理与描边。

uniform float slant : hint_range(0.0, 0.6) = 0.22;

void vertex() {
	// 屏幕坐标 y 向下：减去 y*slant 会让字头向右、字脚向左，即标准斜体方向。
	VERTEX.x -= VERTEX.y * slant;
}