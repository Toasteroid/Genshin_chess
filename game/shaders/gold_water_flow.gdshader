shader_type canvas_item;
// 贝特佳勒湖的金血遮罩（地图.md：「湖泊的水域部分，被一层浓度随机且具有动态流动效果的金色遮罩覆盖」）。
//
// 设计要点：
//   · 流动感**完全在 GPU**：用 TIME 在屏幕空间叠两层错相的波，CPU 一次都不重绘；
//   · 浓度随机：density 控制整体不透明度，waves 决定局部浓淡（不会是一块死金色）；
//   · FRAGCOORD 是屏幕像素 → 缩放地图/移动相机时纹路跟着屏幕走，看起来像"贴在水面上"。
render_mode blend_mix;

uniform vec4 deep_color : source_color = vec4(0.62, 0.45, 0.10, 1.0);
uniform vec4 bright_color : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.55;
uniform float flow_speed : hint_range(0.0, 1.0) = 0.08;
uniform float pattern_scale : hint_range(0.002, 0.08) = 0.014;

void fragment() {
	vec2 uv = FRAGCOORD.xy * pattern_scale;
	float t = TIME * flow_speed * 10.0;

	// 两层错相波：一层慢的重斜向流，一层快的细纹 —— 合起来像水面被搅动
	float slow = sin(uv.x * 1.7 + uv.y * 0.9 + t * 1.6) * 0.5 + 0.5;
	float fast = sin(uv.x * 4.3 - uv.y * 3.1 - t * 3.7) * 0.5 + 0.5;
	float ripple = sin((uv.x + uv.y) * 6.0 + t * 5.3) * 0.5 + 0.5;

	// 浓度随机：用慢波当"金血厚薄"，再叠一点细纹，避免整片金色
	float thickness = clamp(slow * 0.62 + fast * 0.26 + ripple * 0.12, 0.0, 1.0);
	vec4 col = mix(deep_color, bright_color, thickness);

	// 边缘更透一点：让底下的水贴图透出来（不是把湖糊死）
	float breathe = 0.85 + 0.15 * sin(t * 0.7);
	col.a = density * breathe;
	COLOR = col;
}
