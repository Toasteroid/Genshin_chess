# 第一次军事演习·下 · MV 镜头与转场方法调研（影视专业方法 → 固化为本片方案）

> 建立：2026-12-27。触发：用户指出开场剪影「不是一窝蜂涌上来」也不是平面放大，而是「从远处一个黑点逐渐放大，然后走向镜头」；过场过于粗制滥造。用户要求先联网调研影视镜头由远及近的实现与专业转场方法，固化为文档，再回来做。
> 本文件是 **方法调研 + 本 MV 的落地规格**；实现见 `game/tools/vol4_mv/`（工具目录，不进内容指纹）。

## 一、由远及近：影视里怎么做（调研结论）

### 1. 三种「靠近」在摄影上是不同的事

| 手段 | 物理 | 画面规律 | 参考 |
|---|---|---|---|
| 推镜 / 推轨（push-in / dolly in） | 摄影机向前移动 | 透视改变：近处物体变大快、远处背景变化慢；视差出现 | StudioBinder《The Push-in Shot in Film — Ultimate Guide》 |
| 变焦（zoom in） | 焦距变化、机位不动 | 全画面等比放大，透视不变（无压缩/扩张）；显得平 | 同上；与 dolly 对比 |
| 被摄体走向镜头（主体运动） | 机位不动，人朝镜头走来 | 人体透视：先是一点 → 逐渐变大 → 遮挡画面；背景几乎不动 | 本片采用（剪影走向镜头，镜头保持固定） |
| 滑动变焦（dolly zoom / Vertigo 效果） | 机位后退 + 变焦前推同速 | 主体大小不变、背景相对拉伸压缩，制造眩晕/失衡 | [Wikipedia: Dolly zoom](https://en.wikipedia.org/wiki/Dolly_zoom) |

**结论**：本片开场是「机位固定、剪影从远处走向镜头」。不要用平面 scale 线性放大模拟，而应按透视投影建模（见 §3）。

### 2. 透视与距离：近大远小的数学

- 透视投影（小孔成像/针孔模型）下，同一物体在画面中的视大小与到相机的**距离成反比**；与焦距成正比。参考 [Wikipedia: Perspective (graphical)](https://en.wikipedia.org/wiki/Perspective_(graphical))、[Wikipedia: 3D projection](https://en.wikipedia.org/wiki/3D_projection)。
- 因此当人物以近似匀速走近时，画面尺寸按 `1/d(t)` 增长——**天然是「先慢后快」的加速曲线**，不需要额外做夸张的缓动；这正是「逐渐放大」的真实感来源。
- 人物投影点沿「消失点 → 画面下方/外侧」的透视直线移动（地面平面）；脚底 y 从地平线向下滑，x 向两侧散开（或向中心汇聚，取决于站位与镜头朝向）。
- 越远：尺寸小、对比低、边缘被大气软化；越近：尺寸大、对比高、遮挡画面。

### 3. 大气透视（aerial / atmospheric perspective）

[Wikipedia: Aerial perspective](https://en.wikipedia.org/wiki/Aerial_perspective)：物体越远，与背景的**对比度越低、细节越少、饱和度越低、颜色越偏向背景色**（日出日落时偏红）。  
对本片（深红/血锈背景 + 黑剪影）的落地：**远处剪影 = 低对比的暗红黑小点（与背景血色融合、略透明）→ 走近逐渐变为纯黑、轮廓清晰**；不要一开始就是纯黑大图。

### 4. 剪影（silhouette）与逆光

[Wikipedia: Silhouette](https://en.wikipedia.org/wiki/Silhouette)：单一颜色、内部无细节的实心轮廓，靠背后的亮背景衬托。影视中剪影靠**逆光/背光 + 雾/尘/烟**——亮背景越均匀，轮廓越干净；烟尘让远处轮廓变软、近处轮廓变硬。本片：背景保持均匀深红放射光 + 火星尘粒；**近处纯黑、远处暗红朦胧**。

### 5. 纵深线索（depth cues）清单（本片采纳）

1. 透视尺度（1/d）与地平线/消失点（必做）；
2. 大气透视（远：低对比暗红；近：纯黑）；
3. 遮挡与层次：近者盖住远者，z 序按距离排序（必做）；
4. 透视路径：脚底从地平线沿地面透视走向镜头下沿；x 由消失点向站位散开（必做）；
5. 背景动势：火星/尘粒缓慢飘动 + 背景放射光微动（已有 opening_bg）；
6. 节奏呼吸：每人独立时间轴、左右交替、相互重叠，单个登场 ≈ 1s（淡入+站定），走位 4s（用户确认）。

### 6. 「逐个登场、分列左右、每人独立时间轴」的编排原则

- 左右交替（第 1 个左、第 2 个右…），每个剪影有自己的 `s_i = i × 0.70s` 起点与 5.0s 生命周期（淡入 0.45s → 站定 0.55s → 走向镜头 4.0s）；同一时刻多个剪影处于不同阶段（有的刚从远处黑点显形，有的正在放大逼近）——这是「连绵不断」的节奏，而不是先集合再齐步走。
- 每侧 8 条「车道」（近处站位 x 不同），避免前一个挡住后一个；走位最后 0.9s 淡出，防止巨大黑块糊屏。
- 32 个剪影：左列 16 = 妖精村 / A5 特勤队（8 NPC：alyosha、anisya、jeremia、maxim、prasatige、semion、visage、yevgeniya；主要角色：vodyanitsa-support、vesna-strike、odette、sandrone-strike；风妖精：windfae_priest、windfae_engineer、windfae_spearman、windfae_guerrilla）；右列 16 = 愚人众敌军（7thguard_captain、7thguard_arsonist、blizzard_artillery、commander、commissar、ghost、guerrilla、holyfool、houndtrainer、ironcurtain、landcruiser_mini、line_infantry、meteorology、mutant、psychics、towerguard）。素材为透明立绘做黑色剪影（用户批准；原图保留）。

## 二、转场：影视专业方法（调研结论）

### 1. 常见转场谱系

[Wikipedia: Film transition](https://en.wikipedia.org/wiki/Film_transition)：最常见是**硬切**；其它转场（溶解、L-cut、淡入淡出（多为黑）、匹配剪辑、划像/擦除等）用于传达语气/情绪、暗示时间流逝或划分段落。

综合 [StudioBinder: Types of Editing Transitions in Film](https://www.studiobinder.com/blog/types-of-editing-transitions-in-film/)、[Adobe: 转场类型](https://helpx.adobe.com/premiere/desktop/add-video-effects/types-of-effects/transitions.html) 与开源动效库 [灵剪 · 视频转场动效库 v1.1（42 转场）](https://github.com/dososo/blcaptain-lingjian-video/blob/5c2c77b319117de6f15211349ebbe462d3b40384/capabilities/transition-library/TRANSITION_LIBRARY.md) 的四象限：

| 象限 | 定位 | 能量 | 例 |
|---|---|---|---|
| A 隐形接续 | 叙事连续、看不出剪 | 0–1 | 硬切、匹配剪辑、动作匹配、J/L Cut、插入切 |
| B 动势甩带 | 用运动方向把两镜连起来 | 2–5 | 甩镜、推、拉、急推、滑移、旋切、变焦冲模糊 |
| C 时间冲击 | 闪/停制造顿挫 | 3–5 | 闪白、闪黑、定格、跳切、频闪、数字故障、RGB 错位 |
| D 材质装饰 | 墨/光/网点等风格化 | 1–3 | 水墨擦除、遮罩擦除、溶解、漏光、像素化、烧胶片、撕纸、虹膜开合 |

### 2. 三条铁律（灵剪库，来自大量成片经验）

1. **稀缺**：强转场（能量 ≥4）全片 **≤2–3 个**，只压能量曲线拐点；其余用隐形接续。均匀撒花哨转场 = 「AI 味」头号来源。
2. **motivated（有动机）**：每个转场必有动机——运动方向、情绪断点或母题承接；不为炫技而切。
3. **母题**：相邻镜有共同视觉元素时优先匹配剪辑。

**反廉价护栏**（同库）：
- 无缓动匀速滑动 = PPT 幻灯感；推/滑必须有长尾缓动（power2/3 级）。
- 快节奏滥用溶解/淡入淡出 = 拖沓廉价；溶解留给抒情慢段。
- 材质转场套现成预设 = 一眼模板；必须与母题/风格绑定、稀缺点用。
- 闪白/闪黑：任一秒 ≤3 次（无障碍硬线），纯白/纯黑帧 ≤5 帧；闪太久晃眼。
- 甩镜 12–16 帧、急推 8–10 帧、溶解 8–16 帧（同库给的时间尺度，30fps 下 12 帧 = 0.4s、16 帧 ≈ 0.53s）；本片 1.6s 的材质转场属于「可看清材质的叙事段转场」，不是瞬时闪切。

### 3. 本片 6 处转场（全部按母题 + 动机设计，素材经 game_material image 管线生成）

| 边界 | 母题/动机 | 类型 | 时长 | Godot 实现（`compose.gdshader` + `tex/*.png`） |
|---|---|---|---|---|
| 16.652 开场→分镜1 | 舞台「幕间」：演出开始 | **帘幕**：两半幕布合拢盖住 → 向上拉起露出新镜 | 1.8s（合拢0.9 + 拉起0.9） | 生成素材 `curtain.png`（整幅闭合红帷幕）按左右两半滑入（源 UV 映射 + 布料波动 + 边缘受光变暗）；拉起阶段幕布整幅上移 1.08 屏高、底缘卷曲阴影、B 在帘幕下方带软阴影并渐亮 |
| 32.518 分镜1→分镜2 | 战火燃起 | **火焰燃烧**：真实火焰素材自下而上吞没 | 1.6s | 生成素材 `fire.png` 平铺+镜像滚动；燃烧阈值 = uv.y + (1-火亮度)+fbm 噪声；前缘叠加真实火焰与火舌发光，未燃区受火光暖化 |
| 52.514 分镜2→分镜3 | 神圣审判 / 神圣感 | **金光→白**：中心圣光放射扩张 → 过曝纯白 → 白场落入新镜 | 1.6s | 生成素材 `light.png` 中心缩放 + 径向光；p<0.5 叠光渐白，p≈0.5 纯白峰值，p>0.5 白场按 smoothstep 落入 B 并留残余光 |
| 68.537 分镜3→分镜4 | 精神/数据世界→战场 | **红黑数据故障**：RGB 分离 + 行撕裂 + 生成故障纹理叠加 + 分块揭示 | 1.6s | 生成素材 `glitch.png` 整屏叠加 + 行错位闪烁；A/B RGB 三通道错位；噪声分块由 A 揭示 B；红黑暗角呼吸 + 少量白色闪线；`amt=sin(πp)` 保证两端干净 |
| 84.549 分镜4→分镜5 | 战火再燃（呼应前一处） | **火焰燃烧**（同 kind 2，换方向/时间相位） | 1.6s | 同上 |
| 104.252 分镜5→结尾 | 幕落、收束 | **缓慢黑屏**：A 渐黑（缓出），黑场停留后片名逐行出现 | 1.8s（全在边界前） | kind 5：`smoothstep(0,0.62,p)` 黑 + 尾部极迟交 B；结尾段黑场留白 1.1s 后第一屏字幕才淡入 |

**结尾两屏字幕（用户 2026-12-27 口径）**：
- 第一屏：`Welcome to`（in 1.1–7.3s）/ `Snezhnaya`（in 1.45–7.3s，大字）→ 约 7.3s 淡出（0.7s）；
- 黑场留白约 0.8s；
- 第二屏：`Lunar-Flare Studios`（in 8.8–16.9s）/ `Presents`（in 9.15–16.9s）→ 约 16.9s 淡出（0.7s）→ 黑场收尾（结尾段共 18.0s，总片长 122.252s）。
- 字体与质感（用户 2026-12-27 定稿）：不用花体；改用 **Bebas Neue**（粗体窄无衬线，漫威电影字幕感；四选一预览 `MV结尾字体预览.png`，候选 Cinzel Black / Bebas Neue / Oswald SemiBold / Marcellus）＋ **白金色纹路大理石质感**（`game_material` image job `imy5gj66l8cf482` 的 img-01；字体文件 `game/assets/fonts/BebasNeue-Regular.ttf`，OFL 许可存 `BebasNeue-OFL.txt`）。两屏按 1920×1080 透明底烘焙为 `game/tools/vol4_mv/tex/card1.png` / `card2.png`（脚本 `bake_ending_cards.py`：Bebas Neue 大写 + 大理石纹路填充 + 内缘高光 + 暖金外发光 + 深棕投影 + 细金分隔线），`mv_ending.gd` 只画黑底 + 两张卡按 alpha 淡入淡出（卡1 in 1.1–7.3 / 卡2 in 8.8–16.9，FADE_IN 0.9 / FADE_OUT 0.7）；黑底与卡都在同一 `_draw()` 内（避免子节点盖住父 `_draw`）。

- 缓动：所有转场进度均加缓入缓出（`p_eased = p*p*(3-2p)`；帘幕合拢/拉起使用缓动分段）；避免「匀速 = PPT」。
- 颜色/透明度统一在 shader 末尾 clamp 到 [0,1]；所有素材是 `game_material` image 管线整图生成（用户选定路线；MiniMax 视频额度上限后不依赖视频模型）：
  - 帘幕 job `imy5foglk3fca5d` 选 img-00（img-01 保留）；火焰 job `imy5fogm2903116` 选 img-00；圣光 job `imy5fogmkde94fd` 选 img-00；故障 job `imy5fogn03b824f` 选 img-00。
  - 均为 auto 审核、2 候选、选 1 留 1（素材存于 `game/tools/vol4_mv/tex/`，不进内容指纹）。

## 三、本片开场的实现规格（按 §一 落地；用户 2026-12-27 最终口径：4 条轨道 / 48 人 / 后半段加速到 130%）

- **4 条轨道（左 / 中左 / 中右 / 右）**，x = 320 / 740 / 1180 / 1600 像素；人物沿各自轨道直线走向镜头（x 固定为轨道列，脚底从地平线滑向画面下沿）——不是左右两列，也不是平面散点。
- **48 个剪影 = 每条轨道 12 个**（用户口径：没有那么多素材可重复使用敌人素材）。轨道 0（左）12 人 = 8 NPC + vodyanitsa-support / vesna-strike / odette / sandrone-strike；轨道 1（中左）12 人 = 8 windfae_* + 复用 4 个（windfae_priest、windfae_spearman、npc_alyosha、npc_jeremia）；轨道 2（中右）12 人 = 愚人众 12 个；轨道 3（右）12 人 = 其余愚人众 + 复用（line_infantry、guerrilla、ghost、arsonist、captain、commander）。
- 每条轨道是一支行军队列：同一轨道每 `TRACK_PERIOD = 1.0`（音乐时间）启动下一位，4 条轨道同一轮内按 左→中左→中右→右 依次启动、间隔 `TRACK_STAGGER = 0.25`（音乐时间）→ 单个剪影生命周期 5.0s，因此每条轨道同时约 5 人在不同大小上前后相继（远处黑点 → 放大 → 近处淡出），12 轮共 48 人；最后一位约在帘幕开始合拢（15.75s）时开始淡出。
- 相机模型：固定机位；相机到剪影的「距离」`d`：
  - 远景 `D_FAR = 20`（身高 = `H_NEAR / d` ≈ 58px → 画面里就是一个远处的小黑点）；
  - 近景 `D_NEAR = 1.15`（身高 ≈ 1000px，脚底到画面下沿附近，末段淡出）；
  - `H_NEAR = 1150` 像素（d=1 时的身高）。
- 位置：地平线 / 消失点 y=470；近度 `p_n = (1/d − 1/D_FAR) / (1/D_NEAR − 1/D_FAR)`；屏幕 x = 轨道列（+ 同轨相邻轮次 ±18px 小抖动）；脚底 y = lerp(470, 1180, p_n) + 步态起伏；身高 = `H_NEAR / d`。
- 阶段（均按**音乐时间**计）：
  1. **淡入 0.45s**：在轨道尽头的地平线处由透明淡入（约 58px 高的暗红小点）。
  2. **站定 0.55s**：仍在远处小点（轻微呼吸 ±0.8% 身高）。
  3. **走向镜头 4.0s**：`d(u) = D_FAR · (D_NEAR/D_FAR)^(u^1.15)`（u=0.5→≈208px、u=0.8→≈525px、u=1→≈1000px）；颜色由暗红雾化 → 纯黑（大气透视）；最后 15%（u>0.85）淡出；z 序按距离（近者在上）。
- **后半段加速（渲染紧张感，用户口径 130%）**：`M(t) = t`（t ≤ 8.326s）；`M(t) = T/2 + τ + 0.5·(0.30/(T/2))·τ²`（τ = t − T/2；终点速度 = 1.30×）。所有登场间隔与淡入/站定/走位/淡出时长都按 M(t) 计 → 后半段放大速度与撞向镜头消失速度从 100% 线性升到 130%，新剪影的登场间隔也同步缩短到约 77%。
- 背景：`opening_bg.gdshader`（深红/血锈、放射光、锈迹、火星、颗粒、暗角）保持；火星/尘粒是前景纵深线索。

### 屏闪修复（2026-12-27 用户报障：最后一个分镜与结尾报幕出现屏闪）

- **结尾报幕屏闪**：`kind 5 缓慢黑屏` 旧实现在 p>0.8 后把 `B` 混入画面，但此转场的 B 视口是空的 —— Godot 空 SubViewport 的默认清屏色是灰色（≈0.3），于是黑屏结束后漏出约 0.24s（7 帧）由黑渐灰再突然变黑的「灰屏闪」。修复：① `kind 5` 只做 `A → 黑`（`col = mix(a, 0, smoothstep(0,0.65,p))`），不再采样 B；② 两个 SubViewport 底部各加一个纯黑 `ColorRect`（`BlackBase`），彻底杜绝空视口默认灰漏出。抽帧亮度：102.4s 起单调降至近 0，104.2s 之后保持黑（残差 <3% 为编码黑电平）。
- **最后一个分镜屏闪**：进入分镜 5 的 `kind 2 火焰` 转场旧实现阈值主要随 `uv.y`（整条横向火线同时横扫全屏），在约 4–6 帧内把整幅画面刷成高亮火焰（平均亮度 85→113，+33），观感像「屏闪」。修复：阈值改为斜向 + 噪声的不规则前缘（`uv.x*0.45 + uv.y*0.55 + (1-火亮度)*0.18 + fbm*0.30`），任一时刻只有部分画面在燃烧；火焰叠加带宽收窄、混合上限降到 0.68、加光增益减半。修复后抽帧：平均亮度仅 85.8→峰 92.6（+6.8）平滑过渡，随后 101.8 稳定。
- 顺手：`kind 4 故障` 的随机白色闪线概率/强度减半（消除了 67.7s 处单帧亮度尖峰）。

## 四、可验证指标（每次改 MV 后目视/抽帧检查）

- 开场抽帧（每秒 1 帧）：t≈0.5s 应只有 1 个很小的远处黑影（≈60px）；t≈2s 左右各有 1-2 个（既有小点也有开始放大的）；t≈6s 画面左右两侧各有若干处于不同大小的剪影；t≈10s 后近景大剪影渐出；无「一窝蜂全体挤在画面」。
- 转场抽帧：帘幕中点应是生成幕布整幅（红绒 + 金穗）；拉起后半段露出分镜1 且底缘有阴影；火焰前缘有真实火舌与发光；金光中点前为暖金光、p≈0.5 为近纯白；故障段有红黑故障纹理叠加（非纯程序噪声）；结尾黑场后 1.1s 第一行标题才出现。
- 分段抽帧亮度/内容检查（见 §六 记录）与最终录制的完整出片。

## 五、参考链接

- [Wikipedia: Film transition](https://en.wikipedia.org/wiki/Film_transition)
- [Wikipedia: Dolly zoom](https://en.wikipedia.org/wiki/Dolly_zoom)
- [Wikipedia: Perspective (graphical)](https://en.wikipedia.org/wiki/Perspective_(graphical))
- [Wikipedia: Aerial perspective](https://en.wikipedia.org/wiki/Aerial_perspective)
- [Wikipedia: Silhouette](https://en.wikipedia.org/wiki/Silhouette)
- [StudioBinder: Types of Editing Transitions in Film — The Ultimate Guide](https://www.studiobinder.com/blog/types-of-editing-transitions-in-film/)
- [StudioBinder: The Push-in Shot in Film — Ultimate Guide](https://www.studiobinder.com/camera-shots/camera-movements/push-in-shot/)
- [Adobe Help: 转场类型（Premiere 桌面版）](https://helpx.adobe.com/premiere/desktop/add-video-effects/types-of-effects/transitions.html)
- [灵剪 · 视频转场动效库 v1.1（42 转场）TRANSITION_LIBRARY.md](https://github.com/dososo/blcaptain-lingjian-video/blob/5c2c77b319117de6f15211349ebbe462d3b40384/capabilities/transition-library/TRANSITION_LIBRARY.md)

## 六、本轮落地/验证记录

- 2026-12-27 复核：用户确认透视版本「这一版已经不错」；随后口径两次收敛——先「2 列变 4 条轨道」，再最终定为 **4 条轨道 × 12 人 = 48 个剪影、后半段整体加速至 130%**（素材不足复用敌人剪影）。抽帧验证：MV预览_开场四轨48人_抽帧.jpg / 第12.5秒.jpg；最终完整录制抽帧见 CHANGELOG。
- **成片编码（2026-12-27）**：本机两个 ffmpeg（Format Factory N-110064 与 PianoTrans 4.3.1）的 Windows x64 libtheora 编码器存在已知 asm 缺陷（fftrac #8040 / BtbN PR #513「Disable asm for libtheora on win64」）——编码出的 Theora 码流在解码时报 `error in unpack_block_qpis`，不可用；改用 **BtbN FFmpeg-Builds n8.1 latest win64-gpl**（含该修复）从 `mv_record.avi` 转码：`1280×720@30, libtheora -q:v 3 -g 96`（video-only，无音轨）→ `game/assets/video/vol4_mv.ogv` 32.75MB，ffmpeg 全片解码 exit=0 无报错；另出 720p H.264 预览 `vol4_mv_preview.mp4`（39.16MB，含 BGM `metal_and_steel.ogg` 由 0 秒起 + 末 4.7s 淡出，仅供观看；游戏内仍由剧本 bgm 动作单源播放音乐）。Godot 4.7.2 的 Movie Maker 自身也支持直接写 `.ogv`（Theora+Vorbis），但质量参数 `editor/movie_writer/video_quality` 默认 0.75 时码率约 58Mbps，故不用于成片。
- 2026-12-27 再修订（用户方案 B，修复硬伤）：分镜 1/4/5 的视频素材只有 10.13s/段而分镜时长 16~20s，旧 MvShot 循环播放同一素材并在每次循环开场叠化回第 0 帧 → 用户看到「重复播放 + 视频结束跳回开头」的硬伤；用户选定**方案 B：5 个分镜统一为「分镜图 + 程序化微动」，不再用视频素材**。实现：`vol4_mv.gd` 全部 5 段改为 image（style 2/0/1/3/4，时长 15.866/19.996/16.023/16.012/19.703s，缓慢推近+平移+呼吸+粒子/光影），`image_fx.gdshader` 新增风格 2（暖尘/余晖火光）、3（火星/硝烟/战火）、4（雪/冷光微闪）；删除 `mv_shot.gd`、`mv_clips.json`、帧序列与中间视频；MiniMax 分镜产物仅留在 job 记录中，不入片。

- 2026-12-27：按本文件重做开场（透视 d=20→0.72、消失点/地平线、大气透视暗红→纯黑、16 人交替独立时间轴）与 6 处转场（生成素材 curtain/fire/light/glitch + 缓动 + 软阴影）。首轮完整录制发现并修复：MvShot 贴图 modulate.rgb 误设 0.01 导致分镜 1/4/5 全黑；结尾段黑底 ColorRect 子节点盖住父 _draw。修复后分段调试录制的抽帧见 CHANGELOG。
