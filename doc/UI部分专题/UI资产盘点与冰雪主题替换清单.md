# UI 资产盘点与冰雪主题替换清单

> 盘点时间：2026-12-24
> 范围：**游戏局外页面 + 局内大型 UI 资产**（对话框、头像框、标题卡、结算/暂停/HUD 面板等）。
> 核心口径：**背景图正确且保留；只替换运行时计算/绘制的朴素 UI 资产。**
>
> **2026-12-27 收尾（当前权威）：已完成 UI 部分。** 局外 7 页（欢迎/主页/选关/继续游戏/设置/图鉴/选人）全部改版；局内战斗 UI 完成解耦 + 深色三线迁移（17 类×3 线）+ 动态玻璃（8 类×3 线）+ 波次条 1.5×/文字安全区 + 阵亡单叉；元素图标 7 种（冰/水/风/火/雷/草/岩，草/岩后备预接映射）齐全。素材清单 **177 key / 207 文件**，`test_ui_asset_catalog` 42 项，全量 **251 套件 / 10,103 断言 / 0 失败**；`check_volumes.ps1 -Scope shared` PASS（四卷指纹一致）。**测试/预览截图已按仓库约定清理，不入库。** 下文历史段落中的「尚未换皮/剩余页面/旧计数」为过程记录，以本段为准。
>
> **✅ 2026-12-24 最终状态（优先于下文历史草案）**：用户选定 **B 晨雪玻璃**；写实冰晶方案已废弃；**背景图全部保留、未改**。P0 已完成并二次升级：欢迎页 SKIP（`ice_skip_ornate.png`，冰晶嵌边+外框）、主页斜排菜单（`ice_home_menu_ornate.png`，右上→左下）、主页开发者模式复选框（`ice_check_on/off.png`，32×32）；主页另有**四周结霜画框**（`ice_frost_corner.png` + `ice_frost_garland.png` + `ice_star_flower_emblem.png`）、轻雪/星点与极淡冷色暗角。最终规格、分辨率策略和验收见 [`doc/UI_Galgame风格基准与苍星冰花设计规范.md`](UI_Galgame风格基准与苍星冰花设计规范.md) §6–§7。**下文“九宫格 512×96”“覆盖 UI_SubBar”“ice_button.png”“暂停菜单同步”等均为历史草案，已作废**；暂停菜单没有设置 `bar_texture`，不因本轮替换而改变。
> **2026-12-24 追加目标**：用户已确认，当时尚未改版的 5 个局外页面（选关/选人/图鉴/存档/设置）的**页面背景（渐变/纯色底）也纳入定制**，并统一 B 晨雪玻璃；欢迎/主页背景仍保留。完整目标清单、逐项数量与边界见 [`doc/局外UI定制资产目标清单.md`](局外UI定制资产目标清单.md)。下文“背景不替换”只对欢迎/主页和内容背景继续有效。
> **2026-12-24 选关页范例完成**：选关页已按 B 晨雪玻璃完整替换；44 张资产（选关页必需 21 + 可选增强 23 全部）已入库 `game/assets/ui/kit/`，实际规格/alpha/代码见目标清单 §5.10。欢迎/主页/战斗 UI 未动。
> **2026-12-25 选关页重排（星序索引 → 斜向迭代 → 三次补完）**：因用户反馈排版 AI 味重，先改为 1728×920 半透明玻璃书页 + 左侧宋体书脊 + 右侧章节索引（§5.11）；同日再按用户“反横平竖直”意见改为三块独立平行四边形面板沿斜轨滚动、侧面斜向滚动条、尾部超滚回弹，并复用主页“贴边结霜画框”（§5.12）；随后三次补完：**霜花带对边镜像（平边贴屏、凸起朝内）、栏间斜分隔线、三条路线平行四边形切换 Tab 与空路线保留页眉（§5.13）**。本地几何套件 `game/assets/ui/geo/` 现有 21 张（新增 route_tab 4）；旧 44 张 `kit/` 保留（本页继续用背景 + 4 个可选图标）；本页实际引用 25 张 PNG。**结霜画框抽为共享 `screen_frost_frame.gd`，主页霜花同步改为贴边且对边镜像（主页仅动画框表现，背景/标题/菜单未改）。** 调研见 `doc/Galgame式UI排布研究与选关页重排方向.md` §8–§9，实施见目标清单 §5.12–§5.13。
> **2026-12-25 继续游戏页落地**：`saves.tscn` / `saves_page.gd` 改为三栏斜向档案簿：U04 背景、U51–U54 存档槽四态、U30/U31 输入框、U38–U41 细滚动条共 11 张新整图接入；50 槽 5×10 全可见，左书脊保留「已使用存档 03 / 50」，四边结霜底边贴屏；右侧搜索、两枚排序按钮、行内改名与删除。集中素材清单当时为 102 key/130 文件，`test_ui_asset_catalog` 当时 22 项。**当时剩余未替换的局外页面为选人、图鉴、设置三页。** 详见 `doc/继续游戏UI改造_功能拆解与素材清单.md`。
> **2026-12-25 设置页落地**：`settings.tscn` / `settings_page.gd` 改为左书脊当前分辨率 + 右侧 4×2 斜向瀑布按钮（7 个档位 + 返回主页），复用 `geo.route_button` normal/hover 整图并统一思源宋体 28px；接入 U05 背景、`geo.sheet` 与共享 `ScreenFrostFrame` 四边结霜底边贴屏；保留 `DisplaySettings` 唯一链路、成功/失败提示与返回语义。集中素材清单 **103 key / 131 文件**，`test_ui_asset_catalog` **24 项**，新增 `test_settings_page` 18 项。**剩余未替换的局外页面为选人、图鉴两页。** 详见 `doc/设置页UI改造_功能拆解与素材清单.md`。
> **2026-12-26 图鉴页落地**：`codex.tscn` / `codex_page.gd` 改为只读 Galgame 式档案页：U03 背景、U61b 舞台框（立绘固定 560×480）、U62 正面卷宗框、U63 正面技能条、U56–U58 头像索引三态，5 key / 7 文件整图接入；旧斜框/旧 UI 停用，右侧全部正面矩形；集中素材清单 **108 key / 138 文件**，`test_ui_asset_catalog` **26 项**，`test_codex_page` **46 项**真实点击；**剩余未替换的局外页面为选人页**。详见 `doc/图鉴UI改造_功能拆解与素材清单.md`。
> **2026-12-26 开幕页（Splash + 诗篇）落地**：旧 `welcome.tscn`、`welcome_bg.jpg`、`welcome.ogg` 与欢迎页 BGM 退役（此前“欢迎页背景保留”的描述为历史记录）。新增 U64 Lunar-Flare Studios 透明 Logo、U65 黑边背景（均 `game_material` 整图生成、auto 审核并登记 provenance），首屏使用 Godot 官方默认启动图原图作为可缩放 boot splash（非 AI、无重绘）；启动流 = boot splash → studio_splash → opening_poem（HF-Poet 英文 + 霞鹜文楷中文、黑底白字十四行诗滚动，SKIP）→ 主页，全程无 BGM。集中素材清单 **110 key / 140 文件**（新增 3 key、3 文件，退役 1 key、1 文件；含 `ui.splash.godot_boot` 官方原图）；`test_ui_asset_catalog` **30 项**；`test_splash_flow` 21、`test_opening_poem` 20、`test_ui_aspect` 74；全量 246 套件 / 9,801 断言 / 0 失败。详见 `doc/开幕欢迎页_Splash技术规范与素材清单.md`。
> 不含：技能图标、技能特效序列帧、局内小图标（行动栏图标、敌人意图、状态小图标、按钮小图标等）、角色头像/立绘/小人等内容美术、地图地块。
> 判定依据：现有代码与 `game/assets/` 实际文件；运行截图为 1024×768（4:3 实际窗口）基线。

## 0. 先看结论

1. 这个项目的 UI **大部分不是图片**：页面背景多为 `GradientTexture2D`，面板/卡片/按钮多为 `StyleBoxFlat`，回合横幅、波次条、行动条、要求面板、开场红框等由 `_draw()` 或 `StyleBoxFlat` 在运行时计算。
2. **背景图全部保留**：用户 2026-12-24 明确“背景是正确的”，`welcome_bg.jpg`、`index_bg.png`、章节剧情背景、页面背景（含运行时的纯色/渐变底板）都不在本次替换范围。**不要替换背景图**。
3. 当前真正承担“界面外壳”的图片：
   - `assets/ui/welcome_bg.jpg`（欢迎页背景，**保留**）
   - `assets/ui/index_bg.png`（主页背景，**保留**）
   - `assets/ui/button/chat_frame.png`（对话底板，九宫格 36px 角）
   - `assets/ui/button/avatar_frame_inscene.png`（剧情头像框）
   - `assets/ui/button/avatar_frame_{shield,strike,support}.png`（左上角当前角色头像框）
   - 本轮新增：`ice_home_menu_ornate.png`（主页菜单底图）、`ice_skip_ornate.png`（欢迎页 SKIP）、`ice_check_on/off.png`（复选框）、`ice_star_flower_emblem.png` + `ice_frost_corner.png` + `ice_frost_garland.png`（主页结霜画框纹章/角饰/霜花带）
   - `assets/ui/genshin/UI_SubBar_0s_Outline.png` 是旧主页菜单底图，现已不用于主页、已恢复到 HEAD；暂停菜单从未设置 `bar_texture`，所以当前**未使用**。
4. 第一轮替换已完成并在同一天二次升级（2026-12-24）：
   - 主页六条菜单条：旧 128×22 小图拉伸 + 深蓝 tint → `ice_home_menu_ornate.png` 六枚（固定比例整图、冰晶外缘+外框、深蓝字、右上→左下斜排）；**不**同步用于暂停菜单；
   - 欢迎页右上角 `SKIP>>`：默认灰按钮 → `ice_skip_ornate.png`（冰晶嵌边 + 外框 + 三态 StyleBoxTexture）；
   - 主页右下角“开发者模式”：默认 CheckBox 图标 → `ice_check_on/off.png`（32×32 霜花图标）；
   - 主页新增四周结霜画框、轻雪尘/星点与极淡冷色暗角（均不改背景字节）；
   - 欢迎页背景/开场文字/黑色字幕带、主页背景、标题字号、菜单语义与跳转均保持不动；**标题字体在随后追加的字体替换中更新**（见 [`doc/Galgame中文字体替换说明.md`](Galgame中文字体替换说明.md)）。**按钮华丽化本轮只做主页菜单 + SKIP**，其余按钮不动。
5. 其余自动计算的部分（各页面卡片/按钮/面板、标题卡、结果页、回合横幅……）要做成冰雪主题，需要“新增图片资产 + 小范围改造共享 UI 代码”，属于后续阶段，不能只靠替换文件完成。

## 1. 判定口径：哪些是“自动计算的图片”

| 类别 | 含义 | 本项目例子 | 能否直接替换文件 |
|---|---|---|---|
| A. 静态图片 | 有独立图片文件，运行时 `load()` | `welcome_bg.jpg`、`chat_frame.png`、`avatar_frame_*.png` | 能（注意尺寸、alpha、九宫格边距） |
| B. 运行时生成纹理 | `GradientTexture2D`、`StyleBoxFlat`、`_draw()`、`ShaderMaterial` | 选关/选人/图鉴背景；所有面板/按钮；波次条、行动条、回合横幅；标题渐变/冰晶叠层；雪花粒子 | 不能，需新增贴图并改代码 |
| C. 离线烘焙图片 | 由脚本从原图裁切/遮罩生成的静态 PNG | `avatar_pic/`、`avatar_circle/`（`bake_story_art.py`） | 能，但属于**角色内容美术**，不是通用 UI 外壳 |
| D. 引擎默认主题 | 没有图片/样式，直接使用 Godot 默认 Button/Panel | 设置页按钮、存档槽按钮、搜索框；改版前的 SKIP 按钮/开发者模式复选框（现已替换） | 不能，需 Theme 或 `StyleBox` 贴图 |

一句话：**A 类换图即可；B/D 类要“加资产 + 改 UI 代码”；C 类先不动。**

## 2. 局外页面逐页盘点

> 用户口径（2026-12-24）：**背景正确，不改背景**。下表的“背景”一栏只记录现状，不列为替换项；替换对象只看运行时计算/绘制的 UI 部分。

| 页面/入口 | 当前画面来源 | 类型 | 可替换的运行时 UI 资产 | 优先级 |
|---|---|---|---|---|
| **欢迎页** `welcome.tscn` | 背景：`welcome_bg.jpg`（1080×1920，24s 上滚，**保留**）；开场白/标题：Label + `text_gradient.gdshader`；雪花：`data/fx/snowflake.tres` + `TextSnowBurst`；字幕带：`ColorRect` 纯黑；SKIP：`ice_skip_ornate.png` 的 StyleBoxTexture 三态 | A + B | **SKIP 已完成**（冰晶嵌边 + 外框，180×60，深蓝 20px）；后续可选：雪花贴图、标题纹章；背景不动 | 已完成 |
| **主页** `home.tscn` | 背景：`index_bg.png`（2400×1353，cover，**保留**）；标题：英文 HFPoet 112px + 中文思源宋体 SemiBold 58px（在英文文字宽度内居中）；菜单：`ice_home_menu_ornate.png`（1024×240 整图，无九宫格拉伸、无实时霜晶叠层），思源宋体 48px，typography 配置的右上→左下斜排；画框/氛围：`home_frame.gd` + `home_ambience.gd` + `home_vignette.gdshader`；开发者模式：`ice_check_on/off.png` | A + B | 已完成菜单、画框/雪尘/暗角、复选框与字体替换；**不**把菜单底图用于暂停菜单；背景与菜单语义（继续/新游戏/设置/图鉴/帮助/退出）保持不动 | 已完成 |
| **选关页** `level_select.tscn` / `level_select_page.gd` | 页面底色：代码内 `GradientTexture2D`（`0b1219→102028`，**暂不动**）；关卡卡/标签/按钮：`StyleBoxFlat`（`UiStyleClass.panel_style`）；高难度红卡：代码颜色/阴影；无图片 | B | 普通/高难度卡底图、标签/按钮冰晶皮肤、锁定/通关徽章；需要新增图片槽位并改 `level_select_page.gd` | P2 |
| **选人页** `party_select.tscn` / `party_select_page.gd` | 页面底色：`GradientTexture2D`（**暂不动**）；卡片/详情/按钮：`StyleBoxFlat`；空槽：`DashedFrame._draw()`；进入动画：代码 tween；立绘覆盖层：角色立绘内容图片；无 UI 图片 | B | 卡片/详情/按钮贴图、空槽边框；属于共享 UI 改造 | P2 |
| **图鉴页** `codex.tscn` / `codex_page.gd` | **2026-12-26 已完成**：U03 背景 + `geo.sheet` 书页 + U61b 正面舞台框 + U62 正面卷宗框 + U63 正面技能条 + U56–U58 头像索引三态 + 共享 `ScreenFrostFrame`；动态数据来自单位 JSON 的 `codex` 块；敌人页签血霜 shader、技能展开抽屉、立绘/模型霜融切换 | A + B | 5 key / 7 文件整图接入；右侧不再用斜框/旧 UI；详见 `doc/图鉴UI改造_功能拆解与素材清单.md` | 已完成（2026-12-26） |
| **存档页** `saves.tscn` / `saves_page.gd` | **2026-12-25 已完成**：页面背景 U04 `ui_bg_saves.png`；`geo.sheet` 1728×920 书页；槽位 U51–U54；输入 U30/U31；滚动条 U38–U41；排序改用两枚 geo 按钮，删除直删语义未变；共享 `ScreenFrostFrame` 四边结霜底边贴屏 | A + B | 已接入共享 UI 素材与 11 张新 AI 整图；行内改名、检索/排序/删除保持原语义；不再使用默认控件 | 已完成（2026-12-25） |
| **设置页** `settings.tscn` / `settings_page.gd` | **2026-12-25 已完成**：U05 雾面旧钟面雪窗背景、`geo.sheet` 1728×920 书页、左书脊当前分辨率、4×2 斜向瀑布按钮（7 档 + 返回主页，复用路线按钮 normal/hover，思源宋体 28px）、共享 `ScreenFrostFrame` 底边贴屏；`DisplaySettings` 语义不变 | A + B | 已接入共享 UI 素材与 U05；按钮不再追加「当前」文字后缀，改为 hover 整图 + 勾标记 + 左书脊当前值；未新增设置类别 | 已完成（2026-12-25） |
| **尾声** `house.tscn` / `house_scene.gd` | 使用 `StoryView`：剧情背景按章节数据加载；对话框/头像框同局内 | A + 内容 | 复用对话底板/头像框；背景另属章节内容，不列入通用 UI 替换 | P3 |
| **暂停菜单** `BattleScene` PauseLayer / `pause_menu.gd` | 暗色 `ColorRect` 遮罩 + 标题 + `menu_bar.tscn`（**未设置 `bar_texture`/tint**，没有菜单底图；默认实时霜晶层）；存档槽面板默认样式 | B + D | 本轮**不改**暂停菜单，也不替换旧 `UI_SubBar`；如要接入华丽菜单底图，需单独改 `pause_menu.gd` 并验收；遮罩/底色暂不动 | 后续 |

### 当前欢迎页 / 主页运行基线（2026-12-24 最终）

- 欢迎页：竖版冰晶宫殿背景正确，保留；开场文字渐变/描边与黑色字幕带是既定设计，保留；右上角 SKIP 已换成冰晶嵌边+外框的 `ice_skip_ornate.png`。
- 主页：雪地餐桌+黄花背景保留；标题英文 HFPoet 112px、中文思源宋体 SemiBold 58px（与英文标题居中对齐），字号沿用；六枚菜单已换成冰晶外缘+外框的 `ice_home_menu_ornate.png`，**右上→左下斜排**、思源宋体 48px；四周结霜画框由角饰/霜花带/纹章/切角双线组成；另有极慢雪尘/星点与极淡冷色暗角；中央雪桌、玻璃瓶与黄花完整可见；开发者模式已换 32×32 霜花图标。
- 字体：全局默认 UI 字体 Source Han Sans CN Regular；欢迎页中文字幕 LXGW WenKai Lite（斜切保留）；STKaiti 已退出游戏资源。许可证在 `game/assets/fonts/licenses/`；角色分工与来源见 [`doc/Galgame中文字体替换说明.md`](Galgame中文字体替换说明.md)。
- 旧版/闲置资产：`home_bg.jpg`（1920×1080，未引用）、`snow_overlay.png`（512×512，未引用）、`select_pawns_frame.png`（未引用）、`main_menu_select.png`（未引用）、`hints.png`（只在注释里出现）仍不进入本轮替换；`assets/ui/genshin/` 其余 6 张仍未引用。过渡用 `ice_button.png` 已删除；旧 `UI_SubBar_0s_Outline.png` 已恢复 HEAD。

## 3. 局内大型资产盘点

| 资产/界面块 | 当前实现 | 类型 | 替换判断 | 优先级 |
|---|---|---|---|---|
| 对话底板 | `assets/ui/button/chat_frame.png`，493×293，`NinePatchRect` 角 36px | A | **可直接替换**；必须维持尺寸/九宫格安全区，或同步改 `StoryView` 的 36px 边距 | P1 |
| 剧情头像框 | `assets/ui/button/avatar_frame_inscene.png`，227×227，`TextureRect` 缩放 | A | **可直接替换**；保留中央可透视区域与圆形边框位置；直径按对话高度×1.6 计算 | P1 |
| 当前角色头像框 | `avatar_frame_shield.png` / `avatar_frame_strike.png` / `avatar_frame_support.png`，各 256×256；`HeroPortrait` 先画框、再按定位裁剪大头照（菱形/方框/圆环） | A + B | **可替换**；必须保持三种内窗形状和 `WINDOW_BY_ROLE` 的 inset 0.09~0.10 不变，否则头像会露框/被切 | P1 |
| 角色大头照/圆形头像 | `avatar_pic/*.png`（多为 512×512，Anisya 256×256）、`avatar_circle/*.png`（512×512） | A/C | 是**角色内容美术**，不是通用框架；不在本次批量替换 | P3 |
| 剧情背景 | `assets/ui/story/*.png/jpg`，2400×1792 为主；vol1/vol2/vol3 各有归属 | A/内容 | 章节/剧情内容，不是通用 UI；若要统一画风，应逐卷替换并登记资产归属 | P3 |
| 开场标题卡（红框） | `StoryView._title_card`：`StyleBoxFlat`（暗红底、红边 4px、阴影 24px）+ Label | B | 可升级为九宫格红框/冰裂纹贴图；保留剧本动作 `title_card/title_card_hide` 与 5 秒等待语义 | P2 |
| 任务/要求面板 | `StoryView._objective_panel`：`StyleBoxFlat`（蓝边 2px、圆角 14、阴影 8）；高度按文字实时计算 | B | 可换九宫格冰框；必须保留动态高度与「主文案/进度后缀」两源约定 | P2 |
| 右侧 INFO 面板/卡片 | `BattleInfoPanel`：`StyleBoxFlat` 卡片 + `_draw()` 文本；`BattleHud` 外层 `info_style` | B | 可换面板/卡片贴图；需保持点击穿透与滚动区矩形口径 | P2 |
| 左下角色技能面板 | `CharacterSkillPanel`：`StyleBoxFlat` 面板/行样式 | B | 可换九宫格面板/行底图；技能图标按约定不含 | P2 |
| HUD 顶部/Toast/提示 | `BattleHud`：多数 `StyleBoxFlat`；头像+量表用图片/Shader | A + B | 顶部装饰、Toast 面板可换图；HP/WILL/弹匣量表属于局内小件，本次不列入 | P2 |
| 回合/胜败横幅 | `BattleTurnBanner._draw()`：矩形底 + 上下两条线 + 文字 | B | 可换九宫格横幅/材质；必须保持 `tick(delta)` 非阻塞与常驻胜负横幅语义 | P2 |
| 波次条 | `BattleWaveBar._draw()`：半透明矩形 + 边框 + 文字 | B | 可换小面板图；本次不优先 | P2 |
| 行动条 | `TurnOrderBar._draw()` + `avatar_pic` 内容图 | A + B | 可换行背景/当前行动者高亮框；头像内容不动 | P2 |
| 结算页 | `BattleResultLayer`：默认 `PanelContainer` + 默认 Button，无样式 | D | 可做九宫格结算面板 + 按钮主题；保留唯一判定与按钮语义 | P2 |
| 失败重试浮层 | `BattleRetryFlow`：默认 `PanelContainer` + 默认 Button | D | 同上 | P2 |
| 对话 SKIP / 要求「完成」按钮 | SKIP 默认 Button；完成按钮 `StyleBoxFlat` | D/B | 可纳入统一冰晶按钮主题 | P2 |
| 局内小件（不在本次范围） | `HPBar*.png` + `hp_bar.gdshader`；技能图标/行动按钮/意图/状态；`undo.png` 等 | A + B | 本次明确排除；后续如需统一可单列 HUD 小件清单 | — |

> 注：`StoryView` 的对话区域是 `NinePatchRect`（493×293，角 36），直接拉伸会拉坏角；`chat_frame.png` 不能只换图不检查边距。头像框的裁剪不是图片遮罩，而是 `HeroPortrait` 在 `_draw()` 里按 `shield/support/strike` 计算的；换框时必须同步检查裁剪形状。

## 4. 自动计算 / 运行时生成清单（不能“换文件”的）

| 位置 | 生成方式 | 说明 |
|---|---|---|
| `level_select_page.gd` / `party_select_page.gd` / `codex_page.gd` 的页面背景 | `GradientTexture2D` + `Gradient`（`PAGE_BG_TOP` → `PAGE_BG_BOTTOM`） | 三个页面各有一套颜色常量；没有图片路径 |
| `settings.tscn` / `saves.tscn` 背景 | `ColorRect` 纯色 | 没有图片路径 |
| 所有页面卡片、面板、按钮、Pill、下拉/弹窗主题 | `UiStyleClass.panel_style()` / 各脚本内的 `StyleBoxFlat` | 若做统一冰晶视觉，应先建立一个共享样式入口，而不是逐页复制 |
| 欢迎页/主页标题、开场白 | `text_gradient.gdshader` + `text_oblique.gdshader` + Font | 2026-12-24 字体替换后：英文 HFPoet；中文标题/菜单思源宋体；欢迎字幕霞鹜文楷；全局默认 UI 字体思源黑体（见字体说明） |
| 主页菜单条冰晶叠层 | `ice_crystal_frost.gdshader`（`blend_add`） | 主页菜单现在用自带的华丽底图，`typography.json` 的 `frost_overlay=false` 关闭实时叠层；暂停菜单默认仍可用。旧 `UI_SubBar` 不再接主页 |
| 主页结霜画框/氛围 | `home_frame.gd` 的 `_draw()` 画切角双线，并用固定比例角饰/霜花带（`ice_frost_corner.png`、`ice_frost_garland.png`）按视口边长自适应分块；`home_ambience.gd` 画雪尘/星点；`home_vignette.gdshader` 画暗角 | 不拉伸整屏图片；角饰/纹章固定尺寸，霜花带按 `ceil(span/800)` 均分等比；均只做表现、鼠标穿透 |
| 欢迎页雪花消融 | `data/fx/snowflake.tres`（`GradientTexture2D` 32×32）+ `TextSnowBurst` 采样字形轮廓 | 替换“雪点/雪花形状”可改该 `.tres` 或换粒子贴图；属于表现层 |
| 对话开场红框/任务面板 | `StoryView` 内 `StyleBoxFlat` | 见上表 |
| 回合/胜负横幅、波次条、行动条 | 各脚本的 `_draw()` | 见上表 |
| `HeroPortrait` 头像裁剪形状 | `WINDOW_BY_ROLE` + `_draw()`（菱形/圆环/圆角方框） | 这是“自动计算”的遮罩，不是图片 |
| `DashedFrame` 空槽边框 | `_draw()` 虚线 | 选人/图鉴的空槽 |
| `SavesResultRow`、`BattleResultLayer`、`BattleRetryFlow` | 默认 Godot 控件 | 没有样式资源 |

## 5. 可替换资产清单（按阶段）

> 2026-12-24 最终状态：P0 已全部落地，并按用户第二轮意见升级为“冰晶嵌边 + 不规则外缘 + 外框”与四周结霜画框。历史草案（写实冰晶、九宫格 512×96、`ice_button.png` 256×96、覆盖 `UI_SubBar`、暂停菜单同步）均已作废。

### P0 · 已完成：欢迎页 + 主页运行时 UI（背景不动）

| # | 运行时部件 | 最终资产 / 实现 | 接线与改动 |
|---|---|---|---|
| 1 | **欢迎页 SKIP** | `assets/ui/button/ice_skip_ornate.png`，1024×340 RGBA，显示 180×60；冰晶嵌边 + 不规则外缘 + 细双线外框 + 星花；中心是干净文字区 | `welcome.tscn` 的 `SkipButton`：normal / hover / pressed 用同一贴图的 `StyleBoxTexture`（不同 modulate）；深蓝 20px `SKIP>>`；锚点仍在右上 |
| 2 | **主页菜单 ×6** | `assets/ui/button/ice_home_menu_ornate.png`，1024×240 RGBA，显示 420×98；同语法但更细长；中心可放 4 字，无文字/水印 | `typography.json`：路径、420×98、`base_x=288`、`base_y=380`、`step_x=-16`（右上→左下）、`spacing=8`、`slice_margin_x/y=0`、`frost_overlay=false`、normal/hover/pressed/disabled tint、深蓝字色 48px；`home_page._build_menu` 手动斜排；`MenuBarItem` 支持可配上下切片边距、hover/pressed tint 与霜层开关 |
| 3 | **主页开发者模式复选框** | `assets/ui/button/ice_check_on.png` / `ice_check_off.png`，32×32，晨雪玻璃霜花图标；checked/unchecked 可辨 | `home.tscn` 的 `DevModeCheck` 四态图标 + 深蓝文字 + 浅色描边；仍为 Home 直接子节点、锚点右下；因右下角新霜饰而水平左移 74px（offset -334…-130） |
| 4 | **主页结霜画框与氛围** | `ice_frost_corner.png`（源 512×512 冰花角簇）、`ice_frost_garland.png`（源 1536×177 霜花带）、`ice_star_flower_emblem.png`（源 512×512 纹章）；`home_frame.gd`、`home_ambience.gd`、`home_vignette.gdshader` | 切角双线 + 四边霜花带（按可用边长取 `count = max(1, ceil(span / 800))` 块，每块 `span / count`、等比缩放）+ 四角角饰 + 右上纹章；`home_ambience` 的 34 雪尘 + 16 星点固定种子、鼠标穿透；极淡冷青暗角。**背景文件未改** |
| 5 | **旧底图与过渡资产** | `assets/ui/genshin/UI_SubBar_0s_Outline.png` 已恢复 HEAD；`assets/ui/button/ice_button.png` 已删除 | 不保留两套同功能底图；暂停菜单本来就没有使用菜单底图，本轮不改 |
| 6 | **本轮不做** | 其他页面/控件按钮、面板、对话/头像框等 P1/P2；全站 `UiStyle` 重构；除过渡 `ice_button.png` 之外的旧资产清理 | 后续按“共享基础件 → 逐页接入”推进 |

**验收（P0 最终）**
1. 截图对照：`1024×768`（4:3）、`1280×720`（16:9）、`1280×1024`（5:4）、`2560×1080`（超宽）主页；欢迎页 `1024×768`。背景哈希未变。
2. 结构/路径测试：`test_home_continue` 8、`test_home_dev_mode` 15、`test_ui_aspect` 61 全绿；`--import` 成功。
3. 全量、卷指纹基线重签、doc 门禁与最终数字写进 `DECISIONS.md` 一三一。
4. 真实点击探测（临时探针，不入库）：5 个启用项命中各自中心；`帮助` 按 `home.json` 为禁用项、不触发（禁用态可见，不是静默拒绝）。
5. 分辨率：不拉伸整屏框架图；霜花带/角饰固定比例，4 档视口实拍无压字、无越界。

### P1 · 通用 UI 外壳（下一步最值得做）

| 目标 | 现状 | 建议的新资产 | 改动范围 |
|---|---|---|---|
| 对话底板 | `chat_frame.png` 493×293，九宫格 36 | 冰晶/霜花异形对话框，同尺寸或明确新尺寸并同步改 margin | `StoryView` 常量 + `StoryView` 的 36px 边距；L2 |
| 剧情头像框 | `avatar_frame_inscene.png` 227×227 | 冰晶圆形外框，中央透明 | 原位替换可不改代码；若尺寸变需复查布局 |
| 当前角色头像框 | 3 张 256×256 | 三套冰晶框（盾菱形/输出圆环/辅助方框），保持内窗形状 | 原位替换；不得改 `WINDOW_BY_ROLE` 否则改代码 + 测试 |
| 全局冰晶基础件 | 无（当前 `StyleBoxFlat`） | 九宫格面板、标签 Pill、输入框；按钮基础件见 P0 的 `ice_skip_ornate.png` / `ice_home_menu_ornate.png` / `ice_check_*.png`（面板与对话底板仍待做） | 新增共享样式/资产并替换各页 `panel_style`；L2/L3 级 UI 改动，单独提交 + 全量 |

### P2 · 自动计算页面/局内大型部件

- 选关/选人/图鉴/设置/存档页：**背景暂按用户口径保留**；只替换卡片/按钮/输入框等运行时 UI 为九宫格冰晶贴图或统一 Theme。
- 开场标题卡、任务面板、结算/重试面板、回合横幅、波次条、行动条、Info 卡片、角色技能面板：逐项替换为贴图版；每一项都要保留现有动态尺寸、点击穿透、状态语义和测试。
- 建议先做“共享面板/按钮基础件”，再逐页接入；不要在 10 个页面分别手写 `StyleBoxFlat` 颜色。

### P3 · 内容美术（不纳入通用 UI 外壳）

- 章节剧情背景（`assets/ui/story/`，按卷归属）、角色头像/立绘（`assets/ui/avatar/`）、小人/特效、章节地图美术。
- 这些是“内容”，替换时必须同时处理章节资产归属与指纹；不能与通用 UI 混在一个提交。

### 旧版/闲置资产（不替换，建议留待清理决策）

- 未引用：`home_bg.jpg`（1920×1080）、`snow_overlay.png`（512×512，同源文件在 `textures/weather/overlays/snowworldoverlay.png`）、`select_pawns_frame.png`（1362×1918）、`main_menu_select.png`（320×108）、`button/bandage_aid.png`（若不在 `SkillCatalog` 图标路径内）。
- `hints.png` 只在 `StoryView` 注释中被提到，已不是有效引用。
- `assets/ui/genshin/` 其余 6 张（`UI_BtnFrame_*`、`UI_SubBar_0/1/2*`）在本仓库中未找到脚本/场景/数据引用。
- **不建议在本轮顺手删除**；按“一个 commit 一个契约”，先做替换，清理另开任务。过渡用的 `ice_button.png` 已删除，`UI_SubBar_0s_Outline.png` 已恢复 HEAD。

## 6. 最终执行与验证记录（2026-12-24）

1. 使用根目录 `API-KEY.txt` 的火山方舟 Key 配到插件（不写进仓库/文档/回复）；Seedream 5.5 + 透明背景，先自动审核、再人工看样。
2. 生成/裁切批次：晨雪玻璃第一版 → 用户要求“更华丽、冰晶嵌边、外框” → 华丽菜单/SKIP/纹章 → 用户要求“四周结霜画框、按钮改右上→左下” → `ice_frost_corner` / `ice_frost_garland`。每批先看图再接入；过渡用的 `ice_button.png` 已退役。
3. 接入：`home.tscn` 布局重构、`home_page.gd` 斜排、`home_frame.gd` 画框/纹章/标题星轨、`home_ambience.gd`、`home_vignette.gdshader`、`menu_bar.gd` 配置项、`welcome.tscn`、`typography.json`；再 `--import`。
4. 验收：4 档分辨率主页截图、欢迎页截图；`test_home_continue`、`test_home_dev_mode`、`test_ui_aspect`、真实点击探针；全量、`test_architecture.mjs`、`test_doc_integrity.mjs`；`typography.json` 改动导致的卷指纹重签（digest 不变则说明）。
5. 记录：设计规范 §6–§7、本清单、`DECISIONS.md` 一三一、`doc/20261130_2251/CHANGELOG.md`；只按白名单确认自己的文件，不 `git add -A`，不碰用户既有改动。

## 7. 章节隔离与公用底层（本次调查速查）

### 三卷现状（2026-12-24 代码/数据实测）

| 卷 | 关卡 | 规模/类型 | 关键内容 |
|---|---|---|---|
| vol1 | `fairy_village_01` | 115×90，歼灭，6 章剧本，3 波（16 敌人），8 靶子 | 妖精村黄昏；教学三章；尾声 `fairy_village_epilogue.json` |
| vol2 | `betegale_lake_01` | 90×60，营救，9 章剧本，0 波，88 个初始单位（含幸存者/巡逻） | 抱人→撤离→3/6/9 结算→战后 4 章；地图固定种子生成 |
| vol3 | `fairy_village_trainground` | 115×90，歼灭，8 章剧本，3 波（16 敌人），`difficulty=hard`，14 个 `scripted_idle` | 第一次军事演习·上；10 条特训要求；3 首 BGM；开场红框 |

`content_manifest.json` 已登记 `vol1/vol2/vol3`；`campaign.json` 唯一解锁链是 `vol1 → vol2 → vol3`（`requires`，vol3 暂无后继）。三卷都是**同一张 `battle.tscn` + 各自数据**，没有章节专属战斗场景/脚本。

### 章节隔离机制（四道防线 + 流程）

1. **静态审计** `VolumeAudit`（`systems/assembly/volume_audit.gd`）+ `ContentValidator`：
   - 内容只能引用「本卷 or shared」（V2/V3/V7）；
   - campaign 节点与 map 的 volume 一致（V4/V5）；独立剧本登记（V6）；跨卷 `requires` 必须声明 `unlocks_from`（V8）；
   - `data/` 顶层目录必须在内容族登记表（V9）；`asset_ownership.json` 的 V10 拦跨卷资产引用 / 多卷共用未声明 shared；
   - 资产归属表：`assets/ui/button/`、`assets/ui/avatar/`、`assets/ui/char_skill_assets/` 等为 shared；vol1/2/3 的剧情背景与 BGM 分别归属。
2. **数据基线**：`volume_fingerprints.json`（内容 + 引用资产字节 + 全局共享数据 + 索引）；`volume_digest.json`（每卷真实地图 3 局自动对局 + 剧本控制流）。`data/ui/` 属于全局数据，改动会让各卷指纹一起变。
3. **运行时** `VolumeScope` + `BattleScene._check_volume_scope`：开战前按关卡实际引用做两层检查（直接 unit/weapon + 单位→技能/装备/AI/反应→Hediff 引用链）；越界**拒绝开战**，不是跳过单位。
4. **流程门禁**：`check_volumes.ps1` 三档（`content` / `all` / `shared`）+ `run_all_tests.ps1`（当前 242 套件 / 9,669 断言）+ `test_architecture.mjs`（ARCH_GUARD）+ `test_doc_integrity.mjs`；L0–L3 影响面分级、共享层独立提交 + tag。

### 跨章公用底层（不要重复造）

- `scripts/shared/`：`config_loader`、`level_clear_rule`、`board_metrics`、`cell_kind`、`condition_*`、`asset_declarations`（零出边）。
- `scripts/core/`：`BattleSession` / `TurnManager` / `GridState` / `UnitState` / `TargetState` / `CorpseField` / `BattleSnapshot` / 行动栈与 `BattleDirector`；唯一开火链 `CombatFireService → CombatTarget → AttackResolver`；`MoveAction`、`CarryAction`、`SurvivorTimer`、`ExtractionZone`、`PatrolDriver`、`Displacement`、`AreaStrike*`、`RevealRule`、`BattleTransaction`；AI（`AiBrain/AiDriver/TacticalAi`、风格注册表、`EnemyIntent`）。
- `scripts/systems/`：战斗公式与属性（`systems/combat/`）、技能定义、剧本运行时（`StoryRunner/StoryActions/ScriptDefinition/StoryDigest`）、战役图/解锁/关卡契约/敌情简报/任务档位（`systems/campaign/`）、存档（`systems/save/`：`SaveService` 唯一读写盘、`CampaignProgress` 纯内存）、内容装配与卷隔离（`systems/assembly/`）、地图/RNG/条件。
- `scripts/ui/`：`BattleScene` 装配壳 + 协作表现模块（`BattleHud`、`BattleIntents`、`BattlePresenter`、`BattleUnitViews`、`BattleResultLayer`、`StoryView`、`FloatTextLayer`、`HeroPortrait` 等）；页面层 `welcome/home/level_select/party_select/saves/settings/codex/house`；`UiStyle`/`TextStyle`/`ScrollingBackground`/`MenuBarItem`/`BgmPlayer`。
- 全局数据：`data/ui/`、`data/fx/`、`data/skill_effects.json`、`data/ai/weights.json` 等（没有 `volume` 字段，改动进全卷指纹）。图鉴不再有独立数据族：`codex` 块属于单位 JSON。
- 结论：新增章节/内容优先改数据和资产；新机制才在 `core/systems` 加公用模块；不要在 UI 里重写战斗/章节判断，也不要再建一套“章节专用 UI 框架”。

## 8. 工程纪律速记（本次已恢复）

- **测试**：唯一全量入口 `game/tools/run_all_tests.ps1`（默认按 CPU 自动并发 + 慢套件优先，当前 251 套件 / 10,069 断言，约 56s；门禁 PASS 60s）；先单套件（1–8s）→ 相关套件（≤30s）→ 全量；超过 90s 后台跑 + 轮询 ≤ 120s。
- **先红后绿**：bug 修复先有失败断言；纯视觉改动（如本次换图）用**同尺寸截图对照**作为证据链。
- **一个 commit 一个契约**：功能、共享组件/语义、资产替换不混在一起；改共享状态/组件要单独提交 + 守卫。
- **容器归属**：重建/清空只删自己创建的子节点，保留外部挂件。
- **严禁静默失败**：拒绝必有控制台日志 + 玩家可见 HUD；逻辑层 `push_error/push_warning`。
- **状态所有权**：改前查 `STATE_OWNERS.md`；新增/修改状态先登记；红旗动作（skip/clear/snap/if 特判/await 后旧对象）先合流。
- **禁止平行系统**：一个能力一份数据面 + 一个触发者；换模型同提交退役旧面；新面必须自带 ARCH/VolumeAudit 守卫。
- **内容工业化**：规则在公用模块，数值/布局/台词/美术在数据；新地图/角色/敌人/NPC 默认只加数据。
- **不碰用户工作区**：根目录 `git status` 有大量用户已有改动和未跟踪素材；本轮只按白名单触碰自己新增/修改的文件，不 `git add -A`。改用户资产前先 dry-run/对照截图。

## 9. 参考

- 章节与隔离：`DEVELOPMENT.md`、`doc/20261130_2251/ARCHITECTURE.md`、`STATE_OWNERS.md`、`data/content/asset_ownership.json`、`systems/assembly/volume_audit.gd`、`volume_scope.gd`、`volume_fingerprint.gd`、`content_families.gd`。
- UI 现状：`game/scenes/ui/*.tscn`、`game/scripts/ui/*.gd`、`game/scripts/ui/battle/{story_view,hero_portrait,battle_hud,turn_banner,wave_bar,turn_order_bar,battle_result_layer,pause_menu}.gd`、`game/data/ui/*.json`、`doc/UI部分专题/欢迎页与首页.md`、`doc/UI部分专题/玩家操控UI.md`。
- 三卷内容：`doc/关卡说明/第一次军事演习-上/任务清单.md`、`doc/关卡说明/第一次军事演习-上/手测清单.md`、`doc/关卡说明/贝特佳勒湖战役/START_STEPS.md`、`campaign.json`、`content_manifest.json`、`test_vol3_*`。

## 2026-12-27 第 12 批（晨雪玻璃回合/胜负横幅 + 行动轴切角玻璃卡）

- 新素材 banner.turn_wing（job imy43abjs023e9a #0，512×128，透明霜枝星轨；auto_under_user_free_hand）；清单 128 key / 158 文件；BattleStyle catalog_keys 40。
- TurnBanner：深色条 → 晨雪玻璃右上切角横幅 + 两端翼饰（缺图回退纯玻璃条；_ready 持有贴图引用避免 draw 首次 load 占位块）；BANNER_* 6 色改晨雪调色。
- TurnOrderBar：order_* 工厂改 ChamferStyleBox（cut 8/4），浅玻璃底 / 我方霜蓝·敌方绯红·当前深金边框 / 深蓝墨 UID 条；turn_order_bar.gd 零改动。
- 实拍：doc/战斗内UI替换_第十二批_晨雪玻璃横幅_{回合,胜利}_3v3_1920x1080.png、…_晨雪玻璃横幅与行动轴_3v3_1920x1080.png。
- 守卫：decoupling 134（切角+dim+翼饰对拍）、catalog 37（158/128）、turn_order_bar 23；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 13 批（任务面板 + 开场标题卡换皮）

- 新素材 panel.story_objective（imy43jr00f76079 #1，512×192，宽幅晨雪玻璃 + 右上切角 + 四角霜花）、panel.story_title_card（imy43iygj7ff7a4 #0，1024×256，月夜绯红玻璃 + 绯金细线）；清单 130 key / 160 文件；BattleStyle catalog_keys 42。
- StoryView：任务面板 → StyleBoxTexture 装饰底板（整图拉伸）+ 深蓝墨字；完成按钮 → ChamferStyleBox cut 8 淡玻璃三态；开场标题卡 → StyleBoxTexture 月夜绯红装饰底板（960×240，保留红色语义，title_card_border_color 走 token）。
- 实拍：doc/战斗内UI替换_第十三批_任务面板_vol1妖精村_1920x1080.png、…_开场标题卡_vol1妖精村_1920x1080.png。
- 守卫：decoupling 134、catalog 37（160/130）、story_view 23、objective_prompt 11；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 14 批（Galgame 台词框换新 + 字色/SKIP 配套）

- 新素材 dialogue.chat_frame（job imy43qixp4ebf99 #1，640×400，九宫格 68，晨雪玻璃 + 右上切角 + 四角霜花，四边中央干净）；旧 button.chat_frame 保留备用；清单 131 key / 161 文件。
- BattleStyle：CHAT_FRAME_KEY → dialogue.chat_frame；STORY_SPEAKER_COLOR 深古铜金、新增 STORY_TEXT_COLOR 深蓝墨并写入 font_color；STORY_SKIP_* + apply_story_skip_button 切角淡玻璃三态。
- StoryView：_build_skip 接入 apply_story_skip_button；底板布局与推进行为不变。
- 实拍：doc/战斗内UI替换_第十四批_晨雪玻璃台词框_vol1妖精村_1920x1080.png。
- 守卫：asset golden（路径/九宫格 68）、skin golden（speaker/text/skip）；decoupling 135、catalog 37（161/131）、story_view 23、story_skip_dialogue 8；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 16 批（结算页 / 存档槽位选择 / 暂停菜单换皮 + 布局修正）

- 新素材 panel.battle_result（job imy43wwnfa0734e #0，1024×576，晨雪玻璃 16:9 装饰底板 + 淡金霜线）；清单 132 key / 162 文件；BattleStyle catalog_keys 43。
- BattleResultLayer：result_panel_style 居中装饰底板（560×315，修 PRESET_CENTER 偏移）+ 深古铜金/深蓝墨字色 + 主次切角按钮。
- SaveSlotPicker：槽位/取消/存档名输入框切角淡玻璃；修标题与存档名行重叠（标题 560,36·800×48；名行 y98；网格 y160；信息 y540）。
- BattlePauseMenu：菜单项裸白字 → 晨雪玻璃切角五态（apply_pause_menu_item，字号 24 深蓝墨字）。
- 实拍：doc/战斗内UI替换_第十六批_{结算页,存档槽位选择,暂停菜单}_vol1妖精村_1920x1080.png。
- 守卫：skin golden 更新；decoupling 135、catalog 37（162/132）、battle_result 29、pause_menu_save 22、save_ui_restore 24、level_clear_rule 45；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 17 批（三量表晨雪底板）

- 新素材 panel.vitals_plate（job imy444wjg5cf006 #1，1024×320，晨雪玻璃横宽幅 + 右上切角 + 四角霜饰）；清单 133 key / 163 文件；BattleStyle catalog_keys 44。
- VitalsBars：_ready 预热持有底板贴图；_draw 在三条（HP/WILL/弹匣）与数值背后绘制底板（bar_width+18 × size.y+16，缺图省略）；调色板/shader 条本体/数值颜色与行为零改动。
- 实拍：doc/战斗内UI替换_第十七批_三量表晨雪底板_3v3_1920x1080.png。
- 守卫：skin golden vitals_bars 加 plate_texture；decoupling 135（底板对拍 + 源码守卫；44 key）、catalog 37（163/133）、vitals 13、hp_bar 43、shield_boss 22、ui_aspect 104；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 18 批（血条 shader 晨雪玻璃轻量化改版）

- shaders/hp_bar.gdshader：银色金属框/斜向高光/近黑损失区/灰护盾 → 霜白细框 + 深蓝灰外沿 + 深蓝墨损失区与空槽 + 冰银蓝护盾 + 霜绿/霜绯阵营色；填充/高光/内阴影/噪声收敛；uniform 与六段口径/行为零改动（无新素材，清单 133 key / 163 文件）。
- 测试守卫：test_ui_hp_bar 更新为 FRAME_FROST/FRAME_EDGE/LOST 深蓝墨（43 项），vitals 13、shield_boss 22、bandage 41、hero_portrait 59 全绿。
- 实拍：doc/战斗内UI替换_第十八批_晨雪玻璃血条_3v3_1920x1080.png。
- 全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.2s。

## 2026-12-27 第 20 批（长文本压力实拍）

- story_ui_shot.gd 新增 --objective/--speaker/--line 参数；实拍 doc/战斗内UI替换_第二十批_长文本任务与台词_vol1妖精村_1920x1080.png：任务目标 3 行自动增高（角饰与完成按钮无遮挡）、长台词一行排下；无需改代码。
- 第 13/14 批对应「多行文本未实拍」项在 1920×1080 下关闭（>4 行台词与超宽屏仍未实拍）。

## 2026-12-27 第 21 批（有数据存档槽位溢出修复 + 未通关结算/有数据槽位实拍）

- overlay_ui_shot 新增 result_fail / picker_filled（假存档源 3 条数据）；实拍未通关结算页（仅居中「重玩」）与有数据存档槽位页。
- 长存档名撑宽 GridContainer 列 → save_slot_picker 槽位按钮加 clip_text + OVERRUN_TRIM_ELLIPSIS（长名省略、两列等宽、网格 660 内）；实拍复测通过。
- 守卫：test_pause_menu_save 24（裁切省略 + Slots 宽 ≤660）；全量 248 套件 / 10,022 断言 / 0 失败 / WALL 46.8s。

## 2026-12-27 第 22 批（BOSS 顶栏血条实拍）

- 新增 tools/showcase/boss_bar_shot.gd：真实 battle_anisya_slam_ui.tscn + 探针带盾 Normal / BOSS；PROBE 日志 shield_text=9/9 3/3、boss_bars=[912]（顶栏仅 BOSS，棋盘头顶不重复）。
- 实拍 doc/战斗内UI替换_第二十二批_BOSS顶栏与护盾血条_测试场景_1920x1080.png：霜白细框 + 红色 HP 段 + 冰银蓝护盾段 + 红/银数字清晰；无代码/素材改动。

## 2026-12-27 边缘问题修复轮（头像自动裁切 + 敌人技能统一默认图标 + 问题(3) 开放方案）

- 头像：19 avatar_pic + 24 avatar_circle 按头部检测算法重裁（`game/tools/avatar_head_crop.py`；`data/ui/avatar_heads.json`；旧备份 `_vendor/avatar_before_head_crop/`），见 `doc/头像自动裁切_头部检测方案与记录.md`。
- 敌人技能：清单新增 `kit.icon.enemy_skill_default`（job `imy4gi6y0fd2720` #1，256×256）→ **173 key / 203 文件**；图鉴敌人 12 个技能统一默认图标，见 `doc/UI部分专题/敌人技能默认图标_说明.md`。
- 问题 (3) 开放方案见 `doc/UI色块过渡与场景融合_行业调研与解决方案.md` §7（下一轮实施）。
- 全量 251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s。

### 深色玻璃分批（2026-12-27 追加）

- 用户选定「按角色线换色 + 全面深色协调」：沃雅妮莎线=夜渊霜蓝、薇斯纳线=暗林苔绿、奥黛塔线=暮紫星轨。
- 已接入沃雅妮莎线：`button.hud_skill_strip`（1024×160 固定整图、8px 透明留边、深色花边 + BattleGlass 深色背景模糊）、`panel.story_objective`（252×140、8px 留边、固定高度 140、星白文字/深色按钮，长文本自动缩字号避让花边）。旧浅色试点素材备份 `_rollback/battle_ui_before_dark_glass_2026-12-27/`。
- 已储备：`button.hud_skill_strip.vesna/odette` 与 `panel.story_objective.vesna/odette`（工程 `assets/ui/button/lines/{vesna,odette}/` + `data/ui/glass_masks/lines/`；catalog 138 key/168 文件）；后续做到对应线自动切换，其他部件迁移时同步做三线素材。
- 布局修正：技能条固定 1024×160 不拉伸（居中、预留约 5 个额外技能图标位）、技能行 946×50、悔棋 50×50、掩体边界移屏幕右下角；所有花边素材导出强制 `--padding 8` 并断言最外 1px alpha=0。

- **第二轮修正（2026-12-27）**：`ui_glass_mask.py` 用 `binary_fill_holes` 补掉花边镂空带内封闭透明小孔（6 张素材补洞 59–99 处 / 395–4349px，边缘不再漏填）；玻璃内部改浅烟玻璃（`tint_strength 0.32 / glass_floor 0.18 / dimming 0.02`，约 64% 背景可见）；星白文字加深墨描影。相关 8 套件 258 项全绿；全量暂缓重跑。详见方案 §11 与 DECISIONS 一八七。

## 动态玻璃填充（2026-12-27 目标轮 4）

- 8 类局内大面板/对话框（角色技能面板、INFO 三卡、结算底板、三量表底板、波次条、Galgame 台词框）改为透明内区花边框 + BattleGlass 动态模糊（三线共 24 张花边框 + 12 张固定遮罩，清单 key/文件数仍 173/203）；catalog provenance 更新 `glass_dynamic: mask|analytic_rect`、`mask_path/mask_sha256/mask_meta`。
- 固定 4 类用遮罩；INFO 三卡/台词框用解析圆角遮罩（shader `rect_mode=1`，随控件尺寸刷新）；台词框保持全宽贴底九宫格布局。
- 不纳入：开场标题卡（横幅类）、回合/胜负横幅与翼饰、HUD 三开关、角色/剧情头像框、小图标/胶囊/按钮（按口径保持 baked/几何）。
- 备份 `_rollback/battle_ui_before_dynamic_glass_2026-12-27/`；守卫 `test_battle_glass` 23 / `test_ui_asset_catalog` 40；全量 251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s。
