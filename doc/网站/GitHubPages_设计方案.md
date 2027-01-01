# GitHub Pages 设计方案（v5 · 霜夜映画 · 多页面编排 + 网页 Splash + 视觉迁移记录）

> 状态：**设计方案 v5（2027-01-01 修订；v5 已把视觉方向从「寒霜终端」迁移为「霜夜映画」，见 §11 与《游戏官网设计学习_五站调研与Pages迁移.md》）。**
> 修订说明：
> - v1「晨雪星序 · Night-Frost Editorial」（晨雪玻璃 / 书卷 / 宋体 / HFPoet）已被**推翻**；
> - v2 已定：**科技风格「寒霜终端 · FROST TERMINAL」**、**HFPoet 退出网页方案**、新增**网页 Splash**；
> - v3 已定：用户确认要「**丰富详尽、各种次级页面（游戏介绍）都做、风格统一**」，且发行包/截图等**先用占位符占着**；据此把单页方案升级为**多页面站点编排**，并补齐逐页大纲、共用外壳、占位符体系、数据单一真相与守卫。
> - v4 已定：① **预览版实现**（`site/`，47 个页面 + 404，零依赖 Node 静态生成器）；② **前端字符硬规则：任何用户可见内容禁用间隔号 U+00B7 与竖线 |**；③ 记录实际目录、构建/守卫命令、预览方式与已知限制（§10）。
> - **v5（本版）新增**：用户指出 v4「寒霜终端」AI 味太重，要求调研《原神》《少女前线2：追放》《明日方舟》《明日方舟：终末地》《鸣潮》五个游戏官网及其次级页面并迁移。已完成：五站调研学习文档（`doc/网站/游戏官网设计学习_五站调研与Pages迁移.md`）、新视觉方向 **「霜夜映画 / Frost Cinema」**、美学库 style 条目 `ba0eef17-55df-41f4-bc8e-48d76b075cb0`、全站迁移与 4319 项守卫通过（§11）。
> - 本次只改 GitHub Pages 设计方案，**不改游戏本体 UI 与任何 `game/` 内容**。
> 依据：项目内 `doc/UI部分专题/`、`game/data/` 实查（campaign / maps / units / skills）+ 本地 `dsh-ui-ux-pro-max` 设计库 + 联网风格调研（见 §8）。
> 约束：遵守 `AGENTS.md`（§0.3 素材管线、§0.4 大型任务拆分、§12 规则公用/内容私用、§15 禁止平行系统、§8 依赖与边界）与 `CONVENTIONS.md`；不改 `game/`，不在仓库根创建 Godot 项目文件。

---

## 0. 结论速览（TL;DR）

| 项 | 结论 |
|---|---|
| **风格** | **「寒霜终端 · FROST TERMINAL」**：Terminal CLI / 构建日志语法 × Dark Mode 深色层次 × 游戏夜渊—深霜—苍青—星霜色相与霜电路母题（详见 §4） |
| **一句话** | 把整站做成**一个人的工作室的开发者终端与游戏档案**：全站同一套终端外壳、同一套 Token、同一套组件；首页负责「启动 + 总览」，次级页面把游戏介绍拆成**可深读的档案页**（玩法、五章、角色/敌人、画廊、开发日志、获取、工作室、架构、FAQ、致谢）。 |
| **字体** | 思源黑体（Source Han Sans CN，OFL）+ JetBrains Mono（OFL）+ LXGW WenKai Lite（仅游戏引文，OFL）；**HFPoet 永久退出网页方案**（不下发、不转图） |
| **前端字符禁令** | **任何用户可见内容不得出现间隔号 U+00B7（·）与竖线 |**：包括标题、正文、导航、按钮、标签、占位符、Splash 日志、meta description、alt、aria-label、OG 文本与 404。分隔改用 `/`、`//`、`—`、`，` 或 HTML 结构。数据中的禁用字符在输出时由 `clean()` 转写；`check_site.mjs` 机械扫描全部 HTML 可见文本与关键属性（先红后绿） |
| **网页 Splash** | **只在首页 `/` 首次进入时播放**（终端启动序列 ~2.4s；任意点击/按键/ESC 跳过；会话一次；带 hash 深链接与 `prefers-reduced-motion` 直接跳过）。**次级页面不播 Splash**（分享链接直接到达内容），从页脚 `REPLAY INTRO` / `/?splash=1` 可重播。详见 §5 |
| **信息架构** | **多页面**：首页 + 游戏介绍（总览 / 玩法与系统 / 章节索引 + 5 章详情 / 角色与敌人索引 + 自动档案）+ 画廊 + 开发日志索引/文章 + 获取 + 工作室（关于 / 技术与架构）+ FAQ + 致谢/许可 + 404；**任何页面从首页 ≤3 次点击可达**，全部页面在页脚「站点目录」与 `sitemap.xml` 列出 |
| **统一风格的抓手** | ① 唯一 `tokens.css`（颜色/字号/间距/动效全部变量，页面不得写裸 hex）；② 固定外壳（Header/SubNav/Footer/PageHeader/面包屑）；③ 有限组件库（约 15 个，只能用现成组件拼页面）；④ 页面模板只有 4 种（Home / Index / Detail / Article）；⑤ CI 守卫 `check_site.mjs`（裸 hex、缺 alt、坏链、路由未登记、占位符未登记、数字硬编码、HFPoet 残留全部报错） |
| **占位符** | 统一的 `<PlaceholderSlot>` 组件 + `placeholders.json` 台账：Release 下载包、截图、主视觉、OG 图、视频、缺失立绘/长文档案都**明确标注 `[ PLACEHOLDER // 待补充 ]`**，不放假链接、不伪造内容；`release.json` 状态驱动下载页（planned / preview / released） |
| **数据单一真相** | 章节 ← `campaign.json` + 关卡 JSON；角色/敌人档案 ← `data/units/*.json`（codex 27 条）+ `data/skills/*.json`；数字 ← `facts.json`（带 `measured_at`）；美术 ← `gallery.json` + 游戏 `ui_asset_catalog.json`；不在页面手抄第二份 |
| **技术路线（v4 调整）** | **预览版实现为零依赖 Node 静态生成器**（`site/tools/sync_content.mjs → build.mjs → check_site.mjs`，只用 Node 内置模块，无需 npm install），`site/` 目录 + GitHub Actions 构建上传 `site/dist`；`/Genshin_chess/` 子路径；不引入 React/Vue、不引入外部 CDN/追踪。Astro 方案保留为后续可选迁移（见 §10） |
| **站点地址** | `https://toasteroid.github.io/Genshin_chess/` |
| **无障碍 / 性能底线** | WCAG 2.2 AA、对比度 ≥4.5:1、可见焦点、`prefers-reduced-motion`、LCP <2.5s、CLS <0.1、INP <200ms、每屏 ≤2 个主动效；每页唯一 `title/description/canonical/h1` |
| **当前状态（v5）** | 47 个页面 + 404 已迁移为「霜夜映画」：全幅官方主视觉轮播首屏、纸面编辑式次级页、人物舞台、章节展示台与画廊拼贴；美学库已固化条目；守卫 4319 项通过。以下 v4 列表保留为历史记录：47 个页面 + 404（首页、游戏介绍、玩法与系统、5 章详情、角色/敌人索引 + 27 档案、画廊、开发日志 + 3 篇文章、获取、工作室、技术与架构、FAQ、致谢）；Splash；占位符体系；数据单一真相；字体子集化；站点守卫 4319 项通过（§10） |

---

## 1. 本项目 UI 设计风格调研（事实基础，v2/v3 继承）

来源：`doc/UI部分专题/` 下 19 份文档 + `game/data/ui/` 配置 + `game/data/ui/ui_asset_catalog.json`（177 key / 207 文件，含来源与 sha256）。游戏内 UI 已全部完成并冻结，网页只**取用其资产与色相语言**，不修改游戏 UI。

### 1.1 游戏本体两套子系统

| 子系统 | 覆盖范围 | 关键词 |
|---|---|---|
| **局外 Galgame 界面** | 启动图 → Lunar-Flare Studios Splash → 十四行诗开场（`opening_poem`，42s，可跳过）→ 主页、选关、继续游戏（存档 50 槽）、设置、图鉴、选人/出击准备 | 晨雪玻璃 + 星序索引书页（1728×920）+ 结霜画框 + 斜向排版 + 右上切角卡 |
| **局内战斗 UI** | `BattleScene` HUD、技能条、任务面板、波次条、台词框、结算页、暂停菜单、BOSS 血条 | 深色三线玻璃（沃雅妮莎 / 薇斯纳 / 奥黛塔）+ 动态玻璃花边 + **横平竖直** |

- 三线色（`BattleStyle.GLASS_PALETTES`）：沃雅妮莎 tint `#406B8F`（accent `#7FD4FF`）、薇斯纳 tint `#3D6B57`（accent `#6FE0B0`）、奥黛塔 tint `#5C4A80`（accent `#C78BFF`）。
- 游戏开场序列：Godot 启动图 → Lunar-Flare Studios 2.6s 可跳过 Splash → 十四行诗 42s 可跳过 → 主页；网页 Splash 取「工作室启动」位置，改成 2.4s 科技终端序列、不播音频、不抄长诗动画。
- 游戏内字体：HFPoet（许可待核对，**网页不用**）、思源宋体 SemiBold（局外标题）、思源黑体 Regular（全局默认）、LXGW WenKai Lite（诗篇/旁白）、Cambria Math（血条数字）。OFL 许可文件在 `game/assets/fonts/licenses/`。

### 1.2 从游戏 UI 继承与转译（网页口径）

| 项目 | 游戏内原貌 | 网页 v3 取用方式 |
|---|---|---|
| **色相** | 夜渊 `#07182B`、深霜 `#12314D`、苍青 `#7FD4FF`、星白 `#F4FBFF`、月银 `#C7D8E8`、苍紫 `#BAC9FF`、霜薄荷 `#C8F2EF`、微金 `#F4E5B1` | 继承色相做深色科技底；不使用晨雪浅色大面板作站点主表面 |
| **母题** | 苍星（四/八芒星）、六瓣冰花、纤细霜枝 | 转译：苍星 → 节点标记 / 坐标十字 / 光标；冰花 → **霜电路 / 六角晶格**；霜枝 → 45°/90° 走线 |
| **材质** | 月夜玻璃、晨雪玻璃、动态玻璃 | 只保留深色玻璃（「霜面终端面板」）+ 1px 蓝图网格 + HUD 角括号 |
| **版式** | 书页/书脊/星序索引/斜向切角；局内横平竖直 | 保留索引编号（01–05）+ 横平竖直 + 细线；去掉书卷/书脊/斜向排版 |
| **字体** | 见 §1.1 | 思源黑体（主）+ JetBrains Mono（英数/标签/代码）+ 霞鹜文楷（仅游戏引文）；**HFPoet / 宋体主标题退役** |
| **素材规则** | 插画性整图走 `game_material`，禁止手拼；精确几何可矢量；文字不烘图；登记资产清单 | 网页同规则；占位符用 CSS/SVG 画「待补充框」，不拿旧素材拼新图 |

### 1.3 原始色板参考（游戏已批准）

| 名称 | 色值 | 网页用途 |
|---|---|---|
| 夜渊 | `#07182B` | 主背景基底 |
| 深霜 | `#12314D` | 抬升层 / 终端面板 |
| 苍青 | `#7FD4FF` | 信号色：链接、hover、焦点、进度、星点（≤10%） |
| 星白 | `#F4FBFF` | 主文字（对比 >14:1） |
| 月银 | `#C7D8E8` | 次文字 |
| 苍紫 | `#BAC9FF` | 低饱和辅助高光（≤5%） |
| 霜薄荷 | `#C8F2EF` | 冰花/晶格浅线 |
| 微金 | `#F4E5B1` | 版本/选中/警示（≤5%） |
| 深红 | `#6E1B24` / `#8E2A34` | 高难度 / 危险标签 |

配比：约 60% 夜渊/深霜 + 30% 星白/苍青 + 10% 月银/苍紫/霜薄荷。

---

## 2. 插件、设计库与美学库调研

### 2.1 插件安装（已装、已验证）

- `dsh-ui-ux-pro-max` **v1.5.1**（★9，已验证；89 种设计风格、194 个调色板、74 组字体搭配、141 条 UX 规范、25 种图表类型、22 个技术栈；`design_recommend / design_review / design_search`，离线、中文优先）。
- 安装：`dsh plugin --profile desktop add github:ChenYiming-aaa/dsh-ui-ux-pro-max`（已写入 desktop profile 的依赖与 bundles；本会话已成功调用三个工具）。

### 2.2 设计库对科技风格的结果与取舍

| 设计库结果 | 取舍 |
|---|---|
| `terminal-cli-mobile` | **采用语法**：等宽标签、命令行片段、构建日志、编号、克制光标；不采用 Matrix 绿黑、满屏 ASCII、每处闪烁 |
| `cyberpunk-ui` | 仅取 HUD 角括号/信号光；不用 glitch、霓虹紫粉、故障字 |
| `modern-dark-cinema-mobile` | 取深色层次与环境光；不采用 RN/haptics 与紫色 accent |
| `dark-mode-oled` | 不采用纯黑大底（项目夜色是蓝墨 `#07182B`） |
| 通用配色（Coding Bootcamp slate+绿） | 不采用；沿用项目夜蓝/苍青色相 |
| 库推荐字体（Archivo/Space Grotesk） | 不采用；用思源黑体 + JetBrains Mono 解决中文覆盖 |
| UX 规则（对比度、reduced motion、触控、文本重排、内容可见性） | 全部纳入 §4.9 / §5.4 |

### 2.3 美学库查询（如实）

已查询用户美学库（`style` / `theme`，关键词：科技 / 极客 / 终端 / 赛博 / 深色 / 单人工作室）：库内仅 1 条美学风格，**无匹配项**；未取用库内资产，未编造。

---

## 3. 主流前端 UI 风格联网调研（科技极客子集）

### 3.1 要点（来源见 §8）

1. 趋势是点缀层；品牌色与字体稳定优先。
2. 每屏 1–2 个关键动画；不劫持滚动。
3. CSS 优先滚动动效（`animation-timeline: scroll()/view()`）；JS 滚动监听易拖累 LCP/CLS。
4. `prefers-reduced-motion` 必须；用淡入替代位移。
5. 性能即设计：LCP <2.5s、INP <200ms、CLS <0.1。
6. 无障碍硬门槛：WCAG 2.2 AA；对比度 4.5:1；可见焦点；键盘可达。
7. 暗色模式用「背景提亮层级」而不是阴影。
8. 避免「AI 启动页」陈词（紫渐变 + 通用玻璃）；极客风靠**真实内容与真实数据**。
9. Terminal 风格可读性风险：正文不用 mono 满屏、不写满屏终端字；终端块只做标签/数据/代码/日志/档案外框，正文用黑体、行宽 ≤70ch。
10. Splash 实践：每会话一次、可跳过、2–3s 内、不阻塞内容、无布局跳动、`prefers-reduced-motion` 跳过；社区明确反感刷新重播与闪跳。
11. 多页面站点：导航层级稳定、面包屑可见、每页唯一标题/摘要、深链接可直达；共享外壳与设计令牌是「丰富但不散」的关键。

### 3.2 候选风格结论

**「寒霜终端 · FROST TERMINAL」**（Terminal CLI × Dark Cinema × 游戏霜星色相），拒绝霓虹故障风、纯黑 OLED、书卷编辑风（v1）、Brutalism。

---

## 4. 视觉设计系统（科技极客）

### 4.1 设计原则（按优先级）

1. **真实极客**：终端/数字/日志均来自仓库事实（`facts.json` / `chapters.json` / `units.json` / 真实日期），不写假入侵、假告警、假「ACCESS GRANTED」。
2. **单人工作室第一人称**：克制、专业、可验证；不虚构团队、发行日期、评测、销量。
3. **深色蓝夜为底**：夜渊/深霜 + 苍青信号 + 霜白文字；对比第一，玻璃与发光第二。
4. **终端是语法不是皮肤**：mono 只做标签/数据/代码/状态；中文正文用思源黑体；行宽 ≤70ch。
5. **细线与留白**：1px 网格/描边/角括号/十字节点；装饰只贴边/在角；一屏母题 ≤2 种。
6. **动效克制**：≤2 主动效/屏；只动 `transform/opacity/filter`；`prefers-reduced-motion` 回退；不劫持滚动、不自定义光标、不自动音频。
7. **全站统一**：所有页面共用外壳、Token、组件、页头模式与间距节奏；页面差异只来自数据与内容，不来自私有的配色/字体/组件。

### 4.2 色彩 Token（Web）

```css
:root {
  --bg-void: #040912; --night-0: #07182B; --night-1: #0A1F36; --night-2: #12314D;
  --star-0: #F4FBFF; --star-1: #C7D8E8; --muted: #7A93AA; --star-2: #BAC9FF;
  --signal: #7FD4FF; --signal-strong: #2F7BFF;
  --ok: #6FE0B0; --warn: #F4E5B1; --err: #FF7A8A;
  --danger-ink: #6E1B24; --danger-line: #8E2A34;
  --line: rgba(127,212,255,.22); --line-strong: rgba(127,212,255,.48); --line-soft: rgba(244,251,255,.12);
  --grid: rgba(127,212,255,.07);
  --panel-top: rgba(12,36,60,.78); --panel-bottom: rgba(7,24,43,.62); --panel-solid: #0A1A2C;
  --panel-border: rgba(244,251,255,.14); --glow: rgba(127,212,255,.18);
  --line-vodyanitsa: #4AA8FF; --line-vesna: #6FE0B0; --line-odette: #C78BFF;
  --radius: 8px; --radius-sm: 4px;
  --border: 1px solid var(--panel-border);
  --shadow: 0 16px 40px rgba(2,8,18,.45);
  --font-mono: "JetBrains Mono", ui-monospace, SFMono-Regular, Consolas, monospace;
  --font-cn: "Source Han Sans CN", "Noto Sans SC", "Microsoft YaHei", sans-serif;
  --font-kai: "LXGW WenKai Lite", "LXGW WenKai", cursive;
  --content-max: 1200px; --text-max: 70ch;
}
```

- 对比度：星白 on 夜渊 ≈15:1；月银 ≈11:1；`--muted` ≈5.5:1（仅次文字 ≥14px）；苍青 ≈10:1。
- **唯一颜色真源**：`src/styles/tokens.css`；组件/页面不得写裸 hex（守卫检查，见 §7.3）。
- 配比：60% 夜渊/深霜 + 30% 星白/苍青 + 10% 辅助色；终端绿/琥珀/红只做状态。

### 4.3 字体系统（HFPoet 退役）

| 角色 | 字体 | 规格 |
|---|---|---|
| 中文主标题（Hero/页头） | Source Han Sans CN Bold/Heavy | `clamp(36px, 6.5vw, 84px)` / 1.05 |
| 页面 h1 / 分区标题 | Source Han Sans CN Bold | `clamp(26px, 3.6vw, 40px)` / 1.2 |
| 正文/导航/按钮 | Source Han Sans CN Regular/Medium | 16–18px / 1.75（移动 16px）；正文 ≤70ch |
| 英文片名/eyebrow/标签/数字/代码 | **JetBrains Mono**（OFL） | 标签 11–13px 大写宽字距；代码 13–14px / 1.65 |
| 游戏引文/诗篇 | **LXGW WenKai Lite**（OFL） | 仅引用块（≤2 处/页）；18–24px / 1.9 |
| **HFPoet** | — | **不用**：不下发、不转图、不用于 OG |

- 最多 3 族；自托管 woff2 子集；`font-display: swap`；只 preload 首屏关键字体；OFL 许可正文放 `site/public/fonts/licenses/`。
- 文字不烘图；标题/正文为 HTML。

### 4.4 材质与表面

| 表面 | 用途 | 规格 |
|---|---|---|
| **终端底（夜渊）** | 全站底 | `--bg-void → --night-0` 渐变 + 低透明径向青光 + 1px 蓝图网格（alpha≈0.07，32/48px 间距，边缘渐隐） |
| **霜面终端面板** | 卡片、终端窗、列表容器、统计条、代码块 | 深色渐变（`--panel-top/bottom`）+ 1px 边框 + 内 1px 上高光；`backdrop-filter: blur(12px) saturate(1.05)`（`@supports` 回退 `--panel-solid`）；`border-radius: 8px`；不做 16px+ 大圆角 |
| **HUD 角括号** | 卡片/终端窗/图片框四角 | 1px 苍青/霜白 L 形线（12–16px）；只四角；hover 加亮 |
| **代码/日志块** | 终端片段、运行步骤、数据样例 | `#050D18` 实底 + 细网格；JetBrains Mono 13–14px；提示符/注释用 `--muted`，成功用 `--ok`，警示 `--warn`，错误 `--err` |
| **Scrim** | 图片上文字 | 垂直/水平 `rgba(4,9,18,0) → rgba(4,9,18,.86)`；保证 4.5:1 |
| **焦点环** | 键盘导航 | `outline: 2px solid var(--signal); outline-offset: 2px` |
| **扫描线/噪点** | 仅 Hero/Splash | alpha ≤0.03；`pointer-events:none`；`aria-hidden`；不压正文/代码；减少动效下静止 |

明暗层级：底（夜渊）→ 终端面板（night-1/2）→ 代码块（最暗实底）；不叠超过两层玻璃。

### 4.5 母题与图形语言

- **霜电路（主纹）**：45°/90° 1px 走线 + 4px 空心圆/苍星十字节点；只出现在页面边缘、卡片角部、区块分隔处，不穿正文。
- **六角晶格（辅纹）**：冰花六瓣 → 六边形细线晶格；用于 Splash 纹章、图片角标、背景局部（alpha ≤0.12）。
- **苍星节点 / 坐标十字**：四芒星精确 SVG（2 长 2 短 + 中心菱形）；favicon、列表符号、选中态；八芒星仅 Splash/OG 大徽记。
- **终端记号**：`[ 01 ]` 索引、`//` 注释、`>` 提示符、`\_` 光标（500ms 步进，仅 Splash/代码块）、`status: ok`、版本标签。
- 精确几何（网格、走线、角括号、星点、晶格）用 SVG/CSS；**插画性整图**（Hero、OG、章节主画）若新做走 `game_material` 整图提示词管线（人工审核、每步停等、登记 job/sha256）。
- 禁止：glitch、二进制雨、假黑客台词、Matrix 绿黑、霓虹紫粉、3D 写实冰晶/金属、粗描边、满屏装饰、烘字进图。

### 4.6 组件库（全站只用这些组件拼装）

| 组件 | 用途 | 规则 |
|---|---|---|
| `SiteHeader` | 吸顶导航 | 深色玻璃；桌面一级导航 + 两个下拉（游戏介绍 / 工作室）；移动端全屏终端菜单；当前项苍青 + 下划线 |
| `SubNav` | 介绍页二级导航 | 总览 / 玩法与系统 / 章节 / 角色与敌人；仅出现在 `/intro/**` |
| `Breadcrumbs` | 面包屑 | 全站子页；mono 路径风格 `~/silent-spring/intro/chapters/...`；首页不显示 |
| `PageHeader` | 页面头部 | eyebrow（mono）+ h1 + 英文副标（mono）+ 一行摘要 + meta chips + 可选更新时间 |
| `SectionHeader` | 区块标题 | `[ 01 — STORY ]` mono 编号 + 中文标题 + 可选英文小标 |
| `TerminalWindow` | 终端窗口块 | 标题栏（三圆点 + 路径）+ 内容；用于 whoami / 日志 / 数据样例；内容为静态 HTML |
| `HudFrame` | 媒体/关键卡片外框 | 四角括号 + 1px 边框；不滥用 |
| `Panel` | 常规卡片 | 霜面终端面板；圆角 8px；hover 提亮/边框变苍青 |
| `StatChip` / `TagChip` | 数字/标签 | mono；标签只用允许的语义色（信息/通过/警示/危险/线色） |
| `ChapterRow` | 章节索引行 | 编号 + 标题 + 摘要 + 标签 + 线色细条；整行可点；hover 左缘苍青 |
| `UnitCard` | 角色/敌人卡 | 头像 + 名称 + 角色/位阶/元素 + 线色/卷标；可点入档案 |
| `SkillRow` | 技能行 | 名称 + AP/CD/次数 mono + 描述 + 台词；可折叠 |
| `SpoilerBlock` | 剧透折叠 | 原生 `<details>`；摘要带「含第五章剧透」提示；默认折叠 |
| `CodeBlock` | 代码/终端示例 | 实底 + mono + 可选行号；横向滚动 |
| `FigureSlot` | 图片位 | `picture` + alt + caption + 尺寸占位；懒加载 |
| `PlaceholderSlot` | 占位符 | 统一虚线/HUD 框 + `[ PLACEHOLDER // id ]` + 中文待补说明（见 §6.6） |
| `Pager` | 上一页/下一页 | 章节按故事顺序、日志按时间、角色按档案顺序 |
| `RelatedLinks` | 相关页面 | 2–4 个链接；每页底部 |
| `SiteFooter` | 页脚 | 全站站点目录（路由导航）+ OFL 许可 + 仓库链接 + Replay Intro + BUILD 日期 |
| `SkipLink` | 无障碍跳转 | 每页第一个可聚焦元素，跳到 `<main>` |

### 4.7 动效与交互

- 控件 120–180ms `ease-out`；入场 400–600ms `cubic-bezier(0.16,1,0.3,1)`；Splash 见 §5。
- 允许：Splash（仅首页）；页面 Hero 入场（一次）；区块滚动入场（每屏 1–2 个，CSS view timeline + 回退）；hover/焦点；dialog 淡入；光标闪烁（仅 Splash/代码提示符）。
- 禁止：滚动劫持、自动轮播、循环霓虹呼吸、glitch、自定义光标、自动音频/视频、移动端视差。
- `prefers-reduced-motion: reduce` 关闭非必要动画、平滑滚动与 Splash；保留最终状态。
- 键盘：SkipLink、Splash 任意键跳过、导航/下拉/折叠/灯箱全键盘可达、`aria-current`。

### 4.8 响应式与网格

- 断点：`<480` / `480–767` / `768–1023` / `1024–1439` / `≥1440`。
- 网格：桌面 12 列（内容 1200px，边距 32–48px）；平板 8 列；手机 4 列（边距 20px）。详情页桌面左主内容 + 右侧 sticky TOC/侧栏；手机 TOC 折叠到标题下或省略。
- Hero 桌面 7/5 左右；平板/手机上下堆叠；`min-height: 100svh`（含 `100vh` 回退）。
- 流体字体/间距 `clamp()`；正文 70ch；代码块横向滚动；表格包在横向滚动容器里。

### 4.9 无障碍与性能门槛

- WCAG 2.2 AA：正文 4.5:1、大号/图标 3:1；状态不只靠颜色；`lang="zh-CN"`；SkipLink；地标；标题层级不跳级。
- 键盘/读屏：全部功能键盘可达；`<dialog>` 焦点管理；图片 alt（装饰图空 alt）；可访问名称；不写「点击这里」。
- 触控：≥44×44px；hover 不是唯一操作方式。
- 动效：减少动效下无强动；Splash 跳过；光标闪烁关闭。
- 性能预算：首屏传输 ≤500KB（不含 Hero 大图）；图片懒加载；LCP<2.5s、CLS<0.1、INP<200ms；无外部网络请求；Astro 静态输出默认零客户端框架 JS（仅 Splash/菜单/灯箱/搜索等小脚本）；`content-visibility: auto` 用于首屏外区块；每页独立 `title/description/canonical`；Splash 关键 CSS 内联、JS gzip ≤4KB。
- SEO：sitemap.xml、robots.txt、favicon、OG 图（1200×630，不含 HFPoet）、结构化面包屑（可选 JSON-LD）。

### 4.10 主题

- v1 只做夜间主题（夜渊底 + 霜面终端面板）；语义两层次 Token 已命名，未来可扩展但不做浅色切换。

### 4.11 统一风格的硬规则（多页面的关键）

1. **一个外壳**：所有页面经过 `BaseLayout`（Header/SubNav/Footer/SkipLink/meta）；禁止页面自己写导航/页脚。
2. **只有 4 个页面模板**：`HomeLayout`（首页）、`IndexLayout`（列表页）、`DetailLayout`（档案/详情页）、`ArticleLayout`（开发日志文章）。新页面先选模板再填内容。
3. **样式只从 Token 取**：所有颜色、字号、间距、圆角、阴影、动效时长引用 CSS 变量；组件样式集中在 `styles/components.css` 或组件 scoped 样式；**禁止裸 hex / 裸字体名 / 裸圆角**（守卫检查；`tokens.css` 例外）。
4. **页面头部固定模式**：`Breadcrumbs → PageHeader(eyebrow/h1/英文副标/摘要/meta chips) → 可选 SubNav → 主内容 → RelatedLinks/Pager → Footer`。
5. **装饰预算**：每页背景网格 + 至多 2 种母题（霜电路/晶格/星点）；装饰只在边缘/角部；正文区保持干净。
6. **区块节奏固定**：`padding-block: clamp(56px, 8vw, 96px)`；编号 SectionHeader；同一页内不混用不同风格的列表与卡片。
7. **数据不是文案**：章节/角色/技能/数字由数据生成（§6.5），编辑只写「叙述性」内容（简介、FAQ、日志、工作室故事）。
8. **占位符统一**：所有待补资产用 `PlaceholderSlot`，不出现坏图、空链接或假数据。
9. **可达性**：每个页面必须能从首页 ≤3 次点击到达；每个页面在页脚站点目录与 sitemap 登记。
10. **守卫兜底**：§7.3 的 `check_site.mjs` 在构建前强制运行，失败则不允许部署。

### 4.12 前端字符硬规则（用户口径，2027-01-01）

- **任何用户可见内容禁用两个字符**：间隔号 `·`（U+00B7）与竖线 `|`（U+007C）。覆盖范围：页面标题（含 `<title>` 与 meta description）、正文、导航、按钮、标签、占位符文案、Splash 日志、alt、aria-label、OG 文本、错误页、页脚，以及脚本生成后显示给用户的字符串。
- 允许的替代：`/`、`//`、`—`、`：`、`，`、空格，或 CSS/HTML 结构（列表、分隔线）。
- 数据层（campaign.json、units、skills 等）里原本带的 `·`（如章节名「第一次军事演习·上」、人名「阿廖沙·林德贝克五世」）在输出时统一由 `clean()` 转写为空格、`|` 转写为 `/`；**不修改游戏数据本身**。
- 机械守卫：`site/tools/check_site.mjs` 扫描全部生成 HTML 的可见文本节点与 `title/alt/aria-label/content/placeholder/value/data-*` 属性，并扫描内容源文件；任一处命中即失败。先红后绿的验证方式：临时在文案里插入 `·` 与 `|`，运行守卫应报 FAIL，移除后恢复 PASS。

---

## 5. 网页 Splash 规范（仅首页首次进入）

### 5.1 概念与定位

- 名称：**`BOOT SEQUENCE // LUNAR-FLARE STUDIOS`**。
- 目的：延续游戏「Lunar-Flare Studios 启动」的仪式感，用**终端启动 / 构建日志**语言告诉访客「这是一个人的工作室做的、真实可运行的项目」，然后进入首页 Hero。
- **不是**：假黑客入侵、长片头、自动音频/视频、每天强制片头、游戏内 42s 十四行诗动画。
- 时长：**2.4s** 桌面 / **1.9s** 移动；任意点击/按键/ESC 跳过。

### 5.2 时间线（桌面；数据来自 `facts.json`）

| 时间 | 画面 | 文本 / 数据 |
|---|---|---|
| 0.00–0.30s | `#040912` 底 + 蓝图网格淡入；中心光标闪烁；扫描线 ≤3% | — |
| 0.30–0.90s | 中央 **霜星纹章** SVG 线描：六角晶格外框 + 四芒苍星 + 十字准星（stroke-dashoffset，苍青→星白） | 左上 mono：`LUNAR-FLARE STUDIOS // BOOT` |
| 0.90–1.80s | 日志逐行出现（每行 ~160ms；`>` 苍青，字段月银，值星白，`0 FAIL` 终端绿） | `> ENGINE    GODOT 4.7.2 / GDSCRIPT`<br>`> CHAPTERS  5 / 5 PLAYABLE`<br>`> CONTENT   37 UNITS / 62 SKILLS / 10 MAPS`<br>`> QUALITY   362 SUITES / 12,325 ASSERTIONS / 0 FAIL`<br>`> STUDIO    SOLO / LUNAR-FLARE STUDIOS` |
| 1.80–2.20s | 纹章收缩为标题星标；中央定格标题 + 底部 1px 进度线走满 | `THE SILENT SPRING`（Mono Bold 宽字距）+ `寂静的春天`（思源黑体 Bold）；`[ CLICK / ANY KEY TO SKIP ]` |
| 2.20–2.40s | 覆盖层 `opacity 1→0`（0.2s）；Hero 已在其下绘制；结束后移除节点；焦点回 `<main>` | — |

> 数字为 2027-01-01 实测（362 套件 / 12,325 断言 / 0 失败，WALL 95.2s；328 个 GDScript；37 单位 / 62 技能 / 10 地图；182 UI key / 168 个已存在资源文件）；页面与 Splash 统一读 `facts.json`（含 `measured_at`），**禁止多处硬编码**。

### 5.3 触发 / 跳过 / 回退规则（硬性）

| 场景 | 行为 |
|---|---|
| 访问首页 `/` 且新会话 | 播放完整序列（桌面 2.4s / 移动 1.9s），到时自动结束并移除 DOM |
| 首页同会话刷新/返回 | 不重播（`sessionStorage` key `lfs_intro_seen`） |
| 直接进入任何次级页面（`/intro/...`、`/gallery/` 等） | **不播 Splash**；直接到页面（分享链接即时可用） |
| 首页 URL 带 hash（`/#chapters`） | 跳过 Splash 直接到锚点 |
| `/?splash=1` 或页脚 `REPLAY INTRO`（仅首页有效） | 强制重播（清会话标记后播放） |
| `/?splash=0` | 强制跳过 |
| 任意点击 / 按键 / ESC | 立即跳过（≤1 帧隐藏，键盘事件只消费一次） |
| `prefers-reduced-motion: reduce` | **默认直接跳过**；若强制回放，仅显示静态标题卡 0.5s 后消失（无逐行/线描/闪烁）并带跳过按钮 |
| JS 禁用/未加载 | `<noscript>` 样式隐藏 Splash；Hero 始终在 DOM 中；CSS 动画自身有结束状态；JS 再移除节点兜底 |
| `sessionStorage` 不可用 | `try/catch`：本次加载播一次，不抛错、不阻塞 |
| 慢网/低端设备 | Splash 不依赖图片/字体下载；背景纯 CSS；`font-display: swap`；主视觉并行加载 |

> 可选开放项：若以后希望「从任意页面首次进入也播 Splash」，只需在 `BaseLayout` 用配置开关 `splashOnAnyLanding` 放开；**默认仅在首页**（对深链接与 SEO 更友好）。

### 5.4 无障碍与性能硬约束

- Splash 层 `aria-hidden="true"`（装饰文字）；跳过按钮是真实 `<button>`（可聚焦、命名「跳过开场」）；不 `inert` 锁死页面；Tab 可直接进入页面内容。
- 对比度 ≥4.5:1；无 >3Hz 闪烁、无大幅位移/视差；减少动效全静态。
- `position: fixed; inset: 0` 脱离文档流 → 无 CLS；Hero 在覆盖层之下已渲染（非 `display:none`）；若 Splash 成为 LCP 候选，其绘制约 0.3–0.5s，远低于 2.5s 预算。
- 无音频、无 Cookie、无网络请求；只写一个 `sessionStorage` 标记。

### 5.5 代码落点（实施阶段）

- `src/layouts/BaseLayout.astro` 仅在 `isHome && showSplash` 时渲染 `<div id="boot-splash">`；`<head>` 内联 Splash 关键 CSS（≤2KB）；`<noscript><style>#boot-splash{display:none}</style></noscript>`。
- `src/scripts/splash.ts`（编译为小脚本）：读 `sessionStorage` / URL 参数 / hash / `matchMedia` → 决策、跳过事件、移除节点、恢复焦点、写标记。
- 数据：`src/data/generated/facts.json`（构建脚本生成/校验）。

### 5.6 验收清单（Splash）

- [ ] 首页新会话 ≤2.5s 自动进入 Hero，无 CLS / 横向滚动 / console error；
- [ ] 点击/按键/ESC ≤1 帧跳过，不移位；
- [ ] 同会话刷新不重播；`/?splash=1` 与 `REPLAY INTRO` 可重播；`/?splash=0` 跳过；`/#chapters` 跳过并定位；
- [ ] 次级页面（`/intro/chapters/fairy-village/` 等）直接打开不播 Splash；
- [ ] `prefers-reduced-motion` 默认不播；强制回放仅静态卡；
- [ ] 禁 JS / 禁 `sessionStorage` 页面正常无永久遮罩；
- [ ] 读屏不读 Splash 装饰文本、可读出并触发跳过按钮；
- [ ] Splash 资源 ≤4KB gzip；Lighthouse 移动性能 ≥85、无障碍 ≥95；
- [ ] 360×800 / 768×1024 / 1440×900 / 1920×1080 不溢出。

---

## 6. 多页面信息架构与逐页编排

### 6.1 站点地图（路由表）

| 路由（相对 `/Genshin_chess/`） | 页面 | 模板 | 数据来源 | 阶段 |
|---|---|---|---|---|
| `/` | 首页（唯一 Splash） | HomeLayout | chapters / facts / gallery / devlog / release / 编辑文案 | P1 |
| `/intro/` | **游戏介绍 · 总览** | IndexLayout | 编辑文案 + chapters + facts | P1 |
| `/intro/gameplay/` | **玩法与系统** | DetailLayout（TOC） | 编辑文案 + 规则文档 + 代码/数据 | P1 |
| `/intro/chapters/` | 章节索引 | IndexLayout | `chapters.json`（campaign + maps） | P1 |
| `/intro/chapters/fairy-village/` | 第一章《妖精村》 | DetailLayout | `chapters.json` + 章节编辑文案 + units + 占位图 | P1 |
| `/intro/chapters/betegale-lake/` | 第二章《贝特佳勒湖战役》 | 同上 | 同上 | P1 |
| `/intro/chapters/training-camp-i/` | 第三章《第一次军事演习·上》 | 同上 | 同上 | P1 |
| `/intro/chapters/training-camp-ii/` | 第四章《第一次军事演习·下》 | 同上 | 同上 | P1 |
| `/intro/chapters/avengers/` | 第五章《复仇者们》（含剧透折叠） | 同上 | 同上 | P1 |
| `/intro/characters/` | **角色与敌人索引** | IndexLayout + 筛选 | `units.json`（27 条 codex + 派生可操作名单） | P2 |
| `/intro/characters/<unit-id>/` | 角色/敌人档案（自动生成，约 27 页） | DetailLayout | units + skills + chapters 引用 | P2 |
| `/gallery/` | 画廊 | IndexLayout + 筛选 | `gallery.json`（正式素材 + 占位） | P2 |
| `/devlog/` | 开发日志索引 | IndexLayout | 内容集合 `devlog/*.md` | P2 |
| `/devlog/<slug>/` | 日志正文（首批 3 篇种子） | ArticleLayout | `devlog/*.md` | P2 |
| `/download/` | 获取与安装 | DetailLayout | `release.json`（占位/即将发布）+ 编辑文案 | P1（占位）/P3（正式） |
| `/studio/` | 关于工作室 · 单人开发 | DetailLayout | facts + 编辑文案 + devlog | P2 |
| `/studio/stack/` | 技术与架构 | DetailLayout（TOC） | facts + 架构文档 + 代码块 | P2 |
| `/faq/` | 常见问题 | DetailLayout | 编辑文案（未知项标「待公布」占位） | P2 |
| `/credits/` | 制作、致谢与许可 | DetailLayout | 字体 OFL + 素材清单 + 编辑文案 | P2 |
| `/404.html` | 终端 404 | UtilityLayout | 静态 | P0 |
| `/sitemap.xml`、`/robots.txt` | 搜索引擎 | 构建生成 | 路由表 | P0 |

- 路由 slug 用英文小写 kebab（稳定、可读、可分享）；章节 slug ↔ 关卡 id 的映射写在 `chapters.json`。
- **三击可达**：首页 → 介绍/列表 → 详情；任意页面在页脚站点目录与 `sitemap.xml` 登记。
- 可选后续：`/changelog/`（由 CHANGELOG 生成）、`/en/` 多语言、命令面板搜索（§7.11）。

### 6.2 全局导航 / 面包屑 / 页脚

- **一级导航**（桌面）：`游戏介绍 ▾`（总览 / 玩法与系统 / 章节 / 角色与敌人）· `画廊` · `开发日志` · `获取` · `工作室 ▾`（关于 / 技术与架构）· 右侧 `GITHUB ↗`。mono 编号 + 当前项高亮。
- **二级导航 SubNav**（所有 `/intro/**` 页面）：`总览 | 玩法与系统 | 章节 | 角色与敌人`。
- **面包屑**：每页顶部，首页不显示；章节详情如 `首页 / 游戏介绍 / 章节 / 妖精村`；角色档案如 `首页 / 游戏介绍 / 角色与敌人 / 沃雅妮莎`。
- **移动端**：`MENU ≡` 打开全屏终端菜单（站点目录 + 仓库 + Replay Intro）。
- **页脚（全站统一）**：三列目录（游戏 / 探索 / 关于）+ OFL 许可 + 素材声明 + GitHub/Gitee + `REPLAY INTRO` + `BUILD 2026-12-31`。页脚是「站点总目录」，保证任何页面 ≤2 次点击可到其它任意页面。

### 6.3 页面模板与统一头部

```text
BaseLayout
├─ SkipLink → <main>
├─ SiteHeader（吸顶导航）
├─ [若首页] BootSplash
├─ <main>
│  ├─ Breadcrumbs（非首页）
│  ├─ PageHeader：eyebrow(mono) / h1 / 英文副标(mono) / 摘要 / meta chips
│  ├─ [若 /intro/**] SubNav
│  └─ 模板主体
│     - HomeLayout：Hero + 各区块
│     - IndexLayout：筛选/统计 + 列表/网格
│     - DetailLayout：主内容 + 右侧 sticky TOC/侧栏 + Pager + RelatedLinks
│     - ArticleLayout：文章头部 + 正文 + 上一篇/下一篇 + 相关章节
└─ SiteFooter
```

- 所有页面 H1 唯一；英文副标是装饰性 mono（不替代中文标题）。
- 每页头部可放 `// UPDATED 2026-12-31` 或实测日期（数据来自 facts）。

### 6.4 逐页编排（内容大纲）

#### 6.4.1 首页 `/`

| 顺序 | 区块 | 内容 | 组件/说明 |
|---|---|---|---|
| 0 | Splash | 终端启动序列 | §5（仅首页） |
| 1 | Hero | eyebrow `LUNAR-FLARE STUDIOS // SOLO DEV // GODOT 4.7`；H1 `寂静的春天` + 英文 `THE SILENT SPRING`；tagline；CTA `[ 01 ] 查看五章战役`（→ /intro/chapters/）+ `[ 02 ] 获取 · 即将发布`（→ /download/）；右侧 HUD 主视觉位（占位符直到主视觉定稿） | `PageHeader` 变体 / `HudFrame` / `PlaceholderSlot(hero)` |
| 2 | 序章三支柱 | 战棋规则 · 同场景叙事 · 随时可停可续 | 三列，霜电路 SVG 图标 |
| 3 | 五章索引 | 5 行 ChapterRow（编号、标题、标签、线色条），点击进详情 | `chapters.json` 生成 |
| 4 | 游戏介绍入口 | 3–4 张入口卡：玩法与系统 / 章节与故事 / 角色与敌人 / 幕后工作室 | 链到 /intro/gameplay、/intro/chapters、/intro/characters、/studio |
| 5 | 画廊精选 | 6–8 格（优先占位或真实素材），`FIG.xx` 标号 | 链到 /gallery |
| 6 | 开发日志精选 | 最新 3 篇（日期、标题、摘要） | 链到 /devlog |
| 7 | 获取条 | Release 状态（占位 `[ COMING SOON ]`） + 源码运行步骤链接 | 链到 /download |
| 8 | 页脚 | 全站目录 | SiteFooter |

#### 6.4.2 游戏介绍 · 总览 `/intro/`

- **PageHeader**：eyebrow `01 // GAME OVERVIEW`；H1 `游戏介绍`；副标 `THE SILENT SPRING — OVERVIEW`；摘要一句；meta chips：类型（2D 网格战棋）/ 平台（单机 PC） / 引擎（Godot 4.7.2 · GDScript） / 语言（简体中文） / 状态（5 章可玩 · 开发中）。
- **快速事实条（StatStrip）**：5 章 / 10 张地图 / 37 单位 / 62 技能 / 336 测试套件（来自 facts，带 measured_at）。
- **「这是什么游戏」**：4 段简介（RimWorld 信息密度 + X-COM 节奏、行动栈、同场景叙事、随时存档）；每条配一个图标。
- **「世界与故事」**：无剧透简介 + 「三线框架（沃雅妮莎线 / 薇斯纳线 / 奥黛塔线）」+ 链到章节索引（第五章剧透折叠）。
- **「玩法一瞥」**：图标卡（AP 与行动轴 / 命中—闪避—护甲—护盾—HP / 格子掩体与探身 / Hediff / 反应与监视 / 数据驱动关卡）+ 链到 /intro/gameplay/。
- **「适合谁 / 设计目标」**：3–5 条。
- **下一步**：卡链到 玩法与系统 / 章节 / 角色与敌人。

#### 6.4.3 玩法与系统 `/intro/gameplay/`（详细介绍）

右侧 sticky TOC；正文章节：

1. **回合与行动经济**：大回合 / 行动轴 / AP 规则（主武器 = 全 AP + 结束回合、副武器/换弹 = 1AP 不结束，来自 `ApEconomy`）；行动栈与插入点。
2. **一次射击的完整链条**：命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP；代码块展示唯一开火链 `BattleAction → CombatFireService → CombatTarget → AttackResolver`；说明「UI 不算命中/伤害，AI 与真实开火共用同一 Resolver」。
3. **棋盘与格子掩体**：全身挡视线 / 半身可通行 / 探身射击；寻路 `AStarGrid2D`；地形（可由数据驱动）。
4. **行动栈与回合外反应**：监视 / 借机攻击 / 受击反击；「同一 (单位, 反应定义) 只有一个反应源」的唯一登记契约。
5. **状态效果（Hediff）**：flat / percent / multiply / tick 伤害 / 蹲伏解除等（概括性说明 + 数据来自 `data/hediffs`）。
6. **角色与技能**：主动技能 / 被动 / 反应；技能数据独立文件；典型技能机制概览（避免剧透 vol5 核心内容，剧透技能用 SpoilerBlock）。
7. **关卡结束条件**：annihilation / rescue / defense / survival + 剧本 gate；不做「全灭了就赢」的硬编码。
8. **存档与暂停**：自动存档（每 180 帧/6 秒节流）、ESC 存读、主页「继续游戏」50 槽（搜索/排序/改名/删除）、战斗内 10 槽；读档回同一手（血量/AP/站位/回合/行动轴/波次/尸体/倒地倒计时）。
9. **操作方式**：鼠标驱动；点击单位/格子移动或攻击；底部技能栏；右侧信息栏；ESC 暂停。
10. **规则数据说明**：数值来自 JSON 配置（`data/units` / `data/skills` / `data/weapons` / `data/hediffs` / `data/maps`），可复现（20 局存档对拍、全量门禁），链到 /studio/stack/。

- 每节：标题 + 1–2 段 + 可选示意图（SVG 蓝图/占位）+ 可选代码/数据块；文末「以游戏内实际版本为准」。
- 数据来源：`doc/战斗部分专题/战棋战斗机制.md`、`ARCHITECTURE.md`、`README.md`；编辑成玩家/开发者都能读的说明。

#### 6.4.4 章节索引 `/intro/chapters/`

- **PageHeader**：`02 // CHAPTER INDEX`、`章节索引`、摘要。
- **路线图（CampaignGraph）**：从 `campaign.json` 的 `requires` 生成 01 → 05 单链；显示三条角色线图例（沃雅妮莎 / 薇斯纳 / 奥黛塔），并注明后两条线内容预留（真相来自 README 已知限制）。
- **章节列表**：5 个 `Panel`（或 ChapterRow 大卡）：编号、标题、类型标签（`ANNIHILATION` / `RESCUE` / `TRAINING · HARD` / `TRAINING HARD + MV` / `3-IN-1 MAP · EPIC`）、地图尺寸、波次数、剧本章数、必需角色头像小列表（`required_units` → 角色档案链接）、简介 2 行截断；点击进详情。
- **图例说明**：标签/难度色（`hard` / `epic` / 普通）；剧透提示（第五章）。
- 数据：`chapters.json`（campaign + maps + manifest 派生）；**不手写章节卡片**。

#### 6.4.5 章节详情 `/intro/chapters/<slug>/`（模板，5 页）

| 区块 | 内容 | 数据/组件 |
|---|---|---|
| PageHeader | breadcrumb、eyebrow `VOL.01 / CHAPTER`、H1 标题（campaign title）、英文副标、故事摘要（长版可折叠）、meta chips：玩法类型 / 地图尺寸 / 难度 / 波次 / 剧本章数 / 必需角色数 | `chapters.json` + TagChip |
| 概览 StatStrip | 地图尺寸、波次、剧本段落数、必需角色数、难度 | 同上 |
| STORY | campaign description + 编辑补充（章节剧情梗概，分段；第五章关键剧透默认折叠） | `SpoilerBlock` |
| OBJECTIVE / 规则 | 该章结束条件（`clear`）+ 特殊规则（如营救 3/6/9 档评价、高难度特训 control_units、三合一地图、BOSS 行动循环） | maps 数据 + 编辑文案 |
| 登场角色 | 从关卡 `units` / `required_units` / `waves` 生成我方与敌方头像列表（去重；训练假人/待机单位单列），链接到角色档案 | `UnitCard`（小尺寸） |
| 玩法要点 | 3–5 条要点（编辑文案） | 列表 |
| 画面 | 2–4 个截图位（真实图或 `PlaceholderSlot(chapter-art)`） | `FigureSlot / PlaceholderSlot` |
| 开发笔记 | 若有相关 devlog 则链接；否则隐藏 | `RelatedLinks` |
| Pager | 上一章 / 下一章（故事顺序） | `Pager` |

- 第五章：章节摘要顶部放「含第五章核心剧透」提示；剧透内容全部进入 `SpoilerBlock`；不默认展示结局细节。
- 占位：真实截图未提供前用 `PlaceholderSlot`（统一虚线框 + 说明），不拿游戏内旧图拼。

#### 6.4.6 角色与敌人索引 `/intro/characters/`

- **PageHeader**：`03 // ROSTER`、`角色与敌人`、摘要（数据来自 `data/units`）。
- **筛选条**（无 JS 可用分组）：全部 / 可操作角色 / 剧情人物 / 敌人；以及按章过滤（可选）。
- **分组**：跟上游戏图鉴口径（codex.tab：characters / npcs / enemies），并另行派生「可操作角色」= 5 个关卡 `required_units` 的并集（当前 10 个 id）；这避免手写名单漂移。
- **卡片**：`UnitCard`（头像、显示名、name_en、role、element、rank/位阶、卷/线色点、技能数）；有 codex 的 27 条都有档案页；无 codex 的 10 条（如训练假人/幸存者等）不生成独立档案页，在列表底部/章节页中作为「未收录单位」展示（只列名字，不放假资料）。
- **数据真实性提示**：页面标注数据来源与生成时间；缺失字段显示「—」而不是编造。

#### 6.4.7 角色/敌人档案 `/intro/characters/<unit-id>/`（自动生成，27 页）

**布局**：桌面左主内容 + 右 sticky 侧栏（档案卡）。

- **PageHeader**：breadcrumb（首页 / 游戏介绍 / 角色与敌人 / 名称）、eyebrow `ARCHIVE // <ID>`、H1 显示名、英文名（`name_en`）、meta chips：分类（角色/NPC/敌人）、role、element、rank、volume。
- **档案卡（侧栏）**：头像（`avatar`）+ 位阶/定位/元素 + 立绘/小人切换（若素材存在；否则占位符）+ 出现章节链接。
- **基础信息**：来自 units JSON 的 `role` / `element` / `rank` / `ai_profile`（敌人可以显示 AI 类型/行为标签，不泄露内部参数）。
- **属性表（可选）**：`level1`（字段名以实际 JSON 为准：HP/SHOOT/STRIKE/DEF/ARMOR/WILL/MOTIVE/SPEED）用表格/数据条展示；敌人多等级（level1–3）可用页签或折叠。
- **技能（核心）**：`skills` 展开 + 反应（`reactions`）：每个 `SkillRow` 显示名称、AP/CD/次数（有则显示）、描述、台词引用（`quote`）；被动单独分组；第五章/敌方 BOSS 技能默认折叠（SpoilerBlock）。
- **长文档案（编辑补充，可选）**：`characters/<id>.md`；没有则显示 `PlaceholderSlot(bio)` 或不显示该区块（不留空白坏样式）。
  > 实查：单位 JSON 的 `codex` 块目前只含 `tab/order/display_name`（27 条）；**没有长文传记字段**；长文需编辑补充或后续扩展数据。
- **台词/语音**：data 中无 quote 则隐藏；不编造。
- **相关章节**：从关卡 `units/required_units/waves` 反查出现章节（自动）。
- **Pager**：按图鉴顺序（codex.order）或列表顺序上一页/下一页。
- **说明**：27 个 codex 单位自动生成；无 codex 的单位不建档案页。

#### 6.4.8 画廊 `/gallery/`

- **PageHeader**：`04 // GALLERY`、`画廊`、摘要（含素材说明：均为项目自有正式美术；占位待补）。
- **筛选 chips**：全部 / 章节 / 角色 / 场景 / 界面 / 未分类（用纯链接查询参数或小型 JS，保持无 JS 可用）。
- **网格**：2–3 列编辑式网格；每格 `FigureSlot`（真实图）或 `PlaceholderSlot(gallery-xx)`；caption 含 `FIG.01`、所属章节、一句说明。
- **灯箱**：点击真实图打开 `<dialog>`（ESC/焦点陷阱/上一张下一张键盘）；占位格不可点/无灯箱。
- **图片数据**：`gallery.json` 每条 `{id, src, alt, caption, chapter, tags, status: "ready"|"placeholder", source, license}`；**占位项也登记**，素材到位只改数据不改代码。
- **当前阶段**：首批可放现有正式素材（如 Splash 背景、章节背景、CG 分镜、UI 框架，需按 §7.7 登记）；其余用占位符。

#### 6.4.9 开发日志 `/devlog/` 与正文 `/devlog/<slug>/`

- **索引**：PageHeader（`05 // DEVLOG`、`开发日志`）；按日期倒序的文章列表（日期 mono、中文标题、标签：内容/系统/修复/工程、摘要、阅读时间）；可选按标签筛选；分页（每页 10 篇）。
- **文章页**：ArticleLayout：breadcrumb、日期/标签/阅读时间、H1、摘要、正文（Markdown/MDX，支持代码块、图片占位、SpoilerBlock）、右侧 TOC（长文）、上一篇/下一篇、相关章节链接。
- **内容来源**：`src/content/devlog/*.md`（frontmatter：title/date/tags/summary/draft）；**首批 3 篇种子**（可从 CHANGELOG 中 2026-12-27 UI 收尾、2026-12-29 第五章审计收口、2026-12-31 全量门禁等里程碑编辑成篇，事实核对后发布）；**不直接灌整份 CHANGELOG**。
- **草稿**：`draft: true` 不进构建；发布前人工审核；事实数字引用 facts。

#### 6.4.10 获取与安装 `/download/`

- **PageHeader**：`06 // DOWNLOAD`、`获取`、摘要。
- **Release 状态卡**（顶部）：由 `release.json` 驱动：
  - `status: planned`（当前默认）：大号 `[ COMING SOON ]` + `Windows 发行包制作中` + 占位按钮 `[ PLACEHOLDER // release-button ]`（不可点，不是 `href="#"`）+ 预计平台/版本字样标「待公布」；
  - `status: preview/released`：版本号、日期、大小、SHA256、平台按钮、GitHub Releases 链接、镜像（可选）。
- **系统需求表**：占位（OS / CPU / 内存 / 显卡 / 存储，标「待公布」）；配置确定后填真实值。
- **运行源码**（现在就能做）：终端代码块：
  ```text
  git clone https://github.com/Toasteroid/Genshin_chess.git
  # Godot 4.7+ (.NET) 打开 game/ → F5
  ```
  + 链接 GitHub 仓库。
- **安装/常见问题**：3–5 条折叠（未确定项标「待公布」）+ 链 /faq/。
- **更新日志**：链 /devlog/ 或 GitHub CHANGELOG。

#### 6.4.11 关于工作室 `/studio/`

- **PageHeader**：`07 // STUDIO`、`关于工作室`、摘要。
- **`> whoami` 终端窗**：solo developer / Lunar-Flare Studios / Godot 4.7.2 / GDScript；真实事实。
- **「一个人的工作室」叙述**：为什么做、怎么做（数据驱动、全量门禁、美术管线）；克制真诚。
- **可验证的工程数据**（facts.json）：5 章可玩 / 317 GDScript / 336 测试套件 / 11,578 断言 / 0 失败 / 177 UI key / 207 文件 / 37 单位 / 62 技能 / 10 地图（带 measured_at）。
- **Build in public**：GitHub 链接（Gitee 镜像目前因配额未同步，站内不写内部事务）；文档/架构链接。
- **入口**：链到 /studio/stack/、/devlog/、/credits/。
- **联系/署名**：Lunar-Flare Studios；联系渠道未定前用 GitHub Issues（不编邮箱）。

#### 6.4.12 技术与架构 `/studio/stack/`

面向开发者与极客受众的深度页（右侧 TOC）：
1. **技术栈**：Godot 4.7.2 .NET / GDScript / JSON 数据文件；单机 PC。
2. **架构五层**：shared → core → systems → ui → scenes（引用 BUILD.md 事实）；用 SVG/代码块框图。
3. **单一战斗真相**：`BattleAction → CombatFireService → CombatTarget → AttackResolver`。
4. **内容工业化**：地图/角色/技能皆 JSON；数据驱动；内容卷隔离（VolumeAudit / VolumeScope / 指纹 / digest）。
5. **质量门禁**：336 套件 / 11,578 断言；ARCH_GUARD / FRESH_GUARD / COMMIT_GUARD；20 局存档对拍；真实点击验收（数字带 facts 日期）。
6. **存档系统**：唯一写入口 `Save` / `SaveService`；槽位管理；headless 隔离。
7. **UI 资产清单**：177 key / 207 文件；`game_material` 整图生成 provenance。
8. **站点自身**：本站静态构建（Astro）、数据同源生成、CI 守卫（呼应极客主题）。
- 每节有代码/数据示意块（静态文本）与「详见仓库文档」链接。

#### 6.4.13 常见问题 `/faq/`

分组折叠（原生 `<details>`，键盘可用）：
- **获取与平台**：平台（单机 PC / 当前 Windows 源工程；发行包「待公布」）、价格（未知 → 占位「待公布」）、配置（占位）、语言（简体中文；其它待定）。
- **玩法与操作**：鼠标操作、存档、失败重试、难度（normal/hard/epic 数据）。
- **内容进度**：目前 5 章可玩；后续章节（薇斯纳线/奥黛塔线预留，内容未定）；更新（开发日志）。
- **技术与开发**：引擎、开源（仓库可看；许可证范围说明，素材暂未附开源许可）；贡献/反馈（GitHub Issues）。
- **许可与素材**：字体 OFL；游戏素材自有；引用请联系作者。
- 不确定答案必须写「待公布 / TBD」占位，不编造。

#### 6.4.14 制作与致谢/许可 `/credits/`

- 工作室署名 `Lunar-Flare Studios`；「设计 / 程序 / 美术 / 文本：Lunar-Flare Studios（单人工作室）」。
- **字体许可**：Source Han Sans CN（OFL 1.1）、LXGW WenKai Lite（OFL 1.1）、JetBrains Mono（OFL 1.1）；列文件与许可链接/全文；不再列 HFPoet。
- **引擎/工具**：Godot 4.7.2（MIT）；第三方插件与素材清单（以仓库实际为准，未核实先不列或占位「待补充」）。
- **素材声明**：游戏美术/音频为项目自有；AI 生成素材保留 job/候选/sha256 记录；「其余素材暂未附开源许可证；如需引用请先联系作者」（来自 README）。
- **站点技术**：Astro 静态构建；无追踪/无 Cookie。
- **联系**：GitHub 仓库/Issues。
- **页面说明**：不是法务文件；正式发行前可请用户复核。

#### 6.4.15 404 `/404.html`

终端风格错误页：`ERR 404 // PATH NOT FOUND`（中文说明）、返回首页按钮、站点目录（常用页面链接）、`> _` 光标；保持全站 Shell（导航/页脚）。

#### 6.4.16 通用页脚「站点目录」

页脚列出全部路由分组（首页 / 游戏介绍子页 / 画廊 / 开发日志 / 获取 / 工作室子页 / FAQ / 致谢 / GitHub / 字体许可 / Replay Intro）；任何页面都能一次点击到全站。

### 6.5 数据与内容单一真相映射

| 内容 | 真源 | 构建期产物 | 使用页面 |
|---|---|---|---|
| 章节标题/简介/线/解锁链 | `game/data/campaign/campaign.json` | `chapters.json`（含 slug、requires 链） | 首页、章节索引/详情、角色「出现章节」 |
| 章节类型/尺寸/难度/波次/章节数/必选角色 | `game/data/maps/<id>.json` + `content_manifest.json` | `chapters.json` | 章节索引/详情、图例 |
| 单位 codex（27 条，tab/order/display_name）与属性/技能/反应 | `game/data/units/*.json`（+ `data/skills/*.json`） | `units.json`（含派生：可操作名单 = required_units 并集；出现章节） | 角色索引/档案、章节登场角色、首页 stats |
| 事实数字（测试/断言/脚本/UI key 等） | 仓库实测 + `facts.json`（`measured_at`） | `facts.json`（构建期校验基础计数） | Splash、统计条、studio、stack、devlog |
| 画廊图片与说明 | 编辑维护 `gallery.json` + 游戏正式素材/新生成资产 | `gallery.json` | 画廊、首页精选、章节画面 |
| 开发日志 | `site/src/content/devlog/*.md` | 内容集合 | devlog 索引/正文、首页精选 |
| Release 信息 | `site/src/data/release.json`（planned / preview / released） | 构建读取 | 下载页、首页获取条 |
| 占位符台账 | `site/src/data/placeholders.json` | 构建校验 | 全站 |
| 编辑文案（介绍、玩法、FAQ、工作室、致谢、章节/角色补充） | `site/src/content/pages/*.md`、`site/src/content/chapters/<slug>.md`、`site/src/content/characters/<id>.md` | Astro 内容集合 | 对应页面 |
| 字体与许可 | `site/public/fonts/` + OFL 文本（从 `game/assets/fonts/licenses/` 复制） | 静态 | 页脚/致谢 |

- **更新流程**：游戏数据变更 → 重新跑 `sync_content.mjs` → 生成 JSON → 构建；编辑文案与数据在页面上拼接（数据字段由脚本生成，编辑只写叙述性补充，不覆盖数据字段）。
- **禁止**：在 HTML/组件中手写章节/角色/关键数字；重复抄写同一文案到多个页面；用「旧素材拼新图」充当正式主视觉。
- **缺失值**：字段不存在时显示「—」或隐藏区块；禁止编造。

### 6.6 占位符体系（用户确认：这些先用占位符）

**组件 `PlaceholderSlot`**：
```text
┌ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┐   ← 1px dashed 边框（--line），四角 HUD 括号
│  [ PLACEHOLDER // release-banner ]      │   ← mono 11–12px，--muted/--signal
│  发行版主视觉 · 待补充                    │   ← 中文说明 14px
│  计划 1600×900 · AVIF/WebP               │   ← 规格提示（可选）
└ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┘   ← aspect-ratio 固定，防 CLS；不可点击
```
- 所有占位统一这个样式（可带 `aspect-ratio`、尺寸、说明文字），**明确标注占位**，不做得像真实内容；不参与灯箱/搜索索引。
- **台账** `placeholders.json`：`{ id, route, slot, what, requirement, preferredSize, phase, status }`；`status: pending|ready`。构建守卫要求：页面用到的 placeholder id 全部在台账内；台账里 pending 的 id 至少被一处引用（或允许 `unused` 标记）；无占位符则不留空。
- **首批占位清单**（示例）：

| id | 位置 | 待补内容 | 规格建议 |
|---|---|---|---|
| `hero-main` | 首页 Hero 右侧 | Hero 主视觉（霜夜蓝图 / 终端 HUD / 游戏官方视觉） | 1600×1200 或 16:9；AVIF/WebP；走管线或正式美术 |
| `og-home` | 首页 OG | 1200×630 科技风 OG 图 | 静态图 |
| `release-banner` / `release-button` | /download/ 与首页获取条 | Windows 发行包信息与下载按钮 | 由 `release.json` 驱动，状态变为 released 时替换为真实链接 |
| `chapter-01-shot-1` … `chapter-05-shot-2` | 各章详情「画面」 | 实机截图 2–4 张/章 | 16:9，≥1600px 宽，WebP/AVIF；正式宣传素材需登记 |
| `gallery-001` … | /gallery/ | 画廊正式图（先放现有正式素材，其余占位） | 见 gallery.json |
| `character-bio-<id>` | 角色档案 | 长文人物档案（如有） | Markdown 编辑 |
| `trailer` | 首页/介绍 | 宣传视频（可选） | 16:9，poster + 显式播放按钮；不自动播放 |
| `favicon` / `icon` | 全站 | 苍星节点图标 | SVG/ICO（精确几何可程序化） |

- **合规**：占位符是 CSS/SVG 几何，不是「用旧素材拼新资源」；正式主视觉/章节插画如需新图，走 `game_material` 整图管线并经你审核。

### 6.7 剧透策略

- **第五章（vol5）与终局相关内容**：章节详情页顶部提示「含第五章剧透」；剧情梗概/结局/关键角色身份等放入默认折叠的 `SpoilerBlock`；进入后用户自行展开。
- **角色档案**：`volume: vol5` 的单位或 BOSS（如 `Vesna_alter`、元帅）在索引卡上显示剧透徽记，档案剧情/技能区默认折叠。
- **画廊**：第五章 CG 标 `SPOILER` 并默认模糊/折叠（可选）；不自动播放。
- **实现**：原生 `<details>`（无 JS 可用），样式与终端面板一致；默认折叠、不持久化展开状态。
- **不剧透范围**：英雄/系统/玩法/技术页面使用无剧透内容；vol5 机制概括为「BOSS 固定行动循环 / 三合一地图」，不写结局。

### 6.8 文案方向（科技极客版）

- **语气**：第一人称、短句、可验证；像给同行的构建报告与游戏档案；中文正文 + mono 英文标签。
- **真实数据**（带日期/来源）：`一个人的工作室`、`5 章可玩`、`Godot 4.7.2 · GDScript`、`317 个脚本`、`336 套件 / 11,578 断言 / 0 失败（2026-12-31 实测）`、`177 UI key / 207 文件`、`37 单位 / 62 技能 / 10 张地图`。
- **禁止**：假终端入侵台词、假评测/销量/发行日期、夸张营销词、编造团队/办公室、虚构未确认信息（价格、平台、语言、日期）。
- **Hero 示例**：eyebrow `LUNAR-FLARE STUDIOS // SOLO DEV // GODOT 4.7`；H1 `寂静的春天`；EN `THE SILENT SPRING`；tagline `一个人的工作室，五个可玩的战棋章节。战棋 × Galgame 叙事 × 随时可停可续的存档。`；CTA `[ 01 ] 查看五章战役` / `[ 02 ] 获取 · 即将发布`。
- **页脚标语**：`BUILT IN PUBLIC · SOLO STUDIO · GODOT 4.7` 等克制 mono 小字。

### 6.9 五章数据表（来自 `campaign.json` / 关卡实查）

| # | 章（manifest） | 关卡 id / slug | 标题（campaign） | 玩法类型 | 地图 | 难度 | 波次 / 剧本 | 必需角色（required_units） | 角色线 |
|---|---|---|---|---|---|---|---|---|---|
| 01 | 妖精村的日常 | `fairy_village_01` / `fairy-village` | 妖精村 | 歼灭型教学 | 115×90 | 普通 | 3 波 / 6 章+尾声 | alyosha, vodyanitsa | 沃雅妮莎 `#4AA8FF` |
| 02 | 贝特佳勒湖战役 | `betegale_lake_01` / `betegale-lake` | 贝特佳勒湖战役 | 营救型（3/6/9 档） | 90×60 | 普通 | 0 波 / 9 章 | alyosha | 沃雅妮莎 |
| 03 | 第一次军事演习·上 | `fairy_village_trainground` / `training-camp-i` | 第一次军事演习·上 | 高难度特训 | 115×90 | hard | 3 波 / 8 章 | maxim, alyosha, anisya, prasatige, vesna | 沃雅妮莎 |
| 04 | 第一次军事演习·下 | `fairy_village_trainground_2` / `training-camp-ii` | 第一次军事演习·下 | 高难度特训 + 结尾 MV | 115×90 | hard | 3 波 / 8 章 | jeremia, semion, visage, yevgeniya, vesna | 沃雅妮莎 |
| 05 | 复仇者们 | `winter_palace_01` / `avengers` | 复仇者们 | 三合一单地图 · BOSS | 150×50 | epic | 6 波 / 7 章 | vodyanitsa, yevgeniya, anisya, maxim, prasatige, jeremia, semion, visage | 沃雅妮莎 |

> 数据以构建脚本从 `campaign.json` + maps 实测生成；表格仅记录设计阶段的实查结果。

### 6.10 线框示例（首页 + 章节详情）

首页桌面：
```text
┌────────────────────────────────────────────────────────────────────────┐
│ ◈ LUNAR-FLARE / SILENT SPRING  游戏介绍▾ 画廊 开发日志 获取 工作室▾ [GITHUB ↗] │
├────────────────────────────────────────────────────────────────────────┤
│ [ SOLO STUDIO // GODOT 4.7 ]                   ┌─ HUD / 占位主视觉 ─┐   │
│ 寂静的春天                                      │ PLACEHOLDER hero   │   │
│ THE SILENT SPRING                               │                    │   │
│ 一个人的工作室，五个可玩的战棋章节。               └────────────────────┘   │
│ [ 01 查看五章战役 ] [ 02 获取 · 即将发布 ]                              │
├────────────────────────────────────────────────────────────────────────┤
│ 序章三支柱（3 列） / 霜电路图标                                         │
├────────────────────────────────────────────────────────────────────────┤
│ [ 01 — CHAPTERS ]  五章战役                                             │
│ 01 妖精村 ... 02 贝特佳勒湖 ... 03 ... 04 ... 05 复仇者们（五章各一行）       │
├────────────────────────────────────────────────────────────────────────┤
│ 游戏介绍入口（玩法与系统 / 章节与故事 / 角色与敌人 / 幕后工作室）              │
├────────────────────────────────────────────────────────────────────────┤
│ 画廊精选（6–8 格） / 开发日志精选（3 篇） / 获取条（COMING SOON）             │
├────────────────────────────────────────────────────────────────────────┤
│ 页脚：站点目录 · OFL · GitHub/Gitee · REPLAY INTRO · BUILD 2026-12-31    │
└────────────────────────────────────────────────────────────────────────┘
```

章节详情桌面（DetailLayout）：
```text
┌────────────────────────────────────────────────────────────────────────┐
│ ◈ LUNAR-FLARE    游戏介绍▾ 画廊 开发日志 获取 工作室▾          [GITHUB ↗] │
├────────────────────────────────────────────────────────────────────────┤
│ ~/silent-spring/intro/chapters/fairy-village                           │
│ VOL.01 / CHAPTER                                          [ 游戏介绍 ] │
│ 妖精村                                                    [ 玩法与系统 ] │
│ FAIRY VILLAGE                                             [ 章节 ]      │
│ 摘要 …                                                    [ 角色与敌人 ] │
│ [歼灭型] [115×90] [3 波] [6 章+尾声] [普通难度]                            │
├───────────────────────────────────────────┬────────────────────────────┤
│ STORY                                     │  侧栏：                    │
│  …（第一章梗概）                            │  目录（本页章节锚点）        │
│ OBJECTIVE / 规则                           │  章节信息 / 必选角色         │
│  …                                         │  相关链接                  │
│ 登场角色（UnitCard 行）                      │                            │
│ 玩法要点（列表）                            │                            │
│ 画面（FigureSlot / PlaceholderSlot ×2–4）   │                            │
├───────────────────────────────────────────┴────────────────────────────┤
│ ← 上一章                                  下一章 →                     │
│ 页脚站点目录 …                                                          │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 7. 技术实现方案（本轮不写代码）

### 7.1 技术选型（相对 v2 的调整）

| 方案 | 评估 | 结论 |
|---|---|---|
| **Astro 静态输出** | 20+ 页 + 27 个自动档案页 + 共用 Layout/组件 + 内容集合 + 官方图片优化（AVIF/WebP）+ 默认零客户端框架；适合多页面丰富站点并保持统一；构建只需 Node（GitHub Actions 标准流程） | 原推荐；**v4 预览版改用零依赖 Node 静态生成器**（功能等价、免 npm 依赖），Astro 保留为后续可选迁移 |
| **零依赖 Node 静态生成器（v4 预览版实际采用）** | `tools/sync_content.mjs` + `tools/build.mjs` + `tools/check_site.mjs` + `tools/serve.mjs`；共用 layout/组件函数；静态输出；无 npm 依赖、构建秒级；40+ 页面可完全数据驱动 | **预览版采用（见 §10）** |
| 纯静态手写 HTML | 单页时可行；多页面会有 20+ 份 header/footer/章节卡副本 → 天然形成「平行数据面」，违反项目对单一真相的纪律 | 不采用（仅作极简回退） |
| 自研 Node 模板生成器 | 零依赖、可完全可控；但要自己维护模板/转义/图片管线/内容 schema | 不采用（如无法使用 npm 再退回） |
| React/Vue/Next | 对静态展示站过重，客户端 JS 多，违背极简 | 不采用 |

- **客户端 JS 仅限**：Splash 控制、移动菜单、画廊灯箱、字符/画廊筛选（可用查询参数 + 小脚本）、TOC 高亮、可选命令面板/搜索、可选下拉；Astro 默认零框架；无 JS 时核心内容仍可读（导航用链接/细节元素、内容静态渲染）。
- 样式：Astro 组件 scoped CSS + `src/styles/tokens.css`（唯一颜色真源）；不用 Tailwind。
- Node 版本：CI 用 Node 22 LTS；`package.json` + lockfile 入库；`npm ci`。

### 7.2 目录结构（建议）

```text
site/
├─ package.json / package-lock.json / astro.config.mjs / tsconfig.json
├─ src/
│  ├─ layouts/
│  │  ├─ BaseLayout.astro        # html/head/meta/SEO/Splash 挂载点/SkipLink/Header/Footer
│  │  ├─ HomeLayout.astro
│  │  ├─ IndexLayout.astro
│  │  ├─ DetailLayout.astro
│  │  └─ ArticleLayout.astro
│  ├─ components/               # SiteHeader/SubNav/Breadcrumbs/PageHeader/SectionHeader/
│  │                            # TerminalWindow/HudFrame/Panel/StatChip/TagChip/ChapterRow/
│  │                            # UnitCard/SkillRow/SpoilerBlock/CodeBlock/FigureSlot/
│  │                            # PlaceholderSlot/Pager/RelatedLinks/SiteFooter/BootSplash
│  ├─ pages/
│  │  ├─ index.astro
│  │  ├─ intro/index.astro
│  │  ├─ intro/gameplay.astro
│  │  ├─ intro/chapters/index.astro
│  │  ├─ intro/chapters/[slug].astro
│  │  ├─ intro/characters/index.astro
│  │  ├─ intro/characters/[id].astro
│  │  ├─ gallery.astro
│  │  ├─ devlog/index.astro
│  │  ├─ devlog/[slug].astro
│  │  ├─ download.astro
│  │  ├─ studio/index.astro
│  │  ├─ studio/stack.astro
│  │  ├─ faq.astro
│  │  ├─ credits.astro
│  │  └─ 404.astro
│  ├─ content/                  # Astro Content Collections
│  │  ├─ devlog/*.md            # 开发日志（frontmatter: title/date/tags/summary/draft）
│  │  ├─ pages/*.md             # intro/玩法/FAQ/工作室/致谢 等长文案（可选）
│  │  ├─ chapters/<slug>.md     # 章节补充文案（与数据拼接）
│  │  └─ characters/<id>.md     # 角色长文档案（可选）
│  ├─ data/
│  │  ├─ generated/             # 构建期生成：chapters.json / units.json / facts.json
│  │  ├─ facts.json             # measured_at + 实测数字（与生成校验合并）
│  │  ├─ gallery.json
│  │  ├─ release.json
│  │  ├─ placeholders.json
│  │  └─ routes.ts              # 路由表（供 sitemap/页脚目录/守卫）
│  ├─ scripts/                  # splash.ts / menu.ts / lightbox.ts / filters.ts / search.ts（仅必要）
│  └─ styles/                   # tokens.css / base.css / components.css
├─ public/
│  ├─ fonts/ (+ licenses/)      # woff2 子集 + OFL 全文
│  ├─ assets/                   # keyart/ shots/ gallery/ elements/ decor/ og/（优化后）
│  ├─ favicon.ico / icon.svg
│  ├─ robots.txt
│  └─ asset_manifest.json
├─ tools/
│  ├─ sync_content.mjs          # game JSON → src/data/generated/*；生成 sitemap 数据
│  └─ check_site.mjs            # 构建前守卫（见 §7.3）
└─ README.md                    # 站点构建/发布/编辑说明
.github/workflows/pages.yml
```

- **不改 `game/`**；站点工具只读游戏数据。
- **字体**：从 `game/assets/fonts/` 取 OFL 字体做 woff2 子集放到 `site/public/fonts/`（保留 OFL 文本）；HFPoet 不复制。

### 7.3 数据桥接与守卫

`sync_content.mjs`（Node，零第三方依赖为主，用 `node:fs`/`path`）：
- 读 `game/data/campaign/campaign.json` + `content_manifest.json` + `game/data/maps/*.json` → 生成 `chapters.json`（slug、标题、描述、line、requires、volume、map 尺寸、difficulty、clear、waves、剧本段落数、required_units、出现的 units 列表）。
- 读 `game/data/units/*.json` + `skills/*.json` → 生成 `units.json`（27 条 codex + 10 条无 codex 列表、role/element/rank/volume/name_en/avatar/level1/skills/reactions、出现章节反查、可操作名单 = required_units 并集）。
- 生成 `facts.json`：可自动统计的（GDScript 数量、测试文件数、单位/技能/地图文件数、UI key/文件数）与 `measured_at` / 断言总数 / 全量耗时（人工实测后写入 `site/src/data/facts.measured.json` 或 `site/src/data/facts.json`，构建时合并并保留日期）。
- 生成 sitemap 所需路由数据（从 `routes.ts` + 动态 slug）。

`check_site.mjs`（**构建前强制**；任一项失败则不部署；先证明会红再接入）：
1. `chapters.json` 与 `campaign.json` 一致（标题/顺序/requires/level 映射/数量=5）；`units.json` 与 `data/units` 一致（codex 27 条）；`facts.json` 有 `measured_at`。
2. 本地链接/路由检查：所有内部 `href` 指向已登记路由或合法锚点；无 `href="#"` 假按钮；无死链；图片/字体/资源文件存在。
3. 颜色/样式：`src/` 下除 `tokens.css` 外不得出现裸 hex（正则检查 `#[0-9a-fA-F]{3,8}` 白名单注释）；不得出现 `HFPoet` 引用；不得出现 `font-family` 裸名字（须走变量）。
4. 每页必需 meta：`<title>`、`meta description`、`canonical`、唯一 `h1`、`lang="zh-CN"`、`SkipLink`、导航/页脚存在。
5. 图片：`<img`/`<Image>` 必有 `alt`；装饰图 `alt=""`；无缺宽高的图片（防 CLS）。
6. 占位符：页面中 `PlaceholderSlot` 的 id 均在 `placeholders.json`；pending 项均有说明；无空 src。
7. Release：`release.json` 的 `status != released` 时，下载按钮不得是可点击 href；状态为 released 时必须有真实 URL。
8. Splash：`BaseLayout` 中 Splash 仅在首页渲染的条件存在；`prefers-reduced-motion` 与跳过按钮钩子存在。
9. 关键数字：`facts` 里的数字不得在页面硬编码；章节数量不得硬编码。
10. sitemap/页脚目录：`routes.ts` 的每条静态路由在页脚目录或导航中可达；动态页数（5 章 / 27 角色）与生成文件一致。

### 7.4 路由与 base path

- `astro.config.mjs`：`site: 'https://toasteroid.github.io'`，`base: '/Genshin_chess'`；内部链接用工具函数 `url()` / `import.meta.env.BASE_URL` 拼接；不使用以 `/` 开头的硬编码路径（除根相对工具函数）。
- 尾斜杠策略统一（如 `trailingSlash: 'always'`），所有内部链接按同一策略生成；`404.astro` 由 Astro/Pages 自动识别为 404。
- `sitemap.xml`：构建后生成（从 `routes.ts` + 动态路由）；`robots.txt` 指向 sitemap；每页 `canonical` 用 `site + base + path`。
- 静态输出目录 `site/dist`。

### 7.5 占位符实现

- `PlaceholderSlot.astro` props：`id`、`label`、`what`、`size`、`aspect`、`phase`；渲染虚线框 + HUD 角 + mono id + 中文说明 + 规格提示；`aria-hidden` 装饰线，中文说明为可见文本（读屏可达）；不进入灯箱。
- `gallery.json` 的 `status: placeholder` 条目同样渲染 `PlaceholderSlot`。
- `release.json` 状态驱动下载区（planned 显示占位；released 渲染真实按钮）；同一数据也驱动首页获取条。
- 构建守卫检查（§7.3 第 6/7 条）。
- 占位符清单变更需与设计稿同步（台账在 `placeholders.json`，可被编辑/记者查看）。

### 7.6 部署（GitHub Pages）

- **GitHub Actions**：
  1. `on: push: branches: [master], paths: ['site/**', '.github/workflows/pages.yml', 'game/data/campaign/**', 'game/data/content_manifest.json', 'game/data/maps/**', 'game/data/units/**', 'game/data/skills/**']` + `workflow_dispatch`
  2. `actions/checkout` → `actions/setup-node`（Node 22，缓存 npm）→ `npm ci`（在 `site/`）→ `node tools/sync_content.mjs` → `node tools/check_site.mjs` → `npm run build` → `actions/configure-pages` → `actions/upload-pages-artifact`（path: `site/dist`）→ `actions/deploy-pages`
  3. 权限：`contents: read`、`pages: write`、`id-token: write`；environment `github-pages`
- **仓库设置**（实施时由你在 GitHub Settings → Pages 确认）：Source = GitHub Actions；确认 `https://toasteroid.github.io/Genshin_chess/`。
- **本地预览**：`cd site && npm ci && npm run build && npm run preview`（或 `npm run dev`）；构建产物静态，无服务端。
- **回滚**：Pages 历史部署可重新部署上一版；或 revert 提交重新触发 Actions。
- **国内访问**：GitHub Pages 部分网络可能慢；全部资源自托管、无外链；Gitee 镜像仓库超配额（2026-12-31 实测 1938MB > 1024MB 被拒），站点镜像另评估。

### 7.7 素材来源与合规

| 资产 | 来源 | 处理 |
|---|---|---|
| Hero 主视觉 / OG 图 | 现有正式美术，或经你批准的 `game_material` 新生成（建议方向：霜夜蓝图 / 终端 HUD / 战棋网格；**未批准前用占位符**） | 走人工审核每步停等；登记 job/候选/sha256；不手拼旧素材 |
| 章节/画廊图 | 项目自有正式 CG、分镜、关卡背景、UI 框架；实机截图作为正式宣传素材时单独审批登记 | 转 AVIF/WebP + 裁切；登记来源 key 与许可 |
| 7 元素图标 | 游戏现有 7 元素图标 | 复用/转 WebP |
| 装饰 | 精确几何 SVG（霜电路/晶格/苍星/角括号/十字） | 程序化允许 |
| 字体 | 思源黑体、JetBrains Mono、霞鹜文楷（OFL） | woff2 子集 + 许可全文；HFPoet 不用 |
| 截图 | 如确需 | 作为正式宣传素材审批登记；遵守「测试截图不入库」边界（站点静态目录里的正式宣传图不算测试证据，需登记） |

### 7.8 SEO 与元数据

- 每页唯一 `title`、`meta description`、`canonical`、`h1`；OG/Twitter 卡：按页型准备 6–8 张 1200×630 模板/图（首页/介绍/章节/角色/画廊/日志/下载/工作室），占位或用数据生成标题图；**不含 HFPoet**。
- `sitemap.xml`（全部静态 + 动态路由）、`robots.txt`、favicon（苍星节点 SVG/ICO）。
- 结构：章节详情用 `Article`/基础 `WebPage`；面包屑可选 JSON-LD `BreadcrumbList`；图片 alt 有意义；外链 `rel="noopener"`；`html lang="zh-CN"`。
- 不收录占位符作为图片；不生成空页面/重复内容。

### 7.9 与仓库纪律对齐

- 不碰 `game/`；不改旧文档中的历史数字（如需同步另开文档提交）。
- 根目录不创建 Godot 项目文件；`site/` 独立，新增 `site/` 与 `.github/workflows/pages.yml` 属于站点提交，单独 commit（一个 commit 一个契约）。
- `site/data/generated/*` 是派生数据（真相在游戏数据 / facts），配 `check_site.mjs` 守卫；先证明会红再接入（AGENTS §15.4）。
- 文档同步：实施时在 CHANGELOG / DECISIONS 记录（站点技术选型、Splash 规范、页面清单、占位符台账）；用户当前工作区的其它改动不触碰。
- 提交只 add 白名单文件；不动 `doc/墙族POC` 等他人工作区改动。

### 7.10 阶段计划与验收（v3 多页面）

| 阶段 | 内容 | 验收 |
|---|---|---|
| **P0 基建** | Astro 工程、tokens/base 样式、BaseLayout + Header/Footer/SkipLink、PageHeader/Breadcrumbs、PlaceholderSlot、路由表、`sync_content.mjs`、`check_site.mjs`、Pages workflow、404/robots/sitemap | Actions 成功部署；子路径资源 0 404；守卫先红后绿通过；全站骨架页可导航 |
| **P1 核心可读（首页 + 游戏介绍主干）** | Splash（首页）、首页全模块、`/intro/`、`/intro/gameplay/`、`/intro/chapters/` + 5 章详情、`/download/`（占位 Release）、通用页脚目录；Hero/截图占位 | Splash 验收 §5.6；5 章详情自动从数据生成且 0 坏链；360/768/1280/1440/1920 视口检查；键盘全流程；对比度抽检；Lighthouse 移动性能 ≥85 / a11y ≥95；无 console error |
| **P2 详尽内容（次级页面全量）** | `/intro/characters/` + 27 档案（自动）、`/gallery/`（占位/真实）、`/devlog/` + 3 篇种子、`/studio/` + `/studio/stack/`、`/faq/`、`/credits/`、SEO 全量、按页 OG 模板 | 所有路由在导航/页脚目录/sitemap 可达（≤3 击）；自动页与数据一致；剧透默认折叠；占位符全部登记；检查脚本全绿；图片/字体正常 |
| **P3 素材与发布** | 接入真实 Release（`release.json` → released）、截图/主视觉/OG 图（审批后）、日志扩充、可选命令面板搜索、最终文案审校 | 无占位残留（或保留的占位有明确说明）；下载按钮真实且校验 SHA；数字与 facts 一致；Lighthouse 达标；用户审阅通过 |
| **P4 质量收口** | 多浏览器/全视口回归、axe 扫描、性能压测、文档（CHANGELOG/DECISIONS/README 站点说明）、回滚演练 | 验收清单全勾；全站链接 0 坏链；回滚方案明确 |

### 7.11 风险与待确认项（不阻塞本轮设计）

1. **Astro 依赖**：是否接受 `site/` 内引入 Astro（Node 构建、`package.json`/lockfile）？推荐接受；若更希望零依赖，可退回「自研 Node 模板生成器」——功能等价但维护成本更高。
2. **页面深度**：角色/敌人档案 = **27 个 codex 条目自动生成**；10 个无 codex 单位（训练假人、部分 NPC 等）不单独建页，只在索引/章节出现——是否符合预期？是否需要为可操作但不在 codex 的角色单独做精选档案（需补充编辑文案）？
3. **剧透**：默认把第五章与 vol5 角色/BOSS 的剧透内容折叠；是否需要全站「剧透模式」一键开关？
4. **Search / 命令面板**：是否做 `Ctrl+K` 终端命令面板（站内搜索/路由跳转）？可选 P3（纯静态 `search-index.json` + 小脚本）。
5. **开发日志**：3 篇种子文的主题与发布节奏；是否对外公开 `CHANGELOG` 条目或只发精选。
6. **获取**：发行包计划（平台/版本/日期/价格/语言）确定后从 `release.json` 填充；在此之前占位显示 `COMING SOON`；实机截图/视频数量与来源待定。
7. **Hero 主视觉**：占位期间用 CSS/SVG 霜夜蓝图；何时用 `game_material` 生成正式主视觉（需你批准提示词方向与预算，走人工审核）。
8. **FAQ 未定项**：价格、系统需求、语言、发行日期、联系方式等未知；全部标「待公布」，不编造。

---

## 8. 参考与依据

### 8.1 项目内文档（事实来源）

- [AGENTS.md](../../AGENTS.md)（§0.3 素材管线、§0.4 大型任务拆分、§12/§13 内容工业化、§15 禁止平行系统）
- [DEVELOPMENT.md](../../DEVELOPMENT.md)、[BUILD.md](../../BUILD.md)、[CONVENTIONS.md](../20261130_2251/CONVENTIONS.md)
- [UI_Galgame风格基准与苍星冰花设计规范.md](../UI部分专题/UI_Galgame风格基准与苍星冰花设计规范.md)
- [战斗内UI视觉规范_晨雪玻璃_横平竖直.md](../UI部分专题/战斗内UI视觉规范_晨雪玻璃_横平竖直.md)
- [局内战斗UI深色三线迁移清单.md](../UI部分专题/局内战斗UI深色三线迁移清单.md)
- [局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md](../UI部分专题/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md)
- [UI色块过渡与场景融合_行业调研与解决方案.md](../UI部分专题/UI色块过渡与场景融合_行业调研与解决方案.md)
- [Galgame中文字体替换说明.md](../UI部分专题/Galgame中文字体替换说明.md)
- [Galgame式UI排布研究与选关页重排方向.md](../UI部分专题/Galgame式UI排布研究与选关页重排方向.md)
- [局外UI定制资产目标清单.md](../UI部分专题/局外UI定制资产目标清单.md)、[选人页面UI改造_调查与方案预览.md](../UI部分专题/选人页面UI改造_调查与方案预览.md)、[开幕欢迎页_Splash技术规范与素材清单.md](../UI部分专题/开幕欢迎页_Splash技术规范与素材清单.md)
- [README.md](../../README.md)、[doc/20261130_2251/README.md](../20261130_2251/README.md)、[ARCHITECTURE.md](../20261130_2251/ARCHITECTURE.md)
- 游戏数据：`game/data/campaign/campaign.json`、`game/data/content_manifest.json`、`game/data/maps/*.json`、`game/data/units/*.json`（实查：37 单位；codex 27 条 = characters 2 + npcs 8 + enemies 17；10 个无 codex）、`game/data/skills/*.json`（62 个）、`game/data/ui/ui_asset_catalog.json`（177 key / 207 文件）、`typography.json`、`opening_poem.json`
- 各章手测清单：`doc/关卡说明/妖精村/手测清单.md`、`doc/关卡说明/贝特佳勒湖战役/手测清单.md`、`doc/关卡说明/第一次军事演习-上/手测清单.md`、`doc/关卡说明/第一次军事演习-下/手测清单.md`、`doc/关卡说明/复仇者们/手测清单.md`

### 8.2 外部调研（检索日期 2026-12-31 / 2027-01-01）

- Web Design Trends 2026: Glassmorphism, Bento Grids & More — https://theplusaddons.com/blog/web-design-trends-2026/
- A Taxonomy of Web Design Styles（ai-web-design-codex）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/design-styles-taxonomy.md
- Web Design Trends 2025-2026（同一仓库）— https://github.com/Eneryleen/ai-web-design-codex/blob/main/07-aesthetics-and-trends/trends-2025-2026.md
- UI Style Catalog（absolute-ui）— https://github.com/dhruvjainin/absolute/blob/main/skills/absolute-ui/references/style-catalog.md
- Game Landing Page Examples: Patterns That Convert — https://flockbay.com/blog/game-landing-page-examples/
- Apple Design (HIG + Liquid Glass edition) — https://skillhub.360.com/skills/sudewajay/apple-design-skill/apple-design
- 终端/极客与 Splash 实践参考（检索结果）：
  - `dsh-ui-ux-pro-max` 设计库的 Terminal CLI / Cyberpunk UI / Modern Dark 条目（`design_search` / `design_recommend`）
  - "Lineup landing page with a once-per-session splash"：https://github.com/season101/teammatch/pull/123
  - "play the splash (icon animation) on every refresh, with no bare-sky gap and no jump after"：https://github.com/YehudaBriskman/Bothy/issues/466
  - "Aditya Domle Portfolio DESIGN.md"：https://www.sokosumi.com/tools/design-md/analysis/adittya
  - "polite-media"：https://www.npmjs.com/package/polite-media

### 8.3 本机工具

- `dsh-ui-ux-pro-max` v1.5.1（`github:ChenYiming-aaa/dsh-ui-ux-pro-max`，已验证 ★9）安装于 desktop profile；已调用 `design_recommend` / `design_review` / `design_search`（结果见 §2）。
- 用户美学库：当前库内仅 1 条美学风格，无科技/极客匹配项；未取用（如实记录）。

---

## 9. 下一步建议

1. 审阅预览版（§10），提出修改建议；视觉与文案定稿。
2. 正式素材（实机截图、发行包、宣传视频、OG 图）到位后替换占位符与 `release.json`。
3. 在 GitHub 仓库 Settings → Pages 将 Source 设为 GitHub Actions，启用线上站点。
4. 可选：接入命令面板搜索、更多开发日志、Astro 迁移评估。

---

## 10. 预览版实现记录（2027-01-01）

### 10.1 实际采用的实现

- **零依赖 Node 静态生成器**（不引入 Astro/npm 依赖；`package.json` 只声明脚本）：
  - `site/tools/sync_content.mjs`：读 `game/data/campaign/campaign.json`、`content_manifest.json`、`maps/*.json`、`units/*.json`、`skills/*.json`、`reactions/*.json`、`ui_asset_catalog.json`，生成 `site/src/data/generated/{chapters,units,facts}.json`。
  - `site/tools/build.mjs` + `site/tools/lib/{core,ui}.mjs` + `site/tools/pages/{home,intro,media,misc}.mjs`：生成 47 个页面 + `404.html` + `sitemap.xml` + `robots.txt` 到 `site/dist`。
  - `site/tools/check_site.mjs`：**4319 项站点守卫**（数据一致性、页面结构、meta、禁用字符、图片 alt/尺寸、本地链接、占位符台账、release 状态、裸 hex、HFPoet、Splash 仅首页、内容源禁用字符、旧数字残留）。
  - `site/tools/serve.mjs`：本地预览服务器（支持 `/Genshin_chess/` 前缀，404 也走样式）。
  - `site/tools/prepare_assets.py`（PIL 优化官方素材为 WebP/头像）、`site/tools/subset_fonts.py`（fontTools 子集化 woff2）。
- **样式与脚本**：`src/styles/tokens.css`（全部设计令牌 + @font-face，唯一颜色真源）、`site.css`（布局与组件）、`splash.css`（仅首页内联）、`src/scripts/app.js`（Splash 跳过/会话、移动菜单、筛选、灯箱）。
- **页面清单（47 + 404）**：`/`、`/intro/`、`/intro/gameplay/`、`/intro/chapters/` + 5 章详情（`fairy-village` `betegale-lake` `training-camp-i` `training-camp-ii` `avengers`）、`/intro/characters/` + 27 个档案页、`/gallery/`、`/devlog/` + 3 篇文章、`/download/`、`/studio/`、`/studio/stack/`、`/faq/`、`/credits/`、`/404.html`。
- **Splash**：只在首页；内联关键 CSS + 头部小脚本决定是否播放（`?splash=0`、hash、会话标记、prefers-reduced-motion 跳过；`?splash=1` 重播；任意键/指针跳过；CSS 自带自动淡出兜底）；结束或跳过后移除节点并清理 `splash-on` 类。
- **数据单一真相**：页面不手写章节、角色、技能与关键数字；数字来自 `facts.json`：2027-01-01 实测 362 套件 / 12,325 断言 / 0 失败 / WALL 95.2s；328 个 GDScript；37 单位 / 62 技能 / 10 地图；182 UI key / 168 个已存在资源文件；27 条 codex 档案（10 可操作角色 + 17 敌人）。
- **字体**：思源黑体 Regular/Bold、JetBrains Mono Regular/Medium/Bold、霞鹜文楷 Lite，均自托管 woff2 子集（按站点实际用字生成，总大小约 0.9 MB），OFL 许可原文放 `site/public/fonts/licenses/`；**未复制 HFPoet**。
- **素材**：5 张官方插画/界面背景 WebP + 27 个头像 WebP，来源登记 `site/public/assets/asset_manifest.json`；Hero 复用官方第一章插画（未做拼贴）；新美术需求仍走 `game_material` 管线（需用户审批）。

### 10.2 预览方式

```bash
node site/tools/sync_content.mjs
node site/tools/build.mjs
node site/tools/check_site.mjs
cd site && node tools/serve.mjs
# 打开 http://127.0.0.1:8899/Genshin_chess/
```

- 已在本机验证：首页 Splash（播放、3 秒自动消失、Esc 跳过、会话不重播、次级页不播）、章节/角色/画廊/日志/获取/工作室/FAQ/致谢/404 页面、画廊筛选与灯箱、角色筛选（可操作 10 / 敌人 17）、移动端 500px 宽度布局与全屏菜单、字体子集加载、守卫 4319 项 PASS。
- `.github/workflows/pages.yml` 已就绪：push 到 master 时依次执行 sync → build → check → 上传 `site/dist` 并部署 Pages；**需用户在 GitHub Settings → Pages 把 Source 设为 GitHub Actions 才会线上发布**。

### 10.3 占位符现状（尚未到位的正式素材）

- Release：`release.json` 仍为 `planned`（COMING SOON）；下载页按钮为不可点的占位，发行版主视觉占位。
- 截图与视频：每章 2 张画面占位（`chapter-shot-1/2`）、画廊 4 个占位、`trailer` 登记未用。
- 角色长文档案：27 个档案页均显示 `character-bio` 占位。
- OG 图暂指向 Hero 官方插画；未启用 sitemap 之外的额外页型 OG 模板。

### 10.4 已知限制

1. 预览服务器仅绑定 127.0.0.1:8899；GitHub Pages 尚未由用户开启（workflow 已准备）。
2. 角色档案长文与实机截图/发行包为占位；FAQ 中价格、系统需求、发行日期等标为待公布。
3. 旧文档中的过时计数（AGENTS §0.1 / README / BUILD）未在本轮同步，属另一文档同步任务。
4. 未接入站内搜索/命令面板（设计中的可选 P3）。
5. 未做真实多浏览器回归（仅本机 Chrome/Edge 内核验证）；未跑 axe 自动化扫描。
6. 字体子集基于当前站点用字；新增内容后需重跑 `subset_fonts.py` 并重建。

---

## 11. v5 视觉迁移：霜夜映画（Frost Cinema，2027-01-01）

### 11.1 为什么迁移

- 用户评审 v4 预览后明确反馈：「这个前端设计 AI 味太重了」，并要求调研《原神》《少女前线2：追放》《明日方舟》《明日方舟：终末地》《鸣潮》五个游戏官网（含次级页面），落成学习文档并迁移，同时用美学库固化风格。
- 结论：v4 的「深蓝玻璃 + 青色辉光 + 终端 HUD 仪表盘」是典型 AI 模板语言；游戏官网的共性是全幅官方主视觉、巨型排版、原画优先、亮暗编辑节奏、硬边平面设计与克制的动效。
- v2 的「科技/极客 + 寒霜终端」方向作废，仅保留项目冷蓝/暗金/星白色相与单人工作室的工程内容；不再使用终端仪表盘作为站点骨架。

### 11.2 已落地的迁移

- **新风格条目（美学库）**：`霜夜映画 · 电影感游戏官网`（style，ID `ba0eef17-55df-41f4-bc8e-48d76b075cb0`），含完整描述、生成提示词、负面提示词、14 个标签与首页预览图；通过宿主 API 的 create + setPreview 写入，并用 `aesthetic_library` 工具读回确认。
- **设计令牌**（`site/src/styles/tokens.css`）：墨夜 `#050D17` / `#081522`、霜纸 `#EDF1F3`、墨字 `#0B1620`、星白 `#F4FBFF`、霜蓝 `#7FD4FF` 与 `#0C7FB7`、暗金 `#D9C59D`；字体新增思源宋体 SemiBold/Bold（字重 600/700）与 Bebas Neue，JetBrains Mono 仅用于代码/数据，霞鹜文楷用于诗篇引文；HFPoet 仍不使用。
- **首页重构**（`site/tools/pages/home.mjs`）：4 张官方主视觉全幅轮播 + 巨型衬线标题 + 图注/箭头/圆点；ticker 细线速览；纸面故事区（诗篇 + 倾斜叠压插画）；深色章节展示台（点选五章切换大图、标题、描述、参数与链接）；纸面群像 4 张 3:4 肖像卡；官方插画拼贴网格；深色开发日志列表；纸面工作室 8 格大数字；全幅获取 CTA。
- **次级页面**：统一纸面页头（超大衬线标题 + 裁切描边英文水印 + 16:6 官方插画横幅）；章节索引改为左右大卡；章节详情加剧情插画横幅；角色索引改为 3:4 高密度竖卡 + 硬边分段筛选；角色详情新增深色人物舞台（模糊头像底 + 方形头像 + 巨型姓名）；画廊 18 张自有插画/界面 + 4 占位；日志/获取/FAQ/致谢/404 统一新的纸面编辑语言。
- **Splash 重做**（`site/src/styles/splash.css` + `core.mjs` + `app.js`）：官方主视觉缓慢推近 + 墨夜遮罩 + 细线展开 + 巨型衬线片名 + 英文片名；文案与实测数据来自 `facts.json`；逻辑仍为会话一次、`?splash=1` 重播、`?splash=0`/hash/减少动效跳过、任意键/点击跳过，2.4 秒自动结束并清理 `splash-on`。
- **素材**：`site/tools/prepare_assets.py` 扩展为把 16 张官方剧情插画压成 1400px WebP，并重生成 27 张 420px 头像 WebP（共 45 条 manifest 记录）；未新造、未拼贴插画。
- **字体子集**：`site/tools/subset_fonts.py` 加入思源宋体 SemiBold/Bold、Bebas Neue；每次 build 后按新页面用字重新子集（约 1.7MB 全部字体，OFL 文本并存）。
- **导航**：顶部固定透明→墨色；一级项为 首页 / 游戏介绍（下拉：总览、玩法与系统） / 章节 / 角色与敌人 / 画廊 / 开发日志 / 工作室（下拉：关于、技术、FAQ、致谢） + 霜蓝获取方块 CTA；移动端全屏抽屉菜单。
- **保留项**：禁用 `·` 与 `|` 的硬规则与守卫不变；占位符台账、release 状态驱动、单 JavaScript 数据真相（章节/角色/数字来自 game/data 构建期同步）、禁止裸 hex、HFPoet 禁用、Splash 仅首页、所有页面可静态无 JS 阅读核心内容。

### 11.3 验证与真源

- 站点守卫：**4319 项全部通过**；47 条路由与 404 在 `/Genshin_chess/` 子路径下均 200；主视觉轮播、章节展示台、画廊筛选 + 灯箱、角色筛选 10/17、剧透折叠、移动菜单、Splash 播放/跳过/不重播/次级页不播、404 均在浏览器实测；截图保存在本机 `_vendor/site_research/`（未提交）。
- 调研与迁移细节（含五站逐站分析、共性十条、AI 味对照与页面映射表）见 [游戏官网设计学习_五站调研与Pages迁移.md](游戏官网设计学习_五站调研与Pages迁移.md)。
- 已知限制：仍为静态插画 + CSS 动效，不含视频背景/3D/实时视差；真实截图、发行包、长文档案仍为占位；官网调研覆盖到 2027-01-01 的桌面版页面；线上 GitHub Pages 仍待用户在仓库 Settings → Pages 启用 GitHub Actions 源。
