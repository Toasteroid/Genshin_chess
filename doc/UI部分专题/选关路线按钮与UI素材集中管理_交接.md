# 选关路线按钮整图与 UI 素材集中管理 · 交接（2026-12-25）

> **2026-12-27 收尾：UI 部分已完成。** 路线按钮 active/focus 未单独生成但已随各页现状定稿；全部局外页面、局内战斗 UI、7 元素图标均已落地，清单 **177 key / 207 文件**，当前交接入口见 `doc/战斗内UI改造_现状调查与交接.md` §0.0；本文保留为路线按钮与集中素材管理历史记录。

> **给新对话的第一句话**：先读 `AGENTS.md`（尤其 **§0.3 素材生图管线不可擅改**），再读这份交接；不要重新凭印象设计按钮，不要手拼，不要擅自换生成管线。
>
> **当前一句话状态（2026-12-26 更新）**：选关页三条路线按钮已替换为 `game_material` 图片管线生成并通过人工审核的 **normal / hover 整图**（active 尚未生成）；UI 素材集中清单与共享 UI 迁移的代码已落地；**继续游戏（存档）页、设置页、图鉴页与开幕首页（Godot 启动图 → Lunar-Flare Studios Splash → 十四行诗滚动）已完成改版**（分别见 `doc/继续游戏UI改造_功能拆解与素材清单.md`、`doc/设置页UI改造_功能拆解与素材清单.md`、`doc/图鉴UI改造_功能拆解与素材清单.md`、`doc/开幕欢迎页_Splash技术规范与素材清单.md`）。全量门禁与最新计数见 §6（**246 套件 / 9,801 断言 / WALL 128.3s**，`check_volumes` **PASS 266s**，开幕轮最新记录）；当前未替换的局外页面只剩**选人页**（按最新指令后置）；反向 normal 候选留在原 job 中未入库。旧欢迎页（welcome.tscn 等）已从启动流退役，但 `ice_skip_ornate` 按钮素材仍保留在素材库。
>
> **下一步（用户最新指令，2026-12-26）：开始改造战斗内 UI。** 战斗内现状调查、七类划分、深浅耦合和可直接替换素材边界已写入 **`doc/战斗内UI改造_现状调查与交接.md`**；下一对话先读该文档 §0/§4/§6。旧口径“战斗 HUD 明确不在本轮范围/不要迁移”已失效。
> 
> **下一步（2026-12-27 更新）**：素材解耦第 1–5 步已完成，视觉规范已冻结 **v1.0**（§4 Token 数值通过 + §9 七点确认）→ 正在按规范用 `game_material` 生成/同名覆盖首批（**先 11 个通用技能图标一组** → 看效果再继续；自动审核 + 用户最终验收、每项 2 候选/失败最多 1 次重试）→ 再继续其余直接素材并抽 HUD 固定层皮肤层；战斗内 4:3/5:4/超宽守卫已于 2026-12-27 补齐（`test_ui_aspect` 104 项）。详见下方 2026-12-27 更新与 `doc/战斗内UI改造_现状调查与交接.md` §0.5。

> **2026-12-27 更新（战斗内 UI 解耦第 1 步 + 视觉规范草案）**：新增 `game/scripts/ui/battle/battle_style.gd`（战斗 UI 素材唯一取图入口，31 个清单 key）+ `UiStyle.ui_asset_path`；27 个既有战斗 key 去掉 `registered_only`、新增 4 个敌人意图图标 key，清单 **114 key / 144 文件**；9 个战斗 UI 文件的 21 处直接路径与 `core/ai/enemy_intent.gd` 的贴图职责全部收口（`core/` 不再有 `res://assets/ui/`）；新增 `test_battle_ui_decoupling` **62 项** + 语义→路径金标 `tests/fixtures/battle_ui_asset_golden.json`（35 项）。相关 12 套件全绿；全量 **248 套件 / 9,863 断言 / 0 失败 / WALL 129.5s**、`check_volumes -Scope shared` **284s PASS**（catalog 属全局数据，四卷指纹重签）。**2026-12-27 第 2 步**：`battle_style.gd` 扩为 HUD 固定层样式唯一入口，`battle_hud.gd` 的 7 处 `StyleBoxFlat`/内联颜色/字号覆盖改走工厂 + 样式金标 `tests/fixtures/battle_ui_skin_golden.json` 与真实场景对拍（`test_battle_ui_decoupling` 71 项、`test_hud_layout` 22 项）。**2026-12-27 第 3 步**：`character_skill_panel.gd` 与 `info_panel.gd` 的样式全部提取到 `BattleStyle`（删除停用自绘时代 16 个死样式常量，公式 BBCode 输出逐字一致）；样式金标增加 `character_panel`/`info_panel`；`test_battle_ui_decoupling` **93 项**、`test_character_skill_panel` **18 项**、`test_ui_battle_info_panel` **33 项**。**2026-12-27 第 4 步**：自绘型组件 `turn_order_bar.gd` / `turn_banner.gd` / `wave_bar.gd` / `skill_slot.gd` / `vitals_bars.gd` 的颜色与画框提取到 `BattleStyle`（删除 VitalsBars 两个死颜色常量；`test_ui_battle_turn_order_bar` 改引用 BattleStyle token）；样式金标增加 5 段；`test_battle_ui_decoupling` **111 项**。**2026-12-27 第 5 步**：`story_view.gd`（目标提示面板/完成三态按钮/开场标题卡/说话人正文）与 `save_slot_picker.gd`（遮罩/标题/提示）的样式提取到 `BattleStyle`（删除 `_soft_button_box` 与 `OBJECTIVE_FONT_SIZE`；高度测量改读 `STORY_OBJECTIVE_FONT_SIZE`）；样式金标增加 `story_view`/`save_slot_picker`；`test_battle_ui_decoupling` **121 项**、`test_story_view` **23 项**、`test_pause_menu_save` **19 项**。**2026-12-27 测试并发**：`run_all_tests.ps1` 默认按 CPU 自动（本机 24 路）+ 慢套件优先 + 看门狗预算上调；WALL **125.1s → 79.4s**；门禁 **276s → 230s**。四卷指纹不变（各轮均无 data/assets 变更）。**2026-12-27 守卫补齐**：ARCH_GUARD +2（systems 不引用 ui、core/systems 不持有 assets/ui；CodexCatalog 头像校验迁 UI）；`test_ui_aspect` 74→**104 项**（party_select/saves + 战斗内 HUD 4 档宽高比）。`check_volumes -Scope shared` **208s PASS**；当前全量 **248 套件 / 9,969 断言 / 0 失败 / WALL 77.8s**。**2026-12-27 首批素材**：规范冻结 v1.0 后，11 个通用技能图标（move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn）经 `game_material` image 管线生成（每项 2 候选、自动审核 + 用户最终验收推荐候选）并同名覆盖入库（1024→36 预乘 Lanczos；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 11 key provenance）；`test_ui_asset_catalog` **31 项**；四卷指纹重签；实拍 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **221s PASS**；当前全量 **248 套件 / 9,970 断言 / 0 失败 / WALL 78.5s**。**2026-12-27 皮肤层第 6 步收尾**：暂停/结算/悔棋样式进 `BattleStyle`；皮肤层边界定稿（剩余原始色为语义/战术/几何/C 类）；`test_battle_ui_decoupling` **131 项**；`check_volumes -Scope shared` **212s PASS**；当前全量 **248 套件 / 9,986 断言 / 0 失败 / WALL 74.4s**。**2026-12-27 第二批素材**：10 个透明方图图标（意图 ×4 统一 128×128；状态 ×4 + 敌方准星 + 悔棋 36×36）走 `game_material` image 管线同名覆盖入库；`test_ui_asset_catalog` **32 项**、`test_enemy_intent_icon` **52 项**；四卷指纹重签；实拍 `doc/战斗内UI替换_第二批图标_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **217s PASS**；当前全量 **248 套件 / 9,991 断言 / 0 失败 / WALL 78.5s**。**2026-12-27 第三批（大件·头像框）**：职业头像框 ×3 + 剧情头像框（透明圆窗）经 `game_material` image 管线同名覆盖（用户离开授权自由行动 → `auto_under_user_free_hand`，回归后可复核）；`test_ui_asset_catalog` **33 项**；chat_frame 候选比例不符未入库；四卷指纹重签；实拍 `doc/战斗内UI替换_第三批头像框_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **231s PASS**；当前全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 81.1s**。**2026-12-27 第四批（大件·HUD 浅玻璃）**：展开按钮 ×2/掩体按钮/底部技能条底/角色技能面板按 §4 token 浅底化；金标更新 4 段；实拍 `doc/战斗内UI替换_第四批_HUD浅玻璃_3v3_我方回合_1920x1080.png`；无 data/assets 变更（四卷指纹不变）；`check_volumes -Scope shared` **210s PASS**；当前全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 71.5s**。**2026-12-27 第五批（大件·HUD 浅玻璃：INFO+Toast）**：INFO 卡片/药丸/文字/hediff 行与 Toast 浅底化 + `INFO_TEXT_MAIN/INFO_TEXT_DIM` + `BattleStyleClass.info_pill`；金标更新 `toast`/`info_panel`；`test_battle_ui_decoupling` **132 项**；实拍 `doc/战斗内UI替换_第五批_INFO与Toast浅玻璃_3v3_我方回合_1920x1080.png`；无 data/assets 变更；`check_volumes -Scope shared` **228s PASS**；当前全量 **248 套件 / 9,993 断言 / 0 失败 / WALL 79.9s**。用户新指示：浅玻璃面板偏素 → 用插件逐件生成「周边缠绕装饰的细边」面板（用户亲自把关）。**第七批·INFO 三张卡片（用户逐张选定）**：job `imy40j5micbf0d1` 候选 1 / `imy40j5mx096a01` 候选 0 / `imy40j5nde98b66` 候选 1 → `button.panel_info_battle/unit/preview`（512×128/256×256/512×256；nine_slice 0/35/0）；`info_card_style(kind)` 改 `StyleBoxTexture`；清单 **118 key/148 文件**；`test_ui_asset_catalog` **35 项**；实拍 `doc/战斗内UI替换_第七批_INFO装饰卡片_3v3_我方回合_1920x1080.png`；重签指纹；`check_volumes -Scope shared` **60s PASS**；当前全量 **248 套件 / 10,019 断言 / 0 失败 / WALL 43.0s**。**第六批·角色技能面板底板**：job `imy402q8q7323a8` 候选 1 经用户选定 → 新素材 `button.panel_character_skill`（512×512、九宫格 70；清单 115 key/145 文件）；`character_panel_style()` 改 `StyleBoxTexture`；宿主 500×520；`test_ui_asset_catalog` **34 项**；实拍 `doc/战斗内UI替换_第六批_角色技能面板装饰底_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **226s PASS**；当前全量 **248 套件 / 9,995 断言 / 0 失败 / WALL 80.1s**。用户 2026-12-27 口径：战斗内**延续晨雪玻璃但不斜切（横平竖直）**、边框纤细唯美可加边缘装饰、**先出规范草案**；首批 **HUD 固定层 + 低风险直接素材**；**自动审核 + 用户最终验收**；每项 **2 候选、失败最多重试 1 次**；旧素材**同名覆盖旧文件**；等效性验收 = 现有对拍 + 战斗 UI 资产解析金标（保留 1920×1080 画面基线）。规范草案见 **`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md`**（v0.1 待用户审批）；**未获通过前不批量生图**。详见 `doc/战斗内UI改造_现状调查与交接.md` §0.5 与 DECISIONS 一四六。
>
> 注：本文件下方部分段落是上一轮（路线按钮轮）的截点记录；存档页状态、素材计数与测试计数以本顶部说明和 `doc/继续游戏UI改造_功能拆解与素材清单.md` 为准。

## 1. 用户目标、硬约束与纠正

- 路线按钮要求：**圆角斜切平行四边形半透明玻璃 + 右上角大六角雪花向外延出 + 四周优美曲线缠绕**；按钮间距拉大；路线差异通过**字体颜色**体现（选中态颜色更浓、字号仍 16）；文字由游戏文字层叠加，**不烘进 AI 图**。
- **用户纠正（不能再犯）**：按钮必须**写提示词直接生成整张按钮**，不能把玻璃/雪花/曲线拆件用 Pillow 手拼；不得弃用已跑通的 `game_material` 图片管线，更不能先斩后奏。事故与规则已固化在：
  - `AGENTS.md §0.3`（三条最高优先级之一，含 6 条硬规则）
  - `doc/20261130_2251/REGRESSIONS.md` 十六
  - `doc/20261130_2251/DECISIONS.md` 一三七
  - `doc/20261130_2251/CHANGELOG.md` 2026-12-25（纪律事故）
- 用户针对 normal 两候选说：“这两张图片是相反的。选 1，2 可以先留着，需要反方向按钮的时候再直接启用。”
- 用户针对 hover 两候选说：“选第一张。其实这两张都无所谓了，我没看出区别。把按钮替换就行，然后……记录目前的素材UI替换到了哪一步……我准备另开新对话了。”

## 2. 已完成的按钮替换（当前实际代码状态）

### 2.1 已通过的生图结果（人工审核模式）

| 状态 | job id | 通过候选 | 备注 |
|---|---|---|---|
| normal | `imy30hlot8854c0` | `out/img-00.png`（index 0，已 `approved=true`） | 2 张候选，2048×512 透明 RGBA；反向候选见下 |
| normal 反向备用 | `imy30hlot8854c0` | `out/img-01.png`（index 1，**未通过、未删除、未入库**） | 用户要求保留；以后需要反方向按钮再启用 |
| hover | `imy30kccaffd851` | `out/img-00.png`（index 0，已 `approved=true`） | 以通过 normal 的 img-00 为唯一参考；2 张候选几乎无差别 |
| active | 尚未生成 | — | 下一步任务 |
| focus | 尚未生成 | — | 目前页面用通用矩形焦点环 `geo.focus_ring` 过渡 |

- 图片 job 目录：`C:\Users\DELL\.dsh\game-material-master\image-jobs\<jobId>\`；完整提示词可用 `game_material` 的 `getImageJob({jobId})` 取回。
- 已入库的文件（`res://`）：
  - `game/assets/ui/geo/route_button_normal.png`（= normal job `img-00`，sha256 `36e54ac2c9009498c8536c244bab6cc930adc88a86128f62214d2cc7a638ea00`）
  - `game/assets/ui/geo/route_button_hover.png`（= hover job `img-00`，sha256 `bf610331cf8f3f6449545105ab726b929c96ffb52cc9fa0c01c4e672db54289c`）
  - 上述 sha256 登记在 `game/data/ui/ui_asset_catalog.json` 的 `geo.route_button.provenance` 中，`test_ui_asset_catalog.gd` 会逐字节校验；入库图被手改/手拼会失败。
- 已删除的手拼产物（用户否决，不得复活）：`route_button_active.png`、`route_button_focus.png`、`route_button_vines.png`、`snowflake_hex.png` 及各自 `.import`；更早的 `route_tab_*` 素材也已不在。
- 选关页实现：
  - `game/scripts/ui/level_select_page.gd` 的 `_make_route_tabs()` 用 `UiStyleClass.ROUTE_BUTTON_SIZE`（304×76）排列 3 个 `LevelSelectRouteTab`，`ROUTE_BUTTON_GAP=20`；
  - `_apply_route_button_style()`：未选中用 `normal` 整图；hover/pressed 用 `hover` 整图；**选中态暂用 `hover` 整图**（active 尚未生成）；焦点暂用 `UiStyleClass.geo_focus_style()`；
  - 字号 16；三条路线字色 = 路线色 `.darkened(0.60)`（选中）/ `active_ink.lerp(white, 0.08)`（未选中）；底图不按路线 tint；
  - 独立雪花/曲线子节点已全部移除，整张 4:1 图按 304×76 固定显示；
  - `game/scripts/ui/level_select_route_tab.gd` 已简化成普通 `Button` 子类（不再有 `_has_point` 斜切命中、`shear`/`tab_height` 字段）；透明留白与装饰也属于按钮命中矩形。
  - 4:1 原图上下/左右透明留白占比较高，整图缩到 304×76 后玻璃本体约 213×45；截图看文字居中、可读，未压斜分隔线。若新对话要加大按钮/字号，先确认与斜分隔线的净空（按钮右边缘 x=0..304，斜线在第三按钮底部约 x≈318）。
- 已实拍验证 1920×1080 与 1024×768：均无越界、无压字（临时截图属验证件，已按用户要求清理，不入库；临时探针也已删除；需要复拍时另建探针）。

### 2.2 素材清单/取图入口的当前状态

- `game/data/ui/ui_asset_catalog.json`：**110 个 key / 140 个登记文件**（2026-12-26 开幕 Splash/诗篇轮后；新增/减少素材必须同步计数与测试）。
  - 覆盖 `assets/ui/kit`（56 PNG）、`assets/ui/geo`（19 PNG）、`assets/ui/button`（52 PNG）、`assets/ui/splash`（3 PNG：U64 Logo、U65 背景、Godot 官方默认启动图）全部 PNG + `assets/ui` 根目录 `index_bg.png`、`home_bg.jpg`、`snow_overlay.png`（`welcome_bg.jpg` 已随旧欢迎页退役）。
  - `geo.route_button` 当前只登记 states `normal`/`hover`，`nine_slice=null`，带 `ai_generated`/`reusable`/`route`/`settings` 标签与 `provenance`；`pending_states=["active","focus"]`；`reserved` 记录 normal 反向候选；设置页复用 normal/hover 整图。
- `game/scripts/ui/ui_asset_catalog.gd`：清单加载器（`reload/keys/describe/states/path/texture/nine_slice/tags/validate/load_errors`）；缺 key/缺文件/JSON 坏都会 `push_error` 返回空，不静默。
- `game/scripts/ui/ui_style.gd`：页面唯一取图入口（`ui_texture/ui_slice`）；旧的 `kit_texture/geo_texture` 已移除；kit/geo 样式 helper 全部改为 key 取图；路线按钮为 `geo_route_button_style("normal"|"hover")`（整图非九宫格）。
- 已迁移到 key 的共享/局外部分（代码已改，详见下方验证）：
  - `home_page.gd`：`home.json` 的 `background_key="ui.background.index"`，`typography.json` 的 `menu.bar_asset_key="button.ice_home_menu_ornate"`，开发模式勾选框图标 `button.ice_check_on/off`；
  - `home.tscn` 移除了 `ice_check_on/off.png` 的 ext_resource 与 `theme_override_icons`，由 `_setup_dev_mode()` 运行时按 key 设置；
  - `welcome_page.gd`：`welcome.json` 的 `background.texture_key="ui.background.welcome"`，SKIP 按钮 `button.ice_skip_ornate` 运行时建 4 个 StyleBoxTexture；`welcome.tscn` 移除 `ice_skip_ornate.png` ext_resource 与 3 个 skip StyleBoxTexture；
  - `screen_frost_frame.gd`：`button.ice_frost_corner` / `button.ice_frost_garland` 在 `_ready()` 按 key 取图；`home_frame.gd` 的 `button.ice_star_flower_emblem` 同理（注意：子类**不要**再声明同名 `const UiStyleClass`，父类已有会 Parse Error，已踩过并修）；
  - `level_select_page.gd`：背景 `kit.background.level_select`、返回图标 `kit.icon.back`、状态图标 `kit.icon.warning/check/lock`、路线按钮 `geo.route_button`、焦点环 `geo.focus_ring`、斜面板/书页等均走清单；
  - 已扫描：`game/scripts/ui`、`game/scenes/ui`、`game/data/ui`（除 battle 目录与 catalog 自身）没有直接 `res://assets/ui/{kit,geo,button}/` 文件路径。
  - **战斗 HUD 仅登记不改引用**：`button/ice_*` 之外的战斗 button 素材在清单中，`test_ui_asset_catalog.gd` 断言 `button.HPBar` 带 `registered_only`；战斗脚本仍直接引用，不在本轮迁移范围。
- `data/ui/…json` 与 `.tscn` 的旧路径兼容字段已改（`background`/`texture`/`bar_texture` 不再被代码读取）；本轮没有保留双写字段。

## 3. 素材 UI 替换全景（历史 + 当前）

> 详细资产清单与设计见 `doc/局外UI定制资产目标清单.md`、`doc/UI资产盘点与冰雪主题替换清单.md`、`doc/Galgame式UI排布研究与选关页重排方向.md`。本轮新增的集中清单/路线按钮变更以本文件与 `doc/Galgame式UI排布研究与选关页重排方向.md` 的 §9.4 为准。

| 页面/区域 | 当前状态（2026-12-25 截点） | 说明 / 未做 |
|---|---|---|
| 欢迎页 | **已定制**（P0 已完成）；本轮迁移到 key 取图 | SKIP 装饰按钮（`ice_skip_ornate`）、开场背景（`welcome_bg.jpg`，本轮登记为 `ui.background.welcome`）、字体/标题/字幕沿用既有；背景图文件本身没改 |
| 主页 | **已定制**（P0 + 字体 + 四周结霜画框）；本轮迁移到 key 取图 | 6 个菜单底图（`ice_home_menu_ornate`）、开发者模式复选框（`ice_check_on/off`）、结霜角饰/霜花带/纹章（`ice_frost_corner/garland`、`ice_star_flower_emblem`）、背景 `index_bg`；本轮去掉场景内贴图 ext_resource |
| 选关页 | **多轮定制完成**；本轮路线按钮换成 AI 整图 normal/hover | 已做：晨雪玻璃套件/斜向平行四边形面板/斜轨滚动/超滚/斜向滚动条/贴边结霜/斜分隔线/路线切换/空路线；本轮：**normal、hover 已替换；active、focus 待生成**；旧 `route_tab_*` 已全部退出；页内其他 UI 继续走 kit/geo |
| 选人页 | **未替换**（仍是原简易绘制；按最新指令后置） | 仍用 `StyleBoxFlat` 卡片/按钮/面板与其他旧控件；目标 54 张核心包中的选人专属资产未接线；仍是后续 B 晨雪玻璃页面 |
| 图鉴页 | **已完成**（2026-12-26；动态档案 + 正面矩形结构） | U03 背景 + U61b 舞台框 + U62 卷宗框 + U63 技能条 + U56–U58 头像索引三态 + 共享结霜；数据只来自单位 JSON 的 `codex` 块；旧斜框/旧 UI 停用；详见 `doc/图鉴UI改造_功能拆解与素材清单.md` |
| 存档页 | **已完成**（2026-12-25；三栏斜向档案簿） | U04 背景 + U51–U54 槽位 + U30/U31 输入 + U38–U41 滚动条；50 槽全量 5×10、左书脊「03 / 50」、检索/排序/行内改名/删除、四边结霜；详见 `doc/继续游戏UI改造_功能拆解与素材清单.md` |
| 设置页 | **已完成**（2026-12-25；左书脊 + 4×2 斜向瀑布按钮） | 复用 `geo.route_button` normal/hover；U05 `kit.background.settings`；书页/共享结霜；7 档 + 返回主页；`DisplaySettings` 链路、提示/返回语义不变；详见 `doc/设置页UI改造_功能拆解与素材清单.md` |
| 战斗 HUD / 战斗 UI | **下一步优先（用户 2026-12-26 最新指令）；此前“不在范围”作废** | 现状：`battle.tscn` 只留空壳，`BattleHud`/各组件代码建 UI；战斗 UI 不通过 catalog 取图，45 个 `combat_ui` key 仍为 `registered_only`。调查结论、七类、深浅耦合、可直接替换素材清单见 `doc/战斗内UI改造_现状调查与交接.md`；不要在风格/审核模式未确认前批量生图 |
| UI 素材集中管理 | **已迁移；存档、设置、图鉴、开幕 Splash/诗篇轮已完成，剩余选人页接线** | 清单 + `UiAssetCatalog` + `UiStyle` 新入口已建立；home/选关/存档/设置/图鉴/开幕页/共享结霜已迁移（旧 welcome 页退役）；当前清单 110 key / 140 文件。剩下：选人页，以及路线按钮 active/focus |

**未替换素材的页面**：**选人页**（按最新指令后置，不抢占战斗 UI）。存档页与设置页已于 2026-12-25 完成，图鉴页与开幕 Splash/诗篇已于 2026-12-26 完成。选关页内部尚未替换的只有 **路线按钮 active/focus 两个 AI 状态**（以及可选的焦点样式优化），同样后置。**战斗内 UI 已由用户最新指令列为下一步**，其现状、耦合与替换边界见 `doc/战斗内UI改造_现状调查与交接.md`。

## 4. 生图方法（新对话必须沿用）

- **工具**：只走 `game_material`（游戏素材大师）的 **image** 模块；先 `game_material({action:"guide", topic:"image"})`、`guide({topic:"workflow"})`，不确定方法时读 `guide({topic:"methods"})`，不要凭记忆猜方法。
- **步骤**：
  1. `createImageJob({name})` → 拿 `jobId`；
  2. `reviewMode({module:"image", id:jobId, reviewMode:"manual"})`（用户本次选择的模式；**每一步人工审核**）；
  3. 上传参考：`game_material({action:"upload", module:"image", id:jobId, kind:"ref", path:"<绝对路径>", name:"..."})`；
  4. `saveImageJob({jobId, prompt, settings, keying})`；
  5. `runImageJob({jobId})` → **马上** `wait({id:jobId, timeoutSeconds:...})`；
  6. `getImageJob`/`review` 取候选，贴候选图 + `openUrl` 给用户；**停下等用户明确说通过/选哪张**；
  7. `saveImageJob({jobId, approved:true, index:N})` 记录通过；只把通过的候选复制进项目；**不要把未通过候选或手拼图入库**；
  8. 在 `ui_asset_catalog.json` 登记 `job_id/index/sha256`；跑 `test_ui_asset_catalog.gd`；更新页面映射和文档。
- **本轮使用的设置**（`saveImageJob.settings`）：`sizeMode:"custom", size:"2048x512", count:2, watermark:false`；`keying` 始终 `enabled:false`（Seedream 直接产出透明 PNG，不要绿幕抠像）。
- **本轮提示词核心**（全文见 job）：
  - 一张完整按钮整图（不是零件拼贴）、透明背景、4:1；
  - 圆角平行四边形、晨雪玻璃半透明冰白/浅冰蓝、霜白 + 深蓝灰双线细描边、薄而清透、2D Galgame UI/清透水彩细线；
  - 右上角**一朵大六角雪花**（六重对称、压住角并向右上伸出）；四周**优美流动的霜枝/藤蔓曲线**沿边缠绕；中心干净留白供引擎叠字；**禁止文字/水印/多朵雪花/多按钮/3D/厚倒角/金属/重阴影/彩色玻璃**。
  - normal 参考图：`game/assets/ui/kit/ui_button_primary_normal.png`（图一：玻璃材质）、`game/assets/ui/button/ice_frost_corner.png`（图二：细线卷曲）、`game/assets/ui/button/ice_star_flower_emblem.png`（图三：六角星芒线型）。
  - hover 参考图：已通过的 normal `img-00`；提示词要求保持轮廓、雪花、曲线布局完全一致，只做玻璃更亮/更清透、描边稍清晰；本轮实际两张 hover 与 normal 视觉差异很小（用户说没看出区别）。
  - 已知：normal 两张是**相反方向**；用户选了 normal 候选 1（顶边右移方向，和现有页面斜切一致），候选 2 反向备用。
- **下一步 active 的生成约束**：
  - 新建 job（不要复用 finished job 直接重跑），参考图用已通过的 normal（可再加 hover 以体现态差），设置同上、人工审核；
  - 提示词要明确 **active/选中态** 且与 normal 有**明显但克制**的视觉差异（例如更亮的冰白高光、更清晰的霜白描边、轻微内发光；用户已表示 normal/hover 差别不明显，active 应避免同样问题）；保持 4:1、透明、无文字；
  - 生成后先贴候选和 `openUrl` 等用户通过，再复制到 `geo/route_button_active.png`、更新 `ui_asset_catalog.json`（`geo.route_button.states.active` + provenance + sha256 + 把 `pending_states` 去掉 active）、更新测试计数与页面样式；
  - 可选 focus：建议用精确几何焦点环（当前 `geo.focus_ring` 过渡），若要 AI focus 整图则另开 job/审核；不要和 active 混在一起手拼。
- **反方向按钮**：只有当用户明确要“反方向按钮”时，才启用 `imy30hlot8854c0` 的 `img-01`；需要 hover/active 反向态也要分别走生图管线+人工审核；不要改现有 normal 图的方向。

## 5. 代码/数据改动清单（交接用）

- 新增：`game/data/ui/ui_asset_catalog.json`、`game/scripts/ui/ui_asset_catalog.gd`、`game/tests/test_ui_asset_catalog.gd`。
- 修改（本轮相关）：
  - `game/scripts/ui/ui_style.gd`（清单入口/样式 helper）
  - `game/scripts/ui/level_select_page.gd`、`game/scripts/ui/level_select_route_tab.gd`
  - `game/scripts/ui/home_page.gd`、`game/scripts/ui/welcome_page.gd`
  - `game/scripts/ui/home_frame.gd`、`game/scripts/ui/screen_frost_frame.gd`
  - `game/data/ui/home.json`、`welcome.json`、`typography.json`
  - `game/scenes/ui/home.tscn`、`welcome.tscn`
  - `game/tests/test_level_select_diagonal_scroll.gd`、`test_ui_aspect.gd`
  - `game/assets/ui/geo/route_button_normal.png`、`route_button_hover.png`
  - `AGENTS.md`、`REGRESSIONS.md`、`DECISIONS.md`（一三七事故、一三八本轮落地）、`CHANGELOG.md`、本文件；以及已补 §9.4 的 `doc/Galgame式UI排布研究与选关页重排方向.md`、已补 §5.14 的 `doc/局外UI定制资产目标清单.md`
- 删除/替换（本轮相关）：手拼 `geo/route_button_{active,focus,vines}`、`geo/snowflake_hex.png`、旧 `geo/route_tab_*`；旧的 scenery/battle 资源未动。
- **工作树里有大量与本任务无关的用户已有改动**（背景图、字体、战斗脚本、存档 fixture 等）；不要用 `git add -A`/大规模还原，只碰本任务相关文件。
- `AGENTS.md §0.1`、`README.md`、`BUILD.md` 的套件/断言/脚本数字已同步为最新值（**246 套件 / 9,801 断言**；279 个 scripts gd，ui 113；**246 个测试脚本**；163 个 data JSON）；新对话有新增测试/素材时继续同步。

## 6. 测试与验证

- 本轮重点命令（在 `D:\Genshin_chess` 下）：
  - `game\tests\test_ui_asset_catalog.gd`：当前 **30 项**；覆盖清单加载/validate、**110 key/140 文件**、no-duplicate、route button normal/hover、provenance、反向保留候选、sha256、移除手拼 key、kit/geo key、边距、battle registered_only，以及存档页 5 个新 key / 11 张新图、设置页 U05、图鉴页 5 个新 key / 7 张新图与 Splash 3 个新 key / 3 张新图的来源、尺寸、状态、九宫格与 sha256。
  - `game\tests\test_level_select_diagonal_scroll.gd`：当前 **32 项**；斜向滚动/回弹/分隔线/路线切换 + 新增 AI 整图按钮（默认选中用 hover、尺寸 304×76、2048×512、无独立雪花/曲线节点、间距 ≥15、字色、真实点击）。
  - 已跑过并通过：`test_level_select_page` 13、`test_ui_aspect` 61、`test_home_dev_mode` 15、`test_home_continue` 8、`test_vol3_difficulty_ui` 69、`test_level_select_diagonal_scroll` 32、`test_ui_asset_catalog` 24（设置页轮更新）、`test_settings_page` 18（真实点击档位与返回主页）；存档页轮另：`test_saves_page` 22、`test_saves_manage` 33、`test_save_service` 22、`test_pause_menu_save` 17、`test_save_ui_restore` 24、`test_save_continue` 4。
  - **全量门禁** `game\tools\check_volumes.ps1 -Scope shared`：路线按钮轮记录为 PASS（224s）；存档页轮 PASS（255s）；设置页轮 PASS（230s）；图鉴轮 PASS（254s）；**开幕 Splash/诗篇轮最新记录 PASS（266s）**：章节隔离审计 0、内容指纹 4/4、digest 42/42、战斗核心对拍 71/71、存档 20 局对拍 20/20、大地图 parity 11/11；全量 **246 套件 / 9,801 断言 / 0 失败 / WALL 128.3s**；ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0。开幕轮四卷指纹已重签、digest/flow 保持不变；详见 `doc/开幕欢迎页_Splash技术规范与素材清单.md`。
    - 新增 `data/ui/ui_asset_catalog.json` 会改变全局 shared data 指纹，本轮已按标准流程用 `volume_fingerprint.gd -- save res://tests/fixtures/volume_fingerprints.json` 重签基线（`volume_fingerprints.json` 4 个哈希更新）；新对话再改 data/ui 或共享资产后需同样重签并复跑门禁。
  - 文档完整性 `node game/tools/tests/test_doc_integrity.mjs`：**36/36**（2026-12-26 战斗内 UI 调查文档加入 README 后重跑；若再改文档标题/计数，重跑）。
- 实拍临时截图与临时探针 `game/tests/_capture_route_buttons_tmp.gd` 已全部清理；交接时 `%TEMP%` 已清掉截图/预览目录、测试运行日志、旧 `genshin_suite_*` 运行目录等共 559 项（约 296.5 MB）；保留 `image-jobs`、`gmm_galgame_ui_refs` 和生成脚本/job 元数据、`API-KEY.txt`、`_rollback/` 等有用资产。战斗核心 10 局对拍（`flow_snapshot.gd -- compare`）71/71 通过。
- 本轮的 `home_frame.gd` 曾因在子类重复声明 `const UiStyleClass` 导致 `Parse Error: member already exists in parent class`；`test_ui_aspect` 等当时仍打印“失败 0”但实际场景加载失败——已删除重复 const；新对话要养成检查 **stderr/Parse Error**，不能只看退出码或“0 失败”。

## 7. 下一步（按顺序）

1. **战斗内 UI 改造（最新用户指令，当前第一优先）**：先读 `doc/战斗内UI改造_现状调查与交接.md`。本轮调查完成，尚未改战斗内代码、尚未生成战斗 UI 新图。开工前先确认用户三件事：战斗内风格方向、首批范围（建议先 HUD 固定层 + 低风险图标/框体）、生图审核模式与预算。不要未经确认调用 `game_material` 批量生成。
2. **战斗 UI 第一批建议**：按调查文档 §4.3 的尺寸/契约，先接入 11 个通用技能图标、4 档血条、3 个职业头像框、聊天框/剧情头像框、4 个敌人意图图标、准星/状态图标；同时把战斗 UI 从“直接路径”迁到唯一的战斗皮肤入口并补 catalog/provenance 与测试。新插画继续走 `game_material` 整图管线；不得手拼/裁切旧图当新素材；旧图与候选先保留。
3. **战斗 UI 第二批建议**：抽 `BattleHud`/`SkillSlot`/`InfoPanel`/`TurnOrderBar` 等硬编码 `StyleBoxFlat`/`_draw()` 到战斗皮肤层；保留输入、目标、预判、行动轴、剧情/存档等行为契约；按调查文档 §5 跑守卫并补战斗内 4:3/5:4/超宽守卫。
4. **后置项（不抢占战斗 UI）**：选人页（原 B 晨雪玻璃换皮）、路线按钮 `active`/`focus`、反向 normal 候选。待战斗内 UI 收口后再按用户指示回到局外；选人页继续走 `doc/局外UI定制资产目标清单.md` 与 `game_material`。
5. **每次收口**：相关单套件 → 全量 `run_all_tests.ps1` → `check_volumes.ps1 -Scope shared`（改共享数据/素材时重签指纹）→ `test_doc_integrity.mjs` → 更新 `AGENTS.md §0.1`、`README.md`、`BUILD.md`、`DECISIONS/CHANGELOG` 与主交接；一组一张提交，提交正文按模板写影响层/影响卷/共享层/基线/未验证项。
6. **历史遗留清理（非当前优先）**：`home.json`/`welcome.json`/`typography.json` 旧路径字段已在既往轮处理；若用户要“反方向按钮”再启用 normal 反向候选并补 hover/active；否则不要动它。

## 8. 禁止/易踩点（给新对话）

- **禁止**任何手拼整图、拆件组装按钮、用 Pillow 替代生图管线；**禁止**在未获得用户明确通过前 approve/跳步/换候选/删除素材；**禁止**用“更可控/更快/更便宜”作为换管线理由（AGENTS §0.3）。
- 生图提交后先 `wait`，不要在等待时重复提交（真实计费）。
- 路线按钮整图是 4:1（2048×512），页面显示 304×76；**不要**把它当九宫格拉伸，也不要恢复独立雪花/曲线子节点。
- `UiAssetCatalog` 的 `validate()` 会检查 `nine_slice` 字段存在性；没有九宫格必须写 `null`。
- `store` 测试 `test_ui_asset_catalog` 有精确计数 **110/140**；新增 active 或任何素材时同步改清单、测试计数、文档。
- 当前 `AGENTS.md §0.3` 是硬规则；`goal-9646bbc4-adfa-477e-878c-e19c7e37b3b4` 在交接前已**暂停**，新对话按用户新指令重新推进（人工审核点：hover 已通过，下一步 active）。
