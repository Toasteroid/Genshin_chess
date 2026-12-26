# 开幕欢迎页（Splash + 开场诗）技术规范与素材清单

> 日期：2026-12-26
> 状态：**生产实现完成**。替代旧 `scenes/ui/welcome.tscn` / `welcome_page.gd` / `data/ui/welcome.json` / `welcome.ogg` 的开幕影片。
> 启动顺序：**① Godot 官方启动图 → ② Lunar-Flare Studios Splash → ③ 十四行诗开场滚动 → ④ 主页**。
> 全程 **不放 BGM**；第一、二、三段均不创建音频节点，主页在自己的场景开始后才可能有主页 BGM。

## 实装画面

第二张（当前窗口被玩家保存为 1280×1024，可见黑底补边与背景自带黑边）：

![Lunar-Flare Studios Splash 实装截图](开幕欢迎页_实装工作室Splash_1280x1024.png)

开场诗滚动（相同窗口；实际运行中向上滚动，右下 `SKIP >>`）：

![十四行诗开场滚动实装截图](开幕欢迎页_实装开场诗_1280x1024.png)

> 两张截图均为实装场景直接渲染；首屏 Godot 官方启动图是引擎级 boot splash，在 GDScript 场景之前显示。

---

## 一、用户要求与最终决定

1. 先把已完成工作上传 Gitee（已完成；见 §九）。
2. 第一张 Splash 使用 **Godot 图标**（选中方案：Godot 引擎官方默认启动图；用其原图作为自定义 `boot_splash/image`，黑底、keep 等比适配窗口、最短 1500ms；这样默认启动图不再以固定 800×600 显示）。
3. 第二张 Splash 使用个人工作室 **Lunar-Flare Studios** 的 Logo 与 **1 张黑边背景图**（`game_material` 生成，U64/U65）。
4. 取消旧开幕欢迎页及其 BGM；Splash 与开场诗全程静音（选中方案：只取消开场段，主页/关卡既有 BGM 保留）。用户后续追加要求：Lunar-Flare Studios 画面的停留时间加长、Godot 启动图适配当前窗口并延长展示；已把工作室停留从 1.4s 调到 2.0s、Godot 最短展示从 900ms 调到 1500ms，并为首张配置可缩放的官方启动图。
5. 第二张 Splash 展示后，追加**黑底白字的十四行诗开场滚动**：
   - 英文在上、中文在下，逐句对照；
   - 英文用 `HFPoet.ttf`，中文用艺术中文字体 `LXGWWenKaiLite-Regular.ttf`（霞鹜文楷 Lite，沿用项目既有字幕字体）；
   - 纯黑背景、纯白文字，自动向上滚动，可跳过。
6. 先搜索游戏 Splash 行业做法与规范，再写成本技术规范。

---

## 二、调研：Splash 的行业规范与结论

### 2.1 来源

| 来源 | 可引用的规范事实 | 本项目采纳 |
|---|---|---|
| [Godot ProjectSettings 文档](https://docs.godotengine.org/en/4.5/classes/class_projectsettings.html)（`application/boot_splash/*`） | 引擎内置启动画面可设 `show_image`、`image`、`bg_color`、`minimum_display_time`、`stretch_mode`、`use_filter`；`image` 为空时显示官方 Godot 默认启动图；只支持 PNG；`minimum_display_time` 以毫秒计；`stretch_mode` 支持 disabled / keep / keep_width / keep_height / cover / ignore | 第一张 Splash 使用引擎 boot splash；`image` 留空 = 官方 Godot 图；黑底、最短 900ms、保持比例 |
| [Godot 商标政策](https://godot.foundation/policies-and-procedures/trademark-policy) | 明确允许在游戏 Splash 中放置 Godot Logo（“encouraged”），也允许为适配游戏风格做变化；不得把 Godot Logo 当作自家产品 Logo，不得暗示官方背书 | 第一张是 Godot 官方启动标识；第二张 Lunar-Flare Studios 标志独立设计，不使用 Godot 图形 |
| [Apple HIG — Launching](https://developer.apple.com/design/human-interface-guidelines/launching) | 尽快启动（常常“不超过几秒”）；launch screen 不是品牌机会；需要 Splash 时可放在 onboarding 开头；避免使用 Splash 作为加载等待 | 第一、二张总展示约 2.9s；不承载 Loading/公告/更新/登录；不改 Splash 成等待页 |
| [Android Splash screens](https://developer.android.com/develop/ui/views/launch/splash-screen) | 系统启动屏在应用画出第一帧即关闭；图标动画建议 ≤1000ms；不推荐额外 branding image；不要显示 loading；动画应可被舒适跳过 | 官方图标启动最短 0.9s；第二张动画短且 0.45s 后可跳过；不使用虚假加载进度 |
| [Unity Splash Image Player settings](https://docs.unity3d.com/2022.3/Documentation/Manual/class-PlayerSettingsSplashScreen.html) | 可顺序展示多个引擎/品牌 Logo；Logo Duration 范围 2–10s；总时长为 logo 之和 + 0.5s 淡出；首场景未就绪时可能延长；背景图默认会按比例覆盖屏幕，可能裁切部分内容 | 采用短于通用默认的第二张 2.0s；背景必须保留全部关键内容，所以用 **contain + 黑底**，不用 cover 裁切 |
| [Godot 多分辨率文档](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html) | 多分辨率需要确定基准分辨率与宽高比策略；不拉伸关键美术 | Logo/诗列用锚点与居中布局；背景 contain，黑边由图像自带 + 根节点纯黑补足 |

### 2.2 归纳的规范（落地）

1. **少即是多**：Splash 只展示品牌；不显示加载进度、公告、更新提示、用户登录，也不要求点击“继续”。
2. **顺序固定**：引擎启动图（Godot）→ 工作室 Splash（Lunar-Flare Studios）→ 开场诗（用户追加）→ 主页。
3. **静音启动**：Splash/诗篇场景不创建 `AudioStreamPlayer`、不请求 `BgmPlayer`；首页自己的 BGM 从主页加载后才开始。
4. **Splash 不是 loading 遮罩**：主页在开场结束时直接进入，不显示占位页或未完成的 Home。
5. **短动画、可跳过**：Godot 启动图最短 1.5s（不可页面跳过、按窗口等比适配）；工作室 Splash 2.6s（其中停留 2.0s），0.45s 后可任意输入跳过；开场诗 42s 自动滚动，可见 `SKIP >>` 按钮，任意键/鼠标/手柄也可跳过。
6. **黑边优先于裁切**：背景 2560×1440，上下自带约 8% 纯黑电影黑边；运行时 `KEEP_ASPECT_CENTERED`，任何宽高比都补纯黑，不拉伸、不 cover 裁切 Logo/字标。
7. **品牌独立**：Godot 图标仅作为引擎标识；Lunar-Flare Studios 的月焰图形标志独立生成，不混用 Godot 素材。
8. **可访问/可跳过**：不把长开场诗变成强制等待；SKIP 按钮为真实 Button，键盘/鼠标/手柄均可触发跳过。

---

## 三、最终启动序列（已实装）

```text
双击启动
  ↓
[1] Godot 引擎 Boot Splash（application/boot_splash，官方默认启动图原图 + keep 适配窗口，黑底，最短 1500ms，不可页面跳过，无 BGM）
  ↓
[2] scenes/ui/studio_splash.tscn（Lunar-Flare Studios 标志 + 黑边背景；2.6s，其中停留 2.0s；0.45s 后可跳过；无 BGM）
  ↓
[3] scenes/ui/opening_poem.tscn（黑底白字十四行诗向上滚动；42s；SKIP；无 BGM）
  ↓
[4] scenes/ui/home.tscn（主页；主页/关卡既有 BGM 逻辑不变）
```

### 3.1 第一张：Godot 引擎 Boot Splash

- `project.godot` 的 `application/boot_splash/*`：
  - `bg_color = Color(0, 0, 0, 1)`（黑底）
  - `show_image = true`
  - `image = "res://assets/ui/splash/godot_default_splash.png"` = Godot 4.7.2 官方默认启动图原图（800×600 RGBA，Godot 仓库 `main/splash.png`，sha256 `54bf3f11…2c3f932`）；不 AI 重绘、不改内容，商标政策允许在 Splash 使用
  - `minimum_display_time = 1500`（ms；由 900ms 加长）
  - `stretch_mode = 1`（keep：等比缩放适配当前窗口，空余黑底）
  - `use_filter = true`
- 为什么必须显式指定 image：Godot 4.6+ 的默认 splash（image 为空）内部固定以 `SPLASH_STRETCH_MODE_DISABLED` 绘制，不随窗口缩放；指定同一张官方图为自定义 image 后，`stretch_mode=keep` 才会生效。
- 商标依据：Godot Trademark Policy 允许在 Splash 中展示 Godot Logo（见 §2.1）。
- 实现边界：这是引擎级启动图，在 GDScript 主场景加载前显示；页面内无法跳过；实际显示可能因引擎加载而长于 1500ms。

### 3.2 第二张：Lunar-Flare Studios Splash（`studio_splash.tscn`）

- 配置：`game/data/ui/studio_splash.json`
  - `background_key = ui.background.studio_splash`
  - `logo_key = ui.splash.studio_logo`
  - `wordmark = "Lunar-Flare Studios"`
  - `next_scene = res://scenes/ui/opening_poem.tscn`
  - `fade_in_seconds = 0.30`、`hold_seconds = 2.00`、`fade_out_seconds = 0.30`（总 2.6s；用户要求停留稍长）
  - `skip_after_seconds = 0.45`、`skip_fade_out_seconds = 0.20`
- 视觉：
  - 根 Control 下 `Backdrop` ColorRect 纯黑 #000000；
  - 背景 TextureRect 16:9 contain，空余处显示根黑底；背景文件 U65 自带上下黑边；
  - CenterContainer 内 VBox：U64 透明 Logo 图形（约 360×360，按 1920×1080 基准）+ 字标 `Lunar-Flare Studios`（SourceHanSerifCN-SemiBold 58px，霜白/月白）+ 140×2 暖金细线；
  - 无额外按钮、无 Loading、无音频节点。
- 时间线：单个 Tween 串行执行 淡入 0.30 → 停留 2.00 → 淡出 0.30 → 进 `opening_poem.tscn`。
- 输入：0.45s 后任意键/鼠标/触屏/手柄按钮跳过，跳过为 0.20s 淡出；0.45s 前输入忽略。
- 保留旧欢迎页的启动行为：`_ready` 后 0.1s 调用 `DisplaySettings.apply_saved(get_window())`，启动时应用玩家保存的分辨率偏好。
- 错误路径：加载不到图片时 `push_error` + 可见错误 Label；下一场景切换失败时 `push_error` + 可见错误 Label，不静默。
- 脚本不引用 `BgmPlayer`，不创建任何音频播放器。

### 3.3 第三张：十四行诗开场滚动（`opening_poem.tscn`，用户追加）

- 配置：`game/data/ui/opening_poem.json`
  - 字体：英文 `res://assets/fonts/HFPoet.ttf`（46px）；中文 `res://assets/fonts/LXGWWenKaiLite-Regular.ttf`（30px，`chinese_skew=0.18`，继承旧欢迎页的艺术字幕处理）；
  - 字色：`#FFFFFF`；背景：纯黑 #000000；无其它装饰；
  - 文本：14 对英文/中文；4 个诗节，行数为 **4 + 4 + 4 + 2**（十四行诗结构）；
  - 垂直滚动：开始位置 = 视口高度 × 0.62，结束位置 = 诗列底边完全离屏外加上下留白；`scroll_seconds = 42.0`；
  - 跳过：`skip_after_seconds = 0.4`；`skip_fade_out_seconds = 0.25`；右下角 `SKIP >>` 按钮（HF-Poet，白色半透明）与任意键/鼠标/手柄都可跳过；脚本只保留一个 `_leaving` 锁。
- **中英对照行数与原文处理（重要）**：
  - 用户提供英文 14 行；中文原文为 13 行（第 5 行“我被囚于无形之锁，既不开放也不收紧；”对应英文第 5、6 行）。
  - 为达到“十四行诗 / 逐句对照 / 4+4+4+2 诗节”，该项目把中文第 5 行在**逗号处拆成两行**（“我被囚于无形之锁，”/“既不开放也不收紧；”），并把诗节断句与英文对齐：中文第 3 节补入“痛苦滋养我，泪水浸透笑颜；”，第 4 节保留“我厌此生，亦厌死亡；/此乃我因你而陷的境地，■■■■■。”。
  - 全部原始中英文词句、标点与 `■■■■■` 均保留，未翻译改写；英文第 5–6 行与中文拆分的第 5–6 行一一对应。
- 渲染/布局：`PoemClip` 全屏裁剪；`PoemColumn` VBox 逐对排布（英文在上、中文在下，`english_chinese_gap=4`），对间 `pair_gap=26`，诗节间 `stanza_gap=74`；每对 Label 宽 1560、居中、白字；中文字体应用 slight oblique 艺术字效果；自动向上滚动，可跳过。
- 结束：滚动结束或跳过 → 0.4s/0.25s 淡出 → `home.tscn`；失败时 `push_error` + 可见错误 Label。
- 全程无 BGM、无音频节点；主页加载后才由主页自身决定是否播放 BGM。
- 画面参数可在 JSON 调整（`scroll_seconds`、字号、间距、颜色、SKIP 文案），无需改脚本。

---

## 四、视觉方向与素材

### 4.1 Lunar-Flare Studios Logo（U64）

- Emblem（透明底图形标志）由 `game_material` 生成；字标 `Lunar-Flare Studios` 用现有字体运行时排版，避免 AI 生成文字拼写错误。
- 概念：修长新月 + 四芒恒星/日珥火焰；冷银/月白 + 暖金星核；深蓝暗部；几何、简洁、矢量标志感。
- 生成清单：job `imy3c1yr239d0f2`，auto 审核，候选 #1 采用（#0 保留）；1024×1024 RGBA 透明 PNG，sha256 `8761a7418a61c7f29fa353ff1b4939cb3be3a4c3c1b17b41054ea2ed22a37175`。
- 入库：`res://assets/ui/splash/lunar_flare_studios_logo.png`；key `ui.splash.studio_logo`。

### 4.2 第二张 Splash 黑边背景（U65）

- 概念：深夜星空、冷银月轮与极薄暖金日珥弧；远处雪山/冰原剪影；中央低对比留白给 Logo/字标；上下各约 8% 纯黑电影黑边。
- 生成清单：job `imy3c1zwz02e3a9`，auto 审核，候选 #0 采用（#1 保留）；2560×1440 不透明 PNG，sha256 `04b32cc460a999021c22633416e8515a5a6ce9df3790ee83d51573ad97532f9c`。
- 入库：`res://assets/ui/splash/lunar_flare_splash_bg.png`；key `ui.background.studio_splash`。

### 4.3 素材清单（本轮）

- 本轮 Splash 新增 **3 key / 3 文件**：U64 图形 Logo、U65 黑边背景、Godot 官方默认启动图原图（`ui.splash.godot_boot`，800×600，14.7KB，非 AI、无重绘）；旧 `ui.background.welcome` 退役 1 key / 1 文件。
- 集中清单：由 109/139 变为 **110 key / 140 文件**；`test_ui_asset_catalog` 升到 **30 项**，新增 Splash 素材 provenance/sha256/尺寸、上下黑边像素带、U64/U65 取图、Godot 启动图 key 与旧 welcome 退役断言。
- 版式基准：背景 16:9 contain；Logo 约 360×360（以 1920×1080 为基准，按 `canvas_items + expand` 缩放）；字标 58px；字标下方 140×2 金色细线；SKIP 按钮右下角 176×48 逻辑尺寸。
- 黑边：U65 生成图自带上/下黑边；运行时根节点纯黑 + contain 在任意比例补黑，所以 4:3 / 5:4 / 超宽均不裁切、不拉伸。
- 第一张 Splash 使用 Godot 4.7.2 官方默认启动图原图（`ui.splash.godot_boot`），来源与 sha256 登记在 catalog provenance；未做 AI 生成/重绘/修改。

---

## 五、代码与依赖方向

| 文件 | 责任 |
|---|---|
| `game/project.godot` | `run/main_scene = studio_splash.tscn`；`application/boot_splash/*` 黑底/900ms/官方图设置 |
| `game/scenes/ui/studio_splash.tscn` + `scripts/ui/studio_splash.gd` | 第二张 Splash 黑底、背景、Logo/字标、Tween 自动流、真实输入跳过、DisplaySettings 首次应用 |
| `game/data/ui/studio_splash.json` | 第二张配置；`next_scene = opening_poem.tscn` |
| `game/scenes/ui/opening_poem.tscn` + `scripts/ui/opening_poem.gd` + `data/ui/opening_poem.json` | 黑底白字十四行诗滚动；HF-Poet/LXGW 字体；4+4+4+2 逐句对照；42s 自动滚动；SKIP |
| `game/assets/ui/splash/` | U64/U65 与导入 sidecar |
| `game/data/ui/ui_asset_catalog.json` | 两张新图 key/provenance；旧 `ui.background.welcome` 退役 |
| `game/tests/test_splash_flow.gd` | 第一/二张 Splash、真实跳过、无 BGM、旧 welcome 退役 |
| `game/tests/test_opening_poem.gd` | 诗句/诗歌结构、字体、白字黑底、滚动、SKIP 真实点击、自动完成、无 BGM |
| `game/tests/test_ui_aspect.gd` | 覆盖 studio_splash / opening_poem / home / settings / level_select / codex 四档视口 |
| `game/tests/test_ui_asset_catalog.gd` | 新 Splash 素材 provenance/sha256/黑边带、旧 welcome 退役、计数 109/139 |
| `game/tools/tests/test_architecture.mjs` | 新禁令：旧 welcome 页面/BGM 不得回退 |

依赖方向：表现层（Splash/诗篇 UI）→ 配置/素材清单；不依赖逻辑层、不反向依赖、无环。状态所有者：第二张 Splash 的 Tween/跳过状态由 `studio_splash.gd` 独占；诗篇滚动/跳过状态由 `opening_poem.gd` 独占；两者都不写全局状态。`BgmPlayer` 未被调用；主页 BGM 状态仍归主页/全局播放器既有逻辑。

---

## 六、旧开幕欢迎页与 BGM 的退役

- 删除 `game/scenes/ui/welcome.tscn`
- 删除 `game/scripts/ui/welcome_page.gd`（及 `.uid`）
- 删除 `game/data/ui/welcome.json`
- 删除 `game/assets/audio/welcome.ogg`（及 `.import`）
- 删除 `game/assets/ui/welcome_bg.jpg`（及 `.import`）
- `data/ui/ui_asset_catalog.json` 移除 `ui.background.welcome`
- `project.godot` 主场景改为 `res://scenes/ui/studio_splash.tscn`
- `test_ui_aspect` 移除 welcome 页与 welcome 背景检查，替换为 `studio_splash.tscn` + `opening_poem.tscn`
- `test_ui_asset_catalog` 根级图片列表改为三张；扫描 `assets/ui/splash`；加入 Splash 守卫
- `test_architecture.mjs` 禁令表加入 welcome 回退守卫
- **保留**：`BgmPlayer` 组件、主页/关卡/战斗/结局 BGM、文本工具类与可复用共享 UI 组件（`scrolling_background.gd` / `text_snow_burst.gd` / `TimelineRunner` 等未在本轮删除）
- `test_bgm.gd` 不变，仍通过。

> “取消 BGM”按用户选择的默认方案执行：只取消旧 welcome BGM 与 Splash/诗篇段的音乐。主页进入后的 BGM 属于正常游戏音乐；未改 `home.json` 的音乐配置。

---

## 七、验证记录

### 7.1 本轮单套件结果

- `test_splash_flow.gd`：**21 项 / 0 失败**（主场景、boot splash 设置、旧 welcome 退役、无 BGM、真实按键提前/延后跳过、自动 2.6s 进入诗篇）。
- `test_opening_poem.gd`：**20 项 / 0 失败**（14 对/4 诗节、字体、白字黑底、时间缩放验证自动滚动、SKIP 真实点击）。
- `test_ui_asset_catalog.gd`：**30 项 / 0 失败**（110 key / 140 文件、新素材 provenance、黑边带、Godot 启动图原图、旧 welcome 退役）。
- `test_ui_aspect.gd`：**74 项 / 0 失败**（含 studio_splash、opening_poem 四档视口）。
- `test_architecture.mjs`：**10 项 / 0 失败**（新增 welcome 回退禁令后仍 PASS）。
- `test_volume_fingerprints.gd`：**23 项 / 0 失败**；`volume_digest` **42/42 一致**；`test_content_pipeline` **19 项 / 0 失败**。
- 文档完整性 `test_doc_integrity.mjs`：**36 项 / 0 失败**（新增本规范与两张实装截图后重跑；战斗内 UI 调查文档加入 README 后再次重跑）。

### 7.2 全量/门禁

- 全量并行（`run_all_tests.ps1`）：**246 套件 / 9,801 断言 / 0 失败**；最新门禁内 **WALL 128.3s**（另一次全量 129.3s）。
- `check_volumes.ps1 -Scope shared`：**PASS（266s）**；章节隔离审计 0、内容指纹 4/4、战斗+剧本 digest 42/42、战斗核心对拍 71/71、存档 20 局对拍 20/20、大地图 parity 11/11；ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0。
- 四卷指纹已按新数据重签；digest/flow 保持。登录/资源提示、旧 welcome 退役与最终全量均通过。

### 7.3 人工验收路径

1. F5 启动：先看 Godot 官方启动图（黑底，约 0.9s）→ Lunar-Flare Studios 画面（约 2.0s，可 0.45s 后任意键/鼠标跳过）→ 黑底白字十四行诗向上滚动（约 42s，可 SKIP 或任意输入跳过）→ 主页。
2. 全程无 welcome BGM；进入主页后主页 BGM 才开始。
3. 在 4:3 / 16:9 / 5:4 / 超宽窗口下看第二张 Splash：背景等比 contain，黑底补满，不裁 Logo、不裁字标；上下黑边保留。
4. 诗篇：英文在上 HF-Poet、中文在下霞鹜文楷；每对白字；滚动到末尾自动进入主页；点击右下角 `SKIP >>` 真实触发跳过。
5. 旧 welcome 页不再出现在游戏中；`welcome.ogg`、旧背景与配置已不在。

---

## 八、审批与素材记录

- 审核模式：用户选择 **自动审核**；生成后由 agent 检查候选并标记选中项。U64 选 #1（保留 #0），U65 选 #0（保留 #1）；未删除旧候选/未选候选。
- 生成工具：`game_material` image 模块（`doubao-seedream-5-5-261028`，watermark=false，2 候选/任务）。
- 素材 job 链接：
  - U64 Logo：[image job imy3c1yr239d0f2](http://localhost/?dsh-gmm=1&module=image&job=imy3c1yr239d0f2)
  - U65 背景：[image job imy3c1zwz02e3a9](http://localhost/?dsh-gmm=1&module=image&job=imy3c1zwz02e3a9)
- 已确认并实装：第一张 = Godot 官方默认启动图原图（作为自定义 boot image 以 keep 适配窗口，1500ms）；工作室 Splash 停留加长到 2.0s（总 2.6s）；BGM 范围 = 仅开场段；审核模式 = auto；中文诗行第 5 行拆行与诗节对齐以适配 14 行逐句对照；第二张无可见跳过按钮；诗篇有 `SKIP >>` 可见跳过按钮。
- 首屏官方启动图来源：Godot 4.7.2-stable 仓库 `main/splash.png`（800×600，透明底，sha256 `54bf3f11d3e71c76e44f7012c4a8d27ecfd035f63f7c159adc00c182a0c3f932`），未修改。
- 仍可调整（不改代码逻辑）：`opening_poem.json` 的滚动时长、字号、行/节间距、SKIP 文案与阈值；`studio_splash.json` 的 2.0s 时间线；英文/中文字体替换。

---

## 九、Gitee 上传记录

- 上传前 local `master` 已包含 29 个领先提交；`git push origin master` 至 `https://gitee.com/toasteroid/Genshin_Chess.git` 成功。
- 另一次提交 `c98d3aa1`（`feat(ui): 设置页与图鉴页改版 + 动态 codex 档案数据与 AI 整图素材`）已上传。
- **本轮 Splash / 诗篇提交 `fc0613a9` 已推送至 Gitee master**（`c98d3aa1..fc0613a9`，含 U64/U65、Godot 官方启动图、新场景/脚本/测试/文档与旧 welcome 删除）。推送退出码 0；远端仍提示：仓库大小 **1000.598MB** 超过 819MB 且已用 80%+ 配额。删除的 `welcome.ogg` 等文件仍留在 Git 历史中，历史体积不会因删除而缩小。
- 因此大量本地未跟踪的源素材（根 `backgrounds/`、`musics/`、`fonts/`、`textures/` 新文件）与原始构建物未纳入本次提交，也不应盲目提交。后续若 Gitee 配额继续阻塞，先与用户确认 Gitee LFS / 历史清理策略。
- 本地 `.gitignore` 已追加 `API-KEY.txt`、`_rollback/`、`game/bin/`、临时探针/预览输出、`__pycache__` 等保护项，避免敏感/生成物被误提交。
