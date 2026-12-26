shader_type canvas_item;
// 局内战斗部件「长方形花边包线 + Apple 式凸起模糊」背景层着色器（2026-12-27，BattleGlass 模块）。
// 配合 game/tools/ui_glass_export.py 导出的包线整图 + *_glassmask.png（R=覆盖率 / G=SDF / B=补全带）使用。
// 设计：背景层只负责「花边内部」的真背景模糊 + SDF 驱动的边缘折射（凸起镜片感）+ 内沿镜面高光；
//       花边/冰晶本体由调用方在上一层清晰绘制（border_overlay=1 时也可由本 shader 叠加，供自绘组件使用）。
// 文字/图标/子控件不受影响（本材质只挂在背景 Control 上，子节点不继承材质）。
//
// 注意（Godot 4.7 实测）：
//   - canvas_item shader 没有 SCREEN_PIXEL_SIZE 内建量，视口像素尺寸由 uniform 传入；
//   - 读屏需要调用方在绘制顺序上先放 BackBufferCopy（BattleGlass.attach 已自动插入）。

uniform sampler2D border_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

uniform float sdf_range_px = 32.0;
uniform vec2 mask_texel_size = vec2(0.001, 0.001);
uniform vec2 screen_pixel_size = vec2(0.00052083, 0.00092593);
uniform float border_overlay = 0.0; // 0=花边由上层 StyleBox 画（Panel 组件）；1=本 shader 叠加花边（自绘组件）
// 2026-12-27 动态大面板：rect_mode=1 时用解析圆角矩形 SDF（像素单位，随控件尺寸实时更新），
// 供响应式/九宫格面板（INFO 卡片、台词框）复用同一套玻璃/模糊/镜片效果，不依赖固定尺寸 mask 贴图。
uniform float rect_mode = 0.0;
uniform vec2 rect_size_px = vec2(100.0, 100.0);
uniform float rect_inset_px = 10.0;
uniform float rect_radius_px = 18.0; // 0=花边由上层 StyleBox 画（Panel 组件）；1=本 shader 叠加花边（自绘组件）

uniform vec4 tint_color : source_color = vec4(0.90, 0.88, 0.84, 1.0);
uniform float tint_strength = 0.26;
uniform float glass_floor = 0.26; // 雾面提亮底：保证深色墨字可读（Apple regular 思路）
uniform float dimming = 0.06;
uniform float blur_px = 10.0;
uniform float lens_px = 12.0;
uniform float bevel_px = 24.0;
uniform float rim_width_px = 4.0;
uniform float spec_strength = 0.60;
uniform float inner_glow = 0.05;
uniform float opacity = 1.0;

float decode_sdf(vec4 m) {
	return (m.g * 2.0 - 1.0) * sdf_range_px;
}

float sdf_at(vec2 uv) {
	if (rect_mode > 0.5) {
		vec2 half = max(vec2(1.0), rect_size_px * 0.5 - vec2(rect_inset_px));
		float r = min(rect_radius_px, min(half.x, half.y));
		vec2 p = (uv - vec2(0.5)) * rect_size_px;
		vec2 q = abs(p) - (half - vec2(r));
		float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
		return -sd;
	}
	return decode_sdf(texture(mask_tex, uv));
}

vec3 blur_screen(vec2 uv) {
	vec2 px = screen_pixel_size * blur_px;
	vec3 c = texture(screen_tex, uv).rgb * 0.20;
	c += texture(screen_tex, uv + vec2(px.x, 0.0)).rgb * 0.12;
	c += texture(screen_tex, uv - vec2(px.x, 0.0)).rgb * 0.12;
	c += texture(screen_tex, uv + vec2(0.0, px.y)).rgb * 0.12;
	c += texture(screen_tex, uv - vec2(0.0, px.y)).rgb * 0.12;
	c += texture(screen_tex, uv + px * vec2(0.7, 0.7)).rgb * 0.05;
	c += texture(screen_tex, uv + px * vec2(-0.7, 0.7)).rgb * 0.05;
	c += texture(screen_tex, uv + px * vec2(0.7, -0.7)).rgb * 0.05;
	c += texture(screen_tex, uv + px * vec2(-0.7, -0.7)).rgb * 0.05;
	c += texture(screen_tex, uv + px * vec2(1.5, 0.0)).rgb * 0.03;
	c += texture(screen_tex, uv - px * vec2(1.5, 0.0)).rgb * 0.03;
	c += texture(screen_tex, uv + vec2(0.0, 1.5 * px.y)).rgb * 0.03;
	c += texture(screen_tex, uv - vec2(0.0, 1.5 * px.y)).rgb * 0.03;
	return c;
}

void fragment() {
	float sdf = sdf_at(UV);
	float inside = smoothstep(-0.75, 0.75, sdf) * opacity;
	if (inside <= 0.002 && border_overlay < 0.5) {
		discard;
	}
	float sdf_r = sdf_at(UV + vec2(mask_texel_size.x, 0.0));
	float sdf_l = sdf_at(UV - vec2(mask_texel_size.x, 0.0));
	float sdf_d = sdf_at(UV + vec2(0.0, mask_texel_size.y));
	float sdf_u = sdf_at(UV - vec2(0.0, mask_texel_size.y));
	vec2 grad = vec2(sdf_r - sdf_l, sdf_d - sdf_u) * 0.5;
	vec2 n_in = normalize(grad + vec2(1e-5));
	float depth = clamp(sdf, 0.0, bevel_px);
	float bevel_t = depth / bevel_px;
	float bend = pow(1.0 - bevel_t, 2.0);
	// 凸起镜片：靠近花边内沿时把背景采样向外掰弯（折射/放大感）
	vec2 lens_off = -n_in * lens_px * bend;
	vec2 suv = SCREEN_UV + lens_off * screen_pixel_size;
	vec3 sharp = texture(screen_tex, suv).rgb;
	vec3 blurred = blur_screen(suv);
	vec3 chroma;
	chroma.r = texture(screen_tex, suv - n_in * lens_px * bend * 0.05 * screen_pixel_size).r;
	chroma.g = sharp.g;
	chroma.b = texture(screen_tex, suv + n_in * lens_px * bend * 0.05 * screen_pixel_size).b;
	vec3 bg = mix(blurred, chroma, 0.30 * bend);
	vec3 col = mix(bg, tint_color.rgb, tint_strength);
	col = mix(col, tint_color.rgb, glass_floor);
	col *= (1.0 - dimming);
	// 内沿镜面高光：SDF 等值线 + 左上光方向
	float rim = exp(-pow((sdf - rim_width_px * 0.9) / rim_width_px, 2.0));
	float dir = clamp(dot(n_in, normalize(vec2(0.55, 0.84))), 0.0, 1.0);
	col += vec3(1.0, 0.985, 0.95) * rim * (0.25 + 0.75 * dir) * spec_strength;
	col += tint_color.rgb * inner_glow * (1.0 - bevel_t);
	if (border_overlay >= 0.5) {
		vec4 border = texture(border_tex, UV);
		float ba = border.a;
		float ga = inside;
		float out_a = ba + ga * (1.0 - ba);
		if (out_a <= 0.002) {
			discard;
		}
		vec3 out_rgb = (border.rgb * ba + col * ga * (1.0 - ba)) / out_a;
		COLOR = vec4(out_rgb, out_a);
	} else {
		COLOR = vec4(col, inside);
	}
}
