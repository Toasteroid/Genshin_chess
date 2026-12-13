shader_type canvas_item;
// 贝特佳勒湖的金血遮罩（地图.md：「湖泊的水域部分，被一层浓度随机且具有动态流动效果的金色遮罩覆盖」）。
//
// 2026-12-13 用户口径修正：
//   · **半透明**（之前整片不透明，把湖糊死了）；
//   · 湖边几格**保持原样**，越往湖心越浓 → 用一张「离岸距离」贴图做向心渐变，
//     逐格 alpha = density × ramp(离岸深度)。
//
// 流动感仍然全在 GPU（TIME），CPU 一次都不重绘。
render_mode blend_mix;

// R 通道 = 0..1 的浓度（0 = 湖边保持原样，1 = 湖心最浓）
uniform sampler2D depth_tex : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(90.0, 60.0);
uniform float cell_px = 32.0;

uniform vec4 deep_color : source_color = vec4(0.62, 0.45, 0.10, 1.0);
uniform vec4 bright_color : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform float density : hint_range(0.0, 0.85) = 0.45;
uniform float flow_speed : hint_range(0.0, 1.0) = 0.08;
uniform float pattern_scale : hint_range(0.002, 0.08) = 0.014;

void fragment() {
	// 局部坐标 → 0..1 的地图 UV（overlay 节点挂在 MapRoot 原点上）
	vec2 map_uv = VERTEX / (map_size * cell_px);
	float depth = clamp(texture(depth_tex, map_uv).r, 0.0, 1.0);

	vec2 uv = FRAGCOORD.xy * pattern_scale;
	float t = TIME * flow_speed * 10.0;

	// 两层错相波：一层慢的重斜向流，一层快的细纹 —— 合起来像水面被搅动
	float slow = sin(uv.x * 1.7 + uv.y * 0.9 + t * 1.6) * 0.5 + 0.5;
	float fast = sin(uv.x * 4.3 - uv.y * 3.1 - t * 3.7) * 0.5 + 0.5;
	float ripple = sin((uv.x + uv.y) * 6.0 + t * 5.3) * 0.5 + 0.5;

	// 浓度随机：用慢波当"金血厚薄"，再叠一点细纹，避免整片金色
	float thickness = clamp(slow * 0.62 + fast * 0.26 + ripple * 0.12, 0.0, 1.0);
	vec4 col = mix(deep_color, bright_color, thickness);

	// 呼吸 + 向心渐变：湖边 depth≈0 → alpha≈0（保持原样），湖心最浓
	float breathe = 0.85 + 0.15 * sin(t * 0.7);
	col.a = density * depth * breathe;
	COLOR = col;
}
