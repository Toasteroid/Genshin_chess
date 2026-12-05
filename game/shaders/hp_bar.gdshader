shader_type canvas_item;
// 单位血条（第三轮：加质感）。
// 六段口径不变：边框 / 已损失 / 剩余血量 / 护盾 / 外置护甲 / 数字。
// 质感手段（都在 shader 里，无贴图依赖）：
//   ① 投影（HpBarView 另画一层暗板）② 边框金属感：上亮下暗 + 静态斜向高光 + 细噪声
//   ③ 外沿暗线 + 内沿亮线（浮雕感）④ 内区顶部内阴影/底部亮线（凹陷感）
//   ⑤ 填充纵向明暗 + 顶部玻璃高光 + 粗噪声 ⑥ 血量前沿一道亮边 + 已损失的接缝阴影

uniform sampler2D mask_tex : filter_linear;
uniform vec2 bar_px = vec2(44.0, 8.0);
uniform float frame_px = 1.8;
uniform float hp_frac = 1.0;
uniform float shield_frac = 0.0;
uniform float team = 0.0;
uniform float flow = 0.0;
// 调色板（HUD 的量表用）：use_palette=1 时用 palA/palB 代替阵营色
uniform vec3 palA = vec3(0.50, 0.66, 0.50);
uniform vec3 palB = vec3(0.43, 0.58, 0.44);
uniform float use_palette = 0.0;
// 分段（弹匣用）：segments < 2 表示连续条；否则按段填充 seg_filled 段
uniform float segments = 1.0;
uniform float seg_filled = 0.0;
uniform float seg_gap_px = 1.6;

// 低对比阵营色
const vec3 OWN_A = vec3(0.50, 0.66, 0.50);
const vec3 OWN_B = vec3(0.43, 0.58, 0.44);
const vec3 FOE_A = vec3(0.80, 0.60, 0.59);
const vec3 FOE_B = vec3(0.72, 0.53, 0.53);
// 护盾银灰
const vec3 SHIELD_A = vec3(0.78, 0.80, 0.84);
const vec3 SHIELD_B = vec3(0.65, 0.67, 0.72);
const vec3 LOST = vec3(0.17, 0.17, 0.18);
// 边框：银色 + 外沿更深银灰
const vec3 FRAME_SILVER = vec3(0.79, 0.80, 0.82);
const vec3 FRAME_EDGE = vec3(0.44, 0.45, 0.48);

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

// A-B-A 单周期（低对比）
float ab(float t) {
    return 0.5 - 0.5 * cos(t * 6.28318530718);
}

// 在半径 r（世界单位）的一圈上采样轮廓 alpha 的平均值：
// 越靠近轮廓外沿，这个值越小 —— 用它近似「离轮廓边界的距离」，
// 这样边框会沿着**贴图轮廓**（包括两端的尖角）保持恒定厚度，
// 而不是像矩形内缩那样在尖角处被内容物吞掉。
float ring_alpha(vec2 uv, float r) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.7853981634;
        s += texture(mask_tex, uv + vec2(cos(a), sin(a)) * (r / bar_px)).a;
    }
    return s / 8.0;
}

void fragment() {
    if (texture(mask_tex, UV).a < 0.04) {
        discard;
    }
    float w = max(bar_px.x, 0.001);
    float h = max(bar_px.y, 0.001);
    vec2 inset = vec2(frame_px / w, frame_px / h);
    vec2 p = (UV - inset) / max(vec2(1.0) - 2.0 * inset, vec2(0.0001));
    // 内区 = 轮廓**向内腐蚀** frame_px 之后的区域（不是矩形内缩）：
    // 两端尖角处也只有边框，内容物不会再吞掉银色。
    float near_edge = ring_alpha(UV, 0.9);
    float inner_probe = ring_alpha(UV, frame_px * 1.15);
    bool inner = inner_probe > 0.55 && p.x >= 0.0 && p.x <= 1.0
        && p.y >= 0.0 && p.y <= 1.0;

    // 细噪声（按世界像素取整，避免流动时闪）
    vec2 wp = floor(UV * bar_px * 3.0);
    float fine = (hash21(wp) - 0.5) * 0.035;
    float grain = (hash21(floor(UV * bar_px)) - 0.5) * 0.07;

    vec3 color;
    if (inner) {
        float hp_end = clamp(hp_frac, 0.0, 1.0);
        float shield_end = clamp(hp_frac + shield_frac, 0.0, 1.0);
        vec3 col_a = use_palette > 0.5 ? palA : (team > 0.5 ? FOE_A : OWN_A);
        vec3 col_b = use_palette > 0.5 ? palB : (team > 0.5 ? FOE_B : OWN_B);
        bool segmented = segments >= 2.0;
        float seg_index = 0.0;
        bool in_gap = false;
        if (segmented) {
            float segf = p.x * segments;
            seg_index = floor(segf);
            float gapf = seg_gap_px / max(w / segments, 0.001);
            float fract_in = fract(segf);
            in_gap = fract_in < gapf * 0.5 || fract_in > 1.0 - gapf * 0.5;
        }
        if (segmented && (in_gap || seg_index >= seg_filled)) {
            // 弹匣里未装的格子 / 段间缝隙：近黑空槽
            color = LOST;
            color *= mix(1.04, 0.92, UV.y);
            color += grain * 0.5;
        } else if (p.x <= hp_end) {
            float t = p.x + flow;
            color = mix(col_b, col_a, ab(t));
            // 填充纵向明暗 + 顶部玻璃高光
            color *= mix(1.10, 0.86, UV.y);
            color = mix(color, vec3(1.0), smoothstep(0.46, 0.30, UV.y) * 0.10);
            // 前沿亮边（血量与已损失的交界）
            float front = (hp_end - p.x) * w;
            color = mix(vec3(0.92, 0.93, 0.94), color, smoothstep(0.0, 0.45, front + 0.001));
            color += fine;
        } else if (p.x <= shield_end) {
            float t = (p.x - hp_end) + flow;
            color = mix(SHIELD_B, SHIELD_A, ab(t));
            color *= mix(1.08, 0.88, UV.y);
            float front2 = (shield_end - p.x) * w;
            color = mix(vec3(0.95, 0.96, 0.97), color, smoothstep(0.0, 0.45, front2 + 0.001));
            color += fine;
        } else {
            // 已损失：接缝处压一道阴影，往外恢复
            float t = (p.x - hp_end) * w;
            color = mix(vec3(0.08, 0.08, 0.09), LOST, smoothstep(0.0, 1.2, t));
            color *= mix(1.04, 0.92, UV.y);
            color += grain * 0.5;
        }
        // 内区凹陷感：顶部内阴影 + 底部亮线
        color *= mix(0.70, 1.0, smoothstep(0.0, 0.42, UV.y));
        float lip = smoothstep(1.0 - 1.4 / h, 1.0, UV.y);
        color = mix(color, vec3(0.90, 0.91, 0.92), lip * 0.10);
    } else {
        // 边框：金属感（上亮下暗 + 静态斜向高光 + 细噪声）+ 外沿暗线
        float metal = mix(1.16, 0.80, UV.y);
        vec3 silver = FRAME_SILVER * metal;
        float diag = abs(fract((UV.x + UV.y) * 1.35) - 0.5) * 2.0;
        silver += vec3(1.0) * smoothstep(0.55, 1.0, diag) * 0.06;
        silver += fine;
        // 外沿暗线：跟着轮廓走（near_edge 越小 = 越靠外）
        float k = 1.0 - smoothstep(0.0, 0.85, near_edge);
        color = mix(silver, FRAME_EDGE, k);
        // 内沿亮线：靠近内区边界的一圈提亮，形成浮雕
        float rim = smoothstep(0.42, 0.55, inner_probe) * (1.0 - smoothstep(0.55, 0.78, inner_probe));
        color = mix(color, vec3(0.97, 0.98, 1.0), rim * 0.20);
    }

    COLOR = vec4(color, 1.0);
}
