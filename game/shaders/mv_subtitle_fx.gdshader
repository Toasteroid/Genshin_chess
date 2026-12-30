shader_type canvas_item;
// MV 台词字幕条特效（只作用于烘焙好的字幕条贴图）：
//   入场：一道白热金线从左向右扫过，线后文字显形，未揭示区域带轻微扭曲；
//   退场：火焰从右向左沿噪声阈值把整条字幕「烧尽」，燃烧前沿有橙红火光与白热芯。
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;
uniform vec3 line_color : source_color = vec3(1.0, 0.93, 0.72);
uniform vec3 burn_edge : source_color = vec3(1.0, 0.42, 0.08);
uniform vec3 burn_core : source_color = vec3(1.0, 0.92, 0.62);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	float p = clamp(reveal, 0.0, 1.0);
	// 入场：线从左扫到右，线左侧 = 已显形
	float line_noise = fbm(vec2(UV.y * 14.0, time_sec * 5.0));
	float line_x = mix(-0.06, 1.06, p);
	// 扭曲：未揭示区到中线之间带短促的横向抖动，线过后逐渐平复
	float wob = sin(UV.x * 52.0 + time_sec * 11.0) * 0.012 * (1.0 - p) * smoothstep(0.0, 0.12, 1.0 - p);
	vec2 uv = vec2(UV.x, clamp(UV.y + wob, 0.0, 1.0));
	vec4 col = texture(TEXTURE, uv);
	float reveal_mask = 1.0 - smoothstep(line_x - 0.018 - line_noise * 0.006, line_x + 0.018, UV.x);
	// 火焰燃尽：噪声 + 右侧优先的阈值场；burn 0→1 从右往左烧
	float n = fbm(UV * vec2(7.0, 22.0) + vec2(3.1, 11.7));
	float d = (1.0 - UV.x) * 0.62 + n * 0.38;
	float thr = burn * 1.16 - 0.04;
	float keep = smoothstep(thr - 0.02, thr + 0.02, d);
	float edge = exp(-pow((d - thr) / 0.055, 2.0)) * step(0.002, burn) * (1.0 - step(0.998, burn));
	// 已烧尽区域还残留一点暗红余烬边缘
	float ember = smoothstep(thr, thr - 0.16, d) * (1.0 - keep) * step(0.002, burn) * 0.35;
	vec3 rgb = col.rgb;
	rgb = mix(rgb, burn_edge, clamp(edge * 0.85 + ember * 0.5, 0.0, 1.0));
	rgb += burn_core.rgb * edge * 0.65;
	float alpha = col.a * reveal_mask * keep;
	// 入场笔线：细亮线 + 较宽柔光，只在揭示进行中出现
	float in_line = (exp(-pow((UV.x - line_x) / 0.0055, 2.0)) + 0.32 * exp(-pow((UV.x - line_x) / 0.026, 2.0)));
	in_line *= (1.0 - smoothstep(0.86, 1.0, p)) * step(0.002, p) * step(p, 0.998);
	// 亮线略微受噪声调制，像干笔刷出的墨迹/火光
	in_line *= 0.72 + 0.5 * line_noise;
	rgb = mix(rgb, line_color, clamp(in_line * 0.9, 0.0, 1.0));
	alpha = max(alpha, clamp(in_line, 0.0, 1.0) * 0.95);
	COLOR = vec4(rgb, alpha);
}
