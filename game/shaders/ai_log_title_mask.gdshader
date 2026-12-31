shader_type canvas_item;
// 2026-12-31 Vesna's Operation Room 标题：用黑金渐变底图填充字体蒙版区域。
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 mask_uv_scale = vec2(1.0, 1.0);
uniform vec2 mask_uv_offset = vec2(0.0, 0.0);
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 base = texture(TEXTURE, UV * mask_uv_scale + mask_uv_offset);
	vec4 mask = texture(mask_tex, UV);
	COLOR = vec4(base.rgb * tint.rgb, base.a * mask.a * tint.a);
}
