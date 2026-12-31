# GitHub Pages 设计方案（v2 · 科技极客风 + 网页 Splash）

> 状态：**设计方案 v2（2027-01-01 修订；本轮不写任何网页代码）**。
> 修订说明：v1 的「晨雪星序 · Night-Frost Editorial」（以晨雪玻璃 / 书卷 / 思源宋体 / HFPoet 为主）按用户 2027-01-01 口径**整体推翻重定**：
> ① 站点采用**科技风格**，凸显**单人工作室的极客精神**；② **HFPoet 不合适**，退出网页方案；③ 新增**进入网页时的 Splash**。
> 本次只改 GitHub Pages 的设计方案，**不改游戏本体 UI 与任何 `game/` 内容**。
> 依据：项目内 `doc/UI部分专题/`（色板/母题/素材清单/字体许可）+ 本地 `dsh-ui-ux-pro-max` 设计库 + 联网风格调研（见 §8）。
> 约束：遵守 `AGENTS.md`（§0.3 素材管线、§12 规则公用/内容私用、§15 禁止平行系统、§8 依赖与边界）与 `CONVENTIONS.md`；不改 `game/`，不在仓库根创建 Godot 项目文件。

---

## 0. 结论速览（TL;DR）

| 项 | 结论 |
|---|---|
| **推荐风格** | **「寒霜终端 · FROST TERMINAL」** = Terminal CLI / 构建日志语法（等宽、网格、编号、可验证数据） × Dark Mode 深色电影层次 × 游戏「夜渊—深霜—苍青—星霜」色相与霜电路母题 |
| **一句话** | 把 GitHub Pages 做成**一个人的工作室的启动终端 / 构建日志**：深夜蓝屏、1px 蓝图网格、等宽构建信息、苍青信号光；用真实项目数据（5 章、336 套件、11,578 断言、317 个 GDScript）讲极客精神，不演黑客、不堆霓虹。 |
| **核心气质** | 单人工作室 × Godot 4.7 × 战棋 × Galgame 叙事；「Built in public」——每一条数字都可回溯到仓库；第一人称但克制、专业。 |
| **弃用（v1）** | 晨雪玻璃浅色卡片、书页/卷宗/斜向排版、思源宋体主标题、**HFPoet**（永久退出网页方案，不下发、不转图、不用作标题） |
| **保留（游戏资产）** | 夜渊 `#07182B` / 深霜 `#12314D` / 苍青 `#7FD4FF` / 星白 `#F4FBFF` / 月银 / 霜薄荷 / 微金 色相体系；三线识别色；思源黑体（OFL）；霞鹜文楷 Lite（仅游戏引文/诗篇小块，OFL）；游戏正式美术（章节背景、CG、Splash 主视觉、7 元素图标）作为内容素材 |
| **字体（网页）** | 中文/标题/正文：**Source Han Sans CN**（思源黑体，OFL）；英文/标签/数字/代码：**JetBrains Mono**（OFL）；游戏引文/诗篇（可选小面积）：**LXGW WenKai Lite**（OFL）。最多 3 族，全部自托管 woff2 子集 + 许可文件 |
| **网页 Splash** | **必做：终端启动序列 `BOOT SEQUENCE`**，约 **2.4s**（移动端 ~1.9s），**任何点击/按键/ESC 可跳过**；每个浏览器会话只播一次；带 hash 深链接自动跳过；`prefers-reduced-motion` 直接跳过；DOM/CSS 实现、不挡内容、不拖 LCP；详见 §5 |
| **站点形态** | 单页长滚动 + 锚点导航；「幕后/工作室」升为一等区块；`site/` + GitHub Actions 发布；零构建、无外部 CDN/追踪 |
| **站点地址** | `https://toasteroid.github.io/Genshin_chess/`（子路径部署，全部相对路径） |
| **内容单一真相** | 五章数据从 `game/data/campaign/campaign.json` 构建期生成 `site/data/chapters.json`；数字事实统一放 `site/data/facts.json`（带 `measured_at`），Splash 与统计条共用，不在页面各处手抄 |
| **无障碍 / 性能底线** | WCAG 2.2 AA（对比度 ≥ 4.5:1、可见焦点、`prefers-reduced-motion`）、LCP < 2.5s、CLS < 0.1、INP < 200ms；每屏 ≤2 个主动效；扫描线/噪点不压正文 |

---

## 1. 本项目 UI 设计风格调研（事实基础，v2 重新校准关系）

来源：`doc/UI部分专题/` 下 19 份文档 + `game/data/ui/` 配置 + `game/data/ui/ui_asset_catalog.json`（177 key / 207 文件，含来源与 sha256）。游戏内 UI 已全部完成并冻结，网页只**取用其资产与色相语言**，不修改游戏 UI。

### 1.1 游戏本体两套子系统

| 子系统 | 覆盖范围 | 关键词 |
|---|---|---|
| **局外 Galgame 界面** | 启动图 → Lunar-Flare Studios Splash → 十四行诗开场（`opening_poem`，42s，可跳过）→ 主页、选关、继续游戏（存档 50 槽）、设置、图鉴、选人/出击准备 | 晨雪玻璃 + 星序索引书页（1728×920）+ 结霜画框 + 斜向排版 + 右上切角卡 |
| **局内战斗 UI** | `BattleScene` HUD、技能条、任务面板、波次条、台词框、结算页、暂停菜单、BOSS 血条 | 深色三线玻璃（沃雅妮莎 / 薇斯纳 / 奥黛塔）+ 动态玻璃花边 + **横平竖直** |

- 三线色（`BattleStyle.GLASS_PALETTES` 浅烟玻璃参数）：沃雅妮莎 tint `#406B8F`（accent `#7FD4FF`）、薇斯纳 tint `#3D6B57`（accent `#6FE0B0`）、奥黛塔 tint `#5C4A80`（accent `#C78BFF`）；`tint_strength 0.32`、`glass_floor 0.18`、`blur_px 11`。
- 游戏开场是「Godot 启动图 → Lunar-Flare Studios 2.6s 可跳过 Splash → 十四行诗 42s 可跳过 → 主页」；网页 Splash 取「工作室启动片段」的叙事位置，但**改成 2.4s 科技终端启动**、不播 BGM、不抄十四行诗长动画。
- 游戏内正式字体（`game/data/ui/typography.json`）：英文 HFPoet（**许可待核对**，网页不用）、中文标题思源宋体 SemiBold、全局默认思源黑体 Regular、诗篇/旁白 LXGW WenKai Lite、血条数字 Cambria Math。三款 OFL 字体许可文件在 `game/assets/fonts/licenses/`。

### 1.2 从游戏 UI 继承与转译（v2 口径）

| 项目 | 游戏内原貌 | 网页 v2 取用方式 |
|---|---|---|
| **色相体系** | 夜渊 `#07182B`、深霜 `#12314D`、苍青 `#7FD4FF`、星白 `#F4FBFF`、月银 `#C7D8E8`、苍紫 `#BAC9FF`、霜薄荷 `#C8F2EF`、微金 `#F4E5B1` | **继承色相**用于深色科技底与状态色；不继承「晨雪浅色玻璃阅读卡片」——网页正文改用深色终端面板 |
| **母题** | 苍星（四/八芒星）、六瓣冰花、纤细霜枝；「苍星落入冰花」 | **转译为科技母题**：苍星 → 节点标记 / 坐标十字 / 光标；冰花 → **霜电路 / 六角晶格走线**；霜枝 → 45°/90° 电路走线；见 §4.5 |
| **材质** | 月夜玻璃（深色菜单条）、晨雪玻璃（浅色阅读面）、局内动态玻璃 | 只保留**深色玻璃**（网页称「霜面玻璃 / 终端面板」），加 1px 蓝图网格与角括号；不再使用浅色晨雪大面板作为站点主表面 |
| **版式** | 局外书页/书脊/星序索引/斜向切角；局内横平竖直 | 保留「索引编号（01–05）+ 横平竖直 + 细线」；**去掉书卷、书脊、斜向排版**，改成「终端窗口 + 任务索引列表 + 蓝图网格」 |
| **字体** | 思源宋体/黑体、霞鹜文楷、HFPoet | **思源黑体（主）+ JetBrains Mono（英数/标签）+ 霞鹜文楷（仅游戏引文）**；**不用 HFPoet、不用宋体作主标题** |
| **动效** | 克制、有唯一出口、可测 | 继承克制：≤2 主动效/屏、`prefers-reduced-motion`、无滚动劫持；Splash 为唯一一个「开场序列」 |
| **素材规则** | 插画性 UI 美术 `game_material` 整图生成，禁止手拼；精确几何允许矢量；文字不烘图；资产清单登记 | 网页同规则：主视觉/Hero 插画/OG 图若新做走 `game_material` 人工审核管线并登记；霜电路/网格/星点/角括号等**精确几何**用 SVG/CSS；网页文字一律 HTML |

### 1.3 原始色板参考（游戏已批准 Token）

| 名称 | 色值 | 网页 v2 用途 |
|---|---|---|
| 夜渊 | `#07182B` | 深色底/主表面基底 |
| 深霜 | `#12314D` | 抬升层、终端面板 |
| 苍青 | `#7FD4FF` | 信号色：链接、hover、焦点环、进度、星点（面积 ≤10%） |
| 星白 | `#F4FBFF` | 主文字（夜渊上对比 > 14:1） |
| 月银 | `#C7D8E8` | 次文字 |
| 苍紫 | `#BAC9FF` | 低饱和辅助高光（星轨/次强调，≤5%） |
| 霜薄荷 | `#C8F2EF` | 冰花/晶格极浅线色 |
| 微金 | `#F4E5B1` | 极少量：版本徽章/选中星芯（≤5%） |
| 深红 | `#6E1B24` / `#8E2A34` | 高难度/危险标签（不占大面积） |
| 语义色 | 我方 HP 绿 / 敌方 HP 红 / 护盾银白 / 护甲银 / 金数字 | 只用于游戏画面相关说明，不改造 |

配比：约 60% 夜渊/深霜 + 30% 星白/苍青 + 10% 月银/苍紫/霜薄荷；微金 ≤5%。

---

## 2. 插件、设计库与美学库调研

### 2.1 插件安装记录（已装、已验证）

- 插件：`dsh-ui-ux-pro-max` **v1.5.1**（★9，已验证；基于开源 ui-ux-pro-max-skill 优化：89 种设计风格、194 个调色板、74 组字体搭配、141 条 UX 规范、25 种图表类型、22 个技术栈；提供 `design_recommend` / `design_review` / `design_search`，离线可用、中文优先、零网络依赖）。
- 安装命令：`dsh plugin --profile desktop add github:ChenYiming-aaa/dsh-ui-ux-pro-max`
- 验证：`~/.dsh/profiles/desktop/package.json` 已加入依赖与 `dsh.profile.bundles`；本会话已成功调用其三个工具。

### 2.2 设计库对「科技极客风」的结果与取舍

本轮用「科技风格 / 极客 / 单人独立游戏工作室 / 官网 / 终端 / 命令行 / 深色 / 赛博 / 开发者 / 极简」（variance 7 / motion 6 / density 5）重新查询：

| 设计库结果 | 内容 | 我们的取舍 |
|---|---|---|
| `terminal-cli-mobile`（Terminal CLI） | terminal、CLI、monospace、ascii、command line、developer、scanline、blinking cursor；适合开发者工具/极客文化/科幻 noir | **采用语法**：等宽标签、命令行片段、构建日志、`[ 01 ]` 编号、闪烁光标（克制）。**不采用** Matrix 绿黑、满屏 ASCII 花字、每处闪烁光标 |
| `cyberpunk-ui` | Neon、glitch、scanline、HUD、terminal fonts | **仅取 HUD 角括号/信号光**；**不用** glitch 抖动、霓虹紫粉、故障字（可读性与「不演黑客」原则） |
| `modern-dark-cinema-mobile` | 深色电影感、环境光、玻璃、深黑底 | 取深色层次与环境光；不采用移动端 RN/haptics 与紫色 accent |
| `dark-mode-oled` | 纯黑 + 霓虹 | 不采用纯黑大底（项目夜渊是蓝墨夜色 `#07182B`，不是 `#000`） |
| 通用配色 | `Coding Bootcamp`：slate `#020617` + 绿 `#22C55E` | **不采用**——沿用项目夜蓝/苍青色相；终端绿只作「通过/状态」点缀 |
| 字体（库推荐） | Minimalist Portfolio：Archivo + Space Grotesk | 不直接采用；网页中文必须解决中文覆盖，采用思源黑体 + JetBrains Mono |

**结论**：以 `terminal-cli-mobile` + `modern-dark-cinema` 的克制部分做骨架，套上项目自己的夜蓝/苍青色相与霜电路母题，形成「寒霜终端」。

### 2.3 美学库查询（如实说明）

已按工具要求查询用户美学库（`style` 与 `theme`，关键词：科技 / 极客 / 终端 / 赛博 / 深色 / 单人工作室）：库内仅有 1 条美学风格，**无匹配项**；因此没有可复用条目，本轮以项目 UI 文档 + 设计库 + 联网调研为依据，未编造美学库资产。

---

## 3. 主流前端 UI 风格联网调研（科技极客子集）

### 3.1 关键趋势与原则（来源见 §8）

1. **趋势是点缀层**：品牌色与字体稳定 3 年以上；动效/小趋势随周期变化。
2. **少而准的动效**：每屏 1–2 个关键动画；过多动画提高感知摩擦；不劫持滚动（scroll hijacking 普遍被认为「坏掉」）。
3. **CSS 优先**：`animation-timeline: scroll()/view()` 走合成线程、零 JS；JS 滚动监听易拖垮移动端 LCP/CLS。
4. **`prefers-reduced-motion` 是底线**：视差/大幅位移最易触发不适；用交叉淡入代替，不是删功能。
5. **性能即设计**：LCP < 2.5s、INP < 200ms、CLS < 0.1。
6. **无障碍是硬门槛**（WCAG 2.2 AA：4.5:1 正文、3:1 大号/UI、可见焦点、键盘可达）。
7. **暗色靠「背景提亮层级」而不是阴影**；不要照搬浅色阴影逻辑。
8. **避免模板感**：紫渐变 + 星光图标 + 通用玻璃 SaaS 首页已是「AI 启动页」陈词；极客风要用**真实内容、真实数据、真实构建记录**撑起来，而不是贴几行假终端字。
9. **Terminal 风格的可用性风险**（设计库明确警告）：容易牺牲可读性与亲和力；对策——正文不用 mono 满屏、行宽 ≤ 70ch、终端块只做标签/数据/代码/日志、必须有高对比与足够字号。
10. **Splash 最佳实践**（从设计库 UX 规则与社区实践归纳）：每个会话只播一次；必须可跳过；控制在 2–3 秒；不得阻塞内容或造成布局跳动；`prefers-reduced-motion` 简化/跳过；不要每次刷新重复播放（用户社区明确抱怨刷新重播与「闪一下」）。

### 3.2 候选风格对照

| 候选 | 适配度 | 结论 |
|---|---|---|
| **Terminal CLI / 终端极客** | 高：单人工作室、开源仓库、336 套件构建日志天然就是内容 | **主骨架**：终端语言、mono 标签、编号、日志块、光标 |
| **Cyberpunk UI（霓虹/故障）** | 中：容易俗气与伤可读性，且项目色板不是霓虹紫粉 | **限用**：仅角括号 HUD / 少量信号光；不用 glitch、不用霓虹紫 |
| **Dark OLED / 纯黑霓虹** | 中：对比强但缺层次；项目不是纯黑 | **不采用**，用 `#07182B` 深蓝夜色 |
| **Modern Dark Cinema / 深色玻璃** | 高：夜空、玻璃、环境光适合游戏叙事与画廊 | **做层次**：深色玻璃面板 + 低饱和环境光 + scrim |
| **Editorial / Magazine（v1）** | 中：书卷感与游戏叙事契合，但与「科技极客」方向冲突 | **退役**，只保留其中的索引编号/留白/细线纪律 |
| **Bento Grid** | 中：模板化，可做统计条/特性卡 | **少量使用**（工程数据/特性），用日志条与列表打破网格 |
| **Brutalism / Neo-Brutalism** | 低：粗糙块面与游戏审美冲突 | 不采用 |
| **Swiss / Minimal** | 中：可作留白纪律 | 融入，不单独成风 |

**选定**：**「寒霜终端 · FROST TERMINAL」**（Terminal CLI × Dark Cinema × 游戏霜星色相）。

---

## 4. 视觉设计系统（科技极客）

### 4.1 设计原则（按优先级）

1. **真实极客**：终端里的每一行都来自仓库事实或真实构建数据（`facts.json` / `chapters.json` / 帧号/日期）；**不写假黑客入侵、假告警、假「ACCESS GRANTED」**。
2. **单人工作室第一人称**：文案用「我 / 这个仓库 / 这台机器」，克制、专业、可验证；不虚构团队、办公室、发行日期或评测。
3. **深色蓝夜为底**：蓝墨夜色（夜渊/深霜）+ 苍青信号 + 霜白文本；高对比第一，玻璃与发光第二。
4. **终端是语法，不是皮肤**：mono 只做标签/数据/代码/状态；正文用思源黑体保证中文长读舒适；行宽 ≤ 70ch。
5. **细线与留白**：1px 网格/描边、角括号、十字节点；装饰只贴边/在角，不压正文；一屏母题 ≤2 种。
6. **动效克制**：≤2 主动效/屏；只动 `transform/opacity/filter`；`prefers-reduced-motion` 全量回退；不劫持滚动、不自定义光标、不自动音频。
7. **可验证的完成**：每个阶段有验收（构建、Lighthouse、对比度、键盘、移动端视口、链接）。

### 4.2 色彩系统（Web Token）

```css
:root {
  /* 夜色底（项目夜渊色相） */
  --bg-void: #040912;      /* 最深背景（Splash / Hero 边角） */
  --night-0: #07182B;      /* 主背景 */
  --night-1: #0A1F36;      /* 抬升层 */
  --night-2: #12314D;      /* 面板 / 终端窗口 */
  /* 文字 */
  --star-0: #F4FBFF;       /* 主文字 */
  --star-1: #C7D8E8;       /* 次文字 */
  --muted: #7A93AA;        /* 弱文字（≥4.5:1 on --night-0） */
  --star-2: #BAC9FF;       /* 辅助高光 */
  /* 信号色 */
  --signal: #7FD4FF;       /* 苍青：链接 / hover / 焦点 / 进度 / 星点 */
  --signal-strong: #2F7BFF;/* 仅小面积可点击强调 */
  --ok: #6FE0B0;           /* 终端绿：通过 / 成功 / 在线（来自薇斯纳线） */
  --warn: #F4E5B1;         /* 微金：警示 / 版本 / 选中（≤5%） */
  --err: #FF7A8A;          /* 错误（终端可读红，对比 ≥4.5:1） */
  --danger-ink: #6E1B24;
  --danger-line: #8E2A34;
  /* 线 / 网格 / 表面 */
  --line: rgba(127, 212, 255, 0.22);
  --line-strong: rgba(127, 212, 255, 0.48);
  --line-soft: rgba(244, 251, 255, 0.12);
  --grid: rgba(127, 212, 255, 0.07);
  --panel-top: rgba(12, 36, 60, 0.78);
  --panel-bottom: rgba(7, 24, 43, 0.62);
  --panel-solid: #0A1A2C;  /* 无 backdrop-filter 回退 */
  --panel-border: rgba(244, 251, 255, 0.14);
  --glow: rgba(127, 212, 255, 0.18);
  /* 三线识别色（章节/角色） */
  --line-vodyanitsa: #4AA8FF;
  --line-vesna: #6FE0B0;
  --line-odette: #C78BFF;
  /* 尺寸 / 圆角（偏硬朗） */
  --radius: 8px;
  --radius-sm: 4px;
  --border: 1px solid var(--panel-border);
  --shadow: 0 16px 40px rgba(2, 8, 18, 0.45);
  --font-mono: "JetBrains Mono", ui-monospace, SFMono-Regular, Consolas, monospace;
  --font-cn: "Source Han Sans CN", "Noto Sans SC", "Microsoft YaHei", sans-serif;
  --font-kai: "LXGW WenKai Lite", "LXGW WenKai", cursive;
}
```

- **对比度**：`--star-0` on `--night-0` ≈ 15:1；`--star-1` on `--night-0` ≈ 11:1；`--muted` on `--night-0` ≈ 5.5:1（仅次文字，不小于 14px）；`--signal` on `--night-0` ≈ 10:1；`--ok` / `--err` / `--warn` 同样需 ≥4.5:1。
- **比例**：60% 夜渊/深霜 + 30% 星白/苍青 + 10% 月银/辅色；终端绿/琥珀/错误红只做状态，不铺面。
- **渐变/光晕**：只做低透明径向环境光（`radial-gradient`，≤18% alpha）与扫描线（≤3% alpha，仅 Hero，不压正文）。

### 4.3 字体系统（Web；HFPoet 退役）

| 角色 | 字体 | 规格 | 备注 |
|---|---|---|---|
| 网页中文主标题 | **Source Han Sans CN Bold/Heavy**（思源黑体） | `clamp(40px, 7.5vw, 92px)` / 1.05，字距 0.02em | 不再用思源宋体做站点主标题 |
| 分区标题 / 章节标题 | Source Han Sans CN Bold | `clamp(26px, 3.6vw, 40px)` / 1.2 | |
| 正文 / 导航 / 按钮 | Source Han Sans CN Regular / Medium | 16–18px / 1.75（移动 16px） | 长文 `max-width: 70ch` |
| 英文片名 / eyebrow / 标签 / 数字 / 代码 | **JetBrains Mono**（OFL） | 标签 11–13px、`letter-spacing: 0.12–0.28em`、`text-transform: uppercase`；代码 13–14px / 1.65 | 英文主标题用 JetBrains Mono Bold（全大写 + 字距），或与中文标题组成上下组合 |
| 游戏引文 / 开场诗节选 | **LXGW WenKai Lite**（OFL） | `clamp(18px, 2.2vw, 24px)` / 1.9 | **仅**用于「诗篇/台词」引用块（≤2 处），把游戏的叙事温度带进终端 |
| **HFPoet** | — | **不再使用** | 许可待核对 + 气质不匹配科技极客；不下发、不转图、不用于 OG 图 |

- **最多 3 族**：思源黑体 + JetBrains Mono + 霞鹜文楷（可选）；不引入额外网络字体。
- **自托管**：woff2 子集（中文标题 700、正文 400/500；JetBrains Mono 400/700）；`font-display: swap`；只 preload 首屏关键字体；许可文件正文放 `site/fonts/licenses/`（SIL OFL 1.1，保留版权声明）。
- **文字不烘图**：所有标题/标语为 HTML 文本（可搜索/读屏/复制）。

### 4.4 材质与表面（网页实现）

| 表面 | 用途 | 规格 |
|---|---|---|
| **终端底（夜渊）** | 全站底 | `--bg-void → --night-0` 渐变 + 低透明径向青光 + **1px 蓝图网格**（CSS `background-image: linear-gradient(...)`，每 32/48px，alpha ≈0.07，遮罩在区块边缘渐隐） |
| **霜面终端面板** | 章节行、系统卡、统计条、代码块、页脚 | `linear-gradient(180deg, var(--panel-top), var(--panel-bottom))` + `1px solid var(--panel-border)` + 内 1px 上高光 `rgba(244,251,255,.10)`；`backdrop-filter: blur(12px) saturate(1.05)`（`@supports` 回退 `--panel-solid`）；`border-radius: 8px`；不用大面积圆角（v1 的 16px/晨雪浅色退役） |
| **HUD 角括号** | 卡片/终端窗口四角 | 精确 SVG 或 CSS 伪元素：1px 苍青/霜白 L 形线段（12–16px），**只做四角，不环绕整卡**；hover 时角线加亮 |
| **代码/日志块** | 「幕后」终端片段、运行步骤、章节数据样例 | 比面板更暗（`#050D18`）+ 细网格背景 + JetBrains Mono 13–14px + 语法色只用信号色/绿/琥珀/月银，行号/提示符用 `--muted` |
| **Scrim** | 图片上文字 / 画廊说明 / Hero 底部 | 垂直渐变 `rgba(4,9,18,0) → rgba(4,9,18,.86)` 或左侧渐变；保证图片上文字 4.5:1 |
| **焦点环** | 键盘导航 | `outline: 2px solid var(--signal); outline-offset: 2px`；深底统一 |
| **扫描线 / 噪点（可选）** | 仅 Hero 背景 | `repeating-linear-gradient` 1px/4px、alpha ≤0.03 或 SVG noise；`pointer-events:none`、`aria-hidden`；`prefers-reduced-motion` 下静止；不叠在正文/代码上 |

**明暗层级（三档）**：`--bg-void/--night-0`（底）→ `--night-1/--night-2`（抬升 / 终端面板）→ 代码块（最暗实底）。不叠超过两层玻璃；不在玻璃上再盖玻璃。

### 4.5 母题与图形语言

- **霜电路（主纹）**：从「冰花 / 霜枝」转译——1px 走线，只用 45°/90° 折线；分叉节点用 4px 空心圆或苍星小十字；走线只出现在页面边缘、卡片角部、区块分隔处，**不穿过正文**。
- **六角晶格（辅纹）**：冰花六瓣 → 六边形细线网格 / 冰晶对称线稿；用于 Splash 中心纹章、Polaroid 式图片角标、背景局部（alpha ≤0.12）。
- **苍星节点 / 坐标十字**：四芒星简化为精确 SVG（2 长 2 短 + 中心菱形），可作 favicon、列表项目符号、选中态；八芒星仅作 Splash/OG 的大徽记。
- **终端记号**：`[ 01 ]` 索引号、`//` 注释、`>` 提示符、`BLOCK` 光标（500ms 闪烁，仅限 Splash / 少量标题，不遍屏）、`status: ok`、`v2026.12` 版本标签、坐标 `SECTOR 01-A`（仅装饰性，不伪造数据）。
- **允许手工/矢量**：上述精确几何（网格、走线、角括号、星点、晶格）用 SVG/CSS；**插画性整图**（Hero 主视觉、OG 图、章节主画）若新做必须走 `game_material` 整图提示词管线（人工审核、每步停等、登记 job/候选/sha256）。
- **禁止**：glitch 抖动字、随机二进制雨、假终端「ACCESS GRANTED / HACKING」、Matrix 绿黑、霓虹紫粉、3D 写实冰晶/金属、粗描边、满屏装饰、把文字烧进图。

### 4.6 组件规格

| 组件 | 规格 |
|---|---|
| **顶部导航** | 吸顶 64px；深色玻璃（`blur(12px)`）+ 底部 1px 线；左：`◈ LUNAR-FLARE` 字标 + mono `/ SILENT SPRING`；中：`01 战役 / 02 系统 / 03 画廊 / 04 幕后 / 05 获取`（mono 小号，当前项苍青 + 下划线/角标）；右：`GITHUB ↗` 幽灵按钮；移动端折叠为 `MENU [≡]` 全屏终端菜单 |
| **Hero** | 桌面 2 列：左侧 `[ SOLO STUDIO // GODOT 4.7 ]` mono eyebrow → 中文主标题「寂静的春天」思源黑体 Bold → 英文片名 `THE SILENT SPRING` JetBrains Mono（全大写、宽字距）→ 一句 tagline → CTA 主按钮 `[ 01 ] 查看五章战役` + 次按钮 `[ 02 ] 源码 ↗`；右侧/背景：深色主视觉 + 角括号 HUD 框 + 扫描线 + 坐标/状态微标签（`STATUS: PLAYABLE`, `CHAPTERS: 05`）。若主视觉未获批准前用纯 CSS/SVG 的「蓝图网格 + 霜电路 + 霜星纹章」占位，不手拼旧素材 |
| **主按钮 / 次按钮** | 主：`background: var(--signal)` 或透明底 + 苍青描边 + `[ ]` 角括号；文字用 JetBrains Mono Bold / 思源黑体；hover 提亮 + 外发光 10px 苍青；active 下移 1px；focus-visible 2px 焦点环；disabled 降 alpha 但仍可读；不用厚重渐变按钮 |
| **统计数据条** | 4–5 个 mono 数字块（`05 CHAPTERS` / `317 GDSCRIPTS` / `336 TEST SUITES` / `11,578 ASSERTIONS` / `177 UI KEYS`），下方小字 `measured 2026-12-31 · run_all_tests.ps1`；数字来源 `facts.json`；用 1px 分隔线而非卡片 | 
| **章节索引（五章）** | 终端索引列表：每行 = mono 编号 `01–05` + 标题（思源黑体 Bold）+ 2 行简介 + 标签 chips（`ANNIHILATION` / `RESCUE` / `TRAINING · HARD` / `TRAINING HARD + MV` / `3-IN-1 MAP · BOSS`）+ 角色线色细条；hover：整行抬升 1px、左缘苍青竖线出现、编号变苍青；`<details>` 可展开长简介；移动端每章一卡 |
| **系统特性卡（终端/蓝图风）** | 4–6 张，每张：左上角小霜电路图标（SVG）+ 标题 + 1–2 句 + `//` 注释式 mono 标签；可选一个全宽 `<`战斗主链路代码示意`>` 代码块（`BattleAction → CombatFireService → CombatTarget → AttackResolver`）；不要圆角大卡片套渐变图标 |
| **「幕后 / 单人工作室」** | 一等区块：左 = `> whoami` 终端窗口（静态 HTML 文本）列出工作室、引擎、章节数、质量门禁、脚本数，数据来自 facts；右 = 3–4 条 devlog 摘要（事实来自 CHANGELOG，链接到 GitHub）；底部 `STATUS: ALL GREEN` 绿点 + `measured_at`；**必须标注数字日期与来源** |
| **画廊** | 2–3 列编辑式网格；每图 = HUD 角标 + `FIG.01 // CHAPTER 01` mono 说明 + 中文 alt/说明；`loading="lazy"` + `aspect-ratio` 占位；点开原生 `<dialog>` 灯箱（ESC/焦点陷阱） |
| **获取** | 终端代码块：`git clone https://github.com/Toasteroid/Genshin_chess.git`、`# Godot 4.7+ 打开 game/ → F5`；附「当前为 Godot 源工程，暂无预编译 Release」的真实说明；主 CTA 链接仓库；未来有 Release 再替换（不放假下载按钮） |
| **页脚** | 深色终端条：`LUNAR-FLARE STUDIOS`、`© 2026`、GitHub / Gitee 链接、OFL 字体许可链接、素材声明、`REPLAY INTRO` 按钮（重播 Splash）、`BUILD 2026-12-31`；单行 mono 小字 + 1px 顶线 |
| **通用状态** | 链接 hover：苍青下划线从左展开 150ms；按钮状态明显但克制；禁用态置灰但保留可读标签；焦点环永不移除 |

### 4.7 动效与交互

- **时长/缓动**：控件 120–180ms `ease-out`；入场 400–600ms `cubic-bezier(0.16,1,0.3,1)`；Splash 见 §5。
- **允许**：Splash 启动序列（唯一开场）；Hero 入场（标题/终端面板 opacity+translateY 8px，一次）；区块滚动入场（每屏 1–2 个，`animation-timeline: view()`，不支持则 IntersectionObserver 或直接显示）；导航锚点高亮；按钮 hover；画廊 dialog 淡入；光标闪烁（仅 Splash 与代码块提示符，500ms 步进、`prefers-reduced-motion` 关闭）。
- **禁止**：滚动劫持、自动轮播、循环霓虹呼吸灯满屏、glitch 抖动、自定义光标、自动播放音频/视频、移动端视差、大范围 x/y 位移。
- **减少动效**：`@media (prefers-reduced-motion: reduce)` 关闭所有非必要动画/平滑滚动，保留最终可见状态（淡入可保留为极短交叉淡入）；**Splash 直接跳过**（见 §5）。
- **键盘**：跳过链接（到 `<main>`）、Splash 任意键跳过、导航/章节展开/画廊 dialog 全键盘可达、`aria-current` 标注当前锚点。

### 4.8 响应式与网格

- **断点**：`<480` 小手机 / `480–767` 手机 / `768–1023` 平板 / `1024–1439` 桌面 / `≥1440` 宽屏。
- **网格**：桌面 12 列（内容最大宽 1200–1280px，边距 32–48px）；平板 8 列；手机 4 列（边距 20px）；统计条 5→3→2 列；章节列表 1 列始终纵向。
- **Hero**：桌面左右 7/5；平板上下堆叠；手机单列（标题 → 副标 → CTA → 主视觉/蓝图占位）。`min-height: 100svh`（含兼容 `100vh` 回退）。
- **字体/间距**：`clamp()`；4/8px 阶梯；正文 70ch；代码块横向滚动不撑破布局。
- **图片**：`<picture>` AVIF/WebP + `width/height` + `sizes`；Hero 图桌面 ≤ 300KB；手机上小图；`object-position` 保证关键元素不被裁切。
- **测试视口**：360×800、768×1024、1280×800、1440×900、1920×1080。

### 4.9 无障碍与性能门槛

- **WCAG 2.2 AA**：正文 4.5:1、大号文本/图标 3:1；不靠颜色单独传达（状态同时有文字/符号）；`lang="zh-CN"`；跳过链接；`<main>/<nav>/<footer>` 地标；标题层级 h1→h2→h3 不跳级。
- **键盘/读屏**：全部功能键盘可达（含 Splash 跳过、章节展开、画廊）；`<dialog>` 焦点管理；图片有意义的 alt（装饰图空 alt）；按钮/链接可访问名称；不写「点击这里」。
- **触控**：目标 ≥44×44px；hover 不是唯一操作方式。
- **动效**：`prefers-reduced-motion` 下无强动/闪烁；Splash 跳过；光标闪烁关闭。
- **性能预算**：首屏传输 ≤ 500KB（不含首屏主视觉大图；含 HTML/CSS/JS/字体）；图片懒加载；LCP < 2.5s（4G）；CLS < 0.1（所有图片/字体有尺寸/占位）；INP < 200ms（几乎零 JS）；无外部网络请求；`content-visibility: auto` 用于首屏外区块；Splash 关键 CSS 内联 ≤ 2KB、总 JS gzip ≤ 4KB。
- **SEO**：唯一 `<title>`、`meta description`、OG/Twitter 卡（1200×630）、canonical、`sitemap.xml`、`robots.txt`、`favicon.ico`/`icon.svg`（苍星节点）；OG 图不得含 HFPoet。

### 4.10 主题模式

- **v1 只做夜间主题**（夜渊底 + 霜面终端面板）；不提供浅色切换，避免维护两套令牌。
- 语义两层次令牌（基础色 + 角色）已按可扩展写法命名；未来若做浅色，必须重新设计层级而不是简单反色。

---

## 5. 网页 Splash 规范（进入网页时的启动序列）

### 5.1 概念与定位

- 名称：**`BOOT SEQUENCE // LUNAR-FLARE STUDIOS`**。
- 目的：延续游戏「Lunar-Flare Studios 启动」的仪式感，用**终端启动 / 构建日志**的语言告诉访客「这是一个人的工作室做的、真实可运行的项目」，然后进入 Hero。
- **不是**：假黑客入侵、长片头、自动播放音乐/视频、每天看的强制片头、复制游戏内 42s 十四行诗动画。
- 总时长：**2.4s**（桌面）/ **1.9s**（移动，删减两行日志）；**任意点击/按键/ESC 立即跳过**；每个浏览器会话一次。

### 5.2 时间线（桌面；真实数据来自 `site/data/facts.json`）

| 时间 | 画面 | 文本 / 数据 |
|---|---|---|
| 0.00–0.30s | `#040912` 底 + 1px 蓝图网格淡入（alpha 0→0.07）；屏幕中心小光标 `▮` 闪烁；全局扫描线 ≤3% | — |
| 0.30–0.90s | 中央 **霜星纹章** SVG 线描：六角晶格外框 + 四芒苍星 + 细十字准星，`stroke-dashoffset` 1.2px 苍青→星白渐变线，约 0.6s 画完；周围 4 个节点依次点亮 | 左上角 mono 小字：`LUNAR-FLARE STUDIOS // BOOT` |
| 0.90–1.80s | 日志逐行出现（每行 ~160ms，等宽 13–15px；行首 `>` 苍青，字段月银，值星白；`0 FAIL` 用终端绿）：| `> ENGINE    GODOT 4.7.2 · GDSCRIPT`<br>`> CHAPTERS  5 / 5 PLAYABLE`<br>`> CONTENT   37 UNITS · 62 SKILLS · 10 MAPS`<br>`> QUALITY   336 SUITES · 11,578 ASSERTIONS · 0 FAIL`<br>`> STUDIO    SOLO · LUNAR-FLARE STUDIOS` |
| 1.80–2.20s | 纹章收缩为标题旁星标；中央定格：`THE SILENT SPRING`（JetBrains Mono Bold 全大写、宽字距） + `寂静的春天`（思源黑体 Bold）；底部一条 1px 进度线走满（苍青→霜薄荷） | 小字：`[ CLICK / ANY KEY TO SKIP ]` |
| 2.20–2.40s | 覆盖层整体 `opacity 1→0`（0.2s ease-out）并 `visibility:hidden`；Hero 在其下已绘制完成（无位移、无跳动）；焦点回到 `<main>`（若有键盘操作则恢复到跳过按钮/首链接） | — |

> **数据来源**：上表数字为 2026-12-31 全量门禁与内容统计实测（336 套件 / 11,578 断言 / 0 失败；317 个 GDScript；37 单位 / 62 技能 / 10 张地图；177 UI key / 207 文件）。实施时 Splash 与统计条统一读取 `site/data/facts.json`（含 `measured_at` 字段），**禁止在 HTML/CSS 里硬编码多份数字**；内容变更时由构建脚本或守卫校验更新。

### 5.3 触发 / 跳过 / 回退规则（硬性）

| 场景 | 行为 |
|---|---|
| 首次进入（新会话） | 播放完整 2.4s（移动 1.9s）；到 2.4s 自动结束并移除 DOM |
| 同一会话内刷新/返回 | **不重播**（`sessionStorage` key `lfs_intro_seen = 1`）；直接显示首页 |
| URL 带 hash 锚点（`#chapters` 等） | **跳过 Splash**，直接到目标区块（保证分享深链接即时可用） |
| URL `?splash=1` 或页脚 `REPLAY INTRO` | 强制重播（清 session 标记后播放） |
| URL `?splash=0` | 强制跳过（调试/测试用） |
| 任意点击 / 按键 / ESC | 立即跳过（≤1 帧内隐藏，键盘事件只消费一次，不触发页面其他动作） |
| `prefers-reduced-motion: reduce` | **默认直接跳过**；若通过 `?splash=1` 强制回放，则只显示静态标题卡（无逐行打字、无线描、无闪烁）并 0.5s 后消失，提供跳过按钮 |
| JS 未加载/被禁 | `<noscript>` 内联样式隐藏 Splash；Hero 全程在 DOM 中并可见；不允许出现「永远黑屏」——CSS 动画自身也带结束状态（`animation-fill-mode: forwards` → opacity 0 / visibility hidden），再叠加 JS 移除节点的兜底 |
| `sessionStorage` 不可用（隐私模式/禁用） | `try/catch` 兜底：本次加载播一次，不抛错、不阻塞 |
| 低端设备/慢网 | Splash 不依赖图片/字体下载完成：首屏字体用 `font-display: swap`，背景纯 CSS；主视觉图片并行加载（`fetchpriority="high"`）；Splash 不等待任何网络资源 |

### 5.4 无障碍与性能硬约束

- **不阻塞内容**：Hero 的 `<h1>`、导航、正文 DOM 在 Splash 覆盖层之下**已渲染**（不是 `display:none`），搜索引擎与读屏可读；Splash 层 `aria-hidden="true"`（装饰性文字），跳过按钮是真实 `<button>`（可聚焦、名称「跳过开场」）。
- **键盘焦点**：刚进入页面时焦点可留在 `body`；Splash 不设置 `inert` 锁死页面（避免键盘用户被挡），Tab 可直接进入页面；跳过按钮可通过点击/Enter/Space/ESC 触发。
- **对比度**：Splash 文字同样遵守 4.5:1（星白/苍青/绿 on `#040912`）。
- **动效安全**：只有淡入、1px 线描、逐行显示、进度条；无闪烁 >3Hz、无大幅位移、无视差；`prefers-reduced-motion` 全静态。
- **LCP/CLS**：Splash 自身为纯 CSS/SVG（无大图），不造成 CLS（`position: fixed; inset: 0` 脱离文档流）；Hero 关键内容始终布局稳定；若 Splash 成为 LCP 候选，其绘制时间约 0.3–0.5s，仍远低于 2.5s 预算。
- **无音频、无 Cookie、无网络请求**；只在 `sessionStorage` 写一个标记。

### 5.5 代码落点（实施阶段）

- `site/index.html`：`<head>` 内联 Splash 关键 CSS（≤2KB）；`<body>` 首个子元素 `<div id="boot-splash" ...>`（含 SVG 纹章、日志行、跳过按钮）；`<noscript><style>#boot-splash{display:none}</style></noscript>`。
- `site/app.js`（或 inline 小脚本）：读取 `sessionStorage`/`?splash`/`hash`/`matchMedia('(prefers-reduced-motion: reduce)')` → 决定跳过或播放；处理跳过事件；结束/跳过后移除节点并恢复焦点；写入 session 标记。
- 数据：`site/data/facts.json`（`measured_at`、`suites`、`assertions`、`scripts`、`units`、`skills`、`maps`、`ui_keys` 等）与章节数据一起由构建脚本生成/校验；页面所有可能出现的数字从它读取。
- 守卫（实施时）：构建脚本校验 `facts.json` 存在 `measured_at`、`chapters.json` 与 `campaign.json` 一致；若页面出现硬编码数字，守卫报警（防止第二份真相）。

### 5.6 验收清单（Splash）

- [ ] 首次打开（无缓存/新会话）：≤2.5s 自动进入 Hero，无 CLS、无横向滚动条、无 console error；
- [ ] 点击任意处 / 按任意键 / ESC：≤1 帧跳过并移除覆盖层，页面不滚动错位；
- [ ] 同会话刷新：不再播放；`?splash=1` 与页脚 `REPLAY INTRO` 可重播；`?splash=0` 跳过；
- [ ] 带 `#chapters` 的 URL 直接定位，不播 Splash；
- [ ] `prefers-reduced-motion: reduce`：默认不播；强制回放时静态卡无动画；
- [ ] 禁用 JS / 禁 `sessionStorage`：页面正常显示且无永久黑屏；
- [ ] 读屏：Splash 文本不进入可访问树（`aria-hidden`），跳过按钮可被读出与键盘触发；
- [ ] 性能：Splash 相关资源 ≤ 4KB（gzip），不延迟 Hero 关键资源；Lighthouse 移动端性能 ≥ 85、无障碍 ≥ 95；
- [ ] 360×800 / 768×1024 / 1440×900 / 1920×1080 下标题与日志不溢出、不遮挡。

---

## 6. 信息架构与页面内容

### 6.1 站点地图

```text
/                              首页（单页长滚动）
  [ Splash ]                   首屏终端启动序列（会话一次，可跳过；不占锚点）
  #story                       序章 / 三支柱
  #chapters                    五章战役 · 章节索引
  #system                      战斗系统 / 数据驱动
  #characters                  角色与三条角色线（可选，Phase 2）
  #gallery                     画廊
  #studio                      幕后 / 单人工作室（极客核心区块）
  #play                        获取 / 运行 / 仓库
  footer                       字体许可、素材声明、仓库链接、Replay Intro
```

- 单页优先；后续可加 `/chapters/<id>.html`、`/changelog.html`，不在 v1 范围。
- **URL 基路径**：`https://toasteroid.github.io/Genshin_chess/`；全部相对路径（`./`），避免绝对根路径 404。

### 6.2 首页模块清单（PRD）

| 顺序 | 模块 | 目的 | 内容来源 | 布局/风格 | 阶段 |
|---|---|---|---|---|---|
| 0 | **Splash** | 单人工作室启动仪式 + 真实数据预告 | `facts.json` | 终端启动序列（§5）；会话一次、可跳过 | P1 |
| 1 | **导航** | 快速定位 + 仓库入口 | 站点固定 | 吸顶深色玻璃；mono 锚点编号；移动端折叠菜单 | P1 |
| 2 | **Hero** | 3 秒说清「是什么 + 谁做的 + 技术栈」 | 片名、tagline、主视觉/蓝图占位 | 左文案右终端 HUD 主视觉；`STATUS: PLAYABLE` 微标签；双 CTA | P1 |
| 3 | **序章 / 三支柱** | 价值主张：战棋 × Galgame 叙事 × 可停可续 | README / 项目定位 | 三列（移动单列）；编号/图标用霜电路 SVG | P1 |
| 4 | **五章战役** | 展示内容规模与完成度 | **`campaign.json` nodes（title/description/line/requires）** 构建期生成 `chapters.json`；补充标签来自关卡文件与各章文档 | 终端索引列表 01–05（mono 编号 + 标题 + 简介 + 标签 chips + 角色线色条）；`<details>` 展开 | P1 |
| 5 | **战斗系统** | 让策略玩家/开发者感兴趣 | `doc/战棋战斗机制.md`、`ARCHITECTURE.md`、`§12` | 4–6 特性卡 + 1 个全宽「唯一开火链」代码示意块；不堆圆角渐变图标 | P2 |
| 6 | **角色与三条线** | 情感连接（可选） | `data/units`、正式立绘/头像、`campaign.json lines` | 三条线页签（沃雅妮莎/薇斯纳/奥黛塔），线色标识；角色立绘用现有正式立绘 | P2（可选） |
| 7 | **画廊** | 视觉证明 | 官方正式资产（Splash 背景、章节背景、CG 分镜、UI 框架）或经批准宣传图 | 编辑式网格 + HUD 角标 + `FIG.xx` mono 说明 + `<dialog>` 灯箱 | P2 |
| 8 | **幕后 / 单人工作室** | 极客精神核心：可验证的工程实力与 build in public | `facts.json`（336 套件 / 11,578 断言 / 317 脚本 / 177 key·207 文件）、CHANGELOG 摘要、ARCHITECTURE/BUILD 链接 | `> whoami` 终端窗口 + devlog 列表 + `STATUS: ALL GREEN`；数字带 `measured_at` | P2 |
| 9 | **获取** | 明确如何开始 | README 快速开始 + 仓库地址 | 终端代码块（`git clone` + Godot 4.7+ `game/` F5）；**无 Release 时不放假下载按钮** | P3 |
| 10 | **页脚** | 许可、署名、仓库、重播开场 | 字体许可、素材声明 | 单行 mono + 1px 顶线；OFL 许可、GitHub/Gitee、`REPLAY INTRO` | P1 |

### 6.3 页面线框（示意）

桌面（≥1024px）：
```text
┌────────────────────────────────────────────────────────────────────────┐
│ ◈ LUNAR-FLARE / SILENT SPRING   01战役 02系统 03画廊 04幕后 05获取  [GITHUB ↗] │
├────────────────────────────────────────────────────────────────────────┤
│ [ SOLO STUDIO // GODOT 4.7 ]                   ┌─ HUD ─────────────┐   │
│ 寂静的春天                                      │  [ 主视觉 / 蓝图 ] │   │
│ THE SILENT SPRING                               │  STATUS: PLAYABLE │   │
│ 一个人的工作室，五个可玩的战棋章节。               │  CHAPTERS: 05     │   │
│ Godot 4.7 · GDScript · 336 个测试套件。          └───────────────────┘   │
│ [ 01 查看五章战役 ]  [ 02 源码 ↗ ]                                      │
│ > 01 / 05  ·  measured 2026-12-31                                     │
├────────────────────────────────────────────────────────────────────────┤
│ 序章 / 三支柱（3 列，霜电路图标 + // 注释）                                 │
├────────────────────────────────────────────────────────────────────────┤
│ [ 01 — CHAPTERS ]  五章战役                                             │
│ 01  妖精村                ANNIHILATION · 115×90      ▍沃雅妮莎线       │
│ 02  贝特佳勒湖战役         RESCUE · 90×60             ▍                 │
│ 03  第一次军事演习·上      TRAINING · HARD · 115×90   ▍                 │
│ 04  第一次军事演习·下      TRAINING · HARD + MV       ▍                 │
│ 05  复仇者们               3-IN-1 MAP · BOSS · 150×50  ▍                 │
├────────────────────────────────────────────────────────────────────────┤
│ [ 02 — SYSTEMS ]  战斗系统（特性卡 3×2 + 全宽开火链代码块）                  │
├────────────────────────────────────────────────────────────────────────┤
│ [ 03 — CHARACTERS ]  角色与三条线（可选）                                  │
├────────────────────────────────────────────────────────────────────────┤
│ [ 04 — GALLERY ]  画廊（2–3 列 + FIG 标号）                               │
├────────────────────────────────────────────────────────────────────────┤
│ [ 05 — STUDIO ]  幕后 / 单人工作室                                       │
│ > whoami                                  ┌ devlog ───────────────┐    │
│ lunar-flare / solo dev                    │ 2026-12-31 …           │    │
│ > ./run_all_tests.ps1                     │ 2026-12-29 …           │    │
│ SUITES=336  TOTAL=11578  FAILSUITES=0     └────────────────────────┘    │
│ STATUS: ALL GREEN ●                                                      │
├────────────────────────────────────────────────────────────────────────┤
│ [ 06 — PLAY ]  获取：git clone… / Godot 4.7+ 打开 game/ → F5 / 仓库链接     │
├────────────────────────────────────────────────────────────────────────┤
│ LUNAR-FLARE STUDIOS © 2026 · OFL · GitHub / Gitee · [ REPLAY INTRO ]     │
└────────────────────────────────────────────────────────────────────────┘
```

手机（<768px）：
```text
[◈ LUNAR-FLARE]                         [MENU ≡]
──────────────────────────────────────────────
[ SOLO STUDIO // GODOT 4.7 ]
寂静的春天
THE SILENT SPRING
一个人的工作室，五个可玩的战棋章节。
[ 01 查看五章战役 ]  [ 02 源码 ↗ ]
─────────── 主视觉/蓝图 HUD ───────────
> 01 / 05 · measured 2026-12-31
──────────────────────────────────────────────
序章三支柱（1 列）
章节索引 01 → 05（纵向，每章：编号/标题/标签/展开）
系统特性卡（1 列）+ 代码块
画廊（1 列，懒加载）
幕后 / whoami + devlog
获取 / 页脚
```

### 6.4 五章数据表（来自 `campaign.json` / 关卡实测）

| # | 章（manifest title） | 关卡 id | 标题（campaign） | 玩法类型 | 地图 | 可玩证据 / 亮点 | 角色线色 |
|---|---|---|---|---|---|---|---|
| 01 | 妖精村的日常 | `fairy_village_01` | 妖精村 | 歼灭型教学（6 章剧本 + 尾声，3 波） | 115×90 | 出村 → 三段教学 → 三波敌人 → 心控演出 → 尾声；2 名可操作 | 沃雅妮莎 `#4AA8FF` |
| 02 | 贝特佳勒湖战役 | `betegale_lake_01` | 贝特佳勒湖战役 | 营救型（9 章剧本） | 90×60 | 80 名倒地幸存者 + 巡逻兵；抱人 → 撤离区 → 三档评价；固定种子地图可逐字节复现 | 沃雅妮莎 |
| 03 | 第一次军事演习·上 | `fairy_village_trainground` | 第一次军事演习·上 | 高难度特训（8 章剧本，3 波） | 115×90 | 5 人出战 + 训练假人/靶子 + 敌情简报（difficulty=hard） | 沃雅妮莎 |
| 04 | 第一次军事演习·下 | `fairy_village_trainground_2` | 第一次军事演习·下 | 高难度特训（8 章剧本，3 波）+ 结尾 MV | 115×90 | 5 人锁定出战；9 个技能；训练假人按章生成/回收；结局视频 `vol4_mv.ogv` | 沃雅妮莎 |
| 05 | 复仇者们 | `winter_palace_01` | 复仇者们 | 三合一单地图 150×50（7 章剧本，6 波） | 150×50 | 8 单位 / 19 个 vol5 技能；Inscribed 元帅 + BOSS 薇斯纳 Alter（4 回合固定行动循环 + 专属 BOSS 血条 UI）；灵能传送 | 沃雅妮莎 |

> **内容治理**：站点不要在 HTML 里手抄这些简介——从 `campaign.json` 构建期生成 `site/data/chapters.json`（title/description/line/volume/requires），并配一条与 `campaign.json` 对齐的校验守卫。

### 6.5 文案方向（科技极客版）

- **语气**：第一人称、短句、可验证；像一份给同行的构建报告 / 开发者日志，而不是营销稿。适度中英混排（mono 标签用英文，正文中文）。
- **可用的事实**（带日期/来源，实施时从 `facts.json` 取）：「一个人的工作室」「5 个可玩章节」「Godot 4.7.2 · GDScript」「317 个脚本」「336 个测试套件 / 11,578 条断言 / 0 失败（2026-12-31 实测）」「177 UI key / 207 文件」「关卡数据即 JSON」。
- **禁止**：不虚构发行日期/销量/评测/团队规模；不写假终端入侵、假「AI 生成」炫技；不写「AAA」「年度大作」；不写「开源许可」除非仓库实际有（目前 README 写「其余素材暂未附开源许可证」，只声明字体 OFL）。
- **示例 Hero 文案**：
  - eyebrow：`LUNAR-FLARE STUDIOS // SOLO DEV // GODOT 4.7`
  - 中文主标题：`寂静的春天`
  - 英文片名：`THE SILENT SPRING`
  - tagline：`一个人的工作室，五个可玩的战棋章节。战棋 × Galgame 叙事 × 随时可停可续的存档。`
  - CTA：`[ 01 ] 查看五章战役` / `[ 02 ] 源码 ↗`
- **示例 whoami 块**：
```text
> whoami
lunar-flare — solo developer · Godot 4.7.2 / GDScript
> ls data/maps/
fairy_village_01        betegale_lake_01        fairy_village_trainground
fairy_village_trainground_2                     winter_palace_01
> ./run_all_tests.ps1
SUITES=336  TOTAL=11578  FAILSUITES=0  SMOKE_EXIT=0
> _
```
  （这段是静态 HTML 文本，数据来自 facts；不要做假命令行交互。也可以不做终端交互，纯展示。）

---

## 7. 技术实现方案（本轮不写代码）

### 7.1 技术选型

| 方案 | 评估 | 结论 |
|---|---|---|
| **纯静态 HTML + CSS + 原生 JS（零构建）** | 单页 + 少量交互（移动菜单、Splash、灯箱、章节展开）；无框架/CDN；GitHub Actions 只做上传；维护成本最低 | **首选（v1）** |
| Astro 静态输出 | 组件化、Markdown、图片优化；但引入 npm 依赖与构建维护 | 以后需要多页/博客再迁移 |
| Tailwind / React 等 | 需构建；CSS 变量足够实现设计令牌 | 不引入 |

- **CSS**：`site/styles.css`（或 tokens/base/components 三份），颜色全部 `:root` 变量；移动优先；`@supports` 处理 `backdrop-filter` 与 `animation-timeline`；`prefers-reduced-motion` 覆盖。
- **JS**：`site/app.js`（< 4KB gzip）：Splash 控制、移动菜单、锚点高亮、`<dialog>` 灯箱、可选 IntersectionObserver 回退；无 JS 时导航/内容/锚点仍可用（Splash 隐藏）。
- **不引入**框架、CDN、分析/追踪、Cookie、外部字体请求。

### 7.2 目录与内容同步

```text
site/
├─ index.html                 # 首页（含 Splash DOM + 内联关键 CSS）
├─ styles.css                 # 设计令牌 + 样式（或拆 3 个）
├─ app.js                     # Splash 控制 / 菜单 / 灯箱 / 锚点
├─ data/
│  ├─ chapters.json           # 构建期从 campaign.json 生成（不手改）
│  └─ facts.json              # 可验证数字（含 measured_at）
├─ assets/
│  ├─ keyart/                 # Hero 主视觉（AVIF/WebP，含来源）
│  ├─ chapters/               # 章节卡背景/插画（可选）
│  ├─ gallery/                # 画廊图（优化尺寸）
│  ├─ elements/               # 7 元素图标（复用/转换）
│  └─ decor/                  # 精确 SVG（霜电路/晶格/苍星/角括号）
├─ fonts/                     # woff2 子集 + licenses/
├─ asset_manifest.json        # 网页资产登记（来源/job/sha256/许可）
└─ tools/sync_content.mjs     # 生成 chapters/facts 并校验
.github/workflows/pages.yml   # Actions：上传 site/ 到 Pages
```

- **内容单一真相**：`sync_content.mjs` 读 `game/data/campaign/campaign.json`（标题/简介/line/requires）生成 `site/data/chapters.json`；`facts.json` 中的数字带 `measured_at`，与 Splash、统计条、幕后区共用；另加轻量守卫（`site/tools/check_site.mjs` 或并入 sync）：① `chapters.json` 与 `campaign.json` 同步；② 页面引用的本地资源存在；③ 页面不存在未登记的硬编码数字（至少这些关键数字）；④ Splash 标记/可跳过钩子存在。`game/` 不改动，站点工具只放 `site/tools/`。
- **构建期注入**：为保证无 JS 可读与 SEO，推荐构建期把章节 HTML 直接写入 `index.html`（Node 脚本模板替换），`chapters.json` 作为数据副本与守卫对拍；具体在实施阶段定（零构建仍可做到：发布前跑一次生成脚本并提交产物）。

### 7.3 部署（GitHub Pages）

- **GitHub Actions（官方 Pages 工作流）**：
  1. `on: push: branches: [master], paths: ['site/**', '.github/workflows/pages.yml', 'game/data/campaign/campaign.json']` + `workflow_dispatch`
  2. `actions/checkout` → 运行 `node site/tools/sync_content.mjs` 与守卫 → `actions/configure-pages` → `actions/upload-pages-artifact`（path: `site`）→ `actions/deploy-pages`
  3. 权限：`contents: read`、`pages: write`、`id-token: write`；environment `github-pages`
- **仓库设置**（实施时由用户在 GitHub Settings → Pages 确认）：Source = GitHub Actions；确认 `https://toasteroid.github.io/Genshin_chess/` 可访问。
- **备选**：Deploy from a branch 的 `/docs` 目录（但仓库有中文 `doc/`，新增 `docs/` 易混淆；推荐 Actions + `site/`）。
- **缓存/自定义域**：静态资源内容哈希或版本查询串；默认 github.io；自定义域另评估 TLS/国内访问。
- **国内访问**：GitHub Pages 在部分网络环境可能慢/不稳；本方案不承诺解决网络；全部资源自托管、无外链，至少避免第三方失败点。Gitee 镜像仓库目前超过 1024MB 配额被拒（2026-12-31 实测），站点镜像另行评估。

### 7.4 素材来源与合规

| 资产 | 推荐来源 | 处理 |
|---|---|---|
| Hero 主视觉 / 章节主画 | 既有正式美术（Splash 背景、章节背景）或经批准 `game_material` 新生成图（主题：霜电路 / 战术夜蓝 / 终端 HUD，待你确认方向与预算） | 优先复用；新美术走管线 + 人工审核（每步停等）+ 登记 job/sha256 |
| 章节/画廊图 | 项目自有正式 CG、分镜、关卡背景、UI 框架 | 转 WebP/AVIF + 裁切；登记来源 key 与许可 |
| 7 元素图标 | 游戏现有 7 元素图标（冰/水/风/火/雷/草/岩） | 复用/转 WebP |
| 装饰纹样 | 精确几何 SVG（霜电路/六角晶格/苍星/角括号/十字） | 精确几何允许程序化；插画性整图必须管线 |
| 字体 | 思源黑体、JetBrains Mono、霞鹜文楷（均 OFL）+ 许可全文 | woff2 子集 + license；**HFPoet 不再使用** |
| 截图 | 如确需实机画面 | 作为「正式宣传素材」单独审批登记；遵守「测试截图不入库」边界 |

### 7.5 SEO 与元数据

- `<title>`：`寂静的春天 / The Silent Spring — 2D 网格战棋 · 单人工作室`；`meta description` 60–120 字。
- OG/Twitter：`og:image` 1200×630（科技极客风，居中标题 + 霜电路/星芒；**不含 HFPoet**）；`og:type=website`、canonical。
- `sitemap.xml`、`robots.txt`、`favicon.ico` + `icon.svg`（苍星节点/十字）。
- 语义 HTML、图片 alt、外链 `rel="noopener"`、`html lang="zh-CN"`。

### 7.6 与仓库纪律对齐

- **不碰游戏**：不改 `game/`；不修改旧文档中事实数字（如需同步另开 docs 提交）。
- **不改 Godot 项目根**：`site/` 只含静态文件与 Node 小脚本；根目录不创建 `.gd/.tscn/project.godot`。
- **新数据面 + 守卫**：`site/data/chapters.json` / `facts.json` 是派生数据（真相 = `campaign.json` 与仓库实测）；按 AGENTS §15.4 配构建前校验守卫（先证明会红：改坏 `chapters.json` → 守卫 FAIL → 恢复 PASS）。
- **变更记录**：实施站点时在 CHANGELOG / DECISIONS 记录选型（零构建、寒霜终端、Splash 规范）；站点 feat 单独提交，不改游戏代码。
- **提交卫生**：不提交 `node_modules/`、构建缓存、未登记临时截图；新美术登记 `asset_manifest.json`。

### 7.7 阶段计划与验收

| 阶段 | 内容 | 产物 | 验收 |
|---|---|---|---|
| **P0 基建** | `site/` 骨架、`pages.yml`、tokens.css、字体子集、favicon、`sync_content.mjs` + 守卫 | 可部署的空壳站点 | Actions 成功；URL 可访问；子路径资源无 404；守卫红→绿自检通过 |
| **P1 首页核心 + Splash** | Splash、导航、Hero、序章三支柱、五章索引、页脚、响应式、减少动效 | 可对外展示的首页 | Splash 验收（§5.6）+ 360/768/1280/1440/1920 截图检查；键盘全流程；对比度抽检；Lighthouse a11y ≥95、性能 ≥85（移动）；无 console 错误 |
| **P2 内容扩展** | 战斗系统、角色/三线（可选）、画廊灯箱、幕后/工作室、SEO 全套 | 完整首页 | 链接 0 坏链；图片 alt/尺寸齐全；灯箱键盘/ESC 可用；OG 预览正确；LCP/CLS/INP 达标 |
| **P3 获取与发布** | 获取区、Release 占位（无则明确说明）、sitemap/robots、文案审校 | 发布候选 | 用户审阅文案与视觉；无假按钮；数字带日期与仓库实测一致 |
| **P4 质量收口** | 全视口/多浏览器、axe 扫描、性能压测、文档同步 | 正式上线 | 验收清单全勾；回滚方案（重新部署上一版）明确 |

### 7.8 风险与待确认项（不阻塞本轮设计）

1. **Hero 主视觉方向**：纯 CSS/SVG 蓝图+霜电路占位，还是用 `game_material` 新生成一张「单人工作室/终端 HUD/霜夜蓝图」主视觉（需你批准提示词方向与预算，按人工审核每步停等）；新图不得手拼旧素材。
2. **Splash 时长/文案**：默认 2.4s、5 行真实数据（336 套件 / 11,578 断言等）；你希望更短（1.5s）或只保留「LUNAR-FLARE STUDIOS → THE SILENT SPRING」标题？数据是否展示？
3. **是否实机截图/视频**：目前仓库约定不存测试截图；如需实机画面，作为正式宣传素材审批登记（视频可选、带 poster + 显式播放按钮）。
4. **获取方式**：目前为 Godot 源工程；是否计划提供 Windows Release 包（影响获取区文案与文件托管位置——GitHub Releases 较合适）。
5. **页面范围**：v1 单页是否足够；是否需要章节详情页、更新日志页、多语言。
6. **国内访问**：GitHub Pages 可达性；是否同步 Gitee Pages 镜像（另评估）。

---

## 8. 参考与依据

### 8.1 项目内文档（事实来源）

- [AGENTS.md](AGENTS.md)（§0.3 素材管线、§12/§13 内容工业化、§15 禁止平行系统、§0.4 子代理）
- [DEVELOPMENT.md](DEVELOPMENT.md)、[BUILD.md](BUILD.md)、[CONVENTIONS.md](doc/20261130_2251/CONVENTIONS.md)
- [UI_Galgame风格基准与苍星冰花设计规范.md](doc/UI部分专题/UI_Galgame风格基准与苍星冰花设计规范.md)（母题、色板、两种材质、字体）
- [战斗内UI视觉规范_晨雪玻璃_横平竖直.md](doc/UI部分专题/战斗内UI视觉规范_晨雪玻璃_横平竖直.md)（硬性视觉规则与 Token）
- [局内战斗UI深色三线迁移清单.md](doc/UI部分专题/局内战斗UI深色三线迁移清单.md)（三线色板）
- [局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md](doc/UI部分专题/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md)（浅烟玻璃参数）
- [UI色块过渡与场景融合_行业调研与解决方案.md](doc/UI部分专题/UI色块过渡与场景融合_行业调研与解决方案.md)（三层表面系统、Scrim）
- [Galgame中文字体替换说明.md](doc/UI部分专题/Galgame中文字体替换说明.md)（字体分工与 OFL 许可；HFPoet 待核对）
- [Galgame式UI排布研究与选关页重排方向.md](doc/UI部分专题/Galgame式UI排布研究与选关页重排方向.md)（星序索引、排布语法）
- [局外UI定制资产目标清单.md](doc/UI部分专题/局外UI定制资产目标清单.md)、[选人页面UI改造_调查与方案预览.md](doc/UI部分专题/选人页面UI改造_调查与方案预览.md)、[开幕欢迎页_Splash技术规范与素材清单.md](doc/UI部分专题/开幕欢迎页_Splash技术规范与素材清单.md)
- [README.md](README.md)、[doc/20261130_2251/README.md](doc/20261130_2251/README.md)、[ARCHITECTURE.md](doc/20261130_2251/ARCHITECTURE.md)
- `game/data/campaign/campaign.json`、`game/data/content_manifest.json`、`game/data/ui/ui_asset_catalog.json`、`game/data/ui/typography.json`、`game/data/ui/opening_poem.json`
- 各章手测清单：`doc/关卡说明/妖精村/手测清单.md`、`doc/关卡说明/贝特佳勒湖战役/手测清单.md`、`doc/关卡说明/第一次军事演习-上/手测清单.md`、`doc/关卡说明/第一次军事演习-下/手测清单.md`、`doc/关卡说明/复仇者们/手测清单.md`

### 8.2 外部调研（检索日期 2026-12-31 / 2027-01-01）

- Web Design Trends 2026: Glassmorphism, Bento Grids & More — https://theplusaddons.com/blog/web-design-trends-2026/
- A Taxonomy of Web Design Styles（ai-web-design-codex）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/design-styles-taxonomy.md
- Web Design Trends 2025-2026（同一仓库）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/trends-2025-2026.md
- UI Style Catalog（absolute-ui）— https://github.com/dhruvjainin/absolute/blob/main/skills/absolute-ui/references/style-catalog.md
- Game Landing Page Examples: Patterns That Convert — https://flockbay.com/blog/game-landing-page-examples/
- Apple Design (HIG + Liquid Glass edition) — https://skillhub.360.com/skills/sudewajay/apple-design-skill/apple-design（玻璃材质与无障碍参考）
- 终端/极客风与 Splash 实践参考（检索结果）：
  - Terminal CLI / Cyberpunk / Modern Dark 等风格条目：来自本机 `dsh-ui-ux-pro-max` 设计库（`design_search` / `design_recommend`）
  - "Lineup landing page with a once-per-session splash"（PR 标题）：https://github.com/season101/teammatch/pull/123
  - "play the splash (icon animation) on every refresh, with no bare-sky gap and no jump after"（Issue 标题，关于刷新重播与跳变）：https://github.com/YehudaBriskman/Bothy/issues/466
  - "Aditya Domle Portfolio DESIGN.md"（开发者作品集设计文档示例）：https://www.sokosumi.com/tools/design-md/analysis/adittya
  - "polite-media"（动效/媒体与可访问性 npm 包说明）：https://www.npmjs.com/package/polite-media

### 8.3 本机工具

- `dsh-ui-ux-pro-max` v1.5.1（`github:ChenYiming-aaa/dsh-ui-ux-pro-max`，已验证 ★9）安装于本机 `desktop` profile；已调用 `design_recommend` / `design_review` / `design_search`（结果见 §2）。
- 用户美学库（`aesthetic_library`）：当前库内仅 1 条美学风格，无科技/极客匹配项；本次未取用库内资产（如实记录）。

---

## 9. 下一步建议（待你确认后进入实施）

1. 确认 v2 方向「寒霜终端 · FROST TERMINAL」与 **Splash 时长/文案**（默认 2.4s，5 行真实数据；可缩短为纯标题版）。
2. 确认 Hero 视觉：先用纯 CSS/SVG 蓝图 + 霜电路 + 霜星纹章占位，还是用 `game_material` 新生成主视觉（若新生成，按你批准的提示词方向走人工审核每步停等）。
3. 确认是否提供 Release 包 / 实机截图（影响「获取」与「画廊」区）。
4. 实施 P0/P1（另开一轮，按 §7.7 与 §5.6 验收）。
5. 旧文档的过时数字（AGENTS §0.1 / README / BUILD.md）另行文档同步，不与站点代码混在同一提交。
