shader_type canvas_item;
render_mode unshaded;

// vol4 MV 合成器：A(当前段) / B(下一段) 两个 SubViewport 纹理 + 自写转场。
// 转场素材来自 game_material image 管线（用户 2026-12-27 选定）：舞台红帷幕（整幅）、火焰、圣光、红黑故障。
// kind: 0 交叉淡入 | 1 帘幕合拢→拉起 | 2 火焰燃烧 | 3 金光→白 | 4 红黑数据故障 | 5 缓慢黑屏
uniform sampler2D tex_a : filter_linear, repeat_disable;
uniform sampler2D tex_b : filter_linear, repeat_disable;
uniform sampler2D tex_curtain : filter_linear, repeat_disable;
uniform sampler2D tex_fire : filter_linear, repeat_disable;
uniform sampler2D tex_light : filter_linear, repeat_disable;
uniform sampler2D tex_glitch : filter_linear, repeat_disable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int kind = 0;
uniform float clock = 0.0;

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = p * 2.02 + vec2(17.3, 9.1); a *= 0.5; }
	return v;
}

vec3 curtain_sample(vec2 uv) {
	// 布料随气流轻微起伏（水平方向 UV 微扰）
	vec2 cuv = uv;
	cuv.x += 0.0035 * sin(uv.y * 9.0 + clock * 3.0);
	return texture(tex_curtain, clamp(cuv, vec2(0.001), vec2(0.999))).rgb;
}

vec3 transition_curtain(vec2 uv, vec3 a, vec3 b, float p) {
	if (p < 0.5) {
		// 前半：左右两半幕布从两侧合拢，把 A 遮住
		float c = p * 2.0;
		float half_w = c * 0.5;
		if (uv.x <= half_w) {
			// 左半幅：源图 x∈[0,0.5]；幕布右缘位于屏幕 x=half_w
			vec2 cuv = vec2(uv.x + 0.5 - half_w, uv.y);
			vec3 cur = curtain_sample(cuv);
			// 靠近幕布拉合边缘的布料变暗（受光/褶皱）
			cur *= 1.0 - smoothstep(0.44, 0.5, cuv.x) * 0.28;
			// 顶部边缘轻微阴影
			return cur;
		}
		if (uv.x >= 1.0 - half_w) {
			vec2 cuv = vec2(uv.x - 0.5 + half_w, uv.y);
			vec3 cur = curtain_sample(cuv);
			cur *= 1.0 - smoothstep(0.56, 0.5, cuv.x) * 0.28;
			return cur;
		}
		// 幕布未覆盖处：A 在幕布边缘投下柔和阴影
		float d = min(uv.x - half_w, (1.0 - half_w) - uv.x);
		float shadow = smoothstep(0.12, 0.0, d) * smoothstep(0.0, 0.04, c);
		return a * (1.0 - shadow * 0.65);
	}
	// 后半：拉起舞台帘幕，幕布整体向上滑出，露出 B
	float lift = (p - 0.5) * 2.0;
	vec2 cuv = vec2(uv.x, uv.y + lift * 1.08);
	if (cuv.y <= 1.0) {
		vec3 cur = curtain_sample(cuv);
		// 幕布底缘受拉提起：底边轻微卷曲变暗 & 金穗阴影
		cur *= 1.0 - smoothstep(0.94, 1.0, cuv.y) * 0.22;
		return cur;
	}
	// 幕布下方：B 受帘幕投影（靠近底缘更暗），并随幕布上升逐步亮起
	float d = cuv.y - 1.0;
	float shadow = smoothstep(0.16, 0.0, d);
	float fade_in = smoothstep(0.0, 0.35, lift);
	return b * (1.0 - shadow * 0.55) * mix(0.55, 1.0, fade_in);
}

vec3 transition_fire(vec2 uv, vec3 a, vec3 b, float p) {
	// 真实火焰素材：x 方向平铺、y 方向镜像滚动（火舌向上窜）
	vec2 fuv = vec2(uv.x * 1.35 + clock * 0.035, uv.y * 1.1 - clock * 0.16);
	fuv = abs(fract(fuv) * 2.0 - 1.0);
	vec3 fire_col = texture(tex_fire, fuv).rgb;
	float fire_lum = max(fire_col.r, max(fire_col.g, fire_col.b));
	float n = fbm(vec2(uv.x * 2.2 + 0.37, uv.y * 2.0 - clock * 0.12));
	// 斜向+不规则燃烧前缘：任一时刻只有部分屏幕在燃烧（避免整屏同时爆亮 = 屏闪）
	float threshold = uv.x * 0.45 + uv.y * 0.55 + (1.0 - fire_lum) * 0.18 + n * 0.30;
	float diff = (p * 1.95 - 0.30) - threshold;
	float burned = smoothstep(0.0, 0.06, diff);
	vec3 col = mix(a, b, burned);
	// 燃烧前缘：沿前缘叠加真实火焰（窄带、低亮度，不盖满整屏）
	float edge = smoothstep(0.10, 0.0, abs(diff));
	float tongue = smoothstep(-0.18, 0.0, diff) * (1.0 - smoothstep(0.0, 0.05, diff));
	col = mix(col, fire_col, clamp(tongue * 0.52 + edge * 0.26, 0.0, 0.68));
	col += fire_col * (edge * 0.26 + tongue * 0.20);
	// 未燃区被火光照暖
	col = mix(col * vec3(1.03, 0.95, 0.88), col, burned);
	return col;
}

vec3 transition_gold_white(vec2 uv, vec3 a, vec3 b, float p) {
	// 真实圣光素材：以中心为基准缩放 + 轻微移动
	float zoom = 1.0 + 0.30 * sin(p * 3.14159265);
	vec2 luv = (uv - vec2(0.5, 0.52)) * zoom + vec2(0.5, 0.52);
	luv.y += 0.04 * (p - 0.5);
	vec3 light_col = texture(tex_light, clamp(luv, vec2(0.001), vec2(0.999))).rgb;
	if (p < 0.5) {
		float k = smoothstep(0.0, 0.5, p);
		vec3 base = mix(a, vec3(1.0, 0.96, 0.84), k * k);
		vec3 col = base + light_col * (k * 1.25 + k * k * 0.75);
		// 临近中点汇入纯白
		col = mix(col, vec3(1.0, 0.985, 0.93), smoothstep(0.32, 0.5, p) * 0.88);
		return col;
	}
	float k = smoothstep(0.5, 1.0, p);
	float ks = k * k * (3.0 - 2.0 * k);
	vec3 base = mix(vec3(1.0, 0.975, 0.9), b, ks);
	vec3 residual = light_col * (1.0 - ks) * (1.0 - ks) * 0.9;
	return base + residual;
}

vec3 transition_glitch(vec2 uv, vec3 a, vec3 b, float p) {
	float amt = sin(clamp(p, 0.0, 1.0) * 3.14159);
	float tt = floor(clock * 24.0);
	float row = floor(uv.y * 26.0);
	float h = hash11(row * 7.3 + tt * 1.7);
	float shift = (h - 0.5) * 0.24 * amt;
	vec2 uva = vec2(uv.x + shift, uv.y);
	float sp = 0.014 * amt;
	vec3 ca = vec3(texture(tex_a, vec2(uva.x + sp, uva.y)).r, texture(tex_a, uva).g, texture(tex_a, vec2(uva.x - sp, uva.y)).b);
	vec3 cb = vec3(texture(tex_b, vec2(uva.x + sp, uva.y)).r, texture(tex_b, uva).g, texture(tex_b, vec2(uva.x - sp, uva.y)).b);
	// 分块揭示 B
	float m = step(hash21(vec2(floor(uv.y * 30.0), floor(clock * 12.0) * 0.37)), p * 1.15 - 0.05);
	m *= step(0.04, p);
	vec3 col = mix(ca, cb, m);
	// 真实红黑故障素材：整屏叠加 + 行错位 + 闪烁
	vec2 guv = vec2(uv.x, uv.y * 1.18 + hash11(tt) * 0.06);
	guv.x += (hash11(row * 3.1 + tt) - 0.5) * 0.05 * amt;
	guv.y = clamp(guv.y, 0.002, 0.998);
	vec3 gcol = texture(tex_glitch, clamp(guv, vec2(0.001), vec2(0.999))).rgb;
	float flicker = 0.55 + 0.45 * sin(clock * 43.0);
	col = mix(col, max(col, gcol * 1.55), clamp(amt * flicker * 0.9, 0.0, 0.95));
	col += gcol * 0.22 * amt;
	// 行撕裂：随机几条整行横向错位
	float tear = step(0.90, hash11(floor(uv.y * 15.0) * 5.7 + tt * 0.9)) * amt;
	col = mix(col, col, 1.0);
	col *= 0.85 + 0.15 * sin(uv.y * 1100.0);
	// 红色暗角呼吸
	col = mix(col, vec3(0.45, 0.02, 0.02), amt * 0.16 * (1.0 - smoothstep(0.2, 0.8, length(uv - vec2(0.5)))));
	// 少量白色闪线
	float flash = step(0.992, hash11(row * 11.3 + tt * 2.1)) * amt;
	col += vec3(0.9, 0.85, 0.85) * flash * 0.22;
	return col;
}

void fragment() {
	vec2 uv = UV;
	vec3 a = texture(tex_a, uv).rgb;
	vec3 b = texture(tex_b, uv).rgb;
	float p = clamp(progress, 0.0, 1.0);
	// 缓入缓出（灵剪反廉价护栏：匀速 = PPT 幻灯感）
	float q = p * p * (3.0 - 2.0 * p);
	vec3 col = a;
	if (kind == 0) {
		col = mix(a, b, smoothstep(0.0, 1.0, p));
	} else if (kind == 1) {
		col = transition_curtain(uv, a, b, q);
	} else if (kind == 2) {
		col = transition_fire(uv, a, b, q);
	} else if (kind == 3) {
		col = transition_gold_white(uv, a, b, q);
	} else if (kind == 4) {
		col = transition_glitch(uv, a, b, p);
	} else if (kind == 5) {
		// 缓慢黑屏：只把 A 渐黑（不混入 B —— B 此时为空，会漏出视口默认灰色 = 屏闪）
		float k = smoothstep(0.0, 0.65, p);
		col = mix(a, vec3(0.0), k);
	}
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
