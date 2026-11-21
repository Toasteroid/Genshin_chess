shader_type canvas_item;
render_mode blend_mix;

// 轻量级文字渐变：按字形在本行内的纵向位置，在「淡蓝 → 冰蓝」之间插值。
// 外发光交给 Label 的 outline 渲染，这里只做渐变，避免多次纹理采样糊掉字形边缘。

uniform vec4 color_top : source_color = vec4(0.60, 0.80, 1.0, 1.0);
uniform vec4 color_bottom : source_color = vec4(0.88, 0.96, 1.0, 1.0);
uniform float line_height : hint_range(1.0, 512.0) = 64.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	vec4 glyph = texture(TEXTURE, UV);
	float ratio = clamp(local_y / max(line_height, 1.0), 0.0, 1.0);
	vec3 tint = mix(color_top.rgb, color_bottom.rgb, ratio);
	COLOR = vec4(tint, glyph.a * COLOR.a);
}