shader_type canvas_item;
// 单位血条（2026-12-27 第 18 批·晨雪玻璃轻量化改版）。
// 六段口径不变：边框 / 已损失 / 剩余血量 / 护盾 / 外置护甲 / 数字。
// 质感改为晨雪玻璃语言（不依赖额外贴图）：
//   ① 投影（HpBarView 另画一层暗板）② 边框：霜白细框（上亮下稍暗 + 极轻斜光 + 深蓝灰外沿细线）
//   ③ 内沿提亮细线（玻璃霜边）④ 内区轻凹陷（顶部轻阴影/底部霜白唇线）
//   ⑤ 填充柔和纵向明暗 + 顶部玻璃高光 + 细噪声 ⑥ 血量前沿霜白亮边 + 已损失深蓝墨接缝
//   ⑦ 护盾改冰银蓝；空槽/损失区改深蓝墨玻璃（替代旧近黑）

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

// 低对比阵营色（晨雪霜绿 / 霜绯）
const vec3 OWN_A = vec3(0.56, 0.73, 0.62);
const vec3 OWN_B = vec3(0.46, 0.63, 0.53);
const vec3 FOE_A = vec3(0.83, 0.65, 0.65);
const vec3 FOE_B = vec3(0.72, 0.54, 0.55);
// 护盾冰银蓝
const vec3 SHIELD_A = vec3(0.86, 0.92, 0.98);
const vec3 SHIELD_B = vec3(0.72, 0.81, 0.90);
// 已损失 / 空槽：深蓝墨玻璃
const vec3 LOST = vec3(0.075, 0.115, 0.155);
// 边框：霜白 + 深蓝灰外沿
const vec3 FRAME_FROST = vec3(0.93, 0.97, 1.0);
const vec3 FRAME_EDGE = vec3(0.20, 0.32, 0.44);

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

// A-B-A 单周期（低对比）
float ab(float t) {
    return 0.5 - 0.5 * cos(t * 6.28318530718);
}

// 在半径 r（世界单位）的一圈上采样轮廓 alpha 的平均值：
// 越靠近轮廓外沿，这个值越小 —— 用它近似「离轮廓边界的距离」，
// 这样边框会沿着**贴图轮廓**（包括两端的尖角）保持恒定厚度。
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
    // 内区 = 轮廓**向内腐蚀** frame_px 之后的区域（不是矩形内缩）
    float near_edge = ring_alpha(UV, 0.9);
    float inner_probe = ring_alpha(UV, frame_px * 1.15);
    bool inner = inner_probe > 0.55 && p.x >= 0.0 && p.x <= 1.0
        && p.y >= 0.0 && p.y <= 1.0;

    // 细噪声（按世界像素取整，避免流动时闪）
    vec2 wp = floor(UV * bar_px * 3.0);
    float fine = (hash21(wp) - 0.5) * 0.025;
    float grain = (hash21(floor(UV * bar_px)) - 0.5) * 0.05;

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
            // 弹匣里未装的格子 / 段间缝隙：深蓝墨空槽
            color = LOST;
            color *= mix(1.05, 0.94, UV.y);
            color += grain * 0.35;
        } else if (p.x <= hp_end) {
            float t = p.x + flow;
            color = mix(col_b, col_a, ab(t));
            // 填充柔和纵向明暗 + 顶部玻璃高光
            color *= mix(1.06, 0.90, UV.y);
            color = mix(color, vec3(0.96, 0.98, 1.0), smoothstep(0.46, 0.30, UV.y) * 0.13);
            // 前沿霜白亮边（血量与已损失的交界）
            float front = (hp_end - p.x) * w;
            color = mix(vec3(0.95, 0.97, 1.0), color, smoothstep(0.0, 0.40, front + 0.001));
            color += fine * 0.8;
        } else if (p.x <= shield_end) {
            float t = (p.x - hp_end) + flow;
            color = mix(SHIELD_B, SHIELD_A, ab(t));
            color *= mix(1.05, 0.90, UV.y);
            float front2 = (shield_end - p.x) * w;
            color = mix(vec3(0.96, 0.98, 1.0), color, smoothstep(0.0, 0.40, front2 + 0.001));
            color += fine * 0.8;
        } else {
            // 已损失：深蓝墨玻璃 + 接缝处压一道阴影，往外恢复
            float t = (p.x - hp_end) * w;
            color = mix(vec3(0.035, 0.06, 0.09), LOST, smoothstep(0.0, 1.0, t));
            color *= mix(1.04, 0.94, UV.y);
            color += grain * 0.35;
        }
        // 内区轻凹陷：顶部轻阴影 + 底部霜白唇线
        color *= mix(0.84, 1.0, smoothstep(0.0, 0.45, UV.y));
        float lip = smoothstep(1.0 - 1.4 / h, 1.0, UV.y);
        color = mix(color, vec3(0.96, 0.98, 1.0), lip * 0.12);
    } else {
        // 边框：晨雪霜白细框（上亮下稍暗 + 极轻斜光 + 深蓝灰外沿细线）
        float glass = mix(1.06, 0.88, UV.y);
        vec3 frost = FRAME_FROST * glass;
        float diag = abs(fract((UV.x + UV.y) * 1.35) - 0.5) * 2.0;
        frost += vec3(0.82, 0.93, 1.0) * smoothstep(0.55, 1.0, diag) * 0.025;
        frost += fine * 0.6;
        // 外沿暗线：跟着轮廓走（near_edge 越小 = 越靠外）
        float k = 1.0 - smoothstep(0.0, 0.85, near_edge);
        color = mix(frost, FRAME_EDGE, k);
        // 内沿亮线：靠近内区边界的一圈提亮（玻璃霜边）
        float rim = smoothstep(0.42, 0.55, inner_probe) * (1.0 - smoothstep(0.55, 0.78, inner_probe));
        color = mix(color, vec3(0.98, 0.99, 1.0), rim * 0.35);
    }

    COLOR = vec4(color, 1.0);
}
