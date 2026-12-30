shader_type canvas_item;
render_mode unshaded;

// 开场段背景：深红与血锈色、苏联红色革命配色风格；放射光芒 + 锈迹翻涌 + 火星 + 颗粒 + 暗角。
uniform float clock = 0.0;

float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(13.7, 5.1); a *= 0.5; }
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - vec2(0.5, 0.56);
	float r = length(c);
	float ang = atan(c.y, c.x);
	float rays = 0.5 + 0.5 * sin(ang * 26.0 + clock * 0.35 + sin(r * 11.0 - clock * 0.8) * 0.6);
	float halo = 1.0 - smoothstep(0.0, 0.9, r);
	float rust = fbm(vec2(uv.x * 4.0 + clock * 0.05, uv.y * 4.0 - clock * 0.04));
	float rust2 = fbm(uv * 11.0 + vec2(3.1, 7.7));
	vec3 deep = vec3(0.17, 0.018, 0.022);
	vec3 mid = vec3(0.50, 0.05, 0.05);
	vec3 rustc = vec3(0.44, 0.17, 0.06);
	vec3 col = mix(deep, mid, clamp(halo * 0.85 + rays * 0.20 * halo, 0.0, 1.0));
	col = mix(col, rustc, smoothstep(0.45, 0.85, rust * 0.6 + rust2 * 0.5) * 0.45);
	// 左右两侧暗竖条（幕布/阴影柱）
	float pillars = smoothstep(0.12, 0.0, uv.x) + smoothstep(0.88, 1.0, uv.x);
	col *= 1.0 - pillars * 0.55;
	// 火星 / 尘粒飘动
	vec2 grid = vec2(uv.x * 90.0, uv.y * 60.0 + clock * 6.0);
	vec2 gi = floor(grid); vec2 gf = fract(grid);
	float sp = hash21(gi);
	vec2 gp = vec2(hash21(gi + 1.7), hash21(gi + 3.1));
	float d = length(gf - gp - vec2(0.0, -fract(clock * 0.15 + sp) * 0.5));
	float ember = step(0.82, sp) * smoothstep(0.10, 0.0, d);
	col += vec3(1.0, 0.55, 0.2) * ember * 0.9;
	// 胶片颗粒 + 暗角
	float grain = (hash21(uv * vec2(1920.0, 1080.0) + floor(clock * 30.0)) - 0.5) * 0.05;
	col += grain;
	col *= 1.0 - smoothstep(0.35, 0.88, r) * 0.78;
	COLOR = vec4(col, 1.0);
}
