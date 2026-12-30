# GitHub Pages 设计方案（含项目 UI 风格调研与前端风格选型）

> 状态：**设计方案（本轮不写任何网页代码）**。日期：2026-12-31（第 2 轮）。
> 目标：为《寂静的春天 / The Silent Spring》做一个与游戏本体审美同源、且符合现代 Web 工程与无障碍标准的 GitHub Pages 展示站。
> 依据：项目内 UI 专题文档（`doc/UI部分专题/`）+ `doc/UI部分专题/UI_Galgame风格基准与苍星冰花设计规范.md` + 战斗内规范 + 本地安装的 `dsh-ui-ux-pro-max` 设计库 + 公开前端风格资料（见 §7）。
> 约束：遵守 `AGENTS.md`（§0.3 素材管线、§12 规则公用/内容私用、§15 禁止平行系统、§8 依赖与边界）与 `CONVENTIONS.md`；不改 `game/`，不在仓库根创建 Godot 项目文件。

---

## 0. 结论速览（TL;DR）

| 项 | 结论 |
|---|---|
| **推荐风格** | **「晨雪星序 · Night-Frost Editorial」** = 月夜玻璃 / 深色电影感夜空（Glassmorphism + Cinematic Dark） × 晨雪玻璃阅读面 × 星序索引 / 杂志编辑式排版（Editorial Grid） |
| **一句话** | 用游戏的「夜渊—深霜—苍青—星白」夜空做底，用「晨雪玻璃」承载可读正文，用「苍星 / 冰花 / 书页索引」做克制的结构与装饰；不复制游戏 HUD，而是把同一套视觉语法翻译成 Web 原生实现。 |
| **为什么不选通用游戏风** | 设计库对 Gaming 的泛化推荐是「3D 超写实 + 复古未来 + 霓虹紫」，与项目已经完成并冻结的苍星冰花 / 晨雪玻璃审美冲突，也落入了 "AI 启动页紫渐变" 的模板感。 |
| **站点形态** | 单页长滚动 + 锚点导航（`/`），内容分 8 个模块；后续可扩展 `/chapters/` 与 `/changelog/` 子页 |
| **技术路线** | 静态站点、零构建起步（HTML + CSS 变量 + 原生 JS 渐进增强），`site/` 目录 + GitHub Actions 发布到 Pages；不引入外部 CDN / 追踪脚本 |
| **站点地址** | `https://toasteroid.github.io/Genshin_chess/`（项目页，注意 `/Genshin_chess/` 子路径；所有资源用相对路径） |
| **内容单一真相** | 五章卡片数据从 `game/data/campaign/campaign.json` 构建期生成 `site/data/chapters.json`，不在页面手抄第二份（遵守 AGENTS §15 禁止平行系统） |
| **无障碍 / 性能底线** | WCAG 2.2 AA（正文对比度 ≥ 4.5:1、可见焦点、`prefers-reduced-motion`）、LCP < 2.5s、CLS < 0.1、INP < 200ms；每屏最多 2–3 处动效 |
| **本轮已完成** | 安装 `dsh-ui-ux-pro-max`（desktop profile）并调用其 `design_recommend / design_search`；联网调研主流风格；产出本设计文档 |

---

## 1. 本项目 UI 设计风格调研（事实基础）

来源：`doc/UI部分专题/` 下 19 份文档 + `game/data/ui/` 配置 + `game/data/ui/ui_asset_catalog.json`（177 key / 207 文件，含来源与 sha256）。游戏内 UI 已全部完成并冻结，本设计只**继承其语言**，不修改游戏 UI。

### 1.1 两套同源子系统

| 子系统 | 覆盖范围 | 关键词 |
|---|---|---|
| **局外 Galgame 界面** | 启动图 → Lunar-Flare Studios Splash → 十四行诗开场（`opening_poem`，42s，可跳过）→ 主页、选关、继续游戏（存档 50 槽）、设置、图鉴、选人/出击准备 | **晨雪玻璃 + 星序索引书页 + 结霜画框 + 斜向排版 + 右上切角方角矩形** |
| **局内战斗 UI** | `BattleScene` HUD、技能条、任务面板、波次条、台词框、结算页、暂停菜单、BOSS 血条 | **深色三线玻璃（沃雅妮莎 / 薇斯纳 / 奥黛塔）+ 动态玻璃花边框（BattleGlass）+ 横平竖直** |

- 局外的「书页」基准版面是 **1728×920**（1920×1080 下的整页书页），左书脊、标题栏、四边结霜；选关页有斜向平行面板与斜轨滚动；选人页是 3 列 196×236 右上切角名单卡 + 卷宗 + 立绘覆盖。
- 局内规范（`战斗内UI视觉规范_晨雪玻璃_横平竖直` v1.0 已批准冻结）与局外相反，明确要求**所有面板/按钮/卡片/对话框正交**，禁止平行四边形、切角斜边、斜向分隔线、斜轨（这是后续「地图战术 UI 定制化 · 苍星霜轨」的统一方向）。
- 三线色（局内深色玻璃浅烟参数，`BattleStyle.GLASS_PALETTES`）：沃雅妮莎 tint `#406B8F`（accent `#7FD4FF`）、薇斯纳 tint `#3D6B57`（accent `#6FE0B0`）、奥黛塔 tint `#5C4A80`（accent `#C78BFF`）；`tint_strength 0.32`、`glass_floor 0.18`、`blur_px 11`、`dimming 0.02`（约 64% 背景可见）。

### 1.2 核心视觉母题：「苍星冰花」

> 叙事依据：`doc/关卡说明/第一次军事演习-上/第一次军事演习剧本（上）.md`「苍星王庭」。母题：**苍星落入冰花，星辉在霜瓣上流动**。

- **苍星（主纹）**：四芒星为主（竖两芒长、横两芒短），中心嵌小菱形/空芯；八芒星仅作高级变体（徽记/选中/标题），同一屏不混用两种主星；星轨用 2–4 个小碎星 + 极细弧线。
- **冰花（辅纹）**：六瓣几何霜花，细线轮廓 + 轻透明渐变填色，中心可嵌小苍星；不要传统粗白雪花。
- **纤细霜枝 / 卷草线**：只贴边/在角部。
- **硬性规则**：每张素材主母题 ≤ 2 种；装饰只在四角/四边；**不铺满中心、不烘文字/数字、不做多按钮拼贴**；线宽 1–2px（视觉）；禁止 3D 写实冰晶、厚倒角、重金属、强斜面、高饱和色块、厚阴影、粗描边（>3px 视觉）。
- **密度**：小图标 12–32px；组件端饰 32–64px；页面角饰 96–160px。

### 1.3 色板（项目已批准 Token）

| 名称 | 色值 | 用途 |
|---|---|---|
| 夜渊 | `#07182B` | 深色玻璃底（最暗）/ 网页主底色 |
| 深霜 | `#12314D` | 深色玻璃渐变上层 / 次层背景 |
| 苍青 | `#7FD4FF` | 主相：冰面高光、选中、星辉、焦点环 |
| 星白 | `#F4FBFF` | 主文字/边缘高光/星芯 |
| 月银 | `#C7D8E8` | 次文字、细边框、分隔线 |
| 苍紫 | `#BAC9FF` | 次相：星空/星轨、极淡冰紫反光 |
| 霜薄荷 | `#C8F2EF` | 冰花极浅透色 |
| 微金 | `#F4E5B1` | **极少量**（面积 ≤5%）：王庭/星冠/选中微光 |
| 冰白玻璃（晨雪） | `#F4FBFF` 78–86% → `#D0ECFF` 62–72%（上亮下微青） | 大面板、信息栏、任务面板、卡片、对话框 |
| 冰白玻璃（小件） | `#F4FBFF` 60–75% → `#D0ECFF` 48–62% | 技能槽、按钮、标签、槽位 |
| 深蓝墨字 | `#102B45`（主）/ `#12314D`、`#38536B`（次） | 浅底正文、标题、数值 |
| 霜白描边 | `#F4FBFF` / 纯白，alpha 0.85–1.0，1px 视觉 | 内描边、装饰细线 |
| 深蓝灰线 | `#2B4A63` / `#7A93AA`，1px 视觉 | 外轮廓、分隔、双层线外线 |
| 苍青强调 | `#7FD4FF` / `#2F7BFF` | 选中、焦点、星芯（面积 ≤10%） |
| 深红（危险） | `#6E1B24` 字 / `#8E2A34` 细边 | 仅高难度/危险/删除强调，不占大面积 |
| 语义色（不改） | 我方 HP 绿 / 敌方 HP 红 / 护盾银白 / 护甲银 / 伤害飘字红 / 盾伤银灰 / 金数字 | 战斗语义保持 |

**配比规则**：约 60% 夜渊/深霜 + 30% 苍青/星白 + 10% 月银/苍紫/霜薄荷；微金只作星芯或极细线；高饱和蓝不铺满整条。

### 1.4 两种材质，一个体系

| 材质 | 用在哪 | 规格 |
|---|---|---|
| **月夜玻璃（深色）** | 压在画面上的菜单条、SKIP、悬浮标签、HUD 顶栏、网页导航条 | 底 `#0C243C` 70% → `#07182B` 55% 纵向渐变，能透出背景；边 1–1.5px 星白/月银内描边 + 外侧 0.15–0.25 苍青柔光；左上 30–40% 宽斜向柔光带 + 顶部极细亮线；字星白，必要时 1px 深蓝暗描边，不靠厚重发光；形态圆角胶囊/细长六边/两端尖收 |
| **晨雪玻璃（浅色）** | 大段阅读的对话底板、名称札、面板、卡片、存档槽、网页正文卡片 | 底 `#F4FBFF` 86% → `#D0ECFF` 68%，上亮下微青；边 1px 纯白内边 + 外侧极淡蓝灰阴影；字深蓝墨 `#102B45`（正文）/ 苍青或深霜（强调）；形态 14–20px 圆角矩形/云母卡片，边角可做极小星花缺口 |

**行业对齐**：`UI色块过渡与场景融合` 文档提出「晨雪雾化玻璃」三层表面系统——Scrim/Backdrop（局部渐变暗化或背景模糊）→ Tint Layer（主题化雾面底色）→ Texture Layer（只保留边缘与低透明纹理）→ Edge（1px 内高光 + 1px 外沿深色线 + 柔和投影）→ Content（文字/图标，必要时加轻 scrim `α0.25–0.35`）。网页版直接沿用这套分层。

### 1.5 字体分工与授权

| 用途 | 字体 | 授权 | 备注 |
|---|---|---|---|
| 主页中文标题 / 按钮 / 页签 / 书脊 | **Source Han Serif CN SemiBold**（思源宋体） | SIL OFL 1.1 | 清冷、克制，与英式手写体搭配 |
| 全局默认 UI 文字 | **Source Han Sans CN Regular**（思源黑体） | SIL OFL 1.1 | 小字清晰 |
| 欢迎页中文字幕 / 旁白、开场诗篇 | **LXGW WenKai Lite Regular**（霞鹜文楷轻便版） | SIL OFL 1.1 | 电影字幕的楷体质感，保留斜切 |
| 英文主页标题 / 片名 | **HFPoet** | **待核对**（项目文档明确写「本轮未改/待核对」） | **公开网页上线前必须核对许可**；未确认前不把 HFPoet 放到公开站点，英文标题改用 OFL 衬线或思源宋体拉丁 |
| 血条/伤害数字 | Cambria Math | 既有（系统/许可另核） | 网页不需要 |
| 已退役 | STKaiti.ttf（商用字库） | — | 不得在网页重新引入 |

许可证全文在 `game/assets/fonts/licenses/`。网页端需保留 OFL 许可文本并提供版权声明。

### 1.6 版式与动效语法（可直接转译到网页）

- **阅读优先级**：Galgame 排布原则是「画面与文字优先级明确、一条主导轴、三档层级（不一律包裹）、几何承载主题、顺序可见、少即是多但不空、交互服从阅读、文字永远是活控件」。
- **局外**：整页背景 + 居中书页 + 左书脊索引 + 斜向平行面板 + 斜轨滚动 + 四边结霜；选关页是「星序索引」方案 A（方案 B 路线星图、方案 C 左目录+右选中未采用）。
- **局内**：正交、细线、留白；动效克制（如浮字、弹道、播放演出都有唯一出口与可测时序）。
- **从项目文档可复用的设计原则**：不要「真实感写实」；用 2D 平涂 + 细线；清透、有留白；层级通过**字号 / 字重 / 字色 / 材质三档**建立，而不是到处加框；状态差异必须明显但克制（不能 normal/hover 差别过小，也不能共用同一张图冒充）。
- **字体层级**（游戏内参考）：英文片名 112px、中文片名 58px、菜单 48px、正文/字幕 32px；网页端按响应式缩放（§4.3）。

### 1.7 工程约束 → 网页规则

| 游戏仓库规则 | 网页落地 |
|---|---|
| **§0.3 素材管线**：插画性 UI 美术必须 `game_material` 整图提示词生成，禁止手拼；精确几何件（切角线条、布局线、纯矢量小图标）可用本地程序化 | 网页主视觉 / 章节插画 / 背景若需新美术 → 走 `game_material` 图片管线整图生成（人工审核、登记 job / 候选 / sha256）；直接复用游戏既有正式资产也可；**细线星纹、冰花几何、切角线** 允许用精确 SVG 矢量绘制。禁止裁切/拼贴旧素材当新素材 |
| **文字不烘进图** | 网页所有标题/正文/按钮文字是 HTML 文本（可选中、可读屏、可搜索）；图片里只有美术 |
| **UI 素材清单制** | 网页新增美术也登记到 `site/asset_manifest.json`（key、来源、job id、候选、sha256、许可）；复用游戏素材登记原 `ui_asset_catalog.json` key |
| **§15 禁止平行系统 / 单一真相** | 章节标题/简介/解锁链从 `campaign.json` 构建期生成，不在 HTML 里手抄第三份；若保留静态兜底 JSON，必须用守卫脚本校验与 `campaign.json` 一致 |
| **真机/测试截图不入库** | 仓库现有约定：`doc/` 下不保留实拍/测试截图。网页需要视觉素材时优先用**正式美术资产**（Splash、章节背景、CG 分镜、UI 框架）或经批准的正式宣传图；若确需实机截图，按「正式宣传素材」流程单独登记、评审、入库（不混同测试证据） |
| **字体授权** | OFL 字体可随网页分发（附许可）；HFPoet 核许可前不上公开站；不再使用 STKaiti |
| **不把整个游戏塞进一个程序** | 网页与游戏工程解耦：`site/` 独立目录，不修改 `game/`，不把 Godot 文件放在仓库根 |

---

## 2. 插件安装与设计智能库调研

### 2.1 安装记录

- 插件：`dsh-ui-ux-pro-max`（v1.5.1，★9，已验证；基于开源 ui-ux-pro-max-skill 优化：89 种设计风格、194 个调色板、74 组字体搭配、141 条 UX 规范、25 种图表类型、22 个技术栈；提供 `design_recommend` / `design_review` / `design_search`，离线可用、中文优先、零网络依赖）。
- 安装命令（本机 desktop profile）：`dsh plugin --profile desktop add github:ChenYiming-aaa/dsh-ui-ux-pro-max`
- 验证：`~/.dsh/profiles/desktop/package.json` 已出现 `dsh-ui-ux-pro-max` 依赖并加入 `dsh.profile.bundles`；本会话已能调用 `design_recommend` / `design_search` / `design_review` 三个工具并返回结果。

### 2.2 设计库给出的结果与评估

用项目语义查询（独立游戏 / 战棋 / Galgame / 剧情 / 官网 / 晨雪玻璃 / 苍星冰花 / 深色 / 极简）调用 `design_recommend`（variance 6 / motion 5 / density 4，html-tailwind stack）：

| 库的推荐 | 内容 | 我们的评估 |
|---|---|---|
| 风格 #1 | `modern-dark-cinema-mobile`：深色电影感、环境光、玻璃拟态、深黑底、靛蓝光晕（`#020203 / #050506 / #0A0A0C / accent #5E6AD2`） | 可取「深色电影感 + 环境光 + 玻璃」骨架；但配色与移动端 haptics/BlurView 是 React Native 语境，不直接照搬；且不含项目核心「星 / 冰花 / 书页」母题 |
| 风格 #2 | `glassmorphism`：磨砂玻璃、10–20px 背景模糊、半透明白、1px 细边、层叠深度 | **采用其材质技术**（网页用 `backdrop-filter` + `@supports` 回退），但玻璃负责「承载」而非「装饰堆叠」 |
| 风格 #3 / 备选 | `dark-mode-oled`（纯黑/深灰 + 霓虹色）、`editorial-grid-magazine`（杂志编辑网格、非对称、引言、首字）、`bold-typography-mobile-poster`、`kinetic-typography`、`gradient-mesh-aurora-evolved` | `editorial-grid-magazine` 的「编辑/杂志」排版与项目「星序索引 / 书页 / 档案」高度契合，**采用**；OLED 纯黑与霓虹色**不采用**（项目夜渊是蓝墨夜色，不是纯黑；禁止大面积高饱和）；kinetic typography / aurora 只作极克制的动效点缀 |
| 配色 | 通用 Gaming 建议紫 `#7C3AED` + 玫红 `#F43F5E` + 深底 `#0F0F23` | **不采用**——与项目已冻结的苍星冰花色板冲突，且落入 "AI 启动页紫渐变" 模板；项目色板已有完整体系 |
| 字体 | `Spatial Clear`（Inter + Inter） | 不采用；网页字体沿用项目的思源宋体 / 思源黑体 / 霞鹜文楷体系（中文字体是品牌的一部分） |
| UX 规范 | 对比度 ≥4.5:1、可交互控件需语义化 + 可见焦点、文本可重排、减少动效等 | **全部纳入**（§4.9） |
| 落地页模式 | 通用推荐 FAQ/Documentation（明显不匹配）；另检索到 Feature-Rich Showcase（Hero → 特性网格 → 用例 → 信任 → CTA） | 采用 **Feature-Rich Showcase 变体**：Hero → 核心卖点 → 五章展示 → 系统特性 → 画廊 → 获取/仓库 → 页脚；不做 FAQ/搜索（体量不需要） |

---

## 3. 主流前端 UI 风格联网调研

### 3.1 2025–2026 趋势要点（来源见 §7）

1. **趋势是点缀层，不是地基**：品牌色板与字体应稳定 3 年以上，只让动效/小趋势跟随周期。
2. **2–3 处合适的滚动动效胜过每元素都动**；滚动速度劫持（scroll hijacking）普遍被视为「卡顿/坏掉」。
3. **CSS 优先滚动效果**：`animation-timeline: scroll()/view()` 走合成线程、零 JS；JS scroll listener 是移动端 LCP/CLS 退化的主因之一。
4. **`prefers-reduced-motion` 必须**；视差/大幅 x/y 位移最易触发前庭不适；用交叉淡入替代而不是删除功能。
5. **性能即设计**：LCP < 2.5s、INP < 200ms、CLS < 0.1。
6. **无障碍是法律底线**（欧洲无障碍法案 2025-06 生效；WCAG 2.2 AA 为地板）。
7. **玻璃与黏土的纯 CSS 局限**：玻璃需要 `@supports` 回退；未修饰的 glassmorphism 不适合主内容（对比度）。
8. **暗色模式要重建「深度」**：用背景提亮层级（#0a0a0a → #111111），而不是靠阴影。
9. **避免 AI 启动页陈词滥调**：紫渐变 + 星光图标 + 「Ask a question」= 零差异化；也是我们不采用设计库紫配色的原因之一。
10. **字体最多 3 族**；可变字体 / `clamp()` / 容器查询 / `oklch()` 颜色定义 / 语义化两层次色 Token / 三态主题切换是 2026 技术基础。
11. **Bento 成熟但已显模板化**：可用于混合内容特性展示，但要用全宽区块和编辑式版块打破网格，避免「AI 生成感」。
12. **游戏落地页模式**：Hero 立刻说清「是什么 + 为什么值得看」；特性/内容展示、实机画面/视觉、CTA（获取/加入愿望单/仓库）位置固定；可信信息与具体细节（章节、角色、更新）比空泛口号更能转化。

### 3.2 候选风格对照与取舍

| 候选风格 | 适配本项目？ | 取舍结论 |
|---|---|---|
| **Glassmorphism（毛玻璃）** | 高：项目本来就是「晨雪玻璃 / 月夜玻璃 / 动态玻璃」 | **采用为材质层**：但只用 `backdrop-filter` 做导航、浮层、少量卡片；正文必须有 scrim 或实底，保证 4.5:1 |
| **Cinematic Dark / Modern Dark（深色电影感 + 环境光）** | 高：夜渊/深霜夜空、开场诗篇、Lunar-Flare Splash、Galgame 氛围 | **采用为基底**：深蓝夜色 + 缓慢星辉/环境光，避免纯黑 OLED 与霓虹紫 |
| **Editorial Grid / Magazine（编辑/杂志排版）** | 高：项目局外是「星序索引」书页、卷宗、书脊、左目录 | **采用为版式骨架**：章节索引、长文排版、引言/断句、留白、细线；选关/选人用过的斜向只作局部点缀 |
| **Aurora / Mesh Gradient（极光渐变）** | 中：可做 Hero 背景的情绪层，但项目禁止高饱和铺满 | **限用**：只做极低饱和、低对比的夜空渐变/星云，面积受控（≤30% 画面），不可与正文抢读 |
| **Bento Grid（便当格）** | 中：适合系统特性/数据；但已模板化 | **限用**：战斗系统特性区可用，但用「杂志主标题 + 1–2 个破格全宽块」打破模板感 |
| **Big / Kinetic Typography（大字/动态排印）** | 中：项目中文标题思源宋体 58px 与英文 112px 已具大字气质 | **限用**：Hero 标题可大字排版；动效只做一次入场淡入/微移，不做循环打字机/字母乱跳 |
| **Dark Mode OLED / Neon** | 低：项目色板不是纯黑+霓虹 | **不采用**；夜渊 `#07182B` 保持蓝墨夜色，不用 `#000` 大底 |
| **Claymorphism / 3D & Hyperrealism / Retro-Futurism** | 低：项目文档明确禁止写实、厚涂、3D 冰晶；设计库对 Gaming 的推荐不适用 | **不采用** |
| **Brutalism / Y2K / Cyberpunk** | 低 | **不采用** |

**最终选择**：以 **Glassmorphism + Cinematic Dark** 做「夜空 × 玻璃」的材质与氛围，以 **Editorial Grid / 星序索引** 做版式骨架，以**极少量 Aurora 光晕与大字排版**做点缀，命名为 **「晨雪星序 · Night-Frost Editorial」**。

### 3.3 与设计库通用 Gaming 推荐的关系

我们**采纳**了设计库的「深色电影感 + 玻璃拟态 + 编辑排版 + 无障碍/性能」判断；**拒绝**了其霓虹紫配色、Inter 通用字体与移动端 RN 实现细节——因为本项目已有完整且已验收的自有设计系统，网页是它的 Web 延伸，而不是换一套风格。

---

## 4. 视觉设计方案

### 4.1 设计原则（按优先级）

1. **身份先于潮流**：苍星、冰花、书页索引、晨雪/月夜玻璃、思源宋体是品牌资产，> 任何流行模板。
2. **玻璃承载内容，不装饰内容**：每块玻璃下方必须有足够对比的底（scrim 或夜色底），正文对比度 4.5:1 是硬门槛。
3. **留白是结构**：呼吸感来自间距与层级，而不是堆边框/花纹；一屏主母题 ≤ 2 种。
4. **克制的动效**：每屏最多 2–3 个；只动 `transform` / `opacity` / `filter`；尊重 `prefers-reduced-motion`；不劫持滚动；不自定义光标；不自动播放音频。
5. **Web 原生，不照搬游戏 UI**：游戏里 1728×920 书页与切角卡是固定 16:9 舞台；网页要响应式、可缩放、可读屏——保留**语言**，重做**实现**。
6. **可验证的完成**：每个阶段有验收（构建通过、Lighthouse、对比度、键盘走查、移动端视口、链接检查）。

### 4.2 色彩系统（Web Token 建议）

```css
:root {
  /* 夜空底色 */
  --night-0: #07182B;   /* 主底 */
  --night-1: #0C243C;   /* 抬升层 */
  --night-2: #12314D;   /* 卡片/分区底 */
  /* 文字与线 */
  --star-0: #F4FBFF;    /* 主文字（夜空上） */
  --star-1: #C7D8E8;    /* 次文字 */
  --star-2: #BAC9FF;    /* 星空/星轨点缀 */
  --frost-mint: #C8F2EF;
  --cyan: #7FD4FF;      /* 强调/焦点环/星芯 */
  --cyan-deep: #2F7BFF; /* 可点击高亮（慎用大面积） */
  --moon-gold: #F4E5B1; /* 微金：星芯/选中（≤5% 面积） */
  /* 晨雪玻璃阅读面 */
  --glass-light-top: rgba(244, 251, 255, 0.86);
  --glass-light-bottom: rgba(208, 236, 255, 0.68);
  --ink-0: #102B45;     /* 浅底正文 */
  --ink-1: #12314D;
  --ink-2: #38536B;     /* 浅底次文字 */
  /* 月夜玻璃 */
  --glass-dark-top: rgba(12, 36, 60, 0.70);
  --glass-dark-bottom: rgba(7, 24, 43, 0.55);
  --line-frost: rgba(244, 251, 255, 0.90);
  --line-deep: #2B4A63;
  --line-mute: #7A93AA;
  /* 语义 */
  --danger-ink: #6E1B24;
  --danger-line: #8E2A34;
  /* 三线识别色（章节/角色页签） */
  --line-vodyanitsa: #4AA8FF;  /* campaign 沃雅妮莎线 */
  --line-vesna: #6FE0B0;
  --line-odette: #C78BFF;
  /* 三线玻璃 tint（仅做章节卡/标签底色时的低饱和参考） */
  --tint-vodyanitsa: rgba(64, 107, 143, 0.32);
  --tint-vesna: rgba(61, 107, 87, 0.32);
  --tint-odette: rgba(92, 74, 128, 0.32);
  /* 阴影（极淡） */
  --shadow-soft: 0 10px 30px rgba(3, 12, 24, 0.35);
}
```

- **配比**：60% 夜渊/深霜、30% 星白/苍青、10% 月银/苍紫/霜薄荷；微金 ≤5%；深红只用于「高难度/危险」标签。
- **对比度**：星白 `#F4FBFF` 在夜渊 `#07182B` 上约 15:1+；深蓝墨 `#102B45` 在晨雪玻璃实色近似区域 ≥ 10:1；若文字直接压在图片/玻璃上必须加 scrim（`rgba(7,24,43,.55)` 渐变）或改用实色玻璃。
- **可选用 OKLCH 定义**（现代浏览器基线），并在构建时提供 hex 回退。

### 4.3 字体系统（Web）

| 角色 | 字体 | 字号 / 行高（desktop → mobile 用 clamp） | 备注 |
|---|---|---|---|
| 英文片名 / Hero 副标 | **OFL 衬线替代**（如 Cormorant Garamond / EB Garamond）+ 小字距 | clamp(48px, 8vw, 112px) / 1.05 | HFPoet 待许可确认后才可替换；未确认前不嵌入 |
| 中文片名 / 分区标题 | **Source Han Serif CN SemiBold**（思源宋体） | clamp(32px, 5vw, 58px) / 1.2 | 字距 0.02–0.06em；可做首字/断句 |
| 正文 / 导航 / 按钮 | **Source Han Sans CN Regular** | 16–18px / 1.75 | 全局默认；小字 ≥14px |
| 引文 / 诗篇 / 叙述段 | **LXGW WenKai Lite** | clamp(18px, 2.4vw, 26px) / 1.9 | 用于开场诗、章节引文、角色台词；斜切效果可用 CSS transform 轻量还原（可关） |
| 数字 / 数据 | Source Han Sans（tabular-nums） | 14–40px | 如工程数据（336 套件/11,578 断言） |

- **最多 3 族**（中文标题宋体 + 正文黑体 + 引文楷体）；英文衬线是否独立为第 4 族需权衡（可与宋体共用拉丁字形或使用系统 serif，优先控制请求数）。
- **自托管**：woff2 子集化（标题字重 600、正文字重 400、引文 400）；`font-display: swap`；仅 preload Hero 中文标题字体；许可文件放在 `site/fonts/licenses/`。
- **不烘字**：所有标题是 HTML 文本，SEO/读屏/复制可用。

### 4.4 材质与表面（网页实现规格）

| 表面 | 用途 | CSS |
|---|---|---|
| **月夜玻璃（导航/页脚/浮层）** | 吸顶导航、图廊浮层、移动端菜单 | `background: linear-gradient(180deg, rgba(12,36,60,.72), rgba(7,24,43,.58)); backdrop-filter: blur(12px) saturate(1.05); border-bottom: 1px solid rgba(244,251,255,.14); box-shadow: 0 1px 0 rgba(127,212,255,.12)`。回退：`@supports not (backdrop-filter: blur(1px))` → `background: rgba(7,24,43,.94)` |
| **晨雪玻璃（阅读卡片）** | 章节卡、特性卡、引文卡、按钮（次要） | `background: linear-gradient(180deg, rgba(244,251,255,.88), rgba(208,236,255,.72)); border: 1px solid rgba(244,251,255,.9); box-shadow: 0 0 0 1px rgba(43,74,99,.35), 0 12px 28px rgba(3,12,24,.25); color: #102B45; border-radius: 16px`。大卡可叠极淡霜花角饰（SVG） |
| **深色底 + 星辉** | Hero、章节带 | 夜渊底 + 径向渐变（苍青/苍紫低 alpha）+ 极淡噪点（可选 data-URI 或 CSS，≤4% opac） |
| **Scrim** | 图片上文字、Hero 文案区 | `linear-gradient(180deg, rgba(7,24,43,0) 0%, rgba(7,24,43,.65) 70%, rgba(7,24,43,.92) 100%)` 或左右渐变 |
| **焦点环** | 键盘导航 | `outline: 2px solid #7FD4FF; outline-offset: 2px; border-radius: 4px`（深底）；浅底用 `#2F7BFF` |

**明暗档位**：三档表面——(1) 夜色底（`--night-0/1`）→ (2) 月夜玻璃（导航/浮层）→ (3) 晨雪玻璃（正文卡片）。不在晨雪玻璃上再叠晨雪玻璃；不在图片上直接压细字。

### 4.5 纹样与图形语言（组件规则）

- **允许**：用精确 SVG 绘制的苍星（4/8 芒）、六瓣冰花线稿、纤细霜枝、切角线、分隔线小花芯；它们尺寸精确、可无限缩放、可 `currentColor` 随主题变色。
- **必须走管线**：Hero 主视觉插画、章节背景插画、特殊装饰整图（如带蝴蝶/曲线的大幅美术）→ `game_material` 整图提示词生成（中文提示词，人工审核模式，每步停等；记录 job/候选/sha256）。
- **禁止**：用旧素材裁切/拼贴/改色造新图；把文字/数字烧进图片；用 3D 写实冰晶/金属/厚倒角；把装饰铺满卡片中心；使用超过 2 种母题在同一组件。
- **尺寸密度**：小图标（元素图标等）24–32px；组件端饰 32–64px；页面大角饰 96–160px；线宽 1–1.5px（@1x 视口）。
- **CSS 可实现的星尘/冰花微粒**：用 6–12 个绝对定位的小 SVG 星点，做 20–40s 缓慢 opacity/translate 循环；`prefers-reduced-motion` 时静止；总数 ≤ 16。

### 4.6 组件与形状

| 组件 | 规格 |
|---|---|
| **顶部导航** | 吸顶，高 64–72px；左：片名小字标（英文小标 + 中文宋体）；中/右：锚点链接（故事 / 五章 / 系统 / 画廊 / 幕后 / 获取）；右端主按钮「GitHub 仓库」（`target=_blank`，带外部链接标识）；移动端折叠为「菜单」按钮 + 全屏/抽屉月夜玻璃层；当前章节高亮用苍青下划线 + 小星标 |
| **Hero「诗篇」** | 全宽 `min-height: 88svh`；左侧文案（英文副标 + 中文「寂静的春天」+ 一句 tagline + 两个 CTA），右侧/背景为夜空主视觉（渐隐到夜渊底，不用硬边）；下方一句十四行诗/开场白（霞鹜文楷，可滚动淡入，不能自动播放 42s 动画）；CTA 主按钮用右上切角月夜玻璃 + 苍青描边，次按钮为幽灵按钮 |
| **主按钮 / 次按钮** | 主：晨雪玻璃底 + 深蓝墨字（在浅底区）或月夜玻璃 + 星白字（在深底区），1px 霜白/苍青细边，右上切角 12px 作为签名；hover 提亮（border 苍青 + 内高光），active 下压 1px，focus-visible 2px 苍青环；disabled 降透明并保留可读文字；状态差异必须明显 |
| **章节卡（五章）** | 星序索引：左侧大序号 `01–05`（宋体/衬线，月银/苍青），右侧标题（宋体）+ 2–3 行简介（黑体）+ 标签（类型/尺寸/难度）+ 角色线小色点；整卡晨雪玻璃或夜色描边卡片；hover 星标亮起 + 边框变苍青；点击锚点或展开详情（可做 `<details>` 无 JS 展开） |
| **特性卡（战斗系统）** | 4–6 个，编辑式网格（3 列桌面 → 2 列平板 → 1 列手机）；每卡 = 小星/冰花图标（SVG）+ 标题 + 1–2 句说明；不使用厚重图标框和渐变图标；可用 1 个破格全宽条目讲「唯一开火链 / 单一真相」 |
| **数字条** | 以等宽数字展示可验证事实（五章 / 336 套件 / 11,578 断言 / 177 key·207 文件），小字号注释「截至 2026-12-31 全量门禁实测」；数字来自仓库实测，不虚构 |
| **画廊** | 编辑式瀑布流（2–3 列），图片 `loading=lazy` + `aspect-ratio` 占位防 CLS；点击打开原生 `<dialog>`（无 JS 回退到链接）；每图有中文 alt/说明；关闭按钮 + ESC + 焦点陷阱（原生 dialog 自带大部分） |
| **页脚** | 月夜玻璃；Lunar-Flare Studios 标识/署名；字体许可（SIL OFL 1.1：Source Han Serif/Sans、LXGW WenKai Lite 等）与素材声明；GitHub / Gitee 仓库链接；「© 2026 Lunar-Flare Studios」；不使用假备案号/假联系方式 |
| **状态与表格** | 不设表格；若需要标签/键值，使用 `dl` 语义；按钮/链接最小 44×44px 触控目标 |

**形状决策**：项目局外有「右上切角方角矩形」与局部斜向语言，局内则严格横平竖直。网页以**正文区正交、切角只做签名**——按钮与章节卡的右上切角、Hero 的主视觉切角窗；正文段落、阅读卡片保持正交；不整页斜排（Web 阅读与响应式下斜排会牺牲可读性）。

### 4.7 动效与交互

- **时长/缓动**：120–200ms（控件状态）；400–700ms（入场）；`cubic-bezier(0.16, 1, 0.3, 1)` 用于淡入上移；不使用弹簧/弹跳。
- **允许的动效**：Hero 星尘缓慢漂移（≤16 个粒子，20–40s，opacity/translate）；分区间距的 `opacity + translateY(8px)` 入场（`animation-timeline: view()`，不支持时用 IntersectionObserver 或直接显示）；按钮 hover 提亮/描边；章节索引高亮；画廊 dialog 淡入；锚点平滑滚动（尊重减少动效）。
- **禁止**：滚动劫持、自动轮播、无限循环旋转边框、自定义光标、自动播放音频/视频（如需，视频必须 muted + poster + 显式播放按钮 + 可暂停）、移动端视差、大范围 x/y 位移。
- **减少动效**：`@media (prefers-reduced-motion: reduce)` 关闭所有非必要动画与平滑滚动，保留最终状态（交叉淡入代替位移）。
- **键盘**：导航可 Tab、跳过链接（跳到主内容）、dialog 焦点管理、当前锚点 `aria-current`。

### 4.8 响应式与网格

- **断点建议**：`< 480`（小手机）、`480–767`（手机横/大手机）、`768–1023`（平板）、`1024–1439`（桌面）、`≥ 1440`（宽屏）。
- **网格**：12 列桌面（内容最大宽 1200–1280px，边距 32–48px）；8 列平板；4 列手机（边距 20px）；必要时用 CSS Grid `auto-fit / minmax`。
- **Hero**：桌面 7/5 或全宽背景 + 左侧文案；平板居中或下移；手机单列（标题 → 副标 → CTA → 主视觉在下方或作为全宽底图 + scrim）。使用 `min-height: 100svh` 处理移动浏览器地址栏。
- **章节卡**：桌面左索引右卡（双列）；手机纵向时间线（序号在上、卡在下）；不横向滚动卡片（若用轮播，必须是原生 scroll-snap + 可键盘操作，且默认焦点可见）。
- **字体/间距**：`clamp()` 流体排版；单位间距以 4/8px 阶梯；长文 `max-width: 68ch`。
- **图片**：`<picture>` AVIF/WebP + `width/height` + `sizes`；hero 图片桌面 ≤ 300KB（AVIF/WebP）；手机加载较小裁切；`object-position` 保证人物/星芒不被裁掉。
- **测试视口**：360×800、768×1024、1280×800、1440×900、1920×1080。

### 4.9 无障碍与性能门槛

- **WCAG 2.2 AA**：正文 4.5:1、大号文本/图标 3:1；不能只靠颜色传达（如难度标签要有文字）；可见 `:focus-visible`；`lang="zh-CN"`；`<main>`/`<nav>`/`<footer>` 地标；语义标题层级 h1→h2→h3 不跳级。
- **键盘与读屏**：全部功能可键盘到达；跳过链接；dialog 焦点陷阱与 ESC 关闭（原生 `<dialog>`）；图片有意义的 alt（装饰图空 alt）；按钮/链接有可访问名称；不把链接做成「点击这里」。
- **触控**：目标 ≥44×44px；按钮/导航间距足够；不依赖 hover 才能使用的内容。
- **对比度自检**：星白 on 夜渊、墨 on 晨雪实色；玻璃上的文字必须有 scrim/实底抽检；用工具检查 4.5:1。
- **动效**：`prefers-reduced-motion` 完全可用；无闪烁（<3Hz）。
- **性能预算**：首屏传输目标 ≤ 500KB（不含首屏主视觉大图；含字体/HTML/CSS/JS），总图片按需懒加载；LCP < 2.5s（4G），CLS < 0.1（所有图片/字体有占位/尺寸），INP < 200ms（几乎零 JS）；不要外部 CDN/字体请求；`content-visibility: auto` 可用于首屏外区块。
- **SEO**：唯一 `<title>`、`meta description`、`og:title/description/image`、`twitter:card`、canonical、`sitemap.xml`、`robots.txt`、favicon（可做苍星小图标）；图片 `alt`；`<html lang="zh-CN">`。

### 4.10 主题模式

- **v1 只做夜间主题**（夜渊底 + 晨雪玻璃卡）——与游戏氛围一致，也避免维护两套令牌。
- 颜色令牌按「语义两层次（基础色 + 角色）」命名，预留将来 light 模式（交换夜色/晨雪角色）；若要加，遵循「不要反转浅色模式」原则（重新设计层级而非简单反色）。

---

## 5. 信息架构与页面内容

### 5.1 站点地图

```text
/                              首页（单页长滚动）
  #story                       序章 / 一句话
  #chapters                    五章战役 · 星序索引
  #system                      战斗系统 / 内容工业化亮点
  #characters                  角色与三条角色线（可选，Phase 2）
  #gallery                     画廊
  #engineering                 幕后工程（可选，Phase 2/3）
  #play                        获取 / 源码运行 / 下载（Phase 3）
/footer                        字体许可、素材声明、仓库链接
```

- 单页优先：内容体量（5 章 + 系统 + 画廊）不需要多页；锚点即导航。
- 后续可加 `/chapters/<id>.html`（每章详情/剧本节选）与 `/changelog.html`（CHANGELOG 精华版），但不在 v1 范围。
- **URL 基路径**：`https://toasteroid.github.io/Genshin_chess/`；所有链接用相对路径（`./` 或 `index.html#chapters`），避免绝对根路径导致子路径部署 404。

### 5.2 首页模块清单（PRD）

| 顺序 | 模块 | 目的 | 内容来源 | 布局/说明 | 阶段 |
|---|---|---|---|---|---|
| 0 | **导航** | 快速定位 + 仓库入口 | 站点固定 | 吸顶月夜玻璃；锚点高亮；移动端折叠 | P1 |
| 1 | **Hero「诗篇」** | 3 秒说清「是什么 + 气质」 | 片名、tagline、开场诗（`opening_poem.json`）、官方主视觉 | 夜空背景 + 主标题（英文 + 中文）+ tagline + 双 CTA；十四行诗选句（霞鹜文楷） | P1 |
| 2 | **序章 / 一句话** | 价值主张：战棋 × Galgame 叙事 | README / 项目定位 | 三支柱：战棋规则、同场景叙事、可停可续存档 | P1 |
| 3 | **五章战役** | 展示内容规模与完成度 | **`campaign.json` 的 nodes（title/description/line/requires）** 生成 `site/data/chapters.json`；补充数据来自 `content_manifest.json` 与各关卡文档 | 星序索引时间线：`01–05` 大序号 + 标题 + 简介 + 标签；移动端纵向 | P1 |
| 4 | **战斗系统** | 让策略玩家感兴趣 | `doc/战棋战斗机制.md`、`ARCHITECTURE.md`、`§12` | 4–6 特性卡：唯一开火链、行动栈/反应、格掩体/探身、Hediff/三层属性、内容管线（数据驱动） | P2 |
| 5 | **角色与三条线** | 情感连接（可选） | `data/units`、立绘/头像资产、`campaign.json lines` | 三名角色线页签或卡片（沃雅妮莎线/薇斯纳线/奥黛塔线），用三条线识别色；角色立绘用现有正式立绘 | P2（可选） |
| 6 | **画廊** | 视觉证明 | 官方正式资产（Splash、背景、CG 分镜、UI 框架）或经批准宣传图 | 2–3 列瀑布流 + `<dialog>` 灯箱；每图有说明/alt | P2 |
| 7 | **幕后工程** | GitHub 受众/可信度（可选） | 全量门禁实测 336 套件/11,578 断言、章节隔离四道防线、177 key/207 文件 | 数字条 + 3 条短句 + 链接到仓库 docs | P2/P3 |
| 8 | **获取** | 明确如何开始 | `README.md` 快速开始（Godot 4.7+，打开 `game/` F5） | 「克隆仓库 → 用 Godot 4.7+ 打开 `game/` → F5」+ 仓库按钮；**当前没有预编译发行版时不放假下载按钮**；未来 Release 再替换 | P3 |
| 9 | **页脚** | 许可、署名、仓库 | 字体许可、素材声明 | 月夜玻璃；OFL 许可链接；Lunar-Flare Studios；GitHub/Gitee | P1 |

### 5.3 页面线框（示意）

桌面（≥1024px）：
```text
┌──────────────────────────────────────────────────────────────────────┐
│ [星标] 寂静的春天 / The Silent Spring     故事 五章 系统 画廊 幕后 获取  [GitHub] │
├──────────────────────────────────────────────────────────────────────┤
│ 英文片名（OFL 衬线）                                                    │
│ 寂 静 的 春 天            （右侧/背景：夜空主视觉 + 星尘，渐隐）              │
│ 2D 网格战棋 · 五个可玩章节 · 战棋 × Galgame 叙事                   │
│ [进入五章] [查看仓库]                                                    │
│ 「诗篇」一句（霞鹜文楷）                                                  │
├──────────────────────────────────────────────────────────────────────┤
│ 序章 / 三支柱（三列：战棋 × 叙事 × 存档）                                  │
├──────────────────────────────────────────────────────────────────────┤
│ 五章战役 · 星序索引                                                     │
│ 01 妖精村        [晨雪玻璃卡：简介 + 歼灭型 + 115×90]                      │
│ 02 贝特佳勒湖战役 [晨雪玻璃卡：简介 + 营救型 + 90×60]                      │
│ 03 军事演习·上    [晨雪玻璃卡：高难度 + 敌情简报]                          │
│ 04 军事演习·下    [晨雪玻璃卡：高难度 + MV 结尾]                          │
│ 05 复仇者们       [晨雪玻璃卡：三合一 150×50 + BOSS]                      │
├──────────────────────────────────────────────────────────────────────┤
│ 战斗系统（编辑式网格 3×2，含 1 个全宽破格块）                              │
├──────────────────────────────────────────────────────────────────────┤
│ 角色与三条线（Tab/三列）                                                 │
├──────────────────────────────────────────────────────────────────────┤
│ 画廊（2–3 列瀑布流，点击灯箱）                                           │
├──────────────────────────────────────────────────────────────────────┤
│ 幕后工程数字条 + 获取（克隆/Godot 运行）                                  │
├──────────────────────────────────────────────────────────────────────┤
│ 页脚：OFL 字体许可 / 素材声明 / GitHub / Gitee / © Lunar-Flare Studios     │
└──────────────────────────────────────────────────────────────────────┘
```

手机（<768px）：
```text
[片名小标]                                  [菜单 ≡]
────────────────────────────────────
夜空主视觉（上方或背景 + scrim）
英文片名
寂 静 的 春 天
一句话
[进入五章]  [查看仓库]
诗篇一句
────────────────────────────────────
序章三支柱（1 列）
五章（纵向：01 → 02 → 03 → 04 → 05）
系统（1 列卡）
画廊（1 列，懒加载）
获取（步骤）
页脚
```

### 5.4 五章数据表（来自 `campaign.json` / 关卡实测）

| # | 章（manifest title） | 关卡 id | 标题（campaign） | 玩法类型 | 地图 | 可玩证据 / 亮点 | 角色线色 |
|---|---|---|---|---|---|---|---|
| 01 | 妖精村的日常 | `fairy_village_01` | 妖精村 | 歼灭型教学（6 章剧本 + 尾声，3 波） | 115×90 | 出村 → 三段教学 → 三波敌人 → 心控演出→尾声；2 名可操作 | 沃雅妮莎 `#4AA8FF` |
| 02 | 贝特佳勒湖战役 | `betegale_lake_01` | 贝特佳勒湖战役 | 营救型（9 章剧本） | 90×60 | 80 名倒地幸存者 + 巡逻兵；抱人 → 撤离区 → 三档评价；固定种子生成可逐字节复现 | 沃雅妮莎 |
| 03 | 第一次军事演习·上 | `fairy_village_trainground` | 第一次军事演习·上 | 高难度特训（8 章剧本，3 波） | 115×90 | 5 人出战 + 训练假人/靶子 + 敌情简报（difficulty=hard） | 沃雅妮莎 |
| 04 | 第一次军事演习·下 | `fairy_village_trainground_2` | 第一次军事演习·下 | 高难度特训（8 章剧本，3 波）+ 结尾 MV | 115×90 | 5 人锁定出战；9 个技能；训练假人按章生成/回收；结局视频 `vol4_mv.ogv` | 沃雅妮莎 |
| 05 | 复仇者们 | `winter_palace_01` | 复仇者们 | 三合一单地图 150×50（7 章剧本，6 波） | 150×50 | 8 单位 / 19 个 vol5 技能；Inscribed 元帅 + BOSS 薇斯纳 Alter（4 回合固定行动循环 + 专属 BOSS 血条 UI）；灵能传送 | 沃雅妮莎 |

> **内容治理**：站点不要在 HTML 里手写这些简介——从 `campaign.json` 构建期生成 `site/data/chapters.json`（title/description/line/volume/requires），并附一个对齐 `campaign.json` 的校验脚本（见 §6.2）。简介长度很长时在页面做 2 行截断，展开查看全文（`<details>` 或 dialog）。

### 5.5 文案方向

- **语气**：克制、清冷、略带哀伤；与游戏开场诗、campaign 简介一致；不要营销腔、不要感叹号堆叠、不要虚假「年度大作」。
- **双语标签**：英文片名/小标作为视觉节奏；正文中文为主；可配短英文副标（如 THE SILENT SPRING / TACTICAL CHRONICLE）。
- **只写事实**：「五个可玩章节」「战棋 × Galgame 叙事」「Godot 4.7 · GDScript」「336 套件 / 11,578 断言 / 0 失败」均可追溯；不编造发行日期、销量、评测、平台（当前为单机 PC / Windows 源工程运行）。
- **CTA 诚实**：目前没有预编译可执行包时，主 CTA 是「查看五章」/「GitHub 仓库」，获取区给「克隆 + Godot 运行」步骤；不放假下载按钮。
- **章节文案来源**：`campaign.json` 各节点 `description`（较长，页面显示精简摘要 + 可展开全文），不得另写与原设冲突的剧情。

---

## 6. 技术实现方案（本轮不写代码）

### 6.1 技术选型

| 方案 | 评估 | 结论 |
|---|---|---|
| **纯静态 HTML + CSS + 原生 JS（零构建）** | 站点只有单页 + 少量交互（移动菜单、灯箱、章节展开）；无框架/CDN 依赖；仓库不引入 Node 构建链；GitHub Actions 只做上传；任何浏览器直接可看；维护成本最低 | **首选（v1）** |
| Astro（静态输出） | 组件化、Markdown 内容、图片优化好；但引入 npm 依赖与构建步骤，需要 Node 环境与依赖升级维护 | 以后若加博客/章节详情页/多语言再迁移 |
| Tailwind / React / 其他 | 需要构建；设计令牌完全可用原生 CSS 变量实现；插件推荐 html-tailwind 只是通用建议 | 不引入 |

- **CSS 组织**：单个 `site/styles.css`（或 `tokens.css` + `base.css` + `components.css`），全部颜色/间距/字体/动效时长用 `:root` 自定义属性；媒体查询用移动优先；`@supports` 处理 backdrop-filter 与 `animation-timeline`；`prefers-reduced-motion` 覆盖。
- **JS**：单个 `site/app.js`（< 5KB 压缩后）仅用于：移动菜单开合、导航锚点高亮、`<dialog>` 灯箱（可纯 HTML 用 `command`/`commandfor` 或 `showModal()`）、可选 IntersectionObserver 回退；所有内容与链接在无 JS 时仍可访问。
- **无框架、无 CDN、无分析/追踪脚本、无 Cookie**。

### 6.2 目录与内容同步

```text
site/
├─ index.html                 # 首页
├─ styles.css                 # 设计令牌 + 样式（或拆 3 个文件）
├─ app.js                     # 渐进增强（菜单/灯箱/锚点）
├─ data/chapters.json         # 构建期从 campaign.json 生成（不手改）
├─ assets/
│  ├─ keyart/                 # Hero 主视觉（AVIF/WebP，含来源）
│  ├─ chapters/               # 章节卡背景/插画（可选）
│  ├─ gallery/                # 画廊图（优化尺寸）
│  ├─ elements/               # 7 元素图标（复用/转换）
│  └─ decor/                  # 精确 SVG（苍星/冰花/切角线）
├─ fonts/                     # woff2 字体子集 + licenses/
├─ asset_manifest.json        # 网页资产登记（来源/job/sha256/许可）
└─ tools/sync_content.mjs     # 构建期生成 chapters.json（读取 game/data/campaign/campaign.json）
.github/workflows/pages.yml   # Actions：上传 site/ 到 Pages
```

- **内容单一真相**：`site/tools/sync_content.mjs` 只读 `game/data/campaign/campaign.json`（必要时读 `content_manifest.json` 的 title/levels 对应关系）生成 `site/data/chapters.json`；CI 在部署前运行它；另加一条守卫（类似 `test_doc_integrity.mjs` 的轻量 Node 检查）断言 `site/data/chapters.json` 与 `campaign.json` 同步、`chapters.json` 非空、无坏链接（遵守 §15.4 新面自带机械守卫）。注意：`game/` 不改动，生成脚本与校验脚本放在 `site/tools/`。
- **页面内数据引用**：`index.html` 可以直接内联生成的静态内容（零 JS 可读），也可以 JS `fetch('./data/chapters.json')` 渲染；为保证无 JS 与 SEO，**推荐构建期把章节 HTML 直接注入 `index.html`**（模板/Nunjucks 或简单占位符替换），`chapters.json` 作为数据副本与守卫对拍。具体在实施阶段决定。

### 6.3 部署（GitHub Pages）

- **方式**：GitHub Actions（官方 Pages 工作流）：
  1. `on: push: branches: [master], paths: ['site/**', '.github/workflows/pages.yml', 'game/data/campaign/campaign.json']`（也支持手动 `workflow_dispatch`）
  2. `actions/checkout` → （可选）运行 `node site/tools/sync_content.mjs` 与守卫 → `actions/configure-pages` → `actions/upload-pages-artifact`（path: `site`）→ `actions/deploy-pages`
  3. 权限：`contents: read`、`pages: write`、`id-token: write`；environment `github-pages`
- **仓库设置**（实施时由用户在 GitHub 仓库 Settings → Pages 确认）：Source = GitHub Actions；确认 `https://toasteroid.github.io/Genshin_chess/` 可访问。
- **备选**：若不想用 Actions，可把站点放到默认分支 `/docs` 目录并选 Deploy from a branch；但仓库已有 `doc/`（中文文档），新增 `docs/` 容易混淆，且 Actions 的路径范围更清楚——**推荐 Actions + `site/`**。
- **缓存与自定义域**：静态资源尽量带版本查询串或内容哈希；默认使用 github.io 域名；以后如需自定义域名（CNAME）需另评估 TLS/国内访问。
- **国内访问**：GitHub Pages 在中国大陆可能慢/不稳；本方案不承诺解决网络。字体/资源全部自托管、无外链，至少保证可用时无第三方失败点；如需，可在 Gitee 做镜像（单独评估，且注意仓库体积与 Pages 政策）。

### 6.4 资产来源与合规

| 资产 | 推荐来源 | 处理 |
|---|---|---|
| Hero 主视觉 / 章节主画 | 既有正式美术（Splash 背景、章节背景、开场诗画面）或经批准的 `game_material` 新生成图 | 优先复用；新美术走管线 + 人工审核（每步停等）+ 登记 job/sha256 |
| 章节卡插画/背景 | 游戏关卡背景（`game/assets/...` 现有正式资源）经授权复用 | 转 WebP/AVIF、裁切适配；登记来源 key 与许可 |
| 画廊 | 正式 CG/分镜（如 `doc/关卡说明/第一次军事演习-下/分镜素材/` 中的项目自有素材，正式评审后）或界面正式素材 | 大图优化；注意体积；登记来源；不混入测试截图 |
| 7 元素图标 | 游戏现有 7 元素图标（冰/水/风/火/雷/草/岩） | 可复用（128px PNG → WebP/SVG 视情况） |
| 装饰纹样 | 精确几何 SVG（苍星/冰花/切角线） | 手写/程序化精确几何允许；插画性整图必须管线生成 |
| 字体 | 思源宋体/思源黑体/霞鹜文楷（OFL）+ 英文 OFL 衬线 | woff2 子集 + 许可全文；HFPoet 核许可前不嵌入 |
| 截图 | 如确需实机画面 | 作为「正式宣传素材」单独批准与登记；遵守原文「测试截图不入库」的边界 |

### 6.5 SEO 与元数据

- `<title>`：`寂静的春天 / The Silent Spring — 2D 网格战棋`；`meta description` 60–120 字（含玩法、五章、Godot 技术栈）。
- OG/Twitter 卡片：`og:image` 1200×630（由主视觉裁切生成，另一张资产登记），`og:title/description/url/type=website`。
- `sitemap.xml`、`robots.txt`（单页也可只提供 robots 与 canonical）；`favicon.ico` / `icon.svg`（苍星小图标）。
- 语义化 HTML；图片 alt；链接外链 `rel="noopener"`。

### 6.6 与仓库纪律对齐

- **不碰游戏**：不修改 `game/`、不修改 `doc/` 既有文档的事实数字（如要顺手同步旧计数，另开文档同步提交，不与站点代码混）。
- **不改 Godot 项目根**：`site/` 位于仓库根，仅静态文件与 Node 小脚本；不在根目录创建 `.tscn/.gd/project.godot`。
- **新数据面/守卫**：`site/data/chapters.json` 是派生数据（唯一真相仍是 `campaign.json`），按 AGENTS §15.4 配一条机械守卫（构建前校验）；如果未来网页新增任何「手写内容数据」，必须登记来源与校验。
- **变更记录**：实施站点时，在 `CHANGELOG.md` 记录、在 `DECISIONS.md` 记录选型（如「网页用零构建静态方案」），并遵循一个提交一个契约（站点 feat 单独提交，不改游戏代码）。
- **提交卫生**：不提交 `node_modules/`、构建缓存、未登记临时截图；`site/assets` 的新美术有 `asset_manifest.json` 记录。

### 6.7 阶段计划与验收

| 阶段 | 内容 | 产物 | 验收 |
|---|---|---|---|
| **P0 基建** | `site/` 骨架、`pages.yml`、tokens.css、字体子集、favicon、`sync_content.mjs` | 能部署出「Hello」/空白风格页 | Actions 成功；URL 可访问；子路径资源无 404；守卫脚本通过 |
| **P1 首页核心** | 导航、Hero、序章三支柱、五章星序索引、页脚、响应式、减少动效 | 可对外展示的首页 | 360/768/1280/1440/1920 视口截图检查；键盘全流程；对比度抽检；Lighthouse a11y ≥ 95、性能 ≥ 85（移动）；无 console 错误 |
| **P2 内容扩展** | 战斗系统特性区、角色/三线（可选）、画廊灯箱、幕后工程、SEO 全套 | 完整首页 | 链接检查 0 坏链；图片全部有 alt/尺寸；灯箱键盘/ESC 可用；OG 预览正确；LCP/CLS/INP 达到预算 |
| **P3 获取与发布** | 获取/运行步骤、Release 占位（无则明确说明）、sitemap/robots、最终文案审校 | 发布候选 | 用户审阅文案与视觉；0 个「假按钮」；所有数量与仓库实测一致 |
| **P4 质量收口** | 全视口/多浏览器（Chrome/Edge/Firefox/Safari 尽量）、axe 扫描、性能压测、文档同步（CHANGELOG/DECISIONS） | 正式上线 | 验收清单全勾；回滚方案（Actions 重新部署上一版）明确 |

### 6.8 风险与待确认项（不阻塞本轮设计）

1. **HFPoet 授权**：公开站上线前必须核对；未核对时英文标题用 OFL 衬线替代（保留将来替换的 CSS 变量）。
2. **Hero 主视觉**：是否复用现有 Splash/背景，还是用 `game_material` 新生成一张（需你批准提示词方向与预算，按人工审核每步停等）。
3. **是否展示实机截图/视频**：当前仓库约定不存测试截图；如需实机画面，作为正式宣传素材单独审批与登记（视频可选，带 poster + 明确的播放按钮）。
4. **下载方式**：目前是 Godot 源工程；是否计划提供 Windows 构建的 Release 包（会影响「获取」区文案与文件托管位置——GitHub Releases 较合适）。
5. **页面范围**：v1 单页是否足够；是否需要章节详情页、更新日志页、多语言（英/日）版本。
6. **国内访问**：GitHub Pages 的可达性；是否同步 Gitee 镜像。
7. **是否公开 UI 设计文档**：可在站点「幕后」链接仓库文档；或不出站外链接。

---

## 7. 参考与依据

### 7.1 项目内文档（事实来源）

- [AGENTS.md](AGENTS.md)（§0.3 素材管线、§12/§13 内容工业化、§15 禁止平行系统）
- [DEVELOPMENT.md](DEVELOPMENT.md)、[BUILD.md](BUILD.md)、[CONVENTIONS.md](doc/20261130_2251/CONVENTIONS.md)
- [UI_Galgame风格基准与苍星冰花设计规范.md](doc/UI部分专题/UI_Galgame风格基准与苍星冰花设计规范.md)（苍星冰花母题、色板、两种材质、字体）
- [战斗内UI视觉规范_晨雪玻璃_横平竖直.md](doc/UI部分专题/战斗内UI视觉规范_晨雪玻璃_横平竖直.md)（硬性视觉规则与 Token）
- [局内战斗UI深色三线迁移清单.md](doc/UI部分专题/局内战斗UI深色三线迁移清单.md)（三线色板）
- [局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md](doc/UI部分专题/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md)（浅烟玻璃参数）
- [UI色块过渡与场景融合_行业调研与解决方案.md](doc/UI部分专题/UI色块过渡与场景融合_行业调研与解决方案.md)（晨雪雾化玻璃三层表面系统、Scrim）
- [Galgame中文字体替换说明.md](doc/UI部分专题/Galgame中文字体替换说明.md)（字体分工与 OFL 许可）
- [Galgame式UI排布研究与选关页重排方向.md](doc/UI部分专题/Galgame式UI排布研究与选关页重排方向.md)（星序索引、排布语法）
- [局外UI定制资产目标清单.md](doc/UI部分专题/局外UI定制资产目标清单.md)、[选人页面UI改造_调查与方案预览.md](doc/UI部分专题/选人页面UI改造_调查与方案预览.md)、[开幕欢迎页_Splash技术规范与素材清单.md](doc/UI部分专题/开幕欢迎页_Splash技术规范与素材清单.md)
- [README.md](README.md)、[doc/20261130_2251/README.md](doc/20261130_2251/README.md)、[ARCHITECTURE.md](doc/20261130_2251/ARCHITECTURE.md)
- `game/data/campaign/campaign.json`、`game/data/content_manifest.json`、`game/data/ui/ui_asset_catalog.json`、`game/data/ui/typography.json`、`game/data/ui/opening_poem.json`
- 各章手测清单：`doc/关卡说明/妖精村/手测清单.md`、`doc/关卡说明/贝特佳勒湖战役/手测清单.md`、`doc/关卡说明/第一次军事演习-上/手测清单.md`、`doc/关卡说明/第一次军事演习-下/手测清单.md`、`doc/关卡说明/复仇者们/手测清单.md`

### 7.2 外部调研（2026-12-31 检索）

- Web Design Trends 2026: Glassmorphism, Bento Grids & More — https://theplusaddons.com/blog/web-design-trends-2026/
- A Taxonomy of Web Design Styles（ai-web-design-codex）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/design-styles-taxonomy.md
- Web Design Trends 2025-2026（同一仓库）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/trends-2025-2026.md
- UI Style Catalog（absolute-ui）— https://github.com/dhruvjainin/absolute/blob/main/skills/absolute-ui/references/style-catalog.md
- Game Landing Page Examples: Patterns That Convert — https://flockbay.com/blog/game-landing-page-examples/
- Apple Design (HIG + Liquid Glass edition) — https://skillhub.360.com/skills/sudewajay/apple-design-skill/apple-design（玻璃材质与无障碍参考）

### 7.3 本地插件

- `dsh-ui-ux-pro-max`（`github:ChenYiming-aaa/dsh-ui-ux-pro-max`，dshbase 已验证 ★9）— 安装于本机 `desktop` profile；本次已调用 `design_recommend` / `design_search`（详见 §2）。

---

## 8. 下一步建议（待你确认后进入实施）

1. 确认本设计方向「晨雪星序 · Night-Frost Editorial」与页面范围（单页 v1）；
2. 确认 Hero 视觉策略：复用现有正式美术 vs 用 `game_material` 新生成（若新生成，按人工审核每步停等）；
3. 确认是否提供 Release 包/下载，「获取」区按实际情况定稿；
4. 实施 P0/P1（另开一轮，按 §6.7 验收）；
5. 顺手同步旧文档里的过时数字（AGENTS §0.1 / README / BUILD.md），但不与站点代码混在同一提交。
