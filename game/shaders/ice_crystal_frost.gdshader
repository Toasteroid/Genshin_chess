shader_type canvas_item;
render_mode blend_add;

// 简易冰晶叠层：叠在 UI_SubBar 上，给菜单条加霜纹与缓慢扫过的高光。
// 只做叠加光效，不改动底图色值。

uniform float intensity : hint_range(0.0, 1.0) = 0.22;
uniform float speed : hint_range(0.0, 1.0) = 0.12;
uniform vec4 tint : source_color = vec4(0.62, 0.88, 1.0, 1.0);

void fragment() {
	vec2 uv = UV;
	// 两组斜向纹路交叉，形成晶体裂纹
	float vein_a = sin((uv.x * 22.0 + uv.y * 7.0) * 3.0 + TIME * speed * 6.283);
	float vein_b = sin((uv.x * 15.0 - uv.y * 11.0) * 2.4 - TIME * speed * 4.1);
	float veins = smoothstep(0.88, 1.0, abs(vein_a * vein_b));
	// 自左向右缓慢掠过的高光
	float sweep_pos = fract(TIME * speed * 0.5);
	float sweep = smoothstep(0.16, 0.0, abs(uv.x - sweep_pos)) * 0.5;
	// 上下边缘略强，强调冰晶包边
	float edge = smoothstep(0.30, 0.0, min(uv.y, 1.0 - uv.y));
	float strength = clamp(veins * 0.8 + sweep + edge * 0.35, 0.0, 1.0) * intensity;
	COLOR = vec4(tint.rgb * strength, strength);
}