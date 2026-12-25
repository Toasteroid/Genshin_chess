shader_type canvas_item;

// 主页背景上的极淡冷色暗角：只压暗边缘/底部，让中央的雪桌与黄花保持为画面重心。
// 不读取屏幕纹理、不替换背景；由 home.tscn 的 Vignette 节点挂在 Background 之上、UI 之下。

uniform vec4 cold_tint : source_color = vec4(0.03, 0.07, 0.13, 1.0);
uniform float strength : hint_range(0.0, 0.6) = 0.30;
uniform float inner : hint_range(0.0, 1.0) = 0.38;
uniform float outer : hint_range(0.2, 1.4) = 1.02;
uniform float bottom_strength : hint_range(0.0, 0.4) = 0.10;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p * vec2(0.92, 1.04));
	float edge = smoothstep(inner, outer, d);
	float bottom = smoothstep(0.62, 1.0, UV.y) * bottom_strength;
	float alpha = clamp(edge * strength + bottom, 0.0, 0.55);
	COLOR = vec4(cold_tint.rgb, alpha);
}
