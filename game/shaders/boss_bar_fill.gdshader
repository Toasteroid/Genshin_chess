shader_type canvas_item;
// 薇斯纳 Alter 专属 BOSS 血条「内芯填充 + 蒙版遮罩」（2026-12-30）。
// 目的：填充（HP 金 / 护盾银灰 / 已损失暗底）只能出现在外框贴图的透明内芯窗口里，
// 绝不超过血条边缘 / 不盖住外框边框与曲线；外框本体由 BossBarFrameView 在其上再画一遍。
// 蒙版来源 = window_mask_tex（双尖内芯窗口形状遮罩，从外框生成图绿幕内芯提取）：
// 只在窗口内显示填充；窗口外（包括两端尖角外的透明背景/边框）一律 discard，放大后也绝不溢出；
// 外框本体由 BossBarFrameView 在其上再画一遍，边框/蝴蝶/缠绕曲线永远露出。
uniform sampler2D window_mask_tex : filter_linear;
uniform vec4 bar_uv = vec4(0.125, 0.39, 0.753, 0.103);
uniform vec2 bar_px = vec2(678.0, 18.0);
uniform float hp_frac = 1.0;
uniform float shield_frac = 0.0;
uniform vec3 hp_top = vec3(0.98, 0.88, 0.55);
uniform vec3 hp_bottom = vec3(0.76, 0.57, 0.18);
uniform vec3 shield_top = vec3(0.94, 0.95, 0.96);
uniform vec3 shield_bottom = vec3(0.62, 0.65, 0.69);
uniform vec3 lost_top = vec3(0.043, 0.039, 0.031);
uniform vec3 lost_bottom = vec3(0.020, 0.020, 0.020);

void fragment() {
	vec2 uv = UV;
	if (uv.x < bar_uv.x || uv.x > bar_uv.x + bar_uv.z || uv.y < bar_uv.y || uv.y > bar_uv.y + bar_uv.w) {
		discard;
	}
	// 蒙版：只在双尖内芯窗口形状里显示填充（窗口外一律 discard，包括笔直矩形角落）
	float window_mask = texture(window_mask_tex, uv).a;
	if (window_mask <= 0.01) {
		discard;
	}
	float tx = clamp((uv.x - bar_uv.x) / bar_uv.z, 0.0, 1.0);
	float ty = clamp((uv.y - bar_uv.y) / bar_uv.w, 0.0, 1.0);
	float hp_end = clamp(hp_frac, 0.0, 1.0);
	float shield_end = clamp(hp_frac + shield_frac, 0.0, 1.0);
	vec3 col = mix(lost_top, lost_bottom, ty);
	if (tx <= hp_end) {
		col = mix(hp_top, hp_bottom, ty);
		col = mix(col, vec3(1.0), smoothstep(0.32, 0.0, ty) * 0.18);
		col = mix(col, vec3(0.0), smoothstep(0.80, 1.0, ty) * 0.22);
		float front = (hp_end - tx) * bar_px.x;
		col = mix(vec3(1.0, 0.97, 0.86), col, smoothstep(0.0, 1.5, front + 0.001));
	} else if (tx <= shield_end) {
		col = mix(shield_top, shield_bottom, ty);
		col = mix(col, vec3(1.0), smoothstep(0.32, 0.0, ty) * 0.25);
		col = mix(col, vec3(0.0), smoothstep(0.80, 1.0, ty) * 0.16);
		float front2 = (shield_end - tx) * bar_px.x;
		col = mix(vec3(0.96, 0.98, 1.0), col, smoothstep(0.0, 1.5, front2 + 0.001));
	}
	COLOR = vec4(col, window_mask);
}
