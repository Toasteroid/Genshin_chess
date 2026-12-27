# UI 换皮自主验收清单（第 11–22 批）

> 依据用户 2026-12-27 二次授权：用户离开期间由 Agent 自主决策，尽量使用全新定制素材，保持「克制、精美、唯美」与 Galgame 设计规范；**红线：替换任何 UI 层素材不得影响战斗逻辑**；回来后统一验收。
> 本批所有新素材均由 `game_material.image` 管线整图生成（2 候选自主择优，`selection: auto_under_user_free_hand`），经预乘 Lanczos 导出；未手拼、未裁切旧图、未删除任何旧素材。

## 1. 素材总表（清单 122 → 133 key / 152 → 163 文件；新增 11 key / 11 文件）

| 批次 | 新 key | 文件 | job / 候选 | 最终尺寸 | 使用处 / 备注 | 回退方式 |
|---|---|---|---|---|---|---|
| 11 | `board.corner_star` | `assets/ui/board/corner_star.png` | `imy42tuxje976b1` #1 | 256×256 | 范围凸角霜花星饰 + 瞄准起点霜星 | 置空贴图 → 自动回退矢量；`TacticalOverlayStyle.set_texture_override_for_tests` |
| 11 | `board.corner_bracket` | `assets/ui/board/corner_bracket.png` | `imy42tuxje976b1` #0 | 256×256 | 选中格四角霜枝括号 | 同上 |
| 11 | `board.aim_reticle` | `assets/ui/board/aim_reticle.png` | `imy42uf9xae575b` #1 | 512×512 | 瞄准终点冰晶准星（阻挡变绯红） | 同上 |
| 11 | `board.peek_arrow` | `assets/ui/board/peek_arrow.png` | `imy42uvih90d651` #0 | 256×256 | 探身射击线箭头头 | 同上 |
| 11 | `board.sparkle` | `assets/ui/board/sparkle.png` | `imy42v6cj57dbb4` #0 | 128×128 | 范围边缘稀疏星屑 | 同上 |
| 12 | `banner.turn_wing` | `assets/ui/banner/turn_wing.png` | `imy43abjs023e9a` #0 | 512×128 | 回合/胜负横幅两端霜枝星轨（右端镜像；过窄自动省略） | 缺图只画玻璃条 |
| 13 | `panel.story_objective` | `assets/ui/button/story_objective_panel.png` | `imy43jr00f76079` #1 | 512×192 | 任务提示面板底板（252×96 整图拉伸） | 替换 `STORY_OBJECTIVE_PANEL_KEY` 指向旧图/新图 |
| 13 | `panel.story_title_card` | `assets/ui/button/story_title_card.png` | `imy43iygj7ff7a4` #0 | 1024×256 | 开场红框标题卡底板（960×240 整图，保留红色语义） | 替换 `STORY_TITLE_CARD_KEY` |
| 14 | `dialogue.chat_frame` | `assets/ui/button/dialogue_chat_frame.png` | `imy43qixp4ebf99` #1 | 640×400（九宫格 68） | Galgame 台词框（旧 `button.chat_frame` 保留备用） | 把 `CHAT_FRAME_KEY` 改回 `button.chat_frame` 即可整块回滚 |
| 16 | `panel.battle_result` | `assets/ui/button/battle_result_panel.png` | `imy43wwnfa0734e` #0 | 1024×576 | 战斗结算页装饰底板（560×315 整图；晨雪玻璃 + 淡金霜线） | 替换 `RESULT_PANEL_KEY` 指向旧样式/新图 |
| 17 | `panel.vitals_plate` | `assets/ui/button/vitals_plate.png` | `imy444wjg5cf006` #1 | 1024×320 | 左上三条量表背后的晨雪玻璃窄底板（缺图自动省略） | 置空 `VitalsBars._plate_texture` 或替换 `VITALS_PLATE_KEY` |

所有条目已在 `game/data/ui/ui_asset_catalog.json` 登记 `provenance`（job_id / index / approved / source_sha256 / sha256 / processing / refs），并由 `test_ui_asset_catalog.gd`（37 项，163/133）与 `test_battle_ui_decoupling.gd`（135 项，BattleStyle 44 key）守卫。

## 2. 每批改了什么（只看表现层）

- **第 11 批 · 地图战术 UI「苍星霜轨」**（`18fea38d`）：新增 `tactical_overlay_style.gd`（19 色 + 40 几何 + 5 key，缺图安全回退、prewarm 缓存）与 `tactical_overlay_painter.gd`（纯绘制三层线范围/瞄准/探身/选中角括号/格框/命中率牌）；`board_view.gd` / `cover_overlay.gd` / `selection_marker.gd` / `retreat_marker.gd` 迁移；逻辑层与 `aim_line.gd` / `range_outline.gd` / 几何判定零改动。详见 `doc/地图战术UI定制化_设计规范与交接.md`、DECISIONS 一六八。
- **第 12 批 · 晨雪玻璃回合/胜负横幅 + 行动轴**（`6dae700c`）：`turn_banner.gd` 深色直条 → 晨雪右上切角玻璃横幅 + 两端翼饰（缺图回退）；`battle_style.gd` 行动轴 `order_*` 工厂 → ChamferStyleBox 淡玻璃卡（我方霜蓝 / 敌方绯红 / 当前深金 / 深蓝墨 UID 条）；`turn_order_bar.gd` 零改动。DECISIONS 一六九。
- **第 13 批 · 任务面板 + 开场标题卡**（`23eb38c8`）：任务面板换宽幅晨雪玻璃装饰底板（深蓝墨字）；完成按钮改切角淡玻璃；开场标题卡换月夜绯红装饰底板（960×240，红色语义通过 `STORY_TITLE_BORDER` token 保留，真实点击测试仍断言红色占优）。DECISIONS 一七〇。
- **第 14 批 · Galgame 台词框换新**（`db544a8f`）：`CHAT_FRAME_KEY → dialogue.chat_frame`（九宫格 36→68）；说话人深古铜金、正文深蓝墨（新增 `STORY_TEXT_COLOR`）；新增 `STORY_SKIP_*` + `apply_story_skip_button`，SKIP 默认深色按钮 → 晨雪切角小按钮。DECISIONS 一七一。
- **第 16 批 · 结算页 / 存档槽位选择 / 暂停菜单**：
  · `BattleResultLayer`：默认 `PanelContainer`（灰色默认主题）+ 默认 Godot 按钮 → 新增 `panel.battle_result` 晨雪玻璃 16:9 装饰底板（560×315 居中，内容边距 44/38/44/34）+ 深古铜金标题 / 深蓝墨成绩 / 次级墨蓝评价 + 主按钮「继续」深蓝墨底霜白字、次按钮「重玩」淡玻璃深墨字（均为切角玻璃三态 + focus 共用 normal）。同时修正 `PRESET_CENTER` 在 CanvasLayer 下按 0 尺寸定偏移导致面板从屏幕中心向右下长出的旧问题（显式 0.5 锚点 + ±280/±157.5 偏移）。
  · `SaveSlotPicker`：默认灰底槽位/取消按钮/输入框 → `apply_save_picker_button`（切角淡玻璃 + 深蓝墨字，槽位与取消共用）与 `apply_save_picker_name_edit`（切角淡玻璃输入框，深蓝墨字/占位/光标），信息行走 hint 样式；并修正旧版标题与「存档名」行、输入框重叠的问题（标题置顶居中 560,36 / 800×48；存档名行 y=98；槽位网格 y=160；信息行 y=540）。
  · `BattlePauseMenu`：菜单项裸白字（无底图）→ 晨雪玻璃切角按钮（`PAUSE_ITEM_*` + `apply_pause_menu_item`，`MenuBarItem` 内部标签字号 24 / 深蓝墨字 / 取消实时霜晶叠加；normal/hover/pressed/disabled/focus 五态，禁用项「帮助」灰蓝淡玻璃）；条目 id、顺序、点击信号与暂停行为零改动。DECISIONS 一七二。
- **第 17 批 · 三量表晨雪底板**（本批）：`VitalsBars` 在三条量表（HP/WILL/弹匣）与右侧数值背后绘制 `panel.vitals_plate` 晨雪玻璃窄底板（`_ready` 预热持有贴图；`_draw` 先画底板，StatBarView 子节点叠其上；缺图省略）；调色板、shader 条本体、数值颜色/位置、比例/段数逻辑零改动。DECISIONS 一七三。
- **第 18 批 · 血条 shader 晨雪玻璃轻量化改版**（本批）：`shaders/hp_bar.gdshader` 旧银色金属框/斜向高光/近黑损失区/灰护盾 → 霜白细框 + 深蓝灰外沿 + 深蓝墨损失区与空槽 + 冰银蓝护盾 + 霜绿/霜绯阵营色，填充/高光/内阴影/噪声收敛；uniform、六段口径、进度/护盾/分段/宽度/动画与逻辑零改动。无新素材（清单仍 133 key / 163 文件）。DECISIONS 一七四。
- **第 19 批 · 布局修正回归守卫**：`test_battle_result` +1（真实 ResultPanel 卡面 560×315 且中心 == 视口中心，旧 PRESET_CENTER 会红）、`test_pause_menu_save` +1（标题/NameRow/Slots/Info 四行不重叠；抓出 `_grid` 框 470 高压 Info 行 → 收紧为 348）；全量 10,021 断言。DECISIONS 一七五。
- **第 20 批 · 长文本压力实拍**（本批）：真实场景任务目标 3 行自动增高无遮挡、长台词一行排下；`story_ui_shot.gd` 新增 `--objective/--speaker/--line`；无代码/素材改动。DECISIONS 一七六。
- **第 21 批 · 有数据存档槽位溢出修复 + 未通关结算/有数据槽位实拍**（本批）：补拍未通关结算页（仅居中「重玩」）与有数据存档槽位页；发现长存档名撑宽 GridContainer 列 → 槽位按钮加 `clip_text + OVERRUN_TRIM_ELLIPSIS`（长名显示省略号、两列仍等宽、网格 660 内）；`test_pause_menu_save` 23→24（裁切省略 + Slots 宽 ≤660 守卫）。DECISIONS 一七七。
- **第 22 批 · BOSS 顶栏血条实拍**（本批）：新增 `boss_bar_shot.gd`（真实 battle_anisya_slam_ui.tscn + 探针带盾 Normal / BOSS）——顶栏仅显示 BOSS（`boss_bars=[912]`）、霜白细框 + 红色 HP 段 + 冰银蓝护盾段 + 红/银数字清晰；无代码/素材改动。DECISIONS 一七八。

## 3. 实拍证据（均在 `doc/`）

| 截图 | 看到什么 |
|---|---|
| `战斗内UI替换_第十一批_战术高亮_苍星霜轨_3v3_1920x1080.png` | 蓝/黄三层移动范围 + 凸角霜花 + 绿虚线射程 + 瞄准线/准星 + 探身箭头 + 选中四角括号 |
| `战斗内UI替换_第十一批_战术高亮_苍星霜轨_vol1妖精村_1920x1080.png` | 真实章节：阻挡段绯红瞄准线 + 橙色掩体叠层 + 选中括号 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅_回合_3v3_1920x1080.png` | 普通回合横幅：霜蓝边/霜蓝翼饰/深蓝墨字 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅_胜利_3v3_1920x1080.png` | 胜负横幅：深金边/金翼饰/深金「胜利」 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅与行动轴_3v3_1920x1080.png` | 晨雪玻璃横幅 + 新行动轴 + 角色技能面板（第 15 批已重拍修正翼饰占位块） |
| `战斗内UI替换_第十三批_任务面板_vol1妖精村_1920x1080.png` | 宽幅晨雪任务面板 + 切角完成按钮 |
| `战斗内UI替换_第十三批_开场标题卡_vol1妖精村_1920x1080.png` | 月夜绯红装饰标题卡（红色语义保留） |
| `战斗内UI替换_第十四批_晨雪玻璃台词框_vol1妖精村_1920x1080.png` | 晨雪玻璃台词框 + 深蓝墨正文 + 深古铜金说话人 + 晨雪 SKIP + 任务面板同屏 |
| `战斗内UI替换_第十六批_结算页_vol1妖精村_1920x1080.png` | 居中晨雪玻璃结算卡：深古铜金「营救成功」+ 深蓝墨成绩/评价 + 深蓝墨底「继续」/ 淡玻璃「重玩」 |
| `战斗内UI替换_第十六批_存档槽位选择_vol1妖精村_1920x1080.png` | 暗遮罩上标题居中 + 存档名切角输入框 + 10 个切角淡玻璃槽位 + 底部取消按钮（无重叠） |
| `战斗内UI替换_第十六批_暂停菜单_vol1妖精村_1920x1080.png` | 暗遮罩 + 暂停标题 + 8 个晨雪玻璃切角菜单项（禁用项灰蓝淡玻璃） |
| `战斗内UI替换_第十七批_三量表晨雪底板_3v3_1920x1080.png` | 左上三条量表背后的晨雪玻璃窄底板（右上切角 + 角饰），三条与数值清晰叠在底板上 |
| `战斗内UI替换_第十八批_晨雪玻璃血条_3v3_1920x1080.png` | 晨雪玻璃血条 shader：头顶血条 + 三量表条本体（霜白细框、柔和填充、深蓝墨损失/空槽） |
| `战斗内UI替换_第二十批_长文本任务与台词_vol1妖精村_1920x1080.png` | 长文本压力：任务目标 3 行自动增高（角饰/完成按钮无遮挡）+ 长台词在晨雪玻璃台词框内正常排布 |
| `战斗内UI替换_第二十一批_未通关结算页_vol1妖精村_1920x1080.png` | 未通关结算页：深古铜金「营救结束」+ 成绩「救出 1 名幸存者（通关需 3 名）」+ 居中单按钮「重玩」 |
| `战斗内UI替换_第二十一批_有数据存档槽位_vol1妖精村_1920x1080.png` | 有数据存档槽位：三条已存数据 + 7 空槽，长存档名/长章节名省略号裁切不溢出、两列等宽 |
| `战斗内UI替换_第二十二批_BOSS顶栏与护盾血条_测试场景_1920x1080.png` | BOSS 顶栏血条（真实场景探针）：霜白细框、红色 HP 段 + 冰银蓝护盾段、红/银数字 `30/30 8/8`；棋盘头顶不重复画 BOSS 条 |

## 4. 用户验收步骤（真实入口）

1. 启动游戏 → 进入 vol1 妖精村关卡（或任意有剧情战斗）：观察开场红框标题卡（月夜绯红玻璃、红色描边、文字居中）、剧情任务面板（晨雪宽幅、深蓝墨字、切角「完成」按钮）、台词框（晨雪玻璃、深古铜金说话人、深蓝墨正文）、开发者模式下右上 SKIP（晨雪切角）。
2. 进入战斗：顶部回合横幅（普通回合蓝翼、大回合金翼、胜利金 / 失败红，停留后淡出；胜利/失败常驻）；左侧行动轴（浅玻璃切角卡、当前金框、已行动压暗、UID 深墨角标）。
3. 选中我方单位：蓝/黄移动范围（外辉光 + 主色 + 霜白内芯 + 凸角霜花 + 稀疏星屑）；选武器：绿虚线射程；悬停/选中敌人：瞄准线（通段冰蓝 / 阻挡段绯红）+ 起点霜星 + 终点冰晶准星 + 探身冰晶箭头 + 目标红框 + 命中率深蓝墨切角牌；掩体按钮：橙色虚线掩体叠层；选中的四角霜枝括号。
4. 结算/暂停/存档：击败关卡（或按测试路径）看居中结算卡与双按钮；按 ESC 看暂停菜单项与禁用项；暂停里点「保存」看存档槽位选择（槽位/取消/输入框/标题不重叠）；点击槽位与取消仍按原信号工作。
5. 重复命令（任意时刻可跑，最近一次全量结果：**251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**）：
   - `game/tools/run_all_tests.ps1`（全量并行）
   - `game/tools/check_volumes.ps1 -Scope shared`（章节隔离门禁，含指纹/审计/ARCH_GUARD/COMMIT_GUARD）
   - 单套件：`test_tactical_overlay_style.gd` 16、`test_battle_ui_decoupling.gd` 135、`test_ui_asset_catalog.gd` 37、`test_story_view.gd` 23、`test_objective_prompt.gd` 11、`test_story_skip_dialogue.gd` 8、`test_ui_battle_turn_order_bar.gd` 23、`test_ui_battle_scene_flow.gd` 117、`test_battle_result.gd` 30（含结算卡居中布局断言）、`test_pause_menu_save.gd` 24（含槽位页四行不重叠 + 长名裁切省略断言）、`test_save_ui_restore.gd` 24、`test_level_clear_rule.gd` 45、`test_ui_vitals_bars.gd` 13
   - 实拍复现：`godot --path game --resolution 1920x1080 -s res://tools/showcase/tactical_overlay_shot.gd -- --mode=chapter --level=fairy_village_01 --with-cover --out=<abs.png>`；`battle_ui_shot.gd --open-panels`；`story_ui_shot.gd --mode=objective|title`；`tactical_overlay_shot.gd --mode=3v3 --minimal --banner=turn|victory`；`overlay_ui_shot.gd --mode=result|result_fail|picker|picker_filled|pause`；`boss_bar_shot.gd`；`tactical_overlay_shot.gd --mode=3v3 --minimal`；`story_ui_shot.gd --mode=objective --objective=<长文本> --line=<长文本>`

## 5. 红线确认

- **逻辑层零改动**：`aim_line.gd`、`range_outline.gd`、`battle_board_presenter.gd` 及所有 `scripts/core/`、`scripts/systems/` 未改；第 11 批仅 UI 层；第 12–18 批仅 `battle_style.gd` / `story_view.gd` / `battle_result_layer.gd` / `save_slot_picker.gd` / `pause_menu.gd` / `vitals_bars.gd` / `shaders/hp_bar.gdshader` 等表现层与新增素材；结算/存档/暂停的按钮信号、槽位编号、item_ids、暂停状态机均不变。
- **缺图/旧素材安全**：战术高亮缺图自动回退矢量；横幅缺翼饰只画玻璃条；任务/标题/结算/台词底板即使用新 key（旧 key/旧图仍保留可回滚）；对话/标题/结算文案与行为不变。
- **已敲定结论未推翻**：`DECISIONS.md` 既有条目保持；新增决策 一六八–一七八。

## 6. 已知未验证 / 未做（留待用户决定）

- 4K / 超宽屏：横幅翼饰与文字间距、范围角饰密度、对话九宫格、结算卡/存档页在 16:10/21:9 下观感未实拍（存档槽位与暂停菜单沿用绝对像素定位，超宽屏未专门适配）；
- 多行长台词/超长任务文本已在 1920×1080 实拍（第 20 批，目标 3 行自动增高、长台词一行排下）；>4 行超长台词未实拍；
- 失败横幅未截图；未通关结算页已实拍（第 21 批，走 show_result(1,…) 真实表现入口，未跑真实打输流程）；命中率牌仅单测、未真实悬停敌人截图；
- 探身箭头在真实触发场景用合成坐标实拍（与真实预览共用入口）；
- BOSS 血条（HUD 顶部）/ 头顶血条与三量表条本体仍走既有 `HPBar*.png` alpha 掩膜 + `hp_bar.gdshader` 体系：第 17 批加三量表晨雪底板，第 18 批把 shader 质感改为晨雪玻璃（霜白细框/深蓝墨损失/冰银蓝护盾）；BOSS 顶栏条未单独截图；存档槽位页是暗色遮罩 + 新切角按钮（未另生成整页背景）；台词立绘头像框 `button.avatar_frame_inscene` 已是现有晨雪霜环，未换；
- 所有新素材待用户回来后**统一验收**（可单件替换/删除；缺图/旧 key 可回退）。

## 8. 边缘问题修复轮补充验收（2026-12-27，不在第 11–22 批内）

- **头像自动裁切（DECISIONS 一七九）**：重裁 19 张 avatar_pic + 24 张 avatar_circle（头部检测算法；旧头像备份 `_vendor/avatar_before_head_crop/`）；对比图 `doc/头像自动裁切_修正前后对比.png`，实拍 `doc/头像自动裁切_行动轴与HUD实拍_3v3_1920x1080.png`；新增 `test_avatar_head_crop` 13 项。
- **敌人技能统一默认图标（DECISIONS 一八〇）**：`kit.icon.enemy_skill_default`（job `imy4gi6y0fd2720` #1，256×256）→ 清单 **173 key / 203 文件**；图鉴敌人页实拍 `doc/敌人技能默认图标_图鉴敌人页_1920x1080.png`；新增 `test_enemy_default_skill_icon` 6 项。
- **问题 (3) 开放性方案**：`doc/UI色块过渡与场景融合_行业调研与解决方案.md` §7（路线 A/B/C + 5 个待决问题），下一轮实施。

### 8.1 头像裁切回修（用户附图：ghost/mutant 圆头像仍偏，2026-12-27）

- ghost：YOLO 多候选改按头部中心 y 最靠上（选中头盔而非毛领）；mutant：检测器全部失败/误检 → 人工复核覆盖 [825,370,260,340]（method manual_override_reviewed + reviewed/note 入库）。
- 重跑 19 pic + 24 circle（仅 ghost/mutant 4 张变化）；全量输出 YOLO 复检除 mutant 人工覆盖外头部均居中；test_avatar_head_crop 13 项。
- 新实拍：doc/头像裁切回修_图鉴敌人_fatui_ghost_1920x1080.png、doc/头像裁切回修_图鉴敌人_fatui_mutant_1920x1080.png；对比 sheet doc/头像自动裁切_修正前后对比.png 已更新。
- 门禁：251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s。详见 DECISIONS 一八一。

### 8.2 局内玻璃试点（花边包线 + Apple 式凸起模糊；技能条 + 任务面板，2026-12-27）

- 用户两轮提问确认：长方形框 + 缠绕花边/少量冰晶、内部全透明；固定尺寸整图；技能条 4:1 大画布细长条裁透明边缩 1904×92；任务面板 252×140 且运行时固定高度 140；候选 A+A 经用户选定。
- 已接入：技能条/任务面板保留花边 StyleBox + `BattleGlass` 玻璃背景（BackBufferCopy + 13-tap 真背景模糊 + SDF 折射/内沿高光）；旧白底素材备份 `_rollback/battle_ui_before_liquid_glass_2026-12-27/`；遮罩/meta 在 `game/data/ui/glass_masks/`。
- 实拍：`doc/局内玻璃材质_调研/实装_特训_技能条与任务面板_1920x1080.png`、`实装_3v3_技能条_1920x1080.png`、`实装_特训_超宽2560x1080.png`；调研/方案 `doc/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md`。
- 测试：`test_battle_glass` 12、`test_ui_asset_catalog` 38、`test_objective_prompt` 11、`test_story_view` 23、`test_ui_hud_layout` 26、`test_ui_aspect` 104、`test_battle_ui_decoupling` 135、`test_ui_battle_scene_flow` 117；全量 251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s。
- 待办：其余局内白底件迁移、GL 性能实测、超宽 2560 专用技能条整图、4 档宽高比逐档实拍。详见 DECISIONS 一八四。

### 8.3 深色玻璃接入（沃雅妮莎线已接入；薇斯纳/奥黛塔线储备，2026-12-27）

- 用户提问选定三线深色：沃雅妮莎=夜渊霜蓝 / 薇斯纳=暗林苔绿 / 奥黛塔=暮紫星轨；先接入沃雅妮莎线（技能条 A + 任务面板 A），另两线各 2 件储备。
- 接入：技能条固定 1024×160 不拉伸（图标行 946×50 居中、预留约 5 个额外技能位、悔棋 50×50、掩体边界移右下角）；任务面板 252×140 固定高度、文字/按钮距花边内沿 ≥10px 安全区、长文本自动缩字号；两件均深色花边 + 深色玻璃 + 星白文字；素材四周透明留边 8px、最外 1px alpha=0。
- 储备：`assets/ui/button/lines/{vesna,odette}/` + `data/ui/glass_masks/lines/`，catalog 新增 4 key（138 key/168 文件）；`BattleStyle` 已有三线映射与 `BattleScene` 按 campaign 节点 line 切换（现三关均 vodyanitsa）。
- 旧浅色试点备份 `_rollback/battle_ui_before_dark_glass_2026-12-27/`；实拍本地留档 `_vendor/glass_evidence/实装_深色_*`（1920×1080 特训/3v3、超宽 2560×1080、4:3 1024×768、长文本+完成按钮）。
- 测试：`test_battle_glass` 16、`test_ui_asset_catalog` 39、`test_battle_ui_decoupling` 135、`test_story_view` 23、`test_objective_prompt` 11、`test_ui_hud_layout` 26、`test_hud_layout` 22、`test_ui_battle_undo` 35；全量 251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s。
- 待办：其余局内浅色件逐批迁移并同步做三线素材；GL 性能实测；薇斯纳/奥黛塔线真实关卡接入与实拍；长文本缩到 11px 的可读性验收。详见 DECISIONS 一八六。

### 8.3.1 第二轮修正（浅烟玻璃 + 边缘补洞，2026-12-27）

- 用户反馈：内部填充太深；边缘有明显未填充部位；要求填充更轻更浅更透明（增加容错），并改进填充算法、联网调研固化文档。
- 填充算法：`ui_glass_mask.py` 轮廓 `binary_fill_holes` 补洞（封闭镂空小孔并入填充，R/SDF 基于补洞轮廓）；6 张素材重导，补洞 59–99 处（395–4349px）；自测 10 项；文档 §11 + 参考 SciPy/OpenCV/火山引擎/Apple Liquid Glass。
- 浅烟玻璃：三线 tint 提亮、`tint_strength 0.32 / glass_floor 0.18(+卡面 0.03) / dimming 0.02`，有效着色约 44%（旧 78%，约 64% 背景可见）；技能槽/完成按钮三态同步提亮降 alpha；星白文字加深墨描影。
- 守卫/验证：`test_battle_glass` 16 项更新并全绿（meta 补洞字段 / 三线浅色透明阈值 / 文字描影）；相关 8 套件 258 项 0 失败；全量按用户指示暂缓重跑（上轮 251/10,059/0/55.9s）；`volume_fingerprints.json` 已重签；实拍 `_vendor/glass_evidence/实装_浅烟玻璃_*`（本地留档）。

### 8.4 局内战斗 UI 深色三线迁移全量整合（2026-12-27 目标轮 3）

- 17 类素材（第一批 7 面板/卡片 + 第二批 10 台词/标题/头像框/开关/翼饰）×3 线 =51 张全部迁入正式路径；catalog 173 key/203 文件（16 覆盖项含 previous_sha、`panel.wave_bar` 新 key、34 变体 key `reserved_for_line`）。
- `BattleStyle.line_asset_key` 接入全部 17 类访问器；`wave_bar.gd` 使用生成底板（`_ready` 预热修复白块）；HUD/角色技能面板/INFO/行动轴/回合胜负横幅/波次/剧本文本/标题/SKIP/存档槽位/暂停/结算全量深色 token；文字星白 + 深墨描影。
- 不迁移（底层公用）：`board.*` 战术高亮 5 件与黄蓝红绿边界/探身线、HP 条/BOSS 条及 shader、意图/状态/技能/准星/护甲/悔棋图标、内容美术、旧 chat_frame。
- 测试：`test_ui_asset_catalog` 40、`test_battle_glass` 17、`test_battle_ui_decoupling` 135、`test_hud_layout` 22 等；全量 **251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**；volume_fingerprints 重签。
- 实拍本地留档 `_vendor/glass_evidence/实装_三线迁移_*`：特训 1920×1080 / 超宽 2560×1080 / 4:3 1024×768、3v3 面板、暂停、结算、存档槽位、开场标题卡、对话与任务、总览；波次条白块经预热修复并复拍确认。
- 未验证：GL 性能未测；薇斯纳/奥黛塔无真实关卡（按线取图由 17 项检查覆盖）；5:4 未单独截图（自动化 `test_ui_aspect` 104 项通过）。

### 8.5 大面积局内面板/对话框动态玻璃（2026-12-27 目标轮 4）

- 口径：大面积组件（不含横幅）与对话框半透明+模糊，复用底边技能栏方法；小图标/胶囊/小方框不做。范围：角色技能面板、INFO 三卡、结算底板、台词框 + 三量表底板 + 波次条；开场标题卡不做；台词框保持全宽贴底九宫格。
- 素材：8 类×3 线=24 张透明内区花边框重新走 game_material（中空透明候选；中心/最外 1px alpha=0、留边 8px）；固定 4 类带 `ui_glass_export` 遮罩（角色技能面板 500×520 九宫格 70、结算底板 560×315、三量表 286×90、波次条 252×60）；INFO 三卡与台词框用运行时解析圆角遮罩（`rect_mode=1`，inset/radius 10/18 与 12/22）。
- 接入：BattleGlass shader/模块扩展解析圆角 SDF；CharacterSkillPanel、BattleResultLayer(ResultGlassHost 在面板之前)、BattleInfoPanel(InfoGlassCard holder)、BattleHud(VitalsGlassHost 在三量表之前)+VitalsBars.plate_rect_for、WaveBar、StoryView._chat 全部接入；PanelContainer 不自挂子节点；旧 baked 24 张备份 `_rollback/battle_ui_before_dynamic_glass_2026-12-27/`。
- 守卫：`test_battle_glass` 23 项、`test_ui_asset_catalog` 40 项、相关面板/INFO/结算/三量表/剧情/宽高比/布局套件全绿；全量 **251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**；volume_fingerprints 重签。
- 实拍本地留档 `_vendor/glass_evidence/实装_动态玻璃_*`：特训 1920×1080/2560×1080/1024×768、3v3 面板、结算页、对话与任务、总览；`动态玻璃花边候选_*.png`、`动态玻璃花边选定三线素材.png`。
- 未验证：GL 性能未测；薇斯纳/奥黛塔无真实关卡未实拍（自动化覆盖）；解析圆角为近似内区可后续微调；标题卡/横幅/开关/头像框/小图标按口径保持 baked。

### 8.6 目标轮 5 两处修复（波次条文字安全区 / 退役旧 CorpseView）

- 波次条：`wave_bar.gd` 文字改 PAD_X=24、标题基线 30/字号 17、副文基线 42/字号 11，落在生成花边框内沿安全区（mask SDF≥5 约 x18..233/y16..44）；`test_battle_glass` 24 项（旧 PAD=10/18/12 会红）；特写 `_vendor/glass_evidence/修复_波次条文字_特写.png`。
- 阵亡多余下层叉：删除旧 `corpse_view.gd`（暗块+cell 中心红叉）与 `BattleScene.corpse_view` 成员/创建/sync；阵亡只由 UnitView 画「压暗躯体+身上红叉」；`session.corpses` 逻辑数据与规则保留；`test_selection_marker_layer` 8 项；实拍 `_vendor/glass_evidence/修复_阵亡单叉_1920x1080.png`。
- 全量 **251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**；volume_fingerprints 重签；相关套件 battle_scene_model 52、level_clear_rule 45、control_corpses 23、headhunt_corpse_target 7、ui_battle_scene_flow 117 全绿。

### 8.7 目标轮 6 波次条放大 1.5×（治本：文字四周留白）

- 用户反馈上轮只挪文字治标不治本：波次条 252×60 → **378×90**（1.5×），三线重新走 game_material 生成 378×90 透明内区花边框 + 标准遮罩（vody A imy4na909af3e54#0 / vesna B imy4na90ta411bc#1 / odette B imy4na913492e47#1；中空透明）；旧 252×60 备份 `_rollback/battle_ui_before_wavebar_enlarge_2026-12-27/`；catalog wave_bar 三线更新（173 key/203 文件不变）。
- 文字恢复标题 18/副文 12、PAD_X=46、基线 41/59（视觉距花边四周约 23–38px，右侧留白充足）；BattleHud 波次条右 -24/底 186、left=-402/top=96，与任务面板保留 10px 间距；4:3 不冲突。
- 守卫：test_battle_glass 24（378×90 + 文字安全区左≥38/右≤330/上沿≥24/下沿≤66/基线范围）、test_ui_asset_catalog 40（wave_bar 378×90 provenance/mask）、test_ui_hud_layout 26；全量 **251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**；volume_fingerprints 重签。
- 实拍：`_vendor/glass_evidence/修复_波次条文字_特写.png`、`修复_波次条文字_1920x1080.png`、`修复_波次条文字_4x3_1024x768.png`、`波次条放大候选_3线.png`。

### 8.7 选人/出击准备页重制（2026-12-27 目标轮 7；五页全部落地）

- 用户审核：方案预览（`game/tools/showcase/party_select_preview.gd` + `_vendor/glass_evidence/选人调查/选人重构预览_*`）5 项全部通过；追加口径：所有圆角矩形改方角 + 右上切角；必须预留自由选人接口（底部提示「自由选人模式」/允许多选/选中卡右上角对勾；可先不实现）。
- 实装：`party_select_page.gd`（775 行）重写为雪湖背景 + `geo.sheet` + 左标题栏 + `ScreenFrostFrame`；3 列 196×236 右上切角卡 + 空槽；`kit.codex_dossier` 卷宗 + 560×620 内滚区 + kit 滚动条；切角浅玻璃选择器 + 浅玻璃 PopupMenu；4 分段页签 + 信息片；立绘覆盖 622 宽（间隙 16）+ 574×518 托板；`kit.warning_strip` + `kit.modal_panel_danger` 900×482；拆出 `party_select_style/widgets/detail/empty_slot/title_rail/footer/art_overlay/briefing_overlay.gd` 表现层组件；退役旧深色 `fill_detail`/`_make_weapon_row`/`_build_avatar_fallback` 等死代码。
- 自由选人接口：`set_free_selection_available` / `is_free_selection_available` / `is_free_selection_mode` / `free_selection_candidates` / `free_selection_max` / `free_selection_selected` / `free_selection_hint_text`；默认关闭；候选空回退 `PartyBuilder.selectable`；上限/非法候选 Reject + HUD 双通道；选中对勾 `FreeSelectCheck`（`kit.icon.check`）；勾选与固定名单不一致时 `_build_party_members` 拒绝并留痕；状态为页面本地表现状态（STATE_OWNERS 已登记）。
- 数据：`PartyBuilder.default_loadout_of/default_weapon_of` 清理 JSON null → 空串（不再写出 `<null>`）。
- 测试：`test_party_select_page` 51→81（真实像素点击卡片/页签/自由选人多选、立绘 622 + 间隙 16、切角选择器/PopupMenu 主题、分段页签、null 空串、接口全部守卫）；`test_party_builder` 21→23；`test_vol3_difficulty_ui` 69；`test_vol3_click_flow` 23（真实点击简报开关）；`test_ui_aspect` 104；`test_dev_items` 15。
- 全量 `run_all_tests.ps1` **251 套件 / 10,101 断言 / 0 失败 / WALL 56s**；`check_volumes.ps1 -Scope shared` PASS（章节审计 0 违规、四卷指纹一致、WALL 53.3s）；零新增/改动素材，catalog 173 key/203 文件不变，指纹未重签。
- 实拍 `_vendor/glass_evidence/选人调查/选人实装_*`（妖精村/高难度/敌情简报/立绘/自由选人模式/配装下拉/4:3/超宽/总览）；方案预览与现状对照保留。文档：`doc/选人页面UI改造_调查与方案预览.md` §6、`doc/局外UI定制资产目标清单.md` §5.19、CHANGELOG/DECISIONS 一九四/STATE_OWNERS 同步。
- 未做：自由选人真实业务（候选池数据/关卡配置/队伍构建/存档请求）与专属新背景（复用雪湖）；立绘仍仅 3 名角色有原图。

### 8.8 火/雷元素图标补齐（2026-12-27，选人页后续修复）

- 用户报障：火元素角色无图标。核对 5 元素只缺火、雷；用户批准补齐并选自动审核。
- 素材：game_material 新生成并 auto 审核（job `imy4p8ty90c95bf` 火 / `imy4p8tzf4e2c57` 雷，各 #0，参考现有冰/水/风图标）；本地裁 alpha 边+预乘缩放至 128×128（内容最大边 108）；入库 `ui_icon_element_fire.png` / `ui_icon_element_thunder.png` + `.import`。
- 代码：`UiStyle.ELEMENT_ICON_KEYS` 补齐 fire/thunder（5 元素图标齐全；选人页/图鉴元素胶囊统一获取）。
- catalog：175 key / 205 文件（新增 2 key + provenance：selection=auto / job / 源 sha / 入库 sha / 裁剪框）；`test_ui_asset_catalog` 40→42；`volume_fingerprints.json` 重签（shared 新增 PNG）。
- 验证：全量 **251 套件 / 10,103 断言 / 0 失败 / WALL 56.9s**；`check_volumes.ps1 -Scope shared` PASS（章节审计 0 违规、四卷指纹一致、ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0）；实拍 `修复_火雷元素图标_1920x1080.png`、`元素图标_补齐总览.png`。

### 8.9 草/岩元素后备图标（2026-12-27，7 元素齐全）

- 用户补充草、岩两个缺失元素，「先生成后备着，等出对应角色后直接接入即可」；沿用自动审核。
- 素材：game_material 生成 `kit.icon.element_grass`（job `imy4pgsor31f8fe` #0）/ `element_rock`（job `imy4pgsovf15a15` #0），参考现有 5 张图标；加工到 128×128（内容最大边 108）入库 + `.import`。
- 预接入：`UiStyle.ELEMENT_COLORS/ELEMENT_NAMES/ELEMENT_ICON_KEYS` 补齐 grass/rock（草 #8fd36b / 岩 #e3b45f）；未来单位 `element=grass/rock` 自动带名称/颜色/图标。
- catalog 177 key / 207 文件；`test_ui_asset_catalog` 42 项（7 元素齐全 + 草/岩 provenance）；`volume_fingerprints.json` 重签。
- 全量 **251 套件 / 10,103 断言 / 0 失败 / WALL 55.9s**；`check_volumes.ps1 -Scope shared` PASS（四卷指纹一致、ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0）；实拍 `元素图标_七元素_总览.png`。

---

## 十一、收尾：已完成 UI 部分（2026-12-27）

- **结论**：UI 部分全部完成，下一会话不再做 UI 换皮/补图（除用户另行点名的新需求）。局外 7 页（欢迎/Splash/诗篇、主页、选关、继续游戏、设置、图鉴、选人/出击准备）全部按晨雪玻璃/星序索引/对角切角体系改版；局内战斗 UI 完成皮肤解耦、深色三线迁移（17 类×3 线=51 张）、动态玻璃（8 类×3 线=24 张）、波次条 1.5× + 文字安全区、阵亡单叉修复。
- **最后一个页面（选人/出击准备，2026-12-27）**：`party_select_page.gd` 重写为整页 `kit.background.level_select` + `geo.sheet` 1728×920 + 左标题栏 + `ScreenFrostFrame`；3 列 196×236 右上切角卡 + 空槽；右侧 `kit.codex_dossier` 卷宗（560×620 内滚区 + kit 滚动条）；切角选择器 + 浅玻璃 PopupMenu；4 分段页签 + 信息片；立绘覆盖名单区 622 宽（间隙 16）；高难度 `kit.warning_strip` + `kit.modal_panel_danger`；**自由选人接口预留（默认关闭）**：`set_free_selection_available(...)`、底部「自由选人模式」提示、多选、选中卡右上角 `kit.icon.check` 对勾、上限 Reject/HUD 双通道、未接队伍构建时出击明确拒绝；明细见 `doc/选人页面UI改造_调查与方案预览.md` §6 / DECISIONS 一九四。
- **元素图标（2026-12-27）**：7 种齐全（冰/水/风/火/雷/草/岩）。火/雷（DECISIONS 一九五）与草/岩后备（一九六）均走 `game_material.image` 自动审核；草/岩已在 `UiStyle.ELEMENT_COLORS/ELEMENT_NAMES/ELEMENT_ICON_KEYS` 预接（草 #8fd36b / 岩 #e3b45f），出对应角色写 `element=grass/rock` 即用。
- **当前基线**：全量 **251 套件 / 10,103 断言 / 0 失败 / WALL ~56s**；`check_volumes.ps1 -Scope shared` PASS（章节审计 0 违规、四卷指纹一致、ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0）；素材清单 **177 key / 207 文件**，`test_ui_asset_catalog` 42 项；`test_party_select_page` 81、`test_party_builder` 23、`test_vol3_difficulty_ui` 69、`test_vol3_click_flow` 23、`test_ui_aspect` 104、`test_battle_glass` 24、`test_ui_battle_decoupling` 135、`test_dev_items` 15。
- **收尾清理**：按仓库「真机截图不入库」约定删除 `doc/` 下全部测试/预览截图（70 个 tracked PNG）、`_vendor/glass_evidence/`、`_vendor/avatar_head_preview/`、`_vendor/preview_*.png`、临时探针 `game/tests/_tmp_codex_preview_v7.gd`、`__pycache__`、`game/tools/tests/_editor_*.png` 与 `recover_preview2.js`；`game/assets/` 正式资产、`backgrounds/`、`textures/` 等外部素材源、`_vendor` 源/参考资产与 `_rollback` 备份未动。
- **文档**：`doc/战斗内UI改造_现状调查与交接.md` §0.0（交接结论）、`doc/20261130_2251/README.md`、`doc/UI_Galgame风格基准与苍星冰花设计规范.md`、`doc/UI资产盘点与冰雪主题替换清单.md`、`doc/局外UI定制资产目标清单.md`、根 `README.md` 全部同步；历史文档中失效的截图链接已移除或改为文字说明（全仓库 Markdown 图片链接断链 0）。
- **下一会话（非 UI）**：第三关（防御/生存型）内容与选关流程图扩展；剧本时间轴编辑；读档精确到台词；音效/BGM 补全；自由选人真实业务（候选池/关卡配置/队伍构建/存档请求，接口已留，默认关闭）。
