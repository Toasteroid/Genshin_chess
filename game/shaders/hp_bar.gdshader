shader_type canvas_item;
// 单位血条（用户 2026-12-05 第二轮口径）：
//   排版回到上一版（贴图自身比例、薄边框、外置护甲在右侧）；
//   条纹：整条只有 3 个条纹（A-B-A），色差很小，非常缓慢地滚动；
//   边框：银色填充 + 外沿一圈更深的银灰「隔离线」，两者渐变过渡（不流动）。
// 掩码 = HPBar*.png 的 alpha（贴图是白色板）。

uniform sampler2D mask_tex : filter_linear;
uniform vec2 bar_px = vec2(44.0, 4.0);     // 显示尺寸（世界单位）
uniform float frame_px = 1.2;              // 边框厚度（世界单位）
uniform float hp_frac = 1.0;
uniform float shield_frac = 0.0;
uniform float team = 0.0;
uniform float flow = 0.0;                  // 滚动相位（HpBarView 缓慢推进）

// 明暗差很小的两个阵营色（A / B）
const vec3 OWN_A = vec3(0.62, 0.78, 0.62);
const vec3 OWN_B = vec3(0.55, 0.71, 0.56);
const vec3 FOE_A = vec3(0.80, 0.60, 0.59);
const vec3 FOE_B = vec3(0.72, 0.53, 0.53);
// 护盾：白 / 浅灰
const vec3 SHIELD_A = vec3(0.93, 0.94, 0.95);
const vec3 SHIELD_B = vec3(0.84, 0.86, 0.88);
// 已损失：近黑灰（双方一致）
const vec3 LOST = vec3(0.20, 0.20, 0.21);
// 边框：银色 + 外沿更深的银灰
const vec3 FRAME_SILVER = vec3(0.78, 0.79, 0.81);
const vec3 FRAME_EDGE = vec3(0.50, 0.51, 0.54);

// 一个 A-B-A 周期（正弦），t 在 0..1 之间循环时只有一次明暗
float ab(float t) {
    return 0.5 - 0.5 * cos(t * 6.28318530718);
}

void fragment() {
    if (texture(mask_tex, UV).a < 0.04) {
        discard;
    }
    float h = max(bar_px.y, 0.001);
    float w = max(bar_px.x, 0.001);
    vec2 inset = vec2(frame_px / w, frame_px / h);
    vec2 p = (UV - inset) / max(vec2(1.0) - 2.0 * inset, vec2(0.0001));
    bool inner = p.x >= 0.0 && p.x <= 1.0 && p.y >= 0.0 && p.y <= 1.0;

    vec3 color;
    if (inner) {
        float hp_end = clamp(hp_frac, 0.0, 1.0);
        float shield_end = clamp(hp_frac + shield_frac, 0.0, 1.0);
        if (p.x <= hp_end) {
            // 血量：A-B-A，缓慢向右滚动
            float t = p.x + flow;
            color = mix(team > 0.5 ? FOE_B : OWN_B, team > 0.5 ? FOE_A : OWN_A, ab(t));
        } else if (p.x <= shield_end) {
            // 护盾：白-浅灰-白，同样缓慢滚动
            float t = (p.x - hp_end) + flow;
            color = mix(SHIELD_B, SHIELD_A, ab(t));
        } else {
            color = LOST;
        }
        // 与边框之间一条很细的暗缝（否则薄条上框和内容糊在一起）
        vec2 d = min(p, vec2(1.0) - p);
        float edge = min(d.x * w, d.y * h);
        color = mix(color, vec3(0.16, 0.16, 0.17), 1.0 - smoothstep(0.0, 0.55, edge));
    } else {
        // 边框：银色填充；靠近外沿渐变到更深的银灰，形成「隔离线」
        vec2 d = min(UV, vec2(1.0) - UV);
        float edge = min(d.x * w, d.y * h);       // 到轮廓外沿的世界距离
        float k = 1.0 - smoothstep(0.0, max(frame_px * 0.75, 0.35), edge);
        color = mix(FRAME_SILVER, FRAME_EDGE, k);
    }

    COLOR = vec4(color, 1.0);
}
