shader_type canvas_item;
render_mode unshaded;

// vol4 MV 分镜程序化微动叠加层（用户选定方案：5 个分镜统一用分镜图 + 微动，不用视频素材）
// style: 0 贝特佳勒湖（雪+余烬+金光）| 1 生之庭（花瓣+光尘+光晕）| 2 妖精村集会（暖尘+余晖火光）
//        3 第七近卫军冲锋（火星+硝烟+战火）| 4 红毯加冕（雪+冷光微闪）
uniform int style = 0;
uniform float clock = 0.0;
uniform float progress = 0.0;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

// 单层粒子：返回 (alpha, 随机种子)
vec2 layer(vec2 uv, float gx, float gy, float speed, float seed, float size) {
	vec2 g = vec2(uv.x * gx, uv.y * gy + clock * speed);
	vec2 gi = floor(g);
	vec2 gf = fract(g);
	float sp = hash21(gi + seed);
	vec2 gp = vec2(hash21(gi + seed + 1.7), hash21(gi + seed + 3.1));
	float drift;
	if (style == 0) { drift = 0.06 * sin(clock * 0.8 + sp * 6.28); }
	else if (style == 1) { drift = 0.10 * sin(clock * 0.6 + sp * 6.28); }
	else if (style == 2) { drift = 0.09 * sin(clock * 0.5 + sp * 5.1); }
	else if (style == 3) { drift = 0.12 * sin(clock * 1.6 + sp * 7.3); }
	else { drift = 0.07 * sin(clock * 0.7 + sp * 6.28); }
	vec2 d = gf - gp - vec2(drift, 0.0);
	float dist = length(d);
	float dot_shape = smoothstep(size, size * 0.25, dist);
	return vec2(step(0.55, sp) * dot_shape * (0.35 + 0.65 * sp), sp);
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - vec2(0.5, 0.55);
	float r = length(c * vec2(1.0, 0.9));
	vec3 light = vec3(0.0);
	float part = 0.0;
	if (style == 0) {
		// 雪：大颗粒慢落 + 小颗粒快落
		vec2 s1 = layer(uv, 34.0, 20.0, 1.6, 1.3, 0.10);
		vec2 s2 = layer(uv, 70.0, 42.0, 3.0, 4.7, 0.14);
		vec2 s3 = layer(uv, 120.0, 70.0, 4.6, 9.1, 0.20);
		float snow = clamp((s1.x + s2.x * 0.8 + s3.x * 0.5) * 0.9, 0.0, 1.0);
		light += vec3(0.86, 0.92, 1.0) * snow * 0.85;
		part += snow * 0.8;
		// 余烬：向上飘（负速度）
		vec2 e1 = layer(uv, 46.0, 30.0, -2.2, 12.4, 0.12);
		float ember = e1.x * (0.5 + 0.5 * sin(clock * 6.0 + e1.y * 40.0));
		light += vec3(1.0, 0.5, 0.16) * ember * 1.3;
		part += ember;
		// 金色湖面光晕呼吸
		float lake = smoothstep(0.30, 0.85, uv.y) * (1.0 - smoothstep(0.45, 1.0, abs(uv.x - 0.5)));
		float pulse = 0.5 + 0.5 * sin(clock * 0.6) * 0.6 + 0.2;
		light += vec3(1.0, 0.72, 0.30) * lake * 0.28 * pulse;
		part += lake * 0.10 * pulse;
	} else if (style == 1) {
		// 花瓣 + 光尘 + 光晕呼吸
		vec2 p1 = layer(uv, 36.0, 22.0, 1.2, 2.7, 0.11);
		vec2 p2 = layer(uv, 64.0, 38.0, 2.0, 6.1, 0.17);
		float petals = clamp(p1.x * 0.9 + p2.x * 0.6, 0.0, 1.0);
		light += mix(vec3(1.0, 0.72, 0.82), vec3(1.0, 0.9, 0.92), p2.y) * petals * 0.9;
		part += petals * 0.75;
		vec2 d1 = layer(uv, 90.0, 56.0, 0.7, 15.2, 0.22);
		float dust = d1.x * (0.5 + 0.5 * sin(clock * 2.2 + d1.y * 30.0));
		light += vec3(1.0, 0.95, 0.75) * dust * 0.9;
		part += dust * 0.7;
		float halo = 1.0 - smoothstep(0.0, 0.85, r);
		float pulse = 0.55 + 0.45 * sin(clock * 0.5);
		light += vec3(1.0, 0.92, 0.70) * halo * 0.16 * pulse;
		part += halo * 0.05 * pulse;
	} else if (style == 2) {
		// 妖精村集会：暖色浮尘缓升 + 夕阳/火把金光呼吸 + 细小火星
		vec2 d1 = layer(uv, 40.0, 24.0, -0.9, 3.1, 0.14);
		vec2 d2 = layer(uv, 78.0, 46.0, -1.5, 7.9, 0.18);
		float dust = clamp(d1.x * 0.85 + d2.x * 0.55, 0.0, 1.0);
		light += vec3(1.0, 0.82, 0.48) * dust * 0.95;
		part += dust * 0.75;
		vec2 e1 = layer(uv, 52.0, 34.0, -3.0, 11.3, 0.10);
		float ember = e1.x * (0.5 + 0.5 * sin(clock * 5.0 + e1.y * 33.0));
		light += vec3(1.0, 0.48, 0.18) * ember * 1.1;
		part += ember * 0.8;
		float sun = 1.0 - smoothstep(0.0, 0.95, length((uv - vec2(0.5, 0.36)) * vec2(0.8, 1.0)));
		float pulse = 0.55 + 0.45 * sin(clock * 0.45);
		light += vec3(1.0, 0.65, 0.32) * sun * 0.20 * pulse;
		part += sun * 0.06 * pulse;
	} else if (style == 3) {
		// 第七近卫军冲锋：火星飞舞 + 底部战火橙光 + 硝烟暗流
		vec2 e1 = layer(uv, 44.0, 28.0, -3.4, 5.3, 0.11);
		vec2 e2 = layer(uv, 86.0, 52.0, -5.0, 9.7, 0.15);
		float ember = clamp(e1.x * 0.9 + e2.x * 0.6, 0.0, 1.0);
		ember *= (0.55 + 0.45 * sin(clock * 7.0 + e1.y * 40.0));
		light += mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.82, 0.45), e2.y) * ember * 1.35;
		part += ember * 0.9;
		float fire = smoothstep(0.45, 1.0, uv.y) * (1.0 - smoothstep(0.2, 0.85, abs(uv.x - 0.5)));
		float pulse = 0.5 + 0.5 * sin(clock * 1.1) * 0.6 + 0.25;
		light += vec3(1.0, 0.45, 0.18) * fire * 0.26 * pulse;
		part += fire * 0.08 * pulse;
		// 硝烟：低频噪声缓慢流动，压暗画面（用暗色 alpha 层）
		float smoke = vnoise(vec2(uv.x * 2.4 + clock * 0.06, uv.y * 1.8 - clock * 0.12));
		float smoke_mask = smoothstep(0.55, 0.9, smoke) * 0.30;
		light *= (1.0 - smoke_mask);
	} else {
		// 红毯加冕：雪 + 冷光微闪 + 冰蓝光晕呼吸
		vec2 s1 = layer(uv, 36.0, 21.0, 1.4, 2.3, 0.10);
		vec2 s2 = layer(uv, 72.0, 44.0, 2.7, 5.9, 0.14);
		vec2 s3 = layer(uv, 118.0, 68.0, 4.2, 8.7, 0.20);
		float snow = clamp((s1.x + s2.x * 0.8 + s3.x * 0.5) * 0.9, 0.0, 1.0);
		light += vec3(0.88, 0.93, 1.0) * snow * 0.9;
		part += snow * 0.82;
		vec2 g1 = layer(uv, 60.0, 36.0, 0.3, 13.1, 0.24);
		float glint = g1.x * pow(0.5 + 0.5 * sin(clock * 2.6 + g1.y * 50.0), 4.0);
		light += vec3(0.85, 0.93, 1.0) * glint * 1.4;
		part += glint * 0.8;
		float halo = 1.0 - smoothstep(0.0, 0.9, r);
		float pulse = 0.5 + 0.5 * sin(clock * 0.4);
		light += vec3(0.72, 0.84, 1.0) * halo * 0.15 * (0.5 + 0.5 * pulse);
		part += halo * 0.04;
	}
	// 暗角（用 alpha 压黑）
	float vig = smoothstep(0.45, 0.95, r) * 0.55;
	float alpha = clamp(part + vig, 0.0, 0.95);
	vec3 col = (alpha > 0.0001) ? (light / max(part + vig, 0.0001)) : vec3(0.0);
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), alpha);
}
