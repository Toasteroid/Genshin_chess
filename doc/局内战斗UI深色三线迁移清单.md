# 局内战斗 UI 深色三线迁移清单（2026-12-27，目标轮）

> 目标：把**局内战斗 UI** 剩余浅色素材全部迁移为「按角色线换色 + 深色协调 + 花边纤细克制」的三线素材（沃雅妮莎=夜渊霜蓝 / 薇斯纳=暗林苔绿 / 奥黛塔=暮紫星轨）。
> 红线：只改表现层/素材，不碰战斗逻辑、状态所有者与数据面；以下“不迁移”项是底层公用的战斗语义素材，用户明确要求保留。

## 0. 三条角色线色板（沿用 §9/§11）

| 线 | 花边/高光/暗部/点睛 | 浅烟玻璃 tint | 文本 |
|---|---|---|---|
| 沃雅妮莎 · 夜渊霜蓝 | `#B9D3E8` / `#43647F` / `#F4FBFF` / `#7FD4FF`（冰晶 `#C8F2EF`） | `#406B8F` | 星白 `#F4FBFF` |
| 薇斯纳 · 暗林苔绿 | `#A9C9B4` / `#4F6F5B` / `#E6F4EA` / `#6FE0B0`（冰晶 `#C8F2EF`） | `#3D6B57` | `#EAF5EE` |
| 奥黛塔 · 暮紫星轨 | `#B8A8E0` / `#5E4E8A` / `#EFE9FF` / `#C78BFF`（冰晶 `#BAC9FF`） | `#5C4A80` | `#F3EFFF` |

- 配色原则：**深色渐变花边 + 浅烟玻璃内填（更轻、更浅、更透明）+ 星白文字/深墨描影**；不得回到近黑不透明内填。
- 造型原则（用户本轮指示）：**克制、纤细**。花边只做最外一圈细藤/细线，少量小冰晶（每件约 4–8 颗）；不要厚重雕花、大面积冰晶、夸张羽翼或粗倒角；四边中段保持干净留白。
- 底边共用语义色（危险红、阵营红/蓝、黄蓝红绿边界线等）不在本次迁移内。

## 1. 已经迁移（深色 + 三线就绪）

| 项 | key / 文件 | 状态 |
|---|---|---|
| 技能条底板（BattleGlass 透明花边 + 补洞遮罩 + 浅烟玻璃） | `button.hud_skill_strip` + `.vesna/.odette` | ✅ 已接入（默认沃雅妮莎；两线储备） |
| 任务面板（同上；固定 140、自动缩字号） | `panel.story_objective` + `.vesna/.odette` | ✅ 已接入 |
| 技能槽 / 悔棋 / 任务「完成」按钮三态、任务正文/按钮文字与描影 | BattleStyle `chamfer.slot` / `story_view.objective_button` / `apply_*` | ✅ 深色 token（随线） |

## 2. 待迁移美术素材（每条线各 1 套 → 共 17 类 × 3 线 = 51 张）

> 命名/存放约定：现行沃雅妮莎用原 key 路径（覆盖前先备份旧浅色素材到 `_rollback/`）；薇斯纳/奥黛塔用 `game/assets/ui/button/lines/{vesna,odette}/<原名>.png` 与对应 catalog 变体 key（`<key>.vesna/.odette`）。新增 key 同规则（基础路径 + 两线变体）。九宫格边距沿用旧值；整图/九宫格均按目标尺寸导出并留透明安全边 8px（接入时重测实际绘制边距）。每件 2 候选由 Agent 按“克制纤细”自选（用户授权自行判断），provenance 记录候选、job、裁切与 sha；旧浅色素材保留回滚。

### 2.1 HUD 面板/卡片（第一批）

| # | 组件 | key | 目标尺寸 / 九宫格 | 迁移方式 | 状态 |
|---|---|---|---|---|---|
| 1 | 左上三量表底板（HP/WILL/弹匣后） | `panel.vitals_plate` | 1024×320 整图缩放（显示约 312×74） | 生成三线浅烟玻璃细花边整图 | ✅ 已接入（三线） |
| 2 | 右上波次条（新增底板素材） | `panel.wave_bar`（新） | 512×128 整图（显示 252×60；替换自绘切角底） | 生成三线深色浅烟玻璃切角/细花边条；文字 token 深色化 | ✅ 已接入（三线） |
| 3 | 左下角色技能面板 | `button.panel_character_skill` | 512×512，九宫格边距 70 | 生成三线深色浅烟玻璃面板（四角细花边，中段干净可拉伸） | ✅ 已接入（三线） |
| 4 | 右侧 INFO：战斗信息卡 | `button.panel_info_battle` | 512×128 整图 | 生成三线深色浅烟玻璃卡片 | ✅ 已接入（三线） |
| 5 | 右侧 INFO：单位卡 | `button.panel_info_unit` | 256×256，九宫格边距 35 | 生成三线深色浅烟玻璃卡片 | ✅ 已接入（三线） |
| 6 | 右侧 INFO：开火预判卡 | `button.panel_info_preview` | 512×256 整图 | 生成三线深色浅烟玻璃卡片 | ✅ 已接入（三线） |
| 7 | 结算页底板 | `panel.battle_result` | 1024×576，显示 560×315 | 生成三线深色浅烟玻璃细花边底板 | ✅ 已接入（三线） |

### 2.2 剧情/头像框/横幅/按钮（后续批）

| # | 组件 | key | 目标尺寸 / 九宫格 | 迁移方式 | 状态 |
|---|---|---|---|---|---|
| 8 | Galgame 台词框 | `dialogue.chat_frame` | 640×400，九宫格 68 | 生成三线深色浅烟玻璃台词框，四边中段干净、保留 68 安全边 | ✅ 已接入（三线） |
| 9 | 剧情头像框 | `button.avatar_frame_inscene` | 227×227 | 生成三线深色细花边圆形/椭圆头像框（中央透明） | ✅ 已接入（三线） |
| 10 | 角色头像框·盾 | `button.avatar_frame_shield` | 256×256 | 生成三线深色细框（顶部圆拱/盾形轮廓，中央透明） | ✅ 已接入（三线） |
| 11 | 角色头像框·突击 | `button.avatar_frame_strike` | 256×256 | 生成三线深色细框（顶部菱形/尖冠轮廓，中央透明） | ✅ 已接入（三线） |
| 12 | 角色头像框·支援 | `button.avatar_frame_support` | 256×256 | 生成三线深色细框（顶部圆弧/环冠轮廓，中央透明） | ✅ 已接入（三线） |
| 13 | 开场标题卡 | `panel.story_title_card` | 1024×256，显示 960×240 | 生成三线深色标题卡：**保留深绯红语义** + 线色花边/冰晶，文字暖白 | ✅ 已接入（三线） |
| 14 | HUD 技能面板开关 | `button.hud_skill_toggle` | 256×256（显示约 68×76） | 生成三线深色细花边按钮（2:1 内构图，容文本） | ✅ 已接入（三线） |
| 15 | HUD INFO 开关 | `button.hud_info_toggle` | 256×256（显示约 36×56） | 生成三线深色细花边按钮 | ✅ 已接入（三线） |
| 16 | HUD 掩体边界开关 | `button.hud_cover_toggle` | 512×128（显示 156×36） | 生成三线深色细花边横向按钮 | ✅ 已接入（三线） |
| 17 | 回合/胜负横幅翼饰 | `banner.turn_wing` | 512×128 透明翼饰（左右镜像用） | 生成三线深色纤细翼饰（透明底、无底板） | ✅ 已接入（三线） |

## 3. 样式 token 迁移（不新增美术素材，随第二批/整合批次改代码）

| 组件 | 现状（浅色） | 迁移为（按线） |
|---|---|---|
| HUD 顶部 Toast、回合数标签、行动轴（TurnOrderBar） | 深蓝墨字/浅玻璃切角框/浅底高亮 | 星白/月银字、深色切角底+线色边、当前行动者线色高亮 |
| 回合/胜负横幅条（TurnBanner） | 浅玻璃切角条 + 深蓝墨字；胜负色暖红/金 | 深色切角条 + 线色描边、星白字；胜/负保持暖金/绯红语义 |
| 波次条文字 | 深蓝墨字/淡蓝字 | 星白/月银（与 `panel.wave_bar` 配套） |
| INFO 面板：药丸/标题按钮/状态行/公式字体 | 浅玻璃切角/Pill、深墨字 | 深色切角/Pill、线色边、星白/月银字；滚动条保留共用 |
| 角色技能面板标题/提示/空态/行名/行元信息/行描述 | 深古铜金/深蓝墨/灰字 | 星白/月银/线色点睛；行底深色切角 |
| 暂停菜单标题/菜单项（PauseMenu） | 白字/浅玻璃切角五态 | 星白字/深色切角五态、线色描边/高光 |
| 存档槽位选择（SaveSlotPicker 标题/提示/按钮/输入框） | 浅玻璃切角、深墨字 | 深色切角/Pill、星白字、线色焦点边；与结算同批 |
| 结算页文字/主次按钮、失败重试浮层（RetryFlow） | 深古铜金/深蓝墨字/浅玻璃按钮 | 星白/微暖金标题、月银正文、深色按钮三态、线色描边 |
| 剧情：说话人名/正文、SKIP 按钮 | 深古铜金/深蓝墨、浅玻璃切角 SKIP | 线色星白/月银、深色 SKIP 三态；保留危险红仅作提示语义 |
| 技能槽/悔棋/任务按钮 | 已改深色 token | ✅（已随线） |
| 波次/进度条自身颜色（如使用） | 以 BattleStyle 现有 token 为准 | 按线色/星白调整，保留语义色 |

## 4. 明确不迁移（底层公用 / 共享战斗语义 / 内容）

| 类别 | 具体资产/代码 | 原因 |
|---|---|---|
| 战术高亮与瞄准线 | `board.corner_star`、`board.corner_bracket`、`board.aim_reticle`、`board.peek_arrow`、`board.sparkle`；`tactical_overlay_style.gd` 的黄/蓝/红/绿边界线、探身箭头/射击线、范围框、掩体/AoE 警示 | 用户明确：底层共用战斗语义，不迁移 |
| 单位头顶血条/护盾条/位阶血条/BOSS 顶栏 | `button.HPBar` / `HPBar_Elite` / `HPBar_Inscribe` / `HPBar_Boss`、`hp_bar.gdshader`、BossHealthBars | 共享战斗反馈语义（红血/银盾/位阶），按线换色会误导 |
| 战斗图标 | 11 个技能/行动图标（move/open_door/overwatch/main_weapon_fire/sub_weapon_fire/melee_fire/squatdown/wait/emergent_medical/reload/endturn）、状态图标（dead/down/fleeing/stun）、敌人意图 4 图标、`button.armor`、`button.undo`（仅图标）、`button.enemy_aim` / `button.overwatch`（准星语义） | 共享战斗语义图标，不随角色线换色 |
| 元素/区域强化图标等 registered_only 旧图标 | `button.UI_Icon_*` | 图鉴/通用图标，非局内玻璃件 |
| 角色内容美术 | 头像大头照/圆头像/小人/立绘/敌方立绘、故事背景、章节 CG | 内容美术（P3），不在通用 UI 迁移 |
| 旧素材/闲置 | 旧 `button.chat_frame`（493×293 备用）、未引用旧按钮 | 保留回滚，不迁移 |
| 逻辑/数据/状态 | core/systems/data 任何文件 | 红线：换皮不影响战斗逻辑 |

## 5. 验收与守卫（整合批次执行）

- 每件素材：三线齐备、catalog provenance（job/候选/裁切/尺寸/sha/旧 sha）、旧浅色备份到 `_rollback/battle_ui_before_dark_<批>_*`；沿用的金标/测试同步（skin golden、decoupling、catalog、ui_aspect、hud_layout 等）。
- 真实入口实拍（1920×1080 + 超宽 2560×1080 + 4:3 1024×768）：训练/3v3、INFO 面板、角色技能面板、对话/标题卡/任务、暂停/存档槽位/结算、HUD 开关与横幅；检查文字不压花边、花边四周留边、填充更浅透明、无漏填。
- **方案说明**：已接入的技能条/任务面板保持「透明花边 + BattleGlass 动态模糊」；其余剩余组件按现有 9-slice/整图框架与工期，采用**整图浅烟玻璃 + 深色花边**（生成图自带填色，不做动态 BattleGlass）；颜色按三线 palette 统一（深色花边、中深烟玻璃、浅色高光/少量冰晶）。若后续希望把这些面板也改成 BattleGlass 动态模糊，可再单列批次。
- **用户授权**：本轮用户明确“可以自行判断，原则就是选择较为克制纤细的”，因此候选由 Agent 自选并在 provenance 记 `selection: user_delegated_self_judge`（仍保留 A/B 全部候选与 job 记录供回溯）。

---
## 6. 第一批（#1–#7 面板/卡片 × 三线）完成记录（2026-12-27）

- **候选生成**：第一版提示词过浅（白/淡彩玻璃、浅色花边），全部弃用并记入本地留档；第二版改为「深色夜色系 + 深色渐变花边 + 中深烟色玻璃（约 30%–42% 明度，干净无场景）+ 克制纤细」后重新生成；结算页第三版追加严格 16:9 画幅。每件仍生成 2 候选（count=2），候选图与 sheet 本地留档 `_vendor/glass_evidence/migration_batch1/`、`迁移第一批v2候选_<line>.png`、`迁移第一批v3结算候选.png`。
- **自选结果**（按克制纤细 + 内填 30%–42% 明度 + 内区干净 + 画幅匹配；A/B 为各 job 的 img-00/img-01）：

| key | 沃雅妮莎 | 薇斯纳 | 奥黛塔 |
|---|---|---|---|
| `panel.vitals_plate` | B · job `imy4ky7eyc57274` #1 | B · `imy4kze5c6b9745` #1 | A · `imy4kzvj8d027bd` #0 |
| `panel.wave_bar`（新） | A · `imy4kyvca59a1ca` #0 | A · `imy4kze5p9a5b8f` #0 | A · `imy4kzvkyef71e1` #0 |
| `button.panel_character_skill` | A · `imy4kyvdy55c75f` #0 | B · `imy4kze5xdd1fad` #1 | A · `imy4kzvmlb1b107` #0 |
| `button.panel_info_battle` | A · `imy4ky7fd1e85d2` #0 | B · `imy4kze64d0cc07` #1 | A · `imy4kzvofd6aa86` #0 |
| `button.panel_info_unit` | A · `imy4kyvfd27b150` #0 | A · `imy4kze6b15867a` #0 | A · `imy4kzvq809a96e` #0 |
| `button.panel_info_preview` | A · `imy4kyvfx2f4aed` #0 | A · `imy4kze6hc86047` #0 | B · `imy4kzvro7a8614` #1 |
| `panel.battle_result` | B · `imy4l0x1m4eb789` #1（v3） | B · `imy4l0x1w7df4c7` #1（v3） | A · `imy4l0x2436f12c` #0（v3） |
- **导出**：`ui_glass_export.py` 新增 `--no-mask`（整图面板只裁边 + padding 8px + 预乘 Lanczos 缩放，跳过遮罩；`--out-meta` 写面板导出 meta）。21 张成品：目标尺寸与九宫格沿用旧值（vitals 1024×320、wave 512×128、角色技能 512×512 margin70、info_battle 512×128、info_unit 256×256 margin35、info_preview 512×256、battle_result 1024×576）；全部最外 1px alpha=0、透明留边 8px。
- **暂存位置（未接入）**：`game/data/ui/migration_batch1/{vodyanitsa,vesna,odette}/`（7 张/线）+ `_meta/<line>/<key>.json` 导出 meta；旧浅色 6 张已备份 `_rollback/battle_ui_before_dark_migration_batch1_2026-12-27/`，**正式 assets 路径已恢复旧浅色素材**，避免出现「深色底 + 旧深墨字」的半接入状态；下一轮整合批次把成品移入正式路径、登记 catalog 并同步改 token/金标/测试。
- **未做/待办**：第二批 #8–#17（台词框、标题卡、4 个头像框、3 个 HUD 开关、横幅翼饰 × 三线）；第一批的 catalog 登记 / BattleStyle 按线取图 / 深色 token / 测试 / 实拍；全量门禁（待整合后统一跑）。选定三线素材总览：`_vendor/glass_evidence/迁移第一批选定三线素材.png`（本地留档）。

## 7. 第二批（#8–#17 台词/标题/头像框/开关/翼饰 × 三线）完成记录（2026-12-27）

- **生成**：每件 2 候选（count=2）共 30 件；提示词沿用第二批 v2「深色夜色 + 深色渐变花边 + 中深烟色玻璃（约 30–42% 明度、内部干净）+ 少量冰晶 + 克制纤细」。聊天天框初版被生成为 2.2–2.6:1 宽扁条，与 640×400（1.6:1）九宫格不符，追加第三版严格强制「画幅 1536×960、框体占满约 92%×88%、约 1.6:1」后重生成（vody/vesna 通过；odette 第 1 候选 HTTP 500 失败，仅第 2 候选就绪，选用就绪候选）。
- **说明**：`panel.story_title_card` 保留深绯红/暗酒红语义（暗红烟玻璃），花边为深色并点缀线色微冰晶；头像框保持旧形状（inscene=圆环透明心；shield=菱形底板+四角饰；strike=圆环透明心；support=圆角方框底板+四角饰），框装饰在头像裁剪窗外；`banner.turn_wing` 为单侧（左根右尖、透明底）深色纤细翼饰，运行时左右镜像；HUD INFO 开关按竖向比例生成（目标仍按旧契约 256×256）。
- **自选结果**（A/B 为各 job 的 img-00/img-01；chat_frame 为 v3 文件）：

| key | 沃雅妮莎 | 薇斯纳 | 奥黛塔 |
|---|---|---|---|
| `dialogue.chat_frame` | A · `imy4l7zg5eea30f` #0（v3） | A · `imy4l7zgj5bbadd` #0（v3） | B · `imy4l7zh1425237` #1（v3；A 生成失败） |
| `button.avatar_frame_inscene` | B · `imy4l500k308996` #1 | B · `imy4l5lay0b174d` #1 | A · `imy4l672gddb885` #0 |
| `button.avatar_frame_shield` | B · `imy4l500s5f4e56` #1 | A · `imy4l5lb6aec9ce` #0 | A · `imy4l672p2d0fd4` #0 |
| `button.avatar_frame_strike` | B · `imy4l5010b3a04f` #1 | B · `imy4l5lbcad7511` #1 | B · `imy4l672yd24530` #1 |
| `button.avatar_frame_support` | B · `imy4l50169ed564` #1 | A · `imy4l5lbjd1ac97` #0 | B · `imy4l6737c3e104` #1 |
| `panel.story_title_card` | A · `imy4l501b1edaf4` #0 | A · `imy4l5lbpbc5258` #0 | A · `imy4l673c942e8d` #0 |
| `button.hud_skill_toggle` | B · `imy4l501g63544f` #1 | B · `imy4l5lbyb2f2ab` #1 | A · `imy4l673h6463e1` #0 |
| `button.hud_info_toggle` | A · `imy4l501mb2fcb4` #0 | B · `imy4l5lc40276e1` #1 | B · `imy4l673m784d64` #1 |
| `button.hud_cover_toggle` | A · `imy4l501sd81f36` #0 | A · `imy4l5lcb9a060a` #0 | A · `imy4l673q79c343` #0 |
| `banner.turn_wing` | A · `imy4l501x2624b5` #0 | A · `imy4l5lch5a1ae7` #0 | B · `imy4l673vf57925` #1 |

- **导出**：`ui_glass_export.py --no-mask --padding 8`，30 张成品到暂存 `game/data/ui/migration_batch2/{vodyanitsa,vesna,odette}/`（10 张/线）+ `_meta/<line>/<key>.json`；尺寸沿用契约为 640×400(margin68)、227×227、256×256×3、1024×256、256×256×3、512×128、512×128；全部最外 1px alpha=0、透明留边 8px。旧浅色 10 张备份 `_rollback/battle_ui_before_dark_migration_batch2_2026-12-27/`；正式 assets/catalog/脚本暂未改动（仍保持旧浅色，待整合批次）。
- **候选/选定留档（本地，不入库）**：`_vendor/glass_evidence/migration_batch2/`（60 张候选）、`迁移第二批候选_<line>.png`、`迁移第二批v3台词框候选.png`、`迁移第二批选定三线素材.png`。
- **工具/密钥**：用户更新根目录 `API-KEY.txt` 并给出 AGENT PLAN（优先，限额回落默认）；已把 `game_material` 配置切到 AGENT PLAN 的 Ark Base URL 并用 `testArk` 验证通过（不打印明文），第二版台词框 v3 重新生成即通过 AGENT PLAN 完成。
- **待办**：整合批次（catalog/provenance/按线取图/深色 token/九宫格与实拍/测试/门禁）。

## 8. 整合记录（2026-12-27 目标轮 3：全部接入、测试与实拍）

- **素材迁入正式路径**：批次一/二共 51 张成品从 staging 迁入：沃雅妮莎线覆盖 16 个基础路径 + 新增 `button/wave_bar.png`，薇斯纳/奥黛塔线放 `assets/ui/button/lines/<line>/`（各 16 张）与 `assets/ui/banner/lines/<line>/turn_wing.png`；导出 meta 移入 `data/ui/panel_export_meta/{migration_batch1,migration_batch2}/<line>/<key>.json`，staging 目录清理。旧浅色 16 张分别备份在 `_rollback/battle_ui_before_dark_migration_batch{1,2}_2026-12-27/`。
- **catalog**：17 基础 key 更新为深色三线 provenance（`selection: user_delegated_self_judge`、job/候选 index/crop/padding 8/尺寸/source+final sha、16 个覆盖项含 `previous_sha256`、`processing: ...(no_mask)`、refs=0）；新增 `panel.wave_bar` 基础 key 与 34 个 `<key>.vesna/.odette` 变体 key（`reserved_for_line: true`、`glass_line`）→ 清单 **138→173 key / 168→203 文件**。新增测试块覆盖 17 类×3 线（尺寸/九宫格/8px 留边/自主审核 provenance/sha/变体 reserved 与默认 previous_sha；wave_bar 为新 key 无 previous）。
- **按线取图**：`BattleStyle.line_asset_key(base, line)` 统一规则（默认线=基础 key；vesna/odette=`<base>.<line>`），接入所有 17 类访问器：`avatar_frame_path`、`chat_frame_texture/slice`、`story_avatar_frame_texture`、`character_panel_texture`、`info_card_texture`、`hud_button_texture`、`turn_banner_wing`、`story_title_card_style`、`result_panel_style`、`vitals_plate_texture`、新 `wave_bar_texture`（`panel.wave_bar`）；`catalog_keys()` 44→45。`BattleScene` 按 campaign 节点 line 设置，三线切换在工作时自动生效；`test_battle_glass` 新增按线取图 17 类路径检查（16→17 项）。
- **组件/样式接入**：`wave_bar.gd` 优先绘制 `panel.wave_bar` 整图（`_ready` 预热 `_plate_texture` 修复首次 `_draw` 贴图占位白块；缺图回退深色切角）；`battle_style.gd` 全量深色 token——HUD Toast/开关/回合标签、技能条槽位（已）、角色技能面板（行/标题/提示/空态/名字/元信息/描述）、INFO 面板（文字/药丸/标题/Hediff/公式 BBCode 色）、行动轴、回合/胜负横幅（深色条 + 生成翼饰）、波次条、剧本文本/说话人/开场标题/SKIP、存档槽位、暂停菜单、结算页（标题/成绩/评价/主次按钮）；任务正文/按钮沿用上轮；技能槽/悔棋/任务按钮沿用；文字浅色在烟玻璃/暗底上，剧本文本含深墨描影。
- **金标/测试**：更新 `battle_ui_skin_golden.json`（toast/toggle/round_label/cover/character_panel/info_panel/turn_order_bar/turn_banner/wave_bar/story_view/save_slot_picker/pause_menu/battle_result；slot 已在上一轮）；`test_ui_asset_catalog` 38→**40 项**（173/203 计数 + 迁移 17 类三线检查）；`test_battle_glass` 16→**17 项**；`test_battle_ui_decoupling` 135 项（key 数 45）；`test_hud_layout` 22 等同步。**全量门禁 PASS：251 套件 / 10,061 断言 / 0 失败 / WALL 54.1s**；`volume_fingerprints.json` 重签。
- **实拍（本地留档 `_vendor/glass_evidence/`）**：`实装_三线迁移_特训_1920x1080.png`（三量表/波次条/SKIP/INFO/技能/掩体/任务面板/技能条全部深色）、`实装_三线迁移_特训_超宽2560x1080.png`、`实装_三线迁移_特训_4x3_1024x768.png`、`实装_三线迁移_3v3面板_1920x1080.png`（角色技能面板/三张 INFO 卡/行动轴/横幅/己方头像框）、`实装_三线迁移_暂停菜单.png`、`实装_三线迁移_结算页.png`、`实装_三线迁移_存档槽位.png`、`实装_三线迁移_开场标题卡.png`、`实装_三线迁移_对话与任务.png`、`实装_三线迁移_总览.png`。
- **仍未做/说明**：GL 帧率/GPU 未实测；薇斯纳/奥黛塔线暂无真实关卡，仅 catalog/按线路径/自动化检查（未实拍）；生成整图为不透明烟玻璃内填（非动态 BattleGlass；技能条/任务面板仍 BattleGlass）；超宽/4:3 自动化套件通过且已实拍；1280×1024(5:4) 未单独截图。

## 9. 动态玻璃填充（目标轮 4：大面积组件 + 台词框，透明花边框 + BattleGlass 动态模糊）

**用户确认口径**：大面积组件（不含横幅）与对话框改为半透明 + 模糊，直接复用底部技能栏方法；较小图标/胶囊/小方框不做。用户确认范围 = 角色技能面板、INFO 三卡（战斗信息/单位/开火预判）、结算页底板、Galgame 台词框、再加上三量表底板与波次条；开场标题卡不做；保持台词框全宽贴底布局（玻璃用按实际尺寸的圆角内区遮罩，不改布局）。

- **新增素材**：8 类 ×3 线 =24 张透明内区花边框（全部重新走 `game_material` image 管线，每件 2 候选由我按“克制纤细”自选，用户确认“要选中空透明的”；内部中心 alpha=0、最外 1px alpha=0、四周留边 8px）：
  - 固定 mask（与技能条/任务面板同法，`ui_glass_export.py` 生成遮罩）：`button.panel_character_skill` 500×520（九宫格 70）、`panel.battle_result` 560×315、`panel.vitals_plate` 286×90、`panel.wave_bar` 252×60；
  - 解析圆角遮罩（`--no-mask`，运行时按控件实际尺寸在 shader 计算圆角矩形 SDF，不绑固定 mask）：`button.panel_info_battle` 512×128、`button.panel_info_unit` 256×256（九宫格 35）、`button.panel_info_preview` 512×256、`dialogue.chat_frame` 640×400（九宫格 68，保持全宽贴底，inset 12 / radius 22）。
  - 基础 8 路径覆盖 + 16 变体（`button/lines/{vesna,odette}/`）；遮罩放 `data/ui/glass_masks/`（基础 4 + `lines/` 12 张 + 对应 meta，键名沿用 `button.panel_character_skill.json` 等）；导出 meta 归档 `data/ui/panel_export_meta/migration_dynamic/<line>/`；旧浅烟 baked 24 张备份 `_rollback/battle_ui_before_dynamic_glass_2026-12-27/`（backup.json 记录 previous sha）。选定总览 `_vendor/glass_evidence/动态玻璃花边选定三线素材.png`，候选总览 `动态玻璃花边候选_{vodyanitsa,vesna,odette}.png`。
- **catalog**：8 类 ×3 线 provenance 更新为动态玻璃（新 job/候选/尺寸/sha、`previous_sha256` 指向旧 baked、`processing: ...+glassmask` 或 `...(no_mask)`、`glass_dynamic: mask|analytic_rect`、`mask_path/mask_sha256/mask_meta`、tags `dynamic_glass/migration_dynamic`）；key/文件数仍 **173 / 203**（遮罩不计入清单登记文件数）。
- **BattleGlass 扩展**：`battle_glass.gdshader` 新增 `rect_mode / rect_size_px / rect_inset_px / rect_radius_px`——`rect_mode=1` 用解析圆角矩形 SDF（像素单位，随控件尺寸刷新），复用同一套背景模糊/边缘折射/内沿高光；`BattleGlass.make_material/attach` 在 rect_mode 下允许 `mask_tex=null`（绑定 1×1 占位纹理），`_sync_backdrop` 随 owner 尺寸更新 `rect_size_px/mask_texel_size`；固定 mask 类路径不变。
- **组件接入（全部表现层）**：
  - `CharacterSkillPanel`：Panel 直接 `BattleGlass.attach`（mask 500×520，StyleBox 透明花边在上层）；
  - `BattleResultLayer`：新增 `ResultGlassHost`（560×315，Center 锚点与面板重合，加在 `ResultPanel` 之前；PanelContainer 自身不挂玻璃子节点）；
  - `BattleInfoPanel._card`：PanelContainer 外包 `InfoGlassCard` holder（`_sync_card_holder_min` 同步高度），holder 挂解析圆角玻璃（inset 10 / radius 18），`_add_card` 负责入树；
  - `VitalsBars`：新增 `plate_rect_for(size)`（286×90, offset -8,-7）；`BattleHud` 在三量表前插入 `VitalsGlassHost`（同一矩形，先绘制），VitalsBars `_draw` 画透明花边框；
  - `WaveBar`：`_ready` 加载花边框并 `attach` mask 玻璃（252×60），`_draw` 画花边框；
  - `StoryView._build_chat`：NinePatchRect 台词框直接 `attach` 解析圆角玻璃（inset 12 / radius 22），9 宫格花边仍由 NinePatchRect 绘制；保持全宽贴底与九宫格布局。
- **守卫/测试**：`test_ui_asset_catalog`（40 项，更新 8 类尺寸/provenance/mask 并新增 `glass_dynamic` + mask 存在/sha/meta 检查；`panel.wave_bar` 现在也要求 previous_sha256）；`test_battle_glass` 17→**23 项**（新增：8 类×3 线透明花边框尺寸/中心透明/最外 1px 透明/4 固定 mask 与 4 解析圆角无 mask；真实场景角色技能面板/WaveBar/VitalsGlassHost/INFO holder/台词框/结算玻璃宿主检查）；相关套件 `test_character_skill_panel` 18、`test_ui_battle_info_panel` 33、`test_battle_result` 30、`test_ui_vitals_bars` 13、`test_story_view` 23、`test_ui_aspect` 104、`test_ui_hud_layout` 26、`test_hud_layout` 22、`test_ui_battle_turn_banner` 22 全绿。**全量门禁 251 套件 / 10,067 断言 / 0 失败 / WALL 58s**；volume_fingerprints 重签。
- **实拍（`_vendor/glass_evidence/实装_动态玻璃_*`）**：特训 1920×1080 / 超宽 2560×1080 / 4:3 1024×768（三量表、波次条、开关、目标、技能条）、3v3 面板 1920×1080（角色技能面板/INFO 三卡/行动轴/横幅/头像框）、结算页、对话与任务、总览；可见大面积组件内部已随背景实时模糊，台词框仍全宽贴底。
- **未验证/说明**：GL 帧率/GPU 未实测（动态玻璃组件数量增加：角色面板/INFO 最多 2 卡/结算/台词框/三量表/波次条/技能条/任务面板）；薇斯纳/奥黛塔线暂无真实关卡，动态玻璃与按线花边框仅自动化检查覆盖、未实拍；开场标题卡/回合与胜负横幅/翼饰/HUD 三开关/头像框/小图标胶囊按口径保持 baked；INFO/台词框圆角解析遮罩为近似内区（inset/radius 可后续微调），当前实拍未见玻璃越出花边。

## 10. 目标轮 5：两处用户报障修复（波次条文字压花边 / 阵亡多一个下层叉）

- **波次条文字压花边**：`wave_bar.gd` 旧文字位置 `PAD=10`、标题 18、副文 12 是浅烟几何底时代的值，套到生成花边框上会压住左/上花边。按 `wave_bar` 遮罩内沿安全区（SDF≥5 约 x18..233 / y16..44）收进：`PAD_X=24`、`TITLE_BASELINE=30`、`SUB_BASELINE=42`、`TITLE_SIZE=17`、`SUB_SIZE=11`；`_draw` 文字起点改用上述常量，缺图回退切角纯色底同样生效。实拍特写 `_vendor/glass_evidence/修复_波次条文字_特写.png` 确认文字完全落在花边内。
- **阵亡多余下层叉（旧代码/资源残留）**：`UnitView._draw` 的阵亡分支已经按 RimWorld 口径「压暗躯体 + 红叉直接打在身上」绘制；旧 `CorpseView` 表现层（`corpse_view.gd`：暗色方块 + cell 中心红叉，z=8）仍叠在下面，形成第二个叉/黑块。本轮**退役旧 CorpseView 表现层**：删除 `game/scripts/ui/battle/corpse_view.gd`（含 .uid）、`BattleScene.corpse_view` 成员/创建/两处 sync 调用；`session.corpses`（CorpseField 逻辑数据）与 `sync_deaths`、枭首/与海为敌/AI 走位等规则完全保留。阵亡标记现在只由 UnitView 画一次；实拍 `_vendor/glass_evidence/修复_阵亡单叉_1920x1080.png` 确认只剩身上单叉、无下方暗块/叉。
- **守卫**：`test_battle_glass` 23→**24 项**（新增波次条文字安全区：左≥20、右≤232、标题上沿≥14.5、副文下沿≤46、基线范围；旧 PAD=10/字号 18/12 会红）；`test_selection_marker_layer` 7→**8 项**（旧 CorpseView 退役断言 + 真实场景单位 `force_death` 后 session.corpses 留尸、UnitView 保留且 unit.is_dead、无 CorpseView 节点/脚本）；相关套件 `test_battle_scene_model` 52、`test_level_clear_rule` 45、`test_control_corpses` 23、`test_headhunt_corpse_target` 7、`test_ui_battle_scene_flow` 117 全绿。**全量门禁 251 套件 / 10,069 断言 / 0 失败 / WALL 55.1s**；volume_fingerprints 重签。

## 11. 目标轮 6：波次条放大 1.5×（治本：增大控件与花边框，让文字四周留白）

- **用户反馈**：目标轮 5 只把文字挪进花边安全区是治标不治本；应把波次条等比例拉大，让文字离四周更远、从容放下。
- **素材**：波次条 1.5× 放大——`BAR_SIZE` 252×60 → **378×90**；三线重新走 `game_material` 生成 378×90 透明内区花边框（每线 2 候选自选，选中中空透明：vodyanitsa A `imy4na909af3e54` #0、vesna B `imy4na90ta411bc` #1、odette B `imy4na913492e47` #1；生成 2016×480 → 导出 378×90 + 标准遮罩，留边 8px、中心/最外 1px alpha=0）。旧 252×60 花边框/遮罩/meta 备份 `_rollback/battle_ui_before_wavebar_enlarge_2026-12-27/`；候选总览 `_vendor/glass_evidence/波次条放大候选_3线.png`。
- **catalog**：`panel.wave_bar` / `.vesna` / `.odette` 更新尺寸 378×90、新 job/候选 sha、previous_sha256、mask_sha256；key/文件数仍 173/203。
- **文字与布局**：`wave_bar.gd` 按新花边安全区（SDF≥5 约 x15..360 / y15..74）重排：`PAD_X=46`、标题 18 / 基线 41、副文 12 / 基线 59（视觉字形约 y25.7..62，距花边外沿上下约 23–28px、左侧约 38px，右侧留白充足）；`BattleHud._build_wave_bar` 保持右 -24 / 底 186（与任务面板 10px 间距不变），向左上扩展：left=-402、top=96、right=-24、bottom=186；`test_ui_hud_layout` 不重叠/上下分开/右对齐全绿。
- **守卫**：`test_battle_glass`（24 项）波次条尺寸 378×90、文字安全区阈值更新（左≥38、右≤330、标题上沿≥24、副文下沿≤66、基线 39–43/≤61）；`test_ui_asset_catalog`（40 项）`panel.wave_bar` 尺寸 378×90 同步。**全量门禁 251 套件 / 10,069 断言 / 0 失败 / WALL 53.5s**；volume_fingerprints 重签。
- **实拍**：`_vendor/glass_evidence/修复_波次条文字_特写.png`、`修复_波次条文字_1920x1080.png`、`修复_波次条文字_4x3_1024x768.png`（放大后文字四周留白从容、不压花边；4:3 下也不与任务面板/屏边冲突）。
