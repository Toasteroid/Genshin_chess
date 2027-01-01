# 战斗内 UI 改造：现状调查与交接

> 日期：2026-12-26（调查）；2026-12-27（解耦 → 换皮/三线/动态玻璃 → 收尾）
> 状态：**已完成 UI 部分（2026-12-27 收尾）**。局外 7 页（欢迎/主页/选关/继续游戏/设置/图鉴/选人）与局内战斗 UI（深色三线迁移、动态玻璃、波次条/阵亡修复）均已落地；元素图标 7 种（冰/水/风/火/雷/草/岩）齐全；当前全量 **251 套件 / 10,103 断言 / 0 失败 / WALL ~56s**，素材清单 **177 key / 207 文件**。本文仍是下一会话的入口文档：先读 §0.0 收尾结论，§0.5 及以下是历史过程记录（数字为当时截点）。
> 截图说明：本文提到的 `doc/战斗内UI*.png` 实拍与候选截图已按仓库约定清理（真机截图不入库），仅保留文字记录与守卫。
> 本文结论基于当前代码、`data/ui/ui_asset_catalog.json` 与 `scenes/tests/battle_3v3.tscn` 实跑截图，不沿用 `doc/UI部分专题/玩家操控UI.md` / `doc/战斗部分专题/TASKS_BATTLE.md` 的旧实施状态作为事实。旧文档继续作为历史设计来源保留，其中 UI-23、技能栏数量等状态已经过时。

---

## 0.0 交接结论（2026-12-27 收尾）：已完成 UI 部分

> **结论：UI 部分全部完成，下一会话不再做 UI 换皮/补图。**（除用户另行点名的新需求；草/岩元素图标已作为后备预接）

**局外页面（全部晨雪玻璃 + 各页签名版式）**
- 验收/启动流：Godot 启动图 → Lunar-Flare Studios Splash → 十四行诗开场滚动 → 主页（无 BGM；旧 welcome 退役）。
- 主页：A「雪中手记」斜式布局 + 四周结霜；开发者模式复选框。
- 选关：星序索引书页（§5.10–5.14）；继续游戏：三栏斜向档案簿 50 槽（§5.15）；设置：左书脊 + 4×2 斜向瀑布（§5.16）；图鉴：只读档案页（§5.17）；开幕 Splash/诗篇（§5.18）。
- **选人/出击准备（最后一个页面，2026-12-27 实装）**：整页 `kit.background.level_select` + `geo.sheet` 1728×920 + 左标题栏 + `ScreenFrostFrame`；3 列 196×236 **右上切角**名单卡 + 空槽；右侧 `kit.codex_dossier` 卷宗 + 560×620 内滚区 + kit 滚动条；切角浅玻璃选择器 + 浅玻璃 PopupMenu；4 分段页签 + 信息片；立绘覆盖名单区 622 宽（间隙 16）；高难度 `kit.warning_strip` + `kit.modal_panel_danger` 900×482；**自由选人接口已预留（默认关闭）**：`set_free_selection_available(...)` + 底部「自由选人模式」提示 + 多选 + 选中卡右上角对勾 + 上限 Reject/HUD 双留痕 + 未接队伍构建时 `_build_party_members` 拒绝；详见 `doc/选人页面UI改造_调查与方案预览.md` §6 与 DECISIONS 一九四。
- **元素图标（2026-12-27）**：补齐 **7 种**（冰/水/风/火/雷/草/岩）；火/雷（DECISIONS 一九五）与草/岩后备（DECISIONS 一九六，预接 `ELEMENT_COLORS/ELEMENT_NAMES/ELEMENT_ICON_KEYS`，出角色写 `element=grass/rock` 即用）；全部 `game_material.image` 自动审核，128×128 入库 + provenance。

**局内战斗 UI（2026-12-27 完成）**
- 解耦：`BattleStyle` 唯一取图/样式入口 + `battle_ui_skin_golden.json` / `battle_ui_asset_golden.json` 金标；`core/systems` 不引用 ui、不持 UI 素材路径（ARCH_GUARD）。
- 皮肤：17 类×3 线（沃雅妮莎/薇斯纳/奥黛塔）= 51 张深色三线素材接入（按线取图）；8 类×3 线=24 张透明内区花边框 + `BattleGlass` 动态玻璃；波次条放大 1.5×（378×90）+ 文字安全区；阵亡改由 UnitView 画单一红叉（旧 CorpseView 退役）。
- 守卫：`test_battle_glass` 24、`test_ui_asset_catalog` 42、`test_battle_ui_decoupling` 135、`test_ui_aspect` 104、`test_selection_marker_layer` 8 等；`check_volumes.ps1 -Scope shared` 全绿（四卷指纹一致、章节审计 0 违规）。

**收尾整理（2026-12-27）**
- 交接与 UI 文档已同步（本页、`doc/20261130_2251/README.md`、`doc/UI_Galgame风格基准与苍星冰花设计规范.md`、`doc/UI资产盘点与冰雪主题替换清单.md`、`doc/局外UI定制资产目标清单.md`、`doc/UI换皮自主验收清单_第十一至二十二批.md`、根 `README.md`）。
- 按仓库「真机截图不入库」约定清理：`doc/` 下全部测试/预览截图、`_vendor/glass_evidence/`、`_vendor/avatar_head_preview/`、`_vendor/preview_*.png`、临时探针/缓存/编辑器测试截图已删除；保留 `game/assets/` 等正式资产、`_vendor/originals` / `inventory_pack` / `avatar_head_models` / `furniture_originals` / `wall_atlas` 等源/参考资产与 `_rollback/` 备份。

**下一会话（非 UI 部分）**：第三关（防御/生存型）内容与选关流程图扩展；剧本时间轴编辑；读档精确到具体台词；音效/BGM 补全；自由选人真实业务（候选池/关卡配置/自由选人→队伍构建→存档/请求）——接口与守卫已留，需要时接入。

---

## 0.5 2026-12-27 解耦第 1 步与用户口径（**历史截点：优先于下文 2026-12-26 调查数字，但当前状态以 §0.0 为准**）

> 下文 §1/§4.3 中「清单 110 key / 140 文件」「45 个 combat_ui key 全部 registered_only」「战斗 UI 0 处 catalog 取图」「17 个未发现引用」是 2026-12-26 调查截点；本节的数字与状态为当前权威。

**用户 2026-12-27 答复**：① 先出战斗 UI 视觉规范草案 —— 整体延续晨雪玻璃，但**不斜切（横平竖直）**，边框纤细唯美、可有边缘装饰；② 首批 **HUD 固定层 + 低风险直接素材**；③ **自动审核 + 用户最终验收**；④ 每项 **2 候选、失败最多重试 1 次**；⑤ 旧素材**同名覆盖旧文件**；⑥ 等效性验收 = 现有对拍 + 新增战斗 UI 资产解析金标（保留 1920×1080 画面基线截图）。规范草案见 **`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md`**（v0.1，待用户审批；审批前不批量生图）。

**已落地（解耦第 1 步，2026-12-27）**：
- 新增 `scripts/ui/battle/battle_style.gd`（唯一取图入口；31 个清单 key：4 档血条 + 护甲/悔棋 + 准星 2 + 对话底板/剧情头像框 + 3 职业头像框 + 11 通用技能图标 + 4 状态图标 + 4 敌人意图图标；经 `UiStyle.ui_texture/ui_asset_path` 读集中清单）；新增 `UiStyle.ui_asset_path`。
- 9 个战斗 UI 文件（battle_fx / boss_health_bars / hero_portrait / skill_catalog / stat_bar_view / story_view / turn_order_bar / undo_button / unit_view）的 21 处 `res://assets/ui/` 直接路径全部改走 BattleStyle；`StoryView` 对话底板九宫格边距改读清单（36px）。
- `core/ai/enemy_intent.gd` 删除 `ICON_DIR / texture_path_of / texture_of / _textures`（只保留「决策→图标语义」）；`core/` 不再出现 `res://assets/ui/`。
- 集中清单：27 个既有战斗 key 去掉 `registered_only` 并更新 usage；新增 4 个敌人意图图标 key（`button.enemy_intent_{move,shoot,wait,other}`）；**114 key / 144 文件**；仍有 18 个 combat_ui key 为 `registered_only`（14 个旧元素/区域图标、hints、main_menu_select、select_pawns_frame、bandage_aid）——不要假设「改 catalog key 就换皮」，真正换皮需按规范覆盖文件 + 登记 provenance。
- 对拍：新增 `tests/fixtures/battle_ui_asset_golden.json`（35 项语义→路径，从改前 HEAD d8912c53 采集）+ `tests/test_battle_ui_decoupling.gd` **62 项**（静态边界 + 清单接线 + BattleStyle 语义契约 + 改前改后路径/贴图/九宫格对拍）；**先红后绿**（旧代码 43 项中 39 项红）。相关 12 套件全绿；`test_ui_asset_catalog` 30 项（114/144）；四卷指纹重签；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes -Scope shared` **284s PASS**；全量 **248 套件 / 9,863 断言 / 0 失败 / WALL 129.5s**。
- 1920×1080 画面基线截图已按仓库约定清理（真机截图不入库；解耦不改画面，由测试与金标守卫）。

**2026-12-27 第 2 步（HUD 固定层皮肤层解耦，BattleHud）**：`battle_style.gd` 扩为「素材 + HUD 固定层样式」唯一入口（HUD 样式 token + `hud_toast_style/apply_hud_toast`、`hud_skill_strip_style`、`apply_hud_toggle`、`apply_hud_round_label`、`apply_hud_cover_button`）；`battle_hud.gd` 的 7 处 `StyleBoxFlat`、全部内联 `Color(...)`、5 处字号/字色覆盖改走工厂，并删除被 `_clear_panel_background` 覆盖的死样式；对外契约/节点/位置/文本不变。新增 `tests/fixtures/battle_ui_skin_golden.json`（样式金标）+ `test_battle_ui_decoupling` **71 项**（+9）+ `test_hud_layout` **22 项**（+7，真实场景运行时样式对拍）；先红后绿（改前 64 项中 2 项红）。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes -Scope shared` **273s PASS**；全量 **248 套件 / 9,879 断言 / 0 失败 / WALL 126.5s**。其余 HUD 组件（InfoPanel / CharacterSkillPanel / TurnOrderBar / TurnBanner / WaveBar / SkillSlot / HeroPortrait / VitalsBars 等）的样式仍留待后续批次。

**2026-12-27 第 3 步（CharacterSkillPanel + InfoPanel 样式提取）**：`battle_style.gd` 追加角色技能面板与信息面板的样式段与工厂；`character_skill_panel.gd`、`info_panel.gd` 的 StyleBoxFlat / 内联颜色 / 字号字色覆盖 / 公式样式全部改走工厂，并删除停用自绘时代 16 个死样式常量；`battle_ui_skin_golden.json` 增加 `character_panel`/`info_panel`；`test_battle_ui_decoupling` 75→**93 项**、`test_character_skill_panel` 16→**18 项**、`test_ui_battle_info_panel` 32→**33 项**（真实场景面板/卡片实际样式 = 工厂）；先红后绿（改前 75 项中 4 项红）。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；`check_volumes -Scope shared` **277s PASS**；全量 **248 套件 / 9,904 断言 / 0 失败 / WALL 126.4s**。其余 HUD 组件（TurnOrderBar / TurnBanner / WaveBar / SkillSlot / HeroPortrait / VitalsBars / StoryView 等）的样式仍待后续批次。

**2026-12-27 第 4 步（自绘型组件样式提取）**：`battle_style.gd` 追加行动轴（`order_backdrop_style / order_uid_strip_style / order_portrait_tint / order_frame_style` + 颜色/圆角 token）、横幅 6 色、波次条 4 色、技能槽可用/置灰 modulate 与 armed 三角/锁定字色辅助、顶栏量表三条调色板/文字/描边；`turn_order_bar.gd`、`turn_banner.gd`、`wave_bar.gd`、`skill_slot.gd`、`vitals_bars.gd` 改走 BattleStyle（删除 VitalsBars 两个死颜色常量）；`test_ui_battle_turn_order_bar` 改引用 BattleStyle token；样式金标增加 5 段；`test_battle_ui_decoupling` 103→**111 项**（先红后绿：改前 103 项中 10 项红）；`check_volumes -Scope shared` **276s PASS**；全量 **248 套件 / 9,922 断言 / 0 失败 / WALL 125.1s**（四卷指纹不变）。

**2026-12-27 第 5 步（StoryView + SaveSlotPicker 样式提取）**：`battle_style.gd` 追加剧本表现层段（说话人/正文/目标提示面板与「完成」三态按钮/开场标题卡/标签字号字色）与存档槽位选择段（遮罩/标题/提示）；`story_view.gd`、`save_slot_picker.gd` 改走 BattleStyle（删除 `_soft_button_box` 与 `OBJECTIVE_FONT_SIZE`；高度测量改读 `STORY_OBJECTIVE_FONT_SIZE`；删除恒等 modulate；回退改 `Color.TRANSPARENT`）；样式金标增加 `story_view`/`save_slot_picker`；`test_battle_ui_decoupling` 115→**121 项**、`test_story_view` 20→**23 项**、`test_pause_menu_save` 17→**19 项**；先红后绿（改前 115 项中 4 项红）。无 data/assets 变更 → 四卷指纹不变；digest 42/42、flow 71/71、存档 20/20、大地图 parity 11/11 不变；全量 **248 套件 / 9,937 断言 / 0 失败 / WALL 79.2s**（并发优化后）；`check_volumes -Scope shared` **230s PASS**。

**2026-12-27 守卫补齐（宽高比 + 架构）**：`test_ui_aspect.gd` 的 `PAGES` 追加 `party_select`/`saves`，新增 `_test_battle_hud_fit()`（1920×1080 / 4:3 / 5:4 / 超宽四档设计视口：HUD 建出、`hud.host` 可见 Button 与 8 个关键面板都在视口内），74→**104 项**；ARCH_GUARD 新增「systems 不引用 ui」「core/systems 不持有 UI 素材路径（assets/ui）」（10→**12** 项），图鉴头像存在性校验从 `systems/CodexCatalog` 迁到 `ui/CodexRoster.missing_avatar_entries` + `CodexPage` 逐条 `push_error`，`test_codex_page` 46→**48 项**；全量 **248 套件 / 9,969 断言 / 0 失败 / WALL 77.8s**，`check_volumes -Scope shared` **208s PASS**（四卷指纹不变）。

**2026-12-27 第七批（大件·装饰面板：INFO 三张卡片）**：用户逐张选定（job `imy40j5micbf0d1` 候选 1 / `imy40j5mx096a01` 候选 0 / `imy40j5nde98b66` 候选 1）→ 新素材 `button.panel_info_battle/unit/preview`（512×128 / 256×256 / 512×256；nine_slice 0 / 35 / 0；provenance `user_final_acceptance`；清单 **118 key/148 文件**）；`info_card_style(kind)` 改 `StyleBoxTexture`、`info_panel._card(kind)`；金标 `info_panel.card` 改三 kind；`test_ui_asset_catalog` **35 项**、`test_battle_ui_decoupling` 133（35 key）、`test_ui_battle_info_panel` 33、`test_ui_aspect` 104 全绿；重签指纹；实拍 `doc/战斗内UI替换_第七批_INFO装饰卡片_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **60s PASS**；全量 **248 套件 / 10,019 断言 / 0 失败 / WALL 43.0s**。其余大件继续逐件生成 + 用户把关。

**2026-12-27 第六批（大件·装饰面板：角色技能面板底板）**：用户要求「每件单独定制生成、亲自把关」；第 1 件 job `imy402q8q7323a8` 候选 1 经用户选定 → 新素材 `button.panel_character_skill`（512×512、九宫格 70、provenance `user_final_acceptance`；清单 115 key/145 文件）；`character_panel_style()` 改 `StyleBoxTexture`；宿主放大 500×520、内边距 70/70/60/54；金标改纹理/边距；`test_ui_asset_catalog` **34 项**、`test_battle_ui_decoupling` 133（32 key + 文案禁分隔符守卫）、`test_character_skill_panel` 18、`test_ui_aspect` 104 全绿；实拍 `doc/战斗内UI替换_第六批_角色技能面板装饰底_3v3_我方回合_1920x1080.png`；`check_volumes -Scope shared` **226s PASS**；全量 **248 套件 / 9,995 断言 / 0 失败 / WALL 80.1s**。同时按用户指出修复角色技能面板 3 处禁用分隔符「·」（`当前单位 · N 个技能` 改为 `当前单位的角色技能`、`AP · CD`/`%s · %s` 改全角逗号）并新增守卫；重签四卷指纹（新增共享资产）。其余大件（INFO 卡片/展开按钮/底部技能横条/行动轴等）继续逐件生成 + 用户把关。

**2026-12-27 第五批（大件·HUD 浅玻璃：INFO + Toast）**：INFO 卡片/药丸/文字/hediff 行与 Toast 浅底化（强调/语义色浅底适配、BB 串同步）；info_panel.gd 不再套用局外 `UiStyleClass.TEXT_*`，新增 `INFO_TEXT_MAIN/INFO_TEXT_DIM` + `BattleStyleClass.info_pill`；金标更新 `toast`/`info_panel`；`test_battle_ui_decoupling` **132 项**（新增守卫）、`test_ui_battle_info_panel` 33、`test_hud_layout` 22、`test_invalid_fire_toast` 8；实拍 `doc/战斗内UI替换_第五批_INFO与Toast浅玻璃_3v3_我方回合_1920x1080.png`（放大核对深墨可读）；无 data/assets 变更；`check_volumes -Scope shared` **228s PASS**；全量 **248 套件 / 9,993 断言 / 0 失败 / WALL 79.9s**。**用户新指示**：浅玻璃面板偏素，用插件逐件生成「周边缠绕装饰的细边」面板（角色技能面板/INFO 卡片/展开按钮/底部技能横条等，下一批执行）。

**2026-12-27 第四批（大件·HUD 浅玻璃）**：展开按钮 ×2（技能/INFO）+ 掩体按钮 + 底部技能条底 + 角色技能面板按规范 §4 token 浅底化（冰白玻璃底 + 深蓝墨字；`apply_hud_cover_button` 补三态样式；`battle_ui_skin_golden.json` 更新 `skill_strip`/`toggle`/`cover_button`/`character_panel`）；`test_battle_ui_decoupling` 131、`test_character_skill_panel` 18、`test_hud_layout` 22、`test_ui_hud_layout` 26、`test_ui_battle_scene_flow` 117 全绿；实拍 `doc/战斗内UI替换_第四批_HUD浅玻璃_3v3_我方回合_1920x1080.png`（`battle_ui_shot.gd --open-panels` 真实入口打开面板）；无 data/assets 变更（四卷指纹不变）；`check_volumes -Scope shared` **210s PASS**；全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 71.5s**；INFO 面板卡片/信息文字、行动轴、横幅、波次条、三个条、台词框待后续。

**2026-12-27 第三批（大件·头像框）已入库**：职业头像框 ×3（shield 菱形 / support 方框 / strike 圆环 256×256）+ 剧情头像框（透明圆窗 227×227）走 `game_material` image 管线（用户离开授权自由行动 → 代理自动审核选优 `selection: auto_under_user_free_hand`，回归后可复核；预乘 Lanczos 同名覆盖；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 4 key provenance）；inscene 用径向 alpha 校验选中真透明圆心候选；`test_ui_asset_catalog` **33 项**、`test_ui_battle_hero_portrait` 59、`test_story_view` 23；四卷指纹重签；实拍 `doc/战斗内UI替换_第三批头像框_3v3_我方回合_1920x1080.png`；chat_frame 首次因面积不足被拒、重试又比例不符（2.7:1 vs 493×293），按重试预算停止并保留旧图/候选（job `imy3zcsetefaa45`）；`check_volumes -Scope shared` **231s PASS**；全量 **248 套件 / 9,992 断言 / 0 失败 / WALL 81.1s**。下一步按用户「大件」清单继续：三个条/行动轴/左右展开面板与按钮/底部技能横条/台词框（重做）。

**2026-12-27 第二批 10 个透明方图图标已入库**：敌人意图 ×4 统一 128×128（move/shoot/wait/other）；阵亡/倒地/逃跑/眩晕、敌方准星、悔棋 36×36；`game_material` image 管线（每项 2 候选、自动审核 + 用户最终验收推荐候选；预乘 Lanczos 同名覆盖；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 10 key provenance）；`test_ui_asset_catalog` **32 项**、`test_enemy_intent_icon` **52 项**；四卷指纹重签；实拍 `doc/战斗内UI替换_第二批图标_3v3_我方回合_1920x1080.png`；全量 **248 套件 / 9,991 断言 / 0 失败 / WALL 78.5s**；`check_volumes -Scope shared` **217s PASS**。用户 2026-12-27「接着把界面的大件给做了（上方头像框、三个条、行动轴、左右侧展开界面和展开按钮、底部技能横条、台词框、底部头像框），允许自由行动」——下一阶段推进 HUD 大件。

**2026-12-27 皮肤层解耦第 6 步收尾**：`BattlePauseMenu`（遮罩/标题/提示透明度）、`BattleResultLayer`（标题/成绩/评价字号）、`BattleUndoButton`（可用/置灰 modulate）样式收进 `BattleStyle`；样式金标增加 `pause_menu / battle_result / undo_button`；`test_battle_ui_decoupling` 121→**131 项**、`test_pause_menu_save` 22、`test_battle_result` 29、`test_ui_battle_undo` 35；先红后绿（改前 127 项中 6 项红）。皮肤层边界定稿：剩余原始 `Color(` 均为语义/战术色、HeroPortrait 几何遮罩或 C 类单位表现（不在规范 §2 范围）。全量 **248 套件 / 9,986 断言 / 0 失败 / WALL 74.4s**；`check_volumes -Scope shared` **212s PASS**。

**2026-12-27 首批 11 个通用技能图标已入库**：move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn 走 `game_material` image 管线（每项 2 候选、自动审核 + 用户最终验收推荐候选；1024→36 预乘 Lanczos 同名覆盖；旧图备份 `_rollback/battle_ui_2026-12-27/`；catalog 11 key provenance）；`test_ui_asset_catalog` **31 项**；四卷指纹重签；实拍 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`（新增 `game/tools/showcase/battle_ui_shot.gd`）；全量 **248 套件 / 9,970 断言 / 0 失败 / WALL 78.5s**；`check_volumes -Scope shared` **221s PASS**。下一步等用户看效果后继续其余直接素材批次。

**2026-12-27 规范冻结 v1.0**：用户答复 §4 建议 Token 数值「可以」；§9 七点经提问工具确认（字体沿用思源宋体 SemiBold/思源黑体；技能图标深蓝墨线稿+极淡冰蓝填色；血条细框+两端极小霜花；聊天框/头像框四角细霜花+四边双层线；意图图标统一 128×128 透明方图；首批先 11 个技能图标；立即开始生成）。规范升为 v1.0，首批 11 个通用技能图标开始走 `game_material` 生成。

**下一步顺序**：
1. ~~用户审批规范 v0.1~~ → **2026-12-27 已完成：规范冻结 v1.0**（§4 Token 数值「可以」+ §9 七点经提问工具确认；见 DECISIONS 一五四）；
2. 按规范 §5.1 生成/同名覆盖首批直接素材（**已确定：先 11 个通用技能图标一组 → 看效果再继续**）：`game_material` 整图生成、自动审核 + 用户最终验收、每项 2 候选/最多重试 1 次、覆盖前备份旧图 + 登记 provenance（job/index/sha256/previous_sha256）、更新 catalog 测试断言；不改 key/路径（金标保持）；
3. 再抽 HUD 固定层皮肤层（§5.2；BattleHud / CharacterSkillPanel / InfoPanel / TurnOrderBar / TurnBanner / WaveBar / SkillSlot / VitalsBars / StoryView / SaveSlotPicker 已于 2026-12-27 完成，其余组件继续）；**战斗内 4:3/5:4/超宽守卫已于 2026-12-27 补齐**（`test_ui_aspect` 104 项：party_select/saves 页面 + 战斗内 HUD 4 档设计视口）（`test_ui_aspect.gd` 目前不含战斗场景）；
4. 后续解耦批次（不与换皮混做）：`battle_scene.gd` / `battle_intents.gd` 超大模块拆分、UI 编排层（`battle_skill_caster` 等构造 Action 的边界）——需单独先红后绿。

---

## 0. 一句话结论

**战斗内 UI 现在不是一套“把 catalog key 换掉就能换皮”的界面**：真正的界面由 `BattleHud` 和各 UI 组件在代码里 `new()` 出来，`battle.tscn` 只留了四个空壳 Panel；大量文字、面板、边框、高亮线、回合横幅是 `_draw()` 或 `StyleBoxFlat` 手画的。

**能直接换的**：技能图标、头像/头像框、血条贴图、聊天框、敌人意图图标、准星、地图瓦片、小人/武器、子弹、技能特效帧、剧情背景等**文件级/数据级素材**。  
**不能只换素材的**：点击与目标语义、命中/伤害预判、范围/LoS 线、技能可用性、行动轴/敌人意图、回合/波次刷新、结算/暂停/存档、剧情演出与战斗事件反馈；这些是深度耦合层，必须先保行为契约再换表现。

**下一步建议**：先冻结“战斗内 UI 风格与替换清单”，再分两批做：① 低风险的图标/贴图/框体直接替换；② 建战斗 UI 的皮肤层（`UiStyle`/战斗主题）后重构 HUD 面板。不要在未定风格和审核模式前批量生图。

---

## 1. 当前项目进度（2026-12-26）

- **已完成并推送 Gitee**：
  - 开幕欢迎页：Godot 官方启动图（keep 适配窗口、最短 1500ms）→ Lunar-Flare Studios Splash（U64/U65，2.6s，可跳过）→ 十四行诗滚动（HF-Poet + 霞鹜文楷，黑底白字，42s，SKIP）→ 主页；全程无 BGM；旧 welcome 页与 welcome.ogg 退役。
  - 局外：主页、选关、继续游戏（存档）、设置、图鉴已完成改版；路线按钮 normal/hover、U05、图鉴 5 key、Splash 3 key 等均由 `game_material` 生成并登记 provenance。
  - 最近提交：`fc0613a9`（Splash/诗篇实现）、`2202ac78`（Gitee 推送记录）；远端提示仓库约 1000.8MB，超过 819MB 软阈值、配额已用 80%+。
- **仍未完成**：
  - **战斗内 UI 整体换皮（最新用户指令，下一步）**。
  - 局外选人页仍是旧控件/旧样式；路线按钮的 `active` 与 `focus` 状态仍未生成。按最新指令，这两项后置，不抢占战斗 UI。
- **当前基线**：
  - 全量 `run_all_tests.ps1`：**246 套件 / 9,801 断言 / 0 失败 / WALL 128.3s**。
  - `check_volumes.ps1 -Scope shared`：**PASS（266s）**；digest 42/42、flow 71/71、存档 20 局对拍 20/20、大地图 parity 11/11。
  - `test_ui_asset_catalog` **30 项**；`test_splash_flow` 21、`test_opening_poem` 20、`test_ui_aspect` 74；素材集中清单 **110 key / 140 文件**。
- **本轮（文档调查）没有改运行时代码，没有生成新素材**。
- 主交接文档是 `doc/选关路线按钮与UI素材集中管理_交接.md`；本轮已把它的顶部进度、表格和 §7 下一步更新为“先战斗内 UI”，并把原选人页/路线按钮 active 降为后置。

---

## 2. 调查方法、当前画面与运行结构

### 2.1 调查方法

1. 静态盘点 `game/scripts/ui/battle/` 全部 79 个脚本、18,968 行；按 `UiStyle`/catalog 使用、`_draw()`、`StyleBoxFlat`、直接资源路径、输入/状态所有者分组。
2. 从 `battle_3v3.tscn`（正式 `battle.tscn` 的实例）实跑，设置 `pacing_enabled=false` 后进入我方回合，导出 1920×1080 真实画面与 HUD 运行时节点。
3. 对照 catalog 的 45 个 `combat_ui` key、`test_ui_asset_catalog.gd`、`test_hud_layout.gd`、`test_ui_structure.gd`、`test_ui_panel_click_through.gd` 等守卫。
4. 只把“代码实际会读到”的路径计为已用；动态拼路径（如 `avatar_frame_<role>.png`）和通过数据 `icon` 字段读到的文件都计入。

### 2.2 当前战斗画面（我方回合，1920×1080）

这是当前 3v3 测试场景的真实画面，不是设计稿。可见：

- 上方左角：当前角色大头像/头像框 + HP/WILL/弹匣三条量表；本场景没有 BOSS 血条。
- 左侧：行动轴；当前行动者金框置顶，头像右侧是局内 UID。
- 棋盘：外边界荧光描边（蓝/金对应 AP 档位）、橙蓝边线混合、掩体/箱子与环境物。
- 屏幕上方中间：`我方：Linnea 的回合` 横幅（本场景中仍在显示）。
- 右侧贴边：`INFO ◀` 信息栏开关（信息栏默认隐藏）。
- 左下：`技能 ▶` 角色技能面板开关。
- 底部：一排技能按钮（11 个通用 + 当前角色被授予的技能；具体数量随装备决定）、悔棋图标、`掩体边界` 开关。
- 右下：无；`WaveBar` / `BossHealthBars` 在当前 3v3 场景未显示，但它们已建好，其他关卡会用到。

### 2.3 运行时 HUD 节点（实际由 `BattleHud` 建）

`battle.tscn` 只提供：

```text
BattleScene
├── Camera2D
├── Terrain / PropsWall / PropsFurniture / PropsPlant      (TileMapLayer)
├── MapRoot / BoardView / UnitViewLayer / FxLayer / BubbleLayer
└── BattleHUD (CanvasLayer)
    ├── TopBar (Panel, 透明空壳)
    ├── TurnOrderBar (Panel, 透明空壳)
    ├── SkillBar (Panel, 透明空壳)
    └── InfoPanel (Panel, 默认隐藏的透明空壳)
```

`BattleHud.build_all(...)`（`game/scripts/ui/battle/battle_hud.gd:80`）在运行期继续创建：

```text
BattleHUD
├── HeroPortrait / VitalsBars（挂进 TopBar）
├── BossHealthBars（屏幕上方固定，不随相机）
├── WaveBar（右上）
├── InfoPanel 内容 + InfoToggle（右侧贴边）
├── BattleFx + FloatTextLayer（挂到 FxLayer）
├── TurnOrderContent + RoundLabel（挂进 TurnOrderBar）
├── TurnBanner（全屏但不吃鼠标）
├── SkillStripBackground + SkillBar(SkillButtons) + UndoButton + CoverToggle（挂进 SkillBar）
├── CharacterSkillPanelHost + CharacterSkillPanel + CharacterSkillToggle
├── BattleToast
└── （ESC 时由 BattleSaveCoordinator 再建 PauseMenu / SaveSlotPicker；结算时由 BattleResultLayer 再建 ResultLayer）
```

关键事实：

- `battle.tscn` 的四个 HUD 节点里有占位 Hint 文本；`BattleHud` 会把它们隐藏并把宿主 Panel 设成透明（`StyleBoxEmpty`）。**直接在 `.tscn` 里换 Panel 皮肤不会生效**，因为视觉内容是代码后建的。
- 战斗 UI **没有全局 `.theme` 资源**；`project.godot` 只有 `gui/theme/custom_font = SourceHanSansCN-Regular.otf`。各 HUD 组件各自写字号/颜色。
- `game/scripts/ui/battle/` 下 **没有任何文件调用 `UiAssetCatalog` / `UiStyle.ui_texture(...)` 取图**。只有 `info_panel.gd` 用 `UiStyle` 的 `label/pill/panel_style` 代码辅助函数（不是 catalog 贴图）。
- 79 个 `.gd` 中有 **19 个自定义 `_draw()`**（文字、高亮、血条、横幅、准星等），**6 个使用 `StyleBoxFlat`**（面板/按钮/提示）。这决定了“换皮”必须分两层：素材层 + 皮肤/布局层。

---

## 3. 战斗内 UI 的七类

> 分类按“玩家在哪里看到、它为什么存在”切；输入翻译与流程驱动系统单列为支撑层，避免误把它们当素材层。

### 3.1 A 类：HUD 固定层（屏幕四边与固定浮层）

玩家始终能看到的边框和状态显示：

- 顶部当前角色：`HeroPortrait` + `VitalsBars` + 弹药条（`battle_hud.gd`、`hero_portrait.gd`、`vitals_bars.gd`、`stat_bar_view.gd`）。
- 顶部 BOSS 血条：`boss_health_bars.gd`（只显示存活 BOSS，屏幕上方居中，不随相机）。
- 左侧行动轴：`turn_order_bar.gd` + `RoundLabel`（顺序来自 `TurnManager.action_axis()`）。
- 回合/阶段横幅：`turn_banner.gd`（`ROUND_START`/`TURN_START`、结果横幅）。
- 右上波次条：`wave_bar.gd`。
- 右侧信息栏：`info_panel.gd` + `InfoToggle`（当前角色/选中目标、武器/装备/Hediff 折叠、开火预判、每项怎么算）。
- 底部技能栏：`skill_bar.gd` + `skill_slot.gd` + `undo_button.gd` + `CoverToggle`。
- 左下角色技能面板：`character_skill_panel.gd` + `CharacterSkillToggle`。
- 左上/顶部的横条状态提示：`BattleHud.show_toast` 创建的 `BattleToast`。
- 其他常驻文本：`TopBar/Hint`（现已隐藏）、`hud_label`（场景传入，很多提示走它）。

数据关系：全部是**只读展示**，从 `session / scenario / selection / TurnManager / WaveDirector` 现读；`refresh_top_bar`、`refresh_skill_bar`、`refresh_turn_order_bar`、`refresh_info_panel`、`refresh_wave_hud`、`refresh_undo_button` 由 `BattleScene` 在事件/推进后调用。它们不写规则状态，但“什么时候刷新”由战斗流程驱动。

### 3.2 B 类：棋盘交互/战术高亮层（世界坐标上的屏幕反馈）

- 可达格轮廓：`move_range.gd`（BFS + AP 分档）+ `battle_board_presenter.gd` + `range_outline.gd` + `board_view.gd`。
- 瞄准线/探身箭头：`aim_line.gd` + `battle_board_presenter.gd` + `board_view.gd`；红色段必须与 `CombatLineOfSight.cells_between()` 的阻挡格集合等价。
- 掩体边界：`cover_overlay.gd`；悬停/选中/攻击目标框：`board_view.gd` + `selection_marker.gd`。
- 延迟区域轰炸预警：`area_warning_layer.gd`（每帧读 `UnitState.area_strike()`）。
- 敌人意图图标：`enemy_intent_presenter.gd` 计算，`battle_unit_views.gd` 推给 `unit_view.gd` 绘制（只显示下一手，玩家回合内不变）。
- 目标/靶子标记：`target_presenter.gd` + `unit_view.gd` 相关绘制；点击命中区由 `board_interaction.gd` + `click_router.gd` 管。
- 输入：`battle_intents.gd`、`battle_target_intents.gd`、`target_shot_intent.gd`、`selection_state.gd`；这些不是“画面”，但决定高亮和点击语义。

### 3.3 C 类：棋盘与单位实体表现层

- 地图：`map_view.gd`、`tilemap_board_builder.gd`（Terrain / Grass / Debris / Trees；TileSet 来自 `assets/tiles/battle_tileset.tres`、`assets/ui/wall`、`furniture`、`plant`）。
- 水面/遮罩：`water_overlay.gd`；目标与可破坏物：`target_presenter.gd`；尸体/撤离留痕：`corpse_view.gd`、`retreat_marker.gd`。
- 单位：`unit_view.gd` + `battle_unit_views.gd` + `pawn_sprite.gd`（5 层小人、朝向、携带武器、血条/护盾/护甲、状态图标、意图图标）。
- 单位相关数据：`data/units/*.json` 的 `avatar`、`pawn`（各层路径 + `weapon_fit`）、`rank`；武器数据里的 `projectile`。

### 3.4 D 类：技能/操作控件与输入翻译层

- `skill_catalog.gd`：技能条目、11 个通用按钮（移动/开门/监视/主武器/副武器/近战/蹲伏/等待/协助撤退/换弹/结束回合）、可用性判定、装备授予技能、角色主动/被动技能条目；`entries()` 顺序就是技能栏顺序。
- `skill_bar.gd` / `skill_slot.gd`：按条目生成 Button，点击只发 `skill_pressed(id)`；**不用 `Button.disabled`**（否则点击被静默吞掉），视觉置灰但点击仍送出，由 `BattleIntents` 用实时状态拒绝并解释。
- `character_skill_panel.gd`：左下角色主动/被动技能行（只展示，点击发信号）；`undo_button.gd` 悔棋。
- `battle_intents.gd`：**唯一把点击/技能按钮翻译成 BattleAction 的模块**；`battle_target_intents.gd` 管靶子/武器瞄准与锁定；`target_shot_intent.gd` 是纯计划判定；`click_router.gd` 把格坐标转成 SELECT_UNIT/TARGET_ENEMY/CONFIRM_TARGET/MOVE_TO/CLEAR；`selection_state.gd` 是表现层选中值对象。
- 这层与逻辑的耦合最深，见 §4.1。

### 3.5 E 类：战斗反馈/特效层

- 准星与弹道：`battle_fx.gd`（直读 `enemy_aim.png` / `overwatch.png` 作为准星；弹道贴图来自武器定义 `projectile`）。
- 开火时间轴：`shot_presentation.gd`（准星→瞄准线→停留→子弹→收干净；由 `BattlePresenter` 驱动）。
- 飘字：`float_text_layer.gd` 是**一切一过性文字的唯一所有者**；`float_text_components.gd` 是事件→文字组件的词表（DAMAGE_DEALT、护甲、破盾、倒地、阵亡、MISS、OVERWATCH 等）；`BattlePresenter` 消费战斗事件。
- 技能特效：`skill_effect_layer.gd` 按 `data/skill_effects.json` 播 frames / spine38；`battle_fx_director.gd` 管持续特效、飞行/起飞、护盾、嘲讽循环等。
- 不在此层：常态 HP/护甲/状态数字（`UnitView._draw`）、撤离留痕、HUD/台词 Label。

### 3.6 F 类：战斗叙事/演出层

- `story_view.gd`：剧情背景 + 底部对话/立绘 + 说话人 + 当前目标「完成」按钮 + 标题卡 + SKIP；`chat_frame.png`、`avatar_frame_inscene.png`、`avatar_circle/`、台词/背景来自剧本或数据。
- `battle_story_host.gd`：剧本在战斗场景里的唯一宿主（装配 runner/adapter/view、执行剧本动作、SKIP、F 交互）；`story_action_port.gd`：剧本动作→公开 API/演出；`story_world_adapter.gd`：把战斗状态翻译成剧本可问的问题。
- `cinematic_runner.gd` / `battle_cinematic_controller.gd`：剧本驱动的走位/抱人/施法/区域/镜头等演出序列；`story_beacon.gd`、`story_escort_controller.gd`：边缘目标指引、跟随带领。
- `battle_story_wiring.gd`、`story_action_port.gd` 的信号保证「剧情逻辑不许直接抓 UI 节点」；`StoryView` 只被场景调用并只发信号。

### 3.7 G 类：结算/暂停/存档/菜单层

- `battle_result_layer.gd`：唯一结算页（标题/救出数/评价/重玩/继续）；数值/档位全来自 `MissionObjectives`（不是 UI 自己算）。
- `battle_retry_flow.gd`：失败重试（回到章首快照）+ 读取/重试回填后的靶子贴图擦除。
- `pause_menu.gd`：ESC 暂停菜单（返回游戏 / 保存 / 读取存档 / 主页菜单项），复用 `scenes/ui/menu_bar.tscn`；`save_slot_picker.gd`：战斗内 10 槽保存面板；`battle_save_coordinator.gd`：自动存档、ESC 菜单/选槽/写档/继续战斗的装配与协调、暂停树。
- `turn_banner.gd` 的 `show_result` 也属于结果反馈；它与 `BattleResultLayer` 同时存在（前者是常驻结果横幅，后者是数值结算页）。
- 这层是“战斗内 UI”，但与存档/暂停/胜负流程强绑定。

---

## 4. 耦合深度：哪些不能只靠换素材

### 4.1 深耦合（换皮前必须先保行为契约）

| 系统/模块 | 与战斗逻辑的耦合证据 | 改造时必须守住 |
|---|---|---|
| `battle_intents.gd`（946 行） | 唯一把技能按钮/点击翻译成 Action；开火、换弹、蹲伏、协助撤退、等待、结束回合、开门、悔棋都经过它；失败必须双通道（日志 + HUD 原因） | 不允许把“可用性判定”搬进按钮；不允许因布局改动出现静默吞点击；保留 `Reject`/toast；不要新增第二输入翻译者 |
| `battle_target_intents.gd` / `target_shot_intent.gd` | 选中-锁定-再确认（两次点击）语义；靶子/武器槽切换；目标选取合法性 | 保留 armed/locked 状态、`SkillBar.set_armed/set_locked`、瞄准线/准星与真实目标的对应 |
| `click_router.gd` / `selection_state.gd` / `board_interaction.gd` | 纯函数判定点击优先级、格中心/屏幕换算；真实输入测试走这条链 | 不改变点击语义；新 UI 的命中区域要复用坐标换算与 GUI 事件 |
| `attack_preview.gd` | 命中/闪避/伤害链只调用 `AttackResolver.preview_volley`，不复制公式；AP 是否付得起来自 `ApEconomy` | 信息栏所有数值/来源不能提前算死；重构只换显示层，不重写公式 |
| `move_range.gd` / `battle_board_presenter.gd` / `aim_line.gd` / `range_outline.gd` / `cover_overlay.gd` | 可达性用与寻路同一套 solid/对角规则；AP 档位来自 `ApEconomy.move_cost`；LoS 红段必须等于阻挡格集合（避免“线红但打中”） | 视觉重做时保留“画面⇔规则等价”的断言；不要在 UI 里写死 1/2 AP 或自算 LoS |
| `skill_catalog.gd` / `skill_bar.gd` / `skill_slot.gd` | 技能是否显示/可用由真实武器、弹药、使用次数、门、友军状态实时判定；条目的 `implemented`、`missing_task`、装备授予技能、角色技能数据都参与 | 保留“按钮不 disabled、点击必到 Intents、不可用必须解释”；保留技能栏结构不变量（只清自己的 SkillSlot、悔棋按钮保留在末尾）；改图标/槽体时注意 `SIZE=50` 与 36px 源图 |
| `enemy_intent_presenter.gd` | 意图图标由 `AiDriver.preview_inputs` 计算，和 AI 真正行动同源；玩家回合内绝不改 | 不要用固定/随机图标替代；重算时机由回合/波次/死亡事件驱动 |
| `turn_order_bar.gd` / `wave_bar.gd` / `turn_banner.gd` / `boss_health_bars.gd` | 顺序唯一来源是 `TurnManager.action_axis()`；波次来自 `WaveDirector`/`Scene`；横幅消费 `ROUND_START`/`TURN_START`；BOSS 血量来自 `UnitState` | 只换画法和文本排版，顺序/时机/数据源不变；悬浮/点击穿透保持 |
| `battle_result_layer.gd` / `battle_retry_flow.gd` / `battle_save_coordinator.gd` / `pause_menu.gd` / `save_slot_picker.gd` | 结算档位来自 `MissionObjectives`；重试用章首快照；暂停会改 `SceneTree.paused`；保存走 `Save`/`SaveStore`；战斗内保存槽固定 10 | 新面板不能绕过唯一入口；保持 ESC/暂停/节点 `process_mode=ALWAYS`/存档与返回流程；真实点击/存档回归必须跑 |
| `battle_story_host.gd` / `story_action_port.gd` / `story_world_adapter.gd` / `cinematic_runner.gd` / `battle_cinematic_controller.gd` | 脚本动作直接驱动单位/格子/回合/相机；对话期间锁输入、隐藏技能栏、隐藏/显示横幅等；F 交互、SKIP、目标/演出完成标志都牵动剧本推进 | 叙事 UI 的换皮不能改信号/动画时序/输入锁；`StoryView` 的 `advance_requested`/`skip_requested`/`objective_completed`/`busy_changed` 契约保留 |
| `float_text_layer.gd` / `float_text_components.gd` / `shot_presentation.gd` / `skill_effect_layer.gd` / `battle_fx_director.gd` | 消费 `BattleEvent` 的先后与去重（开火逐发、DAMAGE_DEALT 去重、SHOT_RESOLVED/破盾等）；时序由 `BattlePresenter` 等 await 链驱动；技能特效来自 `data/skill_effects.json` | 不改变事件消费语义/时序/去重；换特效图只改数据资源；保留 `FloatTextLayer` 作为唯一一过性文字所有者 |
| `unit_view.gd` / `battle_unit_views.gd` / `pawn_sprite.gd` | 读 `UnitState` 的 rank/HP/护盾/护甲/状态/携带/朝向；`intent_icon` 由 presenter 推入；死亡/尸体/撤离视图由事件驱动 | 素材替换不能改变身份/血条/状态图标/意图图标的生命周期；小人分层/脚点/朝向/武器锚点要匹配 |
| `battle_scene.gd`（1839 行）/ `battle_presenter.gd` / `battle_driver.gd` / `battle_flow.gd` | 场景装配、刷新触发、推进循环、输入锁、演出事件播放；UI 由它创建/转发 | 换皮优先动 UI 组件/皮肤层，避免把新逻辑塞进 `BattleScene`；刷新信号仍由这些所有者驱动 |

**结论**：表内模块不是“可以整体换成漂亮皮肤”的对象。它们的可见部分可以变（颜色/字体/边框/布局），但行为、输入语义、状态来源、时序、错误提示都不可在换皮时被改写。

### 4.2 浅耦合（可安全换外观，但大多需要改绘制代码）

这些是**只读展示**，可以直接改表现；但没有纹理 key：需要代码绘制或新建皮肤资源。

- `HeroPortrait` + `VitalsBars`：头像/框/条贴图可换；内外窗形状和遮挡、字号布局在代码里。
- `BossHealthBars`、`TurnOrderBar`、`BattleTurnBanner`、`BattleWaveBar`、`BattleToast`、`BattleInfoPanel`、`CharacterSkillPanel`、`RoundLabel`：数据只读；目前大量 `_draw()`/`StyleBoxFlat`，换面板/底纹/排版要动代码。
- `SkillSlot` 的背景/冷却/已瞄准三角/LOCK ON 文字由 Button 图标 + `_draw()` 组成；只换图标容易，换槽体/状态视觉要改 `SkillSlot` 或抽皮肤层。
- `BattleResultLayer`：纯代码 `PanelContainer + Label + Button`，无贴图；换风格需要重写构建函数并保 `texts()`/信号契约。
- `PauseMenu`/`SaveSlotPicker`：深色遮罩 + `menu_bar.tscn` 复用主页菜单项；能借用主页菜单资产，但面板底色、标题、绝对坐标和 10 槽网格在代码里（而且与 1920 基准绑定）。

### 4.3 直接素材替换层（规范生成后可直接换文件/改数据路径）

> 这里的“直接”是**工程接线上不需要改战斗逻辑代码**，不是“可以手拼/可以跳过生图审核”。插画性 UI 素材仍必须走 `game_material` 整图管线、登记 provenance；新素材命名/路径替换后同步 catalog 和测试。

| 素材组 | 当前路径/读取方式 | 直接替换条件 | 特别注意 |
|---|---|---|---|
| 通用技能按钮图标（11 个：move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn） | `skill_catalog.gd` 直接写 36×36 PNG 文件名；`SkillSlot` 用 `icon` 放大显示 50×50 | 保留透明 PNG、1:1 方形、文件名/目录；或改 `skill_catalog.gd` 的 `icon_path` | `overwatch.png` 同时是技能图标和 `BattleFx` 我方准星，换图要两端一起验收 |
| 装备授予/角色技能图标 | `data/skills/*.json` 的 `icon`、`data/equipments/*.json` 的 `icon`；`CharacterSkillPanel`/`SkillCatalog` 读取 | 改 JSON 的 `icon` 路径或替换同名文件；保持方形、透明底 | 现有角色技能图标在 `assets/ui/char_skill_assets/...`；`bandage_aid.png` 是装备授予的通用图标 |
| 4 档血条框 | `HPBar.png` 256×24 / `HPBar_Elite.png` 320×48 / `HPBar_Inscribe.png` 510×48 / `HPBar_Boss.png` 160×44；`unit_view`、`stat_bar_view`、`boss_health_bars` 直读 | 同名替换，保持原尺寸和“白/浅色贴图”语义 | 条体走 `hp_bar.gdshader` 染色/流光；替换成已着色图会破坏阵营色；同时影响单位头顶、顶栏量表、BOSS 条 |
| 护甲图标 | `assets/ui/button/armor.png` 128×128；`unit_view`/`hp_bar_view` 直读 | 同名替换 | 与护甲数字叠加显示，尺寸和透明边距敏感 |
| 角色头像/头像框 | 头像：`assets/ui/avatar/avatar_pic/{avatar}.png`（数据 `avatar` 字段）；框：`avatar_frame_<role>.png`（`role=shield/support/strike`，256×256）；`HeroPortrait` 直拼路径 | 改单位 JSON 的 `avatar`/`role` 或同名替换；保持 256×256 方形 | 框形状写死在 `WINDOW_BY_ROLE`（菱形/方/圆的内窗 inset）；换框形要同步改 inset/shape，不能只换图 |
| 剧情头像/框/聊天框 | `story_view.gd` 直读 `chat_frame.png`（493×293，九宫格 36）与 `avatar_frame_inscene.png`（227×227）；头像在 `avatar_circle/` | 改数据引用的头像路径，或同名替换框/聊天框；聊天框保持 36px 九宫格安全区 | `NinePatchRect` 的 36px margin 是代码常量；换聊天框比例要同时改 `story_view.gd` 与 catalog `nine_slice` |
| 敌人意图图标（4 个） | `res://assets/ui/button/enemy_intent/{move,shoot,wait,other}.png`，由 `EnemyIntent.texture_of` 直读、`UnitView` 等比塞入固定槽 | 同名替换；`UnitView.intent_icon_fit` 按原比例适配，不限统一尺寸 | 图标只显示“下一手”，不能把任何图标当作固定装饰；尺寸过扁/过尖会变小 |
| 准星/状态图标 | `enemy_aim.png`、`overwatch.png`（同时是技能图标/我方准星）、`undo.png`、`pawnisdead/down/fleeing.png`、`stun.png`，均 36×36 直读 | 同名替换，保持透明方图 | `stun/pawnis*` 是单位状态指示器；`unit_view` 还会按状态合成显示；不要改变含义 |
| 地图瓦片/障碍/植物/家具 | `assets/tiles/*` + `assets/tiles/battle_tileset.tres`、`assets/ui/wall|furniture|plant` 的 TileSet；`map_view`/`tilemap_board_builder` 读取 | 换同尺寸/同 TileSet 结构的图，或重做 TileSet + 地图数据 | 32px 逻辑格；墙是 4×4 图集切分；多格家具/植物有占地声明；地表层只显示、逻辑 Solid 来自 `GridState` |
| 小人/武器/装备/头部层 | `data/units/*.json` 的 `pawn`（body/head/apparel/hair + `weapon_fit` 各向锚点）；`pawn_sprite.gd` 按层拼装；武器贴图来自武器/装备定义 | 改 `pawn` 路径或替换同名多层 PNG；保持画布/朝向命名（front/side/back 与 south/east/north 两套约定） | 这是“换皮但保持动作/落点”的高风险素材：`weapon_fit`、层画布大小、脚点/朝向必须重新校准；否则会错位/武器飞出格子 |
| 子弹/投掷物 | 武器定义 `projectile` 字段；`battle_fx.spawn_projectile` 读取 | 改武器 JSON 的 `projectile` 路径或同名替换，建议方形透明 32×32（实际按 22px 画） | 近战为空；飞行方向/尺寸由 `BattleFx` 常量控制；缺失时表现层静默降级（设计如此，测试会检查路径） |
| 技能特效 | `data/skill_effects.json` 的 `frames`（PNG 序列）或 `spine38`（Spine 3.8 JSON + images）；`skill_effect_layer.gd` 读取 | 改数据映射/替换同格式资源；frames 需序列完整；spine38 需保持骨骼/附件/事件结构 | 缺失会有 warning + 日志但不崩；持续时间、循环、投射物/连接/持续条件由 `_event_rules`/`BattleFxDirector` 驱动，改素材不能改这些语义 |
| 剧情背景 | 剧本中的背景/图片步骤（`StoryView` 载入），以及 `assets/ui/story/` 等资源 | 改剧本数据/同名替换；保持 cover 显示安全区 | 背景在对话层后面，按 `KEEP_ASPECT_COVERED` 裁切；不是 HUD 皮肤，但属于战斗内画面 |
| 旧 `combat_ui` 键 | `ui_asset_catalog.json` 中 `category=combat_ui` 的 45 个 key（按钮目录 `assets/ui/button/`） | 全部仍标 `registered_only`；当前**没有**任何战斗 UI 代码通过 key 读取 | 不能假设“改 catalog key 就换皮”；要把实际加载点迁到 `UiStyle`/新皮肤层后才生效 |

**45 个 `combat_ui` key 的实际引用现状（静态检索口径）**：

- 28 个被代码/数据路径实际使用（包含 3 个按 `role` 动态拼出的 `avatar_frame_*`，以及 `overwatch.png` 的双用）。
- 17 个未发现引用：14 张元素/区域技能图标（`UI_Icon_Element_*`、`UI_Icon_Area*`；角色技能图标现在走 `data/skills`）、`hints.png`、`main_menu_select.png`、`select_pawns_frame.png`。
- 全部 45 个条目在 catalog 中带有 `battle_hud` + `registered_only` 标签、没有 states；`test_ui_asset_catalog.gd` 目前明确断言 `button.HPBar` 仍带 `registered_only`。**任何“战斗 HUD 接入 catalog”的改造都必须同步改这条测试与相关标签**。
- 以上是现状，不代表旧素材都应删除；后续替换时旧图和候选仍需按 AGENTS §0.3 保留，直到用户确认。

### 4.4 不能靠素材替换的部分（需要代码/皮肤层）

- **整体布局**：HUD 四边定位、技能栏 11+ 个按钮的排列、右侧信息栏默认隐藏/点击展开、左下技能面板展开、底部条高度、10 槽保存面板网格、结算页 Panel 等都在代码中。
- **硬编码样式**：`BattleHud` 的 Toast/Info/Strip/InfoToggle/CharacterSkillToggle 的 `StyleBoxFlat` 颜色、边框、圆角；`TurnBanner`/`WaveBar`/`InfoPanel`/`TurnOrderBar`/`BattleResultLayer` 等的绘制参数。
- **战斗内字体层级**：目前没有战斗专用主题/字体族；项目全局字体是思源黑体，局外换皮使用的字体/字号不会自动进入战斗 HUD。
- **技能槽状态**：可用性置灰透明度、已瞄准三角呼吸、`[LOCK ON]`、冷却/次数说明、工具提示；这些是行为反馈，不是贴图。
- **动态覆盖层**：范围轮廓圆角发光、掩体虚线/斜线、LoS 红段、延迟区域预警、选中红角、意图阴影；属于几何+时序绘制。
- **按钮/面板的点击命中与穿透**：InfoPanel 宿主透明但内容区必须挡点击；面板下方空白不得挡棋盘（`test_ui_panel_click_through.gd`）；技能栏重建不能清掉悔棋；HUD 全屏层不能拦棋盘点击。
- **状态刷新**：由 `BattleScene` 在推进/行动/伤害/回合/波次/读档/演出后主动 refresh；换成新 UI 不能丢掉这些触发点。

---

## 5. 守卫与测试清单（改造时至少跑这些）

| 范围 | 关键套件（示例） |
|---|---|
| HUD 结构与布局 | `test_hud_layout.gd`、`test_ui_structure.gd`、`test_ui_panel_click_through.gd`、`test_ui_battle_scene_flow.gd` |
| 输入/选择/预判 | `test_ui_battle_click_router.gd`、`test_ui_battle_board_interaction.gd`、`test_ui_battle_selection_state.gd`、`test_ui_battle_move_range.gd`、`test_ui_battle_attack_preview.gd`、`test_ui_battle_geometry.gd`、`test_skill_aim_toggle.gd`、`test_skill_aim_target.gd`、`test_ui_battle_click_input.gd` |
| 技能栏/角色面板 | `test_ui_battle_skill_catalog.gd`、`test_ui_battle_skill_wiring.gd`、`test_character_skill_panel.gd`、`test_ui_battle_bandage.gd`、`test_splitter_ui_click.gd`、`test_anisya_maxim_ui_click.gd` |
| 顶栏/血条/行动轴/回合 | `test_ui_battle_hero_portrait.gd`、`test_ui_vitals_bars.gd`、`test_ui_hp_bar.gd`、`test_ui_shield_boss_bar.gd`、`test_ui_battle_turn_order_bar.gd`、`test_ui_battle_turn_banner.gd`、`test_ui_battle_info_panel.gd` |
| 单位/小人/状态图标 | `test_ui_battle_unit_view.gd`、`test_ui_battle_pawn_sprite.gd`、`test_ui_hp_bar.gd`、`test_enemy_intent_icon.gd` |
| 反馈/特效/时序 | `test_ui_battle_fx.gd`、`test_float_text_layer.gd`、`test_flying_effects.gd`、`test_spine_effects.gd`、`test_ui_battle_enemy_shot_timeline.gd`、`test_ui_cinematic_runner.gd`、`test_ui_cinematic_control.gd`、`test_ui_cinematic_rubber.gd` |
| 故事/对话/跳过 | `test_story_view.gd`、`test_story_dialogue_modal.gd`、`test_story_avatars.gd`、`test_story_scene.gd`、`test_story_skip_dialogue.gd`、`test_story_skip_midcombat.gd`、`test_story_skip_planner.gd`、`test_story_action_registry.gd` |
| 结算/重试/暂停/存档 | `test_battle_result.gd`、`test_battle_retry.gd`、`test_pause_menu_save.gd`、`test_save_ui_restore.gd`、`test_save_mid_battle.gd`、`test_ui_battle_undo.gd` |
| 资源目录 | `test_ui_asset_catalog.gd`（精确数量 110 key / 140 文件、45 个 `registered_only`、九宫格、sha256） |

补充：

- `test_ui_aspect.gd` 当前 `PAGES` 只包含 `studio_splash / opening_poem / home / settings / level_select / codex`，**不覆盖战斗场景**。战斗 HUD 还没有 4:3 / 5:4 / 超宽视口的同类守卫；如果改布局，需要新加战斗内分辨率守卫（或在 `test_ui_aspect` 里加战斗页，但注意战斗场景需要先装配/推进）。
- 当前全量 246 套件 / 9,801 断言 / 0 失败，`check_volumes.ps1 -Scope shared` PASS 266s。改战斗 UI 时除了本文档列出的 UI 套件，最终仍要跑全量和 shared 门禁；如果改了 `data/ui/ui_asset_catalog.json` 或共享数据，要按标准流程重签 `volume_fingerprints` 并验证 digest/flow 不变。

---

## 6. 下一步建议（按优先级）

> 尚未生成任何战斗 UI 新素材。下一对话先与用户确认风格方向和审核模式，再用 `game_material` 按清单逐项生成；不要先斩后奏，不要手拼/裁切旧图当新素材。

### 第 0 步：冻结设计方向（先做，不写代码）

- 确认战斗内 UI 的目标风格：延续局外“冰蓝玻璃/斜切”还是另立战斗主题（当前局外换皮与战斗内浅灰科技风不一致）。
- 确认首批范围：建议先做“HUD 固定层”（顶栏、行动轴、技能栏、信息面板、回合横幅、波次条、角色技能面板）与“高频图标/框体”；棋盘交互层/结算/暂停/故事后做。
- 确认审核模式与生图预算；用户之前选过自动审核，但战斗 UI 是新一轮，仍需明确。
- 输出战斗 UI 视觉规范 + 替换清单（key、路径、尺寸、九宫格、状态、是否复用、是否覆盖旧图），再开始生成。

### 第 1 步：建立战斗 UI 的素材接入面

- 在 `ui_asset_catalog.json` 中为战斗 UI 建明确的 `battle_ui` 类型键或迁移现有 `combat_ui` 键，补 provenance（job/候选/sha256）。
- 决定“保留旧文件、只换引用”还是“同名覆盖旧文件”；按 AGENTS §0.3 保留旧产物/候选，旧 `registered_only` 标签与 `test_ui_asset_catalog` 的对应断言同步更新。
- 统一入口建议：`UiStyle` 增加战斗主题 helper，或新建 `battle_style.gd` 作为唯一取图/样式入口；禁止直接路径散落（当前现状就是反例）。
- 建议第一批接入的**低风险**素材：11 个通用技能图标、4 档血条、3 个职业头像框、聊天框/剧情头像框、4 个敌人意图图标、准星、状态图标。角色技能图标与装备图标已有数据字段，可直接改 JSON 路径。每项都按 §4.3 的尺寸/契约出图。
- 小人与地图素材是“文件可换但几何风险高”，建议放到 HUD 皮肤层之后单独做一轮，不在第一批混入。

### 第 2 步：HUD 面板/皮肤层重构（中风险，需代码与守卫）

- 把 `BattleHud` 中的 `StyleBoxFlat`、字号、颜色、间距、按钮视觉提取为战斗皮肤层；保持 `BattleHud.setup/build_all/refresh_*` 对外契约和所有现有测试可读字段。
- 优先顺序建议：TopBar（头像/量表/字号）→ SkillBar/SkillSlot（槽体/图标/armed/locked/置灰）→ TurnOrderBar + RoundLabel → InfoPanel/InfoToggle → CharacterSkillPanel → TurnBanner/WaveBar/Toast → BOSS 血条（复用 HPBar 皮肤）。
- 保持：技能按钮不用 `Button.disabled`；技能栏只清自己的 SkillSlot；悔棋、CoverToggle 等外部挂件位置/保留；InfoPanel 点击穿透；HUD 不挡棋盘。
- 重跑 §5 相关套件，打印并确认无 Parse Error / 无“0 失败但场景加载失败”的假绿。

### 第 3 步：深层交互/演出/结算 UI（按需，高风险）

- 棋盘高亮/掩体/瞄准线/意图图标/区域预警：只允许改视觉参数/画法，几何与规则等价断言必须保留（R-48 等）。
- 技能槽与输入层：除非需要新增交互，否则不要改 `BattleIntents`/`TargetShotIntent`/`ClickRouter` 的语义；要改必须补真实输入测试并跑 `test_ui_battle_scene_flow` 等。
- 剧情/演出/结果/暂停/存档：先补 `test_story_*`、`test_battle_result`、`test_pause_menu_save`、`test_save_ui_restore` 的基线，再动可见层；`process_mode=ALWAYS`、暂停树、存档槽数、信号契约保持不变。
- 如果要变成局外那种“整图面板”，注意 `BattleHud` 各元素位置是 1920 基准且很多是锚点+固定 offset；需要同时设计 4:3 / 5:4 / 超宽策略，并补战斗内 aspect 守卫。

### 第 4 步：收口

- 全量 246 套件 / 9,801 断言（数字随新增测试变化）→ `check_volumes.ps1 -Scope shared` → 指纹重签/digest/flow → doc integrity → 更新 `README`、`BUILD`、`AGENTS §0.1`、`DECISIONS`、`CHANGELOG` 与主交接。
- 首轮交付建议只做“HUD 固定层 + 低风险直接素材”可验收切片；不要一次性同时改战斗逻辑、棋盘几何、剧情时序和素材管线。

---

## 7. 交接清单（给下一对话）

1. 先读本文件 §0、§4、§6，再读 `doc/选关路线按钮与UI素材集中管理_交接.md` 顶部与 §7；不要从旧 `TASKS_BATTLE.md` 的“UI-23 BLOCKED / 10 个技能按钮”直接开工。
2. 检查用户是否已给出战斗 UI 风格/审核模式/首批范围；没有就先问，尤其不要未经批准调用 `game_material` 生成新图。
3. 开工前先拍一份当前 `battle_3v3` 我方回合截图（本文截图可作 1920×1080 基线）；改名/移动 UI 节点前先看 `test_ui_structure`、`test_hud_layout`、`test_ui_panel_click_through` 的结构断言。
4. 任何素材改动必须登记 provenance 并按清单更新 `test_ui_asset_catalog`；先保留旧素材与候选，不删除。
5. 当前 HEAD 的基线与 Gitee 状态见主交接和 `doc/开幕欢迎页_Splash技术规范与素材清单.md` §9；战斗 UI 改动应单独成提交，提交正文按模板写影响层/影响卷/共享层/基线/未验证项。

## 2026-12-27 第 10 批（次级面板去圆角化）

- 用户口径：右侧栏圆角药丸/圆角矩形「AI 味」→ 统一成局外页面用的右上切角矩形（geo.sheet 语言）。
- 真实章节排查：vol1/vol2/vol3 真实战斗双面板并存（波次条 + INFO 卡片）、角色技能行、技能槽、悔棋、Toast 全部排查；发现 WaveBar 旧深色底未替换、INFO 药丸 r=999、Hediff 行 r=4、默认 Godot Button 灰底圆角 r=3。
- 已改：ChamferStyleBox（右上 45° 切角精确几何底板）统一接入 INFO 药丸 / Hediff 行 / 标题按钮 pressed / 波次条（浅玻璃 + 深蓝墨字）/ Toast / 角色技能行 + 图标按钮 / 技能槽 / 悔棋；金标新增 chamfer 段，decoupling 133→134。
- 仍未做：行动轴（TurnOrderBar）、回合/胜负横幅、任务面板与标题卡、台词框、BOSS 血条与三量表、四档血条框。

## 2026-12-27 第 11 阶段（地图战术 UI 定制化·苍星霜轨）

- 新增 doc/地图战术UI定制化_设计规范与交接.md；新增 tactical_overlay_style.gd（唯一皮肤入口，19 色/40 几何/5 素材 key，缺图安全回退 + prewarm）+ tactical_overlay_painter.gd（三层线/霜花角饰/星屑/瞄准线起点准星/冰晶箭头/霜枝角括号；缺图回退矢量）。
- board_view / cover_overlay / selection_marker / retreat_marker 迁移；aim_line / range_outline / presenter / 逻辑层零改动。
- 5 件新素材：board.corner_star / corner_bracket / aim_reticle / peek_arrow / sparkle（game_material.image，自主择优 auto_under_user_free_hand；清单 127 key / 157 文件）；实拍 doc/战斗内UI替换_第十一批_战术高亮_苍星霜轨_{3v3,vol1妖精村}_1920x1080.png。
- 守卫：test_tactical_overlay_style 16 项；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 45.5s。

## 2026-12-27 第 12 批（晨雪玻璃回合/胜负横幅 + 行动轴切角玻璃卡）

- 新素材 banner.turn_wing（job imy43abjs023e9a #0，512×128，透明霜枝星轨；auto_under_user_free_hand）；清单 128 key / 158 文件；BattleStyle catalog_keys 40。
- TurnBanner：深色条 → 晨雪玻璃右上切角横幅 + 两端翼饰（缺图回退纯玻璃条；_ready 持有贴图引用避免 draw 首次 load 占位块）；BANNER_* 6 色改晨雪调色。
- TurnOrderBar：order_* 工厂改 ChamferStyleBox（cut 8/4），浅玻璃底 / 我方霜蓝·敌方绯红·当前深金边框 / 深蓝墨 UID 条；turn_order_bar.gd 零改动。
- 实拍：doc/战斗内UI替换_第十二批_晨雪玻璃横幅_{回合,胜利}_3v3_1920x1080.png、…_晨雪玻璃横幅与行动轴_3v3_1920x1080.png。
- 守卫：decoupling 134（切角+dim+翼饰对拍）、catalog 37（158/128）、turn_order_bar 23；全量 248 套件 / 10,019 断言 / 0 失败 / WALL 46.4s。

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

---

第 11–22 批自主验收材料汇总见 doc/UI换皮自主验收清单_第十一至二十二批.md（11 个新素材、17 张实拍、验收步骤与回退方式）。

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

---

下一轮目标：UI 色块过渡与场景融合（行业调研 + 「晨雪雾化玻璃」三层表面系统提案）见 doc/UI色块过渡与场景融合_行业调研与解决方案.md。
