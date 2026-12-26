# UI 色块过渡与场景融合：行业方案调研及本项目解决方案（下一轮实施目标）

> 日期：2026-12-27 ｜ 状态：**调研完成，尚未实施**（用户指定：本轮只调研并固化文档，下一轮再动手）
> 触发：用户提供当前战斗页实拍（2730×1536，vol3 特训关）并指出「冰白色 UI 区块与地图颜色过渡不自然，有狗皮膏药之感」。
> 约束：不推翻已写入 DECISIONS.md 的结论；不改战斗逻辑；素材管线遵循 AGENTS §0.3；所有新装饰素材走 game_material 整图生成或明确允许的精确几何件，旧素材保留可回滚。

## 0. 结论先行（TL;DR）

当前问题的本质不是「玻璃不好看」，而是 **大面积、近乎不透明的冷白实底 + 硬边界** 直接压在暖棕色地图上：
- 实测 UI 面板底色亮度约 **0.80–0.92**、可见区不透明度 **0.99–1.00**、色相 **197–231°（冷蓝白）**；地图主体亮度 **0.33**、色相 **29°（暖棕）** → 明度断层 **+0.46~+0.58**、色相偏离约 **170–200°**。
- 底部技能栏 / 左上量表 / 任务面板的底板纹理中心是**不透明高亮白**（所谓「半透明」只存在于设计意图与边缘透明区，内部 alpha≈1.0），且 9-slice 拉满整宽，空白面积放大了「白板贴纸」感。

下一轮建议采用组合方案，而不是单纯把面板再调淡一点：
1. **「晨雪雾化玻璃」三层表面系统**：环境同调底色（自适应/暖中性）+ 可控半透明（中心 alpha 0.55–0.68）+ 真实背景柔化（blur/降饱和，按需）→ 让 UI 像「从场景里长出来的雾面玻璃」而不是「贴上去的白纸」。
2. **软边缘渐隐 / 极简 Scrim 替代硬边大底板**：边缘 10–16px alpha 羽化、底部改用「透明→深蓝墨/暖灰蓝」渐变 scrim + 悬浮小岛按钮组，取消整宽白色实底条。
3. **减面积、分岛布局**：面板只包住真实内容（无弹匣时量表收短、技能栏不再满宽空白），视觉重心还给棋盘。
4. **可读性硬底线**：无论怎么融合，正文对比 ≥ 4.5:1、UI 组件/大字 ≥ 3:1（WCAG 2.2 SC 1.4.11 等），文字所在局部保留暗化/提亮 scrim 或深墨描边。

## 1. 现状取证（量化）

### 1.1 用户实拍区域采样（2730×1536，取色均值）

| 区域 | 平均 RGB | 相对亮度 | 色相 | 饱和度 | 与地图亮度差 | 与地图色相差 |
|---|---|---|---|---|---|---|
| 地图主体（暖棕训练场） | 0.39, 0.32, 0.26 | **0.333** | **29°** | 0.34 | — | — |
| 底部技能栏空白区 | 0.91, 0.92, 0.94 | **0.917** | 231° | 0.03 | **+0.584** | ~202° |
| 左上量表底板空白 | 0.87, 0.91, 0.96 | **0.904** | 212° | 0.09 | **+0.571** | ~183° |
| 波次条卡片空白 | 0.74, 0.81, 0.84 | **0.800** | 197° | 0.12 | **+0.467** | ~168° |
| 任务面板空白 | 0.76, 0.80, 0.84 | **0.791** | 213° | 0.09 | **+0.458** | ~184° |
| 行动轴普通卡片 | 0.55, 0.58, 0.58 | 0.572 | 179° | 0.04 | +0.239 | ~150° |
| 行动轴卡片间背景 | 0.44, 0.46, 0.48 | 0.455 | 215° | 0.07 | +0.122 | — |

### 1.2 关键底板素材实测（RGBA，可见区统计）

| 素材（清单 key） | 尺寸 | 平均 alpha（全图） | 可见区 alpha 均值 | 可见区平均亮度 | 色相 / 饱和度 |
|---|---|---|---|---|---|
| `button.hud_skill_strip`（技能栏底板） | 416×104 | 0.94 | **0.99** | **0.91** | 220° / 0.04 |
| `panel.vitals_plate`（三量表底板，第 17 批） | 1024×320 | 0.93 | **1.00** | **0.91** | 215° / 0.07 |
| `panel.story_objective`（任务面板） | 512×192 | 0.94 | **0.99** | **0.89** | 217° / 0.06 |
| `dialogue.chat_frame`（台词框） | 640×400 | 0.94 | **1.00** | **0.90** | 216° / 0.07 |
| `panel.battle_result`（结算底板） | 1024×576 | 0.75 | **1.00** | **0.90** | 215° / 0.07 |
| `button.hud_cover_toggle`（掩体开关底图） | 512×128 | 0.95 | 0.99 | **0.91** | 218° / 0.04 |

结论：**大多数「晨雪玻璃」生成底板在导出后是一块内部完全不透明的冰白高亮面**；真正透出的部分只在透明边角。与先前定义的「半透明玻璃」意图有落差，这是「狗皮膏药」感的第一根因。

### 1.3 代码/资产定位（下一轮需要动的表面）

- 底部技能栏：`game/scripts/ui/battle/battle_hud.gd`（`SkillStripBackground` 9-slice 拉满全宽）+ `BattleStyle.hud_skill_strip_style()` / `HUD_SKILL_STRIP_*`；素材 `button.hud_skill_strip`（9-slice 边距 72/38，内部不透明，槽位按钮 `apply_hud_slot_button` 淡玻璃切角）。
- 左上三量表：`BattleStyle.VITALS_PLATE_KEY` + `VitalsBars._draw`（第 17 批加的 `panel.vitals_plate` 整图拉伸；无弹匣时下半仍保留空白板）。
- 右侧波次条/任务提示：`BattleStyle` 的 `WAVE_*`（ChamferStyleBox α0.82 浅冰白）与 `story_objective_panel_style()`（`panel.story_objective` 整图，内部 opaque）。
- 左侧行动轴：`ORDER_BACKDROP`（α0.78 浅冰白切角）+ 头像；采样亮度 0.57，其实已比大底板克制，可作为「中间档参考」。
- 其它：任务标题卡/结算卡/存档槽位/暂停菜单同为高亮底板；台词框/立绘头像框为剧情态（非地图常驻），可最后统一。
- 相关规范：`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md`、`doc/20261130_2251/DECISIONS.md` 第 4–18 批、`doc/UI换皮自主验收清单_第十一至二十二批.md`。

### 1.4 为什么会产生「狗皮膏药」感（根因拆解）

1. **明度断层**：面板亮度 0.8–0.92 vs 地图 0.33，人眼先看到一块块发光白板，而不是棋盘内容（视觉层级倒置）。
2. **色温对撞**：冷蓝白（~210–230°）压在暖棕（~29°）/苔绿地图上，缺少环境色吸收；同一套 UI 在 vol1 雪原会自然一些，在 vol3 暖色地图就最刺眼。
3. **硬边界 + 大色块**：矩形/切角硬边 + 近乎全不透明填充 + 9-slice 拉满整宽 → 像贴上去的膏药；没有边缘羽化、背景柔化、光晕过渡。
4. **空白面积过大**：底部条 2730×~100 只有中间 11 个 48px 图标，左右大段空白；无弹匣时量表底板仍按固定 90 高留白。
5. **层次单一**：所有面板同一亮度/白度，没有「主次 surface」分级；本应更轻的常驻 HUD（量表/波次/技能栏）与更重的剧情/结算面板用了同一种「白」。
6. **纹理噪点/霜花在低缩放下像涂改液**：高亮玻璃纹理在 1:1 缩放后接近纯白块，装饰细节变弱，只剩白色面积。

## 2. 行业主流 / 领先方案调研

### 2.1 材质化半透明：Liquid Glass / visionOS Materials / Fluent Acrylic & Mica

- **Apple Liquid Glass（WWDC25）**：把材料定义为「动态弯曲/聚焦光线的数字超材料（meta-material）」，核心是 **Lensing（透镜/折光）+ 自适应（Adaptivity）+ 明确原则（Principles）**；它强调在**保持内容可透出**的同时，通过光的折射/高光边缘建立控件形状与层级，而不是用不透明底板「盖住」内容。官方章节：Dynamics / Adaptivity / Principles。
  - 对本项目：高亮靠「边缘高光 + 细描边 + 轻微折光/渐变」定形，中心保持低对比半透明，让地图颜色透上来；不需要照搬折光（2D 实现成本高），取其「**薄、透、靠边界光而非填充面**」的原则。
- **Windows Fluent Acrylic / Mica**：Acrylic 是「半透明纹理」，用于在界面内建立深度与层级；官方明确给出工程经验：**不要叠加多层 Acrylic 表面**（会形成视觉错觉/噪声）、**不要多块 Acrylic 边对边相接**（会出现重复条纹与接缝）；垂直侧栏/大面积常驻区域建议用不透明背景，**瞬时/浮层**更适合 Acrylic；且 Acrylic 渲染 GPU 开销较高。Mica 则是**不透明、动态**材质（采样主题/桌面壁纸）。
  - 对本项目：不是所有面板都要上实时模糊；**大面积常驻 HUD 用低对比半透明色/轻微渐变**，浮层/模态（暂停、结算、存档）才用更强材质；避免相邻条状面板边对边叠 Acrylic 产生条纹（我们的波次条/任务面板/行动轴正属于此类）。
- **visionOS / Apple HIG Materials**：系统材质用于建立层级，需根据背景明暗与上下文调整（背景内容会影响可读性）；Apple 开发者论坛已有「iOS 26 透明度导致可读性/无障碍问题」的讨论——说明行业领先方案同样需要**可读性兜底**（局部变暗/提高不透明度/更强对比）。

### 2.2 软边缘渐隐与 Scrim 渐变（Soft-edge / Scrim）

- **Chrome Modern Web Guidance《Soft-edge content fade》**：内容边缘用渐隐（mask/gradient）过渡到背景，避免硬切线（检索到标题与指南链接；页面抓取受网络限制未取全文）。
- **视频/影像领域渐变叠层**：如 imgix 的 Gradient Overlays and Fades API——在画面顶部/底部叠加透明→颜色的梯度层来承载字幕/控件，既保可读又不遮住画面主体；影视字幕的 scrim 同理。
- **游戏 HUD 通行做法**：底部/顶部用**渐变 scrim（vignette band）**代替整块底板；按钮/文字浮在 scrim 上；只有需要高亮的焦点元素才给小面积玻璃底板。
  - 对本项目：底部技能栏是最适合 scrim + 悬浮小岛的部位；顶部量表/右侧卡片可用「底板边缘 alpha 渐隐 + 与内容同大小的紧凑底」减少硬边面积。

### 2.3 自适应色调 / 动态色彩（Adaptive Tint / Dynamic Color）

- **Apple Liquid Glass Adaptivity**：材料自动适配不同上下文与环境；内容/背景变化时材质可动态响应（课程章节包含 Adaptivity）。
- **Material Design 3（Material You）动态色彩**：从源色生成 tonal palette / color roles，让表面颜色随环境/主题变化，而不是固定一套表面灰白。
- 对本项目：**按卷/关卡主题决定 UI surface 基色**——vol1 雪原可用冰蓝白；vol3 暖棕训练场/第二章暖色场景则把基色向「暖灰蓝/米白」混合，降低冷暖对撞；同一套形状/切角/玻璃语言保持不变，只换 `surface tint` token（可由关卡 theme/palette 派生，不写地图分支）。

### 2.4 对比度与可读性底线（Accessibility）

- **WCAG 2.2 SC 1.4.11 Non-text Contrast（AA）**：UI 组件与有意义图形对相邻颜色的对比至少 **3:1**；正文文字仍需满足 4.5:1（大字号 3:1）。
- 玻璃/透明方案必须保证：①文字与图标对比不因透出地图纹理而下降；②文字下方局部采用 scrim/暗化/深色描边/阴影；③状态/焦点可辨（≥3:1）；④不在复杂纹理上直接放小字（可叠低透明度局部底）。
- 对本项目：当前深蓝墨文字已有高对比，下一轮调整面板亮度/透明度时必须同步做**对比度自动校验**（多张真实地图样本上采样最亮/最暗底）。

### 2.5 减面积与浮动岛（Floating Islands）

- 结构建议来自 Acrylic 指南（按用途区分表面：常驻/垂直侧栏 vs 瞬时浮层）+ 现代 HUD 的「岛状控件」：底部不再铺满整宽，改为「底部渐变 scrim + 居中紧凑按钮岛」；左上量表用与条同高的贴身底板或直接无底条+描边；右侧信息卡按需展开。

### 2.6 定形手段：内高光 / 细描边 / 柔和投影 / 去白块

- Liquid Glass 用**高光与透镜边缘**界定形态；Acrylic 用**tint + 背景模糊 + 细边界**；Windows 还强调透明表面边缘相接会产生接缝，需避免。
- 对本项目：保留已验收的「晨雪霜花/切角」装饰，但把**中心填充从几乎纯白高亮改为低亮半透明**，白色只作为：1px 内高光边、角饰、细霜纹；投影改为柔和大范围低透明，避免脏灰边。

## 3. 推荐方案：「晨雪雾化玻璃」三层表面系统

### 3.1 设计原则（下一轮评审基准）

1. **环境同调**：常驻 HUD surface 基色从「纯冷冰白」改为「主题化雾面色」：vol1 冰蓝白 / vol2–3 暖灰蓝（与场景主色混合 ≥25%）。
2. **明度贴近**：常驻大面板亮度不高于地图亮度 + 0.28~0.32（目标面板 0.55–0.66，而非 0.80–0.92）；让棋盘保持最高对比区。
3. **真半透明**：大面板中心 alpha 0.50–0.68（文字局部/小元素需要时可局部叠加 scrim），边缘与角饰可保留更高不透明。
4. **边缘柔化**：大面板边缘或贴屏边做 10–16px alpha 羽化/渐隐；不再用硬切全宽白条。
5. **面积克制**：控件底板只包住内容；技能栏改「底部 scrim + 紧凑岛」，量表跟内容高度走。
6. **可读性底线**：正文 ≥4.5:1、UI ≥3:1；任何透底方案必须叠加局部 scrim/描边/阴影保证。
7. **不推翻既有**：切角、霜饰、晨雪/月夜玻璃语言、色相语义保持；旧素材不删，可回滚。

### 3.2 草案 Token（供下一轮定稿，先文档不落代码）

| Token | 现状（典型） | 建议（草案） |
|---|---|---|
| `SURFACE_BASE`（常驻 HUD） | #EAF6FF，α0.82–0.93（实际可见 α≈1） | 主题雾面色：冷地图 #DDEDF7 / 暖地图 #E3E1DA 混场景主色 25–35%，α 0.55–0.65 |
| `SURFACE_LUM_CLAMP` | 无 | 面板可见区平均亮度 clamp 到 0.55–0.68（按主题微调） |
| `SURFACE_FEATHER` | 0（硬边） | 贴屏/大面板外沿 12–16px alpha 渐隐；9-slice 中心不再整块白 |
| `SURFACE_BORDER` | 深蓝灰 1.2–1.6px + 霜白线 | 保留 1px 霜白内高光（α0.45）+ 1px 深蓝墨外沿（α0.45–0.65），只描边不填白 |
| `SURFACE_TEXT` | #102B45（深蓝墨） | 保持；在其下加局部轻 scrim（α0.25–0.35）或柔和投影保证复杂背景上可读 |
| `SURFACE_SHADOW` | 基本无/弱 | 大范围柔和阴影（如 y+4 blur 18 α0.18 深蓝墨），增强浮起感但不过重 |
| `SCRIM_BOTTOM` | 无 | 底部透明→深蓝墨/暖灰蓝 α0.55–0.7 渐变（高 ~120–160px），承载技能栏 |
| `BLUR`（可选浮层） | 无 | 模态/浮层：背景降采样高斯模糊 6–10px + saturate 1.05；常驻大面板可只做轻微模糊或不做 |

### 3.3 分层结构（每个 Surface）

1. **Scrim / Backdrop**（可选）：局部渐变暗化或背景模糊（Godot screen-reading shader / SubViewport 降采样）；只用于浮层或贴边区域，避免多层 Acrylic 边对边叠加。
2. **Tint Layer**：主题化雾面底色（低亮、半透明、可含环境主色混合），承担主要「融合」作用。
3. **Texture Layer**：现有/新生成霜花角饰与细纹——只保留边缘与低透明纹理，中心不再高亮不透明；如现有纹理不透明，可用 shader 把中心 alpha 压下、白色只留边缘（或下一轮通过 game_material 重新生成真正雾面底板，先验收再切换）。
4. **Edge**：1px 内高光 + 1px 外沿深色线 + 柔和投影；贴屏边做渐隐。
5. **Content**：文字（深蓝墨/主题色）/ 图标 / 数值；局部可加轻 scrim。

### 3.4 各部件改造建议（下一轮优先级）

| 优先级 | 部件 | 现在的问题 | 建议 |
|---|---|---|---|
| P0 | 底部技能栏（`BattleHUD.SkillStripBackground` / `hud_skill_strip`） | 9-slice 拉满整宽、内部不透明亮度 0.91、左右大片空白 | ① 底部改「透明→深蓝墨/暖灰蓝」渐变 scrim（无白板）；或 ② 保留细长玻璃条但高度贴紧按钮、两端 alpha 渐隐、中心亮度压到 0.58–0.65、α0.55；按钮组居中紧凑岛；`掩体边界` 放回岛内或右侧独立小 chip |
| P0 | 左上三量表（`VitalsBars` / `vitals_plate`） | 不透明冰白 0.91、无弹匣时下方留白、与地图冷暖对撞 | 底板按实际显示条数收缩高度（无弹匣只包 2 条）；底板亮度/α 降到与主题一致；可用「贴身细边 + 局部微 scrim」替代大整图；数值保留深墨/霜白描边 |
| P1 | 右侧波次条 / 任务面板（`wave_bar` / `story_objective`） | 亮度 0.80/0.79、冷白；与暖地图反差大 | 换主题雾面底（降亮降 α）+ 暖地图 tint；保留切角/角饰；文字区局部 scrim；面板可缩窄/减少留白 |
| P1 | 左侧行动轴（`ORDER_*`） | 亮度 0.57 尚可，但整体仍偏白且卡片偏亮 | 轻微降亮 + 主题 tint；当前金框/已行动压暗保持 |
| P2 | 信息卡 / 技能面板 / INFO / 掩体开关 | 同为高亮底板，但面积较小 | 统一到同一 surface token；掩体开关白底+浅字需复核对比 |
| P2 | 浮层：暂停 / 结算 / 存档槽位 / 任务标题卡 | 暗遮罩 + 高亮卡（模态场景允许更「重」） | 保留戏剧性亮卡但亮度略降、加柔和投影；可试验背景模糊（Acrylic 原则：仅浮层、避免多层） |
| P3 | 台词框 / 标题卡（剧情态） | 非地图常驻，当前可读性已实拍通过 | 随统一 tint 微调，保可读性；不急于大改 |

### 3.5 自适应主题色（环境同调）

- **数据源**：关卡/地图已带主题与调色板（`data/maps/*.json` 的 `palette`、`data/ui/typography.json` 等，建议读取地图主色/环境色，纯数据驱动，禁止 `if map_id`）。
- **公式草案**：`surface_base = mix(ICE_SNOW_BASE, clamp(map_avg_color, lum 0.30–0.45), 0.25–0.35)`，再 clamp 亮度到 0.58–0.66、alpha 0.55–0.65；无障碍/对比测试兜底。
- **两档主题**：vol1 雪原保持偏冰蓝白（匹配雪景，现有第 11–22 批素材可直接兼容）；vol2/vol3 暖色场地用暖灰蓝/米白 tint（解决用户截图场景）。

### 3.6 Godot 4 实现路径（下一轮技术选项）

1. **Shader 级材质（推荐先做）**：对 Panel 的 `draw_style_box`/自定义绘制加 CanvasItem shader：`tint`、`center_alpha`、`feather`（边缘 UV alpha 渐隐）、`inner_highlight`、`outer_line`；9-slice 的现有纹理可以作为 `frost_tex` 输入，但在 shader 里把中心 alpha 压低、只保留边缘霜饰。
2. **真实背景模糊（进阶/按需）**：Godot 4 的 screen-reading shader（`hint_screen_texture` / BackBufferCopy）或 SubViewport 降采样高斯模糊；仅用于浮层/贴边 scrim，注意性能（Acrylic 官方提示 GPU 开销；避免多层/边对边叠）。Godot 文档参考：Screen-reading shaders。
3. **Scrim 渐变**：用 GradientTexture2D/Polygon 或 `ChamferStyleBox` + 渐变 shader 绘制底部渐变带，完全程序化、无新图；或由 game_material 生成柔和雾化渐变底（按 §0.3 整图生成，不手拼）。
4. **主题 tint 注入**：由关卡主题/地图调色板计算 `surface_tint` 写入 BattleStyle/皮肤层（表现层读数据层，单向依赖），或作为 `BattleStyle` 的静态上下文参数；加入金标与解耦测试。
5. **素材合规**：如需要新的「雾面基底」装饰图，必须通过 `game_material` 整图生成（提示词明确半透明/低亮/暖中性，导出后实测可见区 alpha 与亮度），旧素材保留；精确几何（切角/scrim/描边/羽化）可程序化；不裁切/拼贴旧图（§0.3）。

### 3.7 反模式（明确避免）

- 仅把白色改成浅灰/浅蓝但保持 opaque（换汤不换药，明度断层仍在）。
- 所有面板都上实时高斯模糊（GPU 开销 + Acrylic 警告的多层/条纹问题）。
- 用降低文字对比来「融合」（违反 WCAG 与既有可读性验收）。
- 在现有旧图上裁切/拼接「半透明预览」（违反 §0.3；必须管线整图或 shader/几何）。
- 无脑缩小 UI 或删信息（状态语义与可读性必须保留；用户仍要看清血量/波次/目标/技能）。

## 4. 下一轮（非本轮）实施计划与验收标准

### 4.1 分阶段任务（建议顺序）

1. **P0 现状基线与对比度测试**：固化本文件的采样脚本/截图；新增测试/金标（surface 亮度/alpha/tint、正文对比 ≥4.5、UI 对比 ≥3、边缘 feather 存在）。
2. **P1 底部技能栏 + 左上三量表**（用户最先看到的「膏药」）：先设计「底部 scrim + 紧凑岛」与「量表贴身底板/低亮雾面」，真场景 vol1/vol2/vol3 实拍对比；同步保留开关回滚。
3. **P2 波次条 / 任务面板 / 行动轴 / 小开关** 统一 surface token；右侧面板在暖色地图自动切暖 tint 验证。
4. **P3 浮层（暂停/结算/存档/标题卡）**：若需要可试验背景模糊 shader，测量性能；保持可读性。
5. **P4 门禁与交付**：更新金标/decoupling/catalog（若新增素材）、重签指纹（若素材变更）、全量门禁、3 关实拍、更新 DECISIONS/CHANGELOG/验收清单。

### 4.2 量化验收指标（建议）

- 面板可见区平均亮度与地图亮度差：由 +0.46~+0.58 降到 **≤ 0.28~0.32**（P0 两个部件优先达标）；
- 面板中心可见 alpha：由 0.99–1.00 降到 **0.55–0.68**（文字局部 scrim 可叠加）；
- 暖色地图（vol3）面板与地图色相差：由 ~170–200° 降到 **≤ 90–120° 或色相贴近暖中性**；
- 底部技能栏大块空白面积显著减少（或完全改为 scrim 带）；
- 可读性：正文对比 ≥4.5:1、UI 边/图标 ≥3:1（在 3 张不同明暗场景上采样）；
- 既有守卫：`test_battle_ui_decoupling`、`test_ui_asset_catalog`、相关 HUD 测试全绿；全量 248 套件 0 失败。

### 4.3 风险与未决

- 新素材是否重新走 game_material 生成（提示词控制的半透明玻璃能否被模型正确输出 alpha 待验证）；若管线产物内部仍不透明，优先用 shader 压中心 alpha + 保留边缘装饰，避免手改素材。
- 实时背景模糊在 Godot 4 下的性能与窗口缩放兼容（SubViewport 尺寸、screen texture 对 CanvasLayer 的覆盖范围）需原型验证。
- 自适应 tint 的取值需要用户审美验收（vol3 偏暖灰蓝还是保持冷白但降亮），下一轮先做 2–3 个对比实拍再定。
- 全部既有 DECISIONS 结论保持；本文件只是下一轮提案，实施前会先以新 DECISIONS 条目落定最终方案。

## 5. 参考来源（检索日期 2026-12-27）

1. Apple Developer — Meet Liquid Glass（WWDC25，章节 Dynamics / Adaptivity / Principles）: https://developer.apple.com/videos/play/wwdc2025/219/
2. Apple Developer — Human Interface Guidelines: Materials: https://developer.apple.com/design/human-interface-guidelines/materials
3. Microsoft Learn — Acrylic material（含避免多层 Acrylic、避免边对边条纹、垂直面板用不透明、GPU 开销）: https://learn.microsoft.com/en-us/windows/apps/design/style/acrylic
4. Microsoft Learn — Mica material（不透明动态材质，采样主题/壁纸）: https://learn.microsoft.com/en-us/windows/apps/design/style/mica
5. W3C WAI — Understanding SC 1.4.11 Non-text Contrast (Minimum 3:1): https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html
6. Chrome for Developers — Modern Web Guidance: Soft-edge content fade（标题检索到；页面抓取受网络限制未取全文）: https://developer.chrome.com/docs/modern-web-guidance/guides/visual-design/soft-edge-content-fade
7. imgix Docs — Gradient Overlays and Fades（视频渐变叠层/字幕 scrim 做法参考）: https://docs.imgix.com/en-US/apis/video/gradient
8. Apple Developer Forums — iOS 26 UI transparency causes readability and accessibility issues（社区讨论，透明可读性反例）: https://developer.apple.com/forums/thread/811219
9. Material Design 3 — Color system / dynamic color: https://m3.material.io/styles/color/system/overview
10. Godot Docs — Screen-reading shaders（Godot 4 背景采样/模糊实现参考）: https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html

## 6. 本地证据索引

- 用户实拍：本轮对话附件（2730×1536，vol3 特训关）；本文件 §1 数据由 Pillow 对截图区域与 `game/assets/ui/` 资产采样得出（采样脚本临时放 `C:/Users/DELL/AppData/Local/Temp/ui_stats.py`、`ui_stats2.py`）。
- 相关代码：`game/scripts/ui/battle/battle_hud.gd`、`battle_style.gd`、`vitals_bars.gd`、`story_view.gd`、`turn_order_bar.gd`、`wave_bar.gd`；素材清单 `game/data/ui/ui_asset_catalog.json`。
- 相关文档：`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md`、`doc/UI换皮自主验收清单_第十一至二十二批.md`、`doc/20261130_2251/DECISIONS.md`（第 4–18 批与一六八–一七八）。
