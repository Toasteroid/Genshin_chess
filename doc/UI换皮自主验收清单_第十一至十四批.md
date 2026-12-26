# UI 换皮自主验收清单（第 11–14 批）

> 依据用户 2026-12-27 二次授权：用户离开期间由 Agent 自主决策，尽量使用全新定制素材，保持「克制、精美、唯美」与 Galgame 设计规范；**红线：替换任何 UI 层素材不得影响战斗逻辑**；回来后统一验收。
> 本批所有新素材均由 `game_material.image` 管线整图生成（2 候选自主择优，`selection: auto_under_user_free_hand`），经预乘 Lanczos 导出；未手拼、未裁切旧图、未删除任何旧素材。

## 1. 素材总表（清单 122 → 131 key / 152 → 161 文件；新增 9 key / 9 文件）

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

所有条目已在 `game/data/ui/ui_asset_catalog.json` 登记 `provenance`（job_id / index / approved / source_sha256 / sha256 / processing / refs），并由 `test_ui_asset_catalog.gd`（37 项，161/131）与 `test_battle_ui_decoupling.gd`（135 项）守卫。

## 2. 每批改了什么（只看表现层）

- **第 11 批 · 地图战术 UI「苍星霜轨」**（`18fea38d`）：新增 `tactical_overlay_style.gd`（19 色 + 40 几何 + 5 key，缺图安全回退、prewarm 缓存）与 `tactical_overlay_painter.gd`（纯绘制三层线范围/瞄准/探身/选中角括号/格框/命中率牌）；`board_view.gd` / `cover_overlay.gd` / `selection_marker.gd` / `retreat_marker.gd` 迁移；逻辑层与 `aim_line.gd` / `range_outline.gd` / 几何判定零改动。详见 `doc/地图战术UI定制化_设计规范与交接.md`、DECISIONS 一六八。
- **第 12 批 · 晨雪玻璃回合/胜负横幅 + 行动轴**（`6dae700c`）：`turn_banner.gd` 深色直条 → 晨雪右上切角玻璃横幅 + 两端翼饰（缺图回退）；`battle_style.gd` 行动轴 `order_*` 工厂 → ChamferStyleBox 淡玻璃卡（我方霜蓝 / 敌方绯红 / 当前深金 / 深蓝墨 UID 条）；`turn_order_bar.gd` 零改动。DECISIONS 一六九。
- **第 13 批 · 任务面板 + 开场标题卡**（`23eb38c8`）：任务面板换宽幅晨雪玻璃装饰底板（深蓝墨字）；完成按钮改切角淡玻璃；开场标题卡换月夜绯红装饰底板（960×240，红色语义通过 `STORY_TITLE_BORDER` token 保留，真实点击测试仍断言红色占优）。DECISIONS 一七〇。
- **第 14 批 · Galgame 台词框换新**（`db544a8f`）：`CHAT_FRAME_KEY → dialogue.chat_frame`（九宫格 36→68）；说话人深古铜金、正文深蓝墨（新增 `STORY_TEXT_COLOR`）；ADD `STORY_SKIP_*` + `apply_story_skip_button`，SKIP 默认深色按钮 → 晨雪切角小按钮。DECISIONS 一七一。

## 3. 实拍证据（均在 `doc/`）

| 截图 | 看到什么 |
|---|---|
| `战斗内UI替换_第十一批_战术高亮_苍星霜轨_3v3_1920x1080.png` | 蓝/黄三层移动范围 + 凸角霜花 + 绿虚线射程 + 瞄准线/准星 + 探身箭头 + 选中四角括号 |
| `战斗内UI替换_第十一批_战术高亮_苍星霜轨_vol1妖精村_1920x1080.png` | 真实章节：阻挡段绯红瞄准线 + 橙色掩体叠层 + 选中括号 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅_回合_3v3_1920x1080.png` | 普通回合横幅：霜蓝边/霜蓝翼饰/深蓝墨字 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅_胜利_3v3_1920x1080.png` | 胜负横幅：深金边/金翼饰/深金「胜利」 |
| `战斗内UI替换_第十二批_晨雪玻璃横幅与行动轴_3v3_1920x1080.png` | 晨雪玻璃横幅 + 新行动轴 + 角色技能面板（**第 15 批已重拍修正翼饰预热带出的旧占位块**） |
| `战斗内UI替换_第十三批_任务面板_vol1妖精村_1920x1080.png` | 宽幅晨雪任务面板 + 切角完成按钮 |
| `战斗内UI替换_第十三批_开场标题卡_vol1妖精村_1920x1080.png` | 月夜绯红装饰标题卡（红色语义保留） |
| `战斗内UI替换_第十四批_晨雪玻璃台词框_vol1妖精村_1920x1080.png` | 晨雪玻璃台词框 + 深蓝墨正文 + 深古铜金说话人 + 晨雪 SKIP + 任务面板同屏 |

## 4. 用户验收步骤（真实入口）

1. 启动游戏 → 进入 vol1 妖精村关卡（或任意有剧情战斗）：观察开场红框标题卡（月夜绯红玻璃、红色描边、文字居中）、剧情任务面板（晨雪宽幅、深蓝墨字、切角「完成」按钮）、台词框（晨雪玻璃、深古铜金说话人、深蓝墨正文）、开发者模式下右上 SKIP（晨雪切角）。
2. 进入战斗：顶部回合横幅（普通回合蓝翼、大回合金翼、胜利金 / 失败红，停留后淡出；胜利/失败常驻）；左侧行动轴（浅玻璃切角卡、当前金框、已行动压暗、UID 深墨角标）。
3. 选中我方单位：蓝/黄移动范围（外辉光 + 主色 + 霜白内芯 + 凸角霜花 + 稀疏星屑）；选武器：绿虚线射程；悬停/选中敌人：瞄准线（通段冰蓝 / 阻挡段绯红）+ 起点霜星 + 终点冰晶准星 + 探身冰晶箭头 + 目标红框 + 命中率深蓝墨切角牌；掩体按钮：橙色虚线掩体叠层；选中的四角霜枝括号。
4. 重复命令（任意时刻可跑，最近一次全量结果：**248 套件 / 10,019 断言 / 0 失败 / WALL 45.2s**）：
   - `game/tools/run_all_tests.ps1`（全量并行）
   - `game/tools/check_volumes.ps1 -Scope shared`（章节隔离门禁，含指纹/审计/ARCH_GUARD/COMMIT_GUARD）
   - 单套件：`test_tactical_overlay_style.gd` 16、`test_battle_ui_decoupling.gd` 135、`test_ui_asset_catalog.gd` 37、`test_story_view.gd` 23、`test_objective_prompt.gd` 11、`test_story_skip_dialogue.gd` 8、`test_ui_battle_turn_order_bar.gd` 23、`test_ui_battle_scene_flow.gd` 117
   - 实拍复现：`godot --path game --resolution 1920x1080 -s res://tools/showcase/tactical_overlay_shot.gd -- --mode=chapter --level=fairy_village_01 --with-cover --out=<abs.png>`；`battle_ui_shot.gd --open-panels`；`story_ui_shot.gd --mode=objective|title`；`tactical_overlay_shot.gd --mode=3v3 --minimal --banner=turn|victory`

## 5. 红线确认

- **逻辑层零改动**：`aim_line.gd`、`range_outline.gd`、`battle_board_presenter.gd`、`battle_style.gd` 之外的脚本未引入任何战斗规则/状态写入；第 11 批改动仅 UI 层；第 12–14 批仅 `battle_style.gd` / `story_view.gd`（均为表现层）与新增素材。
- **缺图/旧素材安全**：战术高亮缺图自动回退矢量；横幅缺翼饰只画玻璃条；文案/按钮/对话行为与布局不变；旧 `button.chat_frame` 与旧配色 token 仍可回滚（`CHAT_FRAME_KEY` 一处改回）。
- **已敲定结论未推翻**：`DECISIONS.md` 既有条目保持；新增决策一六八–一七一。

## 6. 已知未验证 / 未做（留待用户决定）

- 4K / 超宽屏：横幅翼饰与文字间距、范围角饰密度、对话九宫格观感未实拍；
- 多行长台词在 204px 对话底板内、超长任务文本在装饰面板内的换行留白未逐一实拍；
- 失败横幅 / 「营救结束」未截图；命中率牌仅单测、未真实悬停敌人截图；
- 探身箭头在真实触发场景用合成坐标实拍（与真实预览共用入口）；
- BOSS 血条（HUD 顶部）/ 头顶血条 / 三量表（HP·WILL·弹匣）仍走既有 `HPBar*.png` alpha 掩膜 + `hp_bar.gdshader` 金属框体系，本轮未换；暂停/结算/存档槽为暗色遮罩语言，未换；台词立绘头像框 `button.avatar_frame_inscene` 已是现有晨雪霜环，未换；
- 所有新素材待用户回来后**统一验收**（可单件替换/删除；缺图/旧 key 可回退）。
