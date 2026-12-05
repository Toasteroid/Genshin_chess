shader_type canvas_item;
// 单位血条（用户 2026-12-05 六段口径）：
//   边框（斜向条纹，向右下流动）+ 已损失（近黑灰）+ 剩余血量（纵向条纹，向右流动）
//   + 护盾（白/浅灰/深灰三色条纹，向右流动）+ 外置护甲（在 UnitView 里用 armor.png 画）
// 掩码来自 HPBar*.png 的 alpha（贴图本身是白色板，形状即血条轮廓）。

uniform sampler2D mask_tex : filter_linear;
uniform vec2 bar_px = vec2(60.0, 9.0);   // 显示尺寸（世界单位），决定条纹疏密
uniform float frame_ratio = 0.24;        // 边框厚度（占高度的比例）
uniform float hp_frac = 1.0;             // 剩余血量占内区宽度
uniform float shield_frac = 0.0;         // 护盾占内区宽度
uniform float team = 0.0;                // 0 = 我方，1 = 敌方
uniform float flow = 0.0;                // 流动时间（秒；HpBarView 传负增量 = 向右/右下推进）
uniform float stripe_period = 5.0;       // 条纹周期（世界单位）

// 平滑条纹：返回 0..1 的渐变权重（不是硬边，条纹之间有过渡）
float band(float coord) {
    return 0.5 + 0.5 * sin(coord * 6.28318530718);
}

// 三色条纹权重（白 / 浅灰 / 深灰），用两路错相的平滑波插值
float tri_band(vec2 uv, out float w0, out float w1, out float w2) {
    float a = band(uv.x * 2.0);
    float b = band(uv.x * 2.0 + 0.5);
    w0 = a;
    w1 = b * (1.0 - a);
    w2 = (1.0 - a) * (1.0 - b);
    return 1.0;
}

void fragment() {
    float mask = texture(mask_tex, UV).a;
    if (mask < 0.04) {
        discard;
    }
    float t = frame_ratio;
    vec2 inner = vec2(t, t);
    vec2 inner_size = vec2(1.0 - 2.0 * t, 1.0 - 2.0 * t);
    vec2 p = (UV - inner) / inner_size;          // 内区坐标 0..1
    bool in_inner = p.x >= 0.0 && p.x <= 1.0 && p.y >= 0.0 && p.y <= 1.0;

    // 浅色 / 深色（我方绿、敌方红）
    vec3 light_c = team > 0.5 ? vec3(0.98, 0.52, 0.48) : vec3(0.62, 0.96, 0.64);
    vec3 dark_c  = team > 0.5 ? vec3(0.46, 0.09, 0.09) : vec3(0.10, 0.46, 0.16);
    // 护盾三色
    vec3 shield_white = vec3(0.97, 0.98, 1.0);
    vec3 shield_light = vec3(0.80, 0.83, 0.88);
    vec3 shield_dark  = vec3(0.46, 0.49, 0.55);

    vec3 color;
    if (in_inner) {
        float hp_end = clamp(hp_frac, 0.0, 1.0);
        float shield_end = clamp(hp_frac + shield_frac, 0.0, 1.0);
        if (p.x <= hp_end) {
            // 剩余血量：纵向条纹（沿 x 变化），向右循环流动
            float c = p.x * bar_px.x / stripe_period + flow;
            float k = band(c);
            color = mix(dark_c, light_c, k);
        } else if (p.x <= shield_end) {
            // 护盾：白/浅灰/深灰三色条纹，向右循环流动
            float w0; float w1; float w2;
            tri_band(vec2((p.x - hp_end) * bar_px.x / stripe_period + flow, 0.0), w0, w1, w2);
            color = shield_white * w0 + shield_light * w1 + shield_dark * w2;
        } else {
            // 已损失血量：近黑灰（双方一致），保留一点点纵向渐变免得死板
            color = mix(vec3(0.16, 0.16, 0.17), vec3(0.10, 0.10, 0.11), UV.y);
        }
    } else {
        // 边框：斜向条纹，向右下流动（x 与 y 同向叠加 = 45°）
        float c = (UV.x * bar_px.x + UV.y * bar_px.y) / stripe_period + flow;
        float k = band(c);
        color = mix(dark_c, light_c, k);
    }

    // 内区与边框之间一道暗缝：让「框」和「内容」分得开
    if (in_inner) {
        vec2 d = min(p, vec2(1.0) - p);
        float edge = min(d.x, d.y);
        float seam = 1.0 - smoothstep(0.0, 0.035, edge);
        color = mix(color, vec3(0.05, 0.05, 0.06), seam * 0.85);
    } else {
        // 边框外沿也压一道暗边，避免亮地形上糊在一起
        float outer = smoothstep(0.06, 0.0, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
        color = mix(color, vec3(0.05, 0.05, 0.06), outer * 0.55);
    }
    // 顶部提亮 / 底部压暗：给条一点体积感
    color *= mix(1.12, 0.86, UV.y);
    COLOR = vec4(color, 1.0);
}
