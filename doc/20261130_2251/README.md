# 当前阶段快照（2026-12-06 更新）

> 注：本快照里的 **214 套件 / 8,600 断言** 是历史数字；当前基线是 **247 套件 / 10,002 断言**（见根 `README.md` / `AGENTS.md`）。继续游戏页与设置页已于 2026-12-25 改版，图鉴页已于 2026-12-26 改为单位 JSON `codex` 块驱动的只读档案页；开幕欢迎页同日改为 Godot 启动图 → Lunar-Flare Studios Splash → 十四行诗开场滚动 → 主页，全程无 BGM，旧 welcome 页与 welcome.ogg 退役。2026-12-27：战斗内 UI 素材解耦第 1 步完成（`BattleStyle` 唯一取图入口 + 集中清单 114 key / 144 文件 + 逻辑层移除 UI 素材路径 + 35 项语义→路径金标对拍）；同日晚第 2–5 步完成 BattleHud / CharacterSkillPanel / InfoPanel、自绘型组件（TurnOrderBar、TurnBanner、WaveBar、SkillSlot、VitalsBars）与 StoryView / SaveSlotPicker 的样式提取（`BattleStyle` 样式工厂 + `battle_ui_skin_golden.json` 样式金标对拍）；全量测试默认并发改为按 CPU 自动（24 路）+ 慢套件优先（WALL ~78s）；ARCH_GUARD 新增 systems→ui 与 assets/ui 两条检查（CodexCatalog 头像校验迁 UI）；`test_ui_aspect` 补 party_select/saves 页面 + 战斗内 HUD 4 档宽高比守卫（104 项）；战斗内 UI 视觉规范已冻结 v1.0（§4 Token 数值通过 + §9 七点确认）；首批 11 个通用技能图标已生成并同名覆盖入库（每项 2 候选、用户最终验收推荐候选、用户 2026-12-27「通过了，请继续」；实拍 `doc/战斗内UI替换_首批技能图标_3v3_我方回合_1920x1080.png`）；同日晚皮肤层解耦第 6 步收尾（暂停/结算/悔棋样式进 `BattleStyle`，皮肤层边界定稿）；第二批 10 个透明方图图标（意图 ×4 统一 128×128 + 状态 ×4 + 敌方准星 + 悔棋）已入库（用户最终验收推荐候选；实拍 `doc/战斗内UI替换_第二批图标_3v3_我方回合_1920x1080.png`）；第三批（大件·头像框）职业头像框 ×3 + 剧情头像框已入库（用户离开授权自由行动 → 代理自动审核选优 `auto_under_user_free_hand`，回归后可复核；chat_frame 因候选比例不符未入库）；同日第四批（大件·HUD 浅玻璃）展开按钮/掩体按钮/底部技能条底/角色技能面板浅底化（§4 token；实拍 `doc/战斗内UI替换_第四批_HUD浅玻璃_3v3_我方回合_1920x1080.png`）；第五批 INFO 面板 + Toast 浅底化 + 药丸深墨（实拍 `doc/战斗内UI替换_第五批_INFO与Toast浅玻璃_3v3_我方回合_1920x1080.png`）。用户新指示：浅玻璃面板偏素，用插件逐件生成「周边缠绕装饰的细边」面板（用户亲自把关）；第 1 件角色技能面板底板（job `imy402q8q7323a8` 候选 1，用户选定）已入库并九宫格接入（实拍 `doc/战斗内UI替换_第六批_角色技能面板装饰底_3v3_我方回合_1920x1080.png`）。

## 〇、本章（第二关 / 2026-12-13）加的一条硬索引

> 这一章的工程事故复盘：**`AGENTS.md` §15（禁止平行系统）+ §16（血泪教训：工程纪律就是生死线）**。
> 改动本章任何东西之前先读这两章 —— 10 起事故、3 条血律、5 句自问都在里面。

## 一、一句话状态

妖精村（歼灭型）与贝特佳勒湖（营救型）**两章都能从开场打到结局**；五名自机角色与敌方 AI 技能全部落地；
失败可**重试当前章节**；**存档系统已投入使用**（自动存档 + ESC 保存/读取 + 主页快捷继续；继续游戏页 50 槽，战斗内保存选择 10 槽），
读档回到**同一手**（血量/AP/站位/回合/行动轴/波次/尸体/倒地倒计时）；
单位血条与 HUD 量表重做、敌人意图指示器与小人对齐。

## 二、可验证的数字

- Godot 全量：**214 套件 / 8,600 断言 / 0 失败 / ~100s**（含 `ARCH_GUARD` 架构守卫 + `COMMIT_GUARD` 提交守则自测；并行 8 路；其中 20 局存档对拍约占一半）
- 文档完整性：**25 项**（`game/tools/tests/test_doc_integrity.mjs`）
- 存档：继续游戏页 50 槽位（战斗内保存选择 10 槽）+ **主页「继续游戏」页的点槽继续 / 搜索 / 排序 / 改名 / 删除**；战斗自动存档每 180 帧（服务内 6 秒节流）；
  **20 局随机进度存档/读档逐项对拍 20/20 一致**（含倒地/尸体/技能 CD/行动轴）
- 关卡：`fairy_village_01.json`（115×90，**8 个靶子**：教学二 4 + 纵列 4，3 波敌人，6 个剧本章节 + 尾声）
- 技能：角色 5 名 + 敌方 3 种主动技能（精确瞄准 / 防御强化 / 纵火狂）
- 图鉴：角色 2、NPC 8、敌人 8（含第三卷四名敌人；3 位文档 NPC 已迁为正式单位）

## 二·五、2026-12-13 这一轮（第二关收尾 + 平行系统清查 + 工程纪律）

- **BGM 单一数据面**：只走剧本 `bgm` 动作（每章开头声明），关卡 `bgm` 段与场景阶段切换退役；
  修掉「跳过章节直接进战后剧情还放 fight」。
- **关卡结束条件 `LevelClearRule`**：annihilation / rescue / defense / survival + `gate` 剧本闸门；
  修掉「营救关被 6 名巡逻兵全灭误判收摊」；营救型结束改出**一级结算页**（成绩 / 评价 / 继续 / 重玩）。
- **救援计数**：删 `session.extracted_count`，统一 `session.rescued_count()`（随单位存档，读档不再归零）。
- **解锁唯一判据**：`campaign.json` 的 `next` / `requires`；删尾声剧本 `unlocks`（它写的关卡根本不存在）；
  顺带修掉「跨卷解锁读的是源卷 unlocks_from → 永远跳过」这个被旧 OR 掩盖的真 bug。
- **P2/P3**：暂停唯一入口（`force_resume`）、任务面板拆主文案 + 进度后缀、`MapData.is_water_tile()`、
  剧本动作词表 `StoryActions` + 覆盖守卫、`/root/Save` 兜底改报错。
- **工程纪律**：`AGENTS.md` §15 禁止平行系统 + §16 血泪教训；跑测门禁修假绿（0 断言也算通过）、
  修回被误抹的 UTF-8 BOM；新增 `BUILD.md` 与 `doc/build/*.svg` 结构图。

守卫：`test_level_clear_rule` 45 / `test_unlock_single_truth` 11 / `test_save_progress_restart` 8 /
`test_story_action_registry` 9 / `test_betegale_bgm` 14；全量 **214 套件 / 8,600 断言 / 0 失败 / ~100s**。

## 三、2026-12 这轮做完的（存档 / 意图 / UI / 章节隔离）

- **四个边界缺陷补齐（2026-12-07，为 vol2「Betegale」开工前）**：
  ① **资产归属三态** → 新增 `data/content/asset_ownership.json` + VolumeAudit **V10**（跨卷资产引用 / 多卷共用未声明 shared 都红）；
  ② **运行期引用链** → `VolumeScope.check_content_chain`（单位→技能/主副武器/护甲·小道具/反应/AI→Hediff），越界仍拒绝开战；
  ③ **剧本控制流 digest** → 新增 `story_digest.gd`，桩世界走完 StoryRunner，记录章节/动作/等待/SKIP 补跑并并入每关 digest；
  ④ **内容族单一登记表** → `content_families.gd` 派生四张表 + V9 白名单 + 一致性守卫。
  守卫：`test_volume_audit` 14→25 项、`test_volume_scope` 21→32 项、新套件 `test_story_digest` 12 项；
  去掉引用链接线实测 5 红，旧 digest 基线缺 story 段直接被判红。
- **章节隔离补齐（2026-12-07，用户问「做新章不动通用模块会不会把旧章改坏」）**：机制本来就有
  （VolumeAudit / 内容指纹 / 战斗 digest / VolumeScope / L0–L3 门禁），但找到**四个能绕过去的洞**并堵上：
  ① **资产字节不在指纹里**（改一张共享贴图旧章就变而无人知晓）→ 指纹覆盖本章引用到的资产 sha256，
  实测 vol1 地图直接引用 **152 个资产**；② **全局共享数据不在指纹里**（`data/ui`、
  `skill_effects`、`ai/weights` 等）→ 改动现在让每一卷指纹同时变，内容族索引只进 `shared`；
  ③ **equipments / reactions 两个内容族整族漏审计**（`armor/gear` 还被当成 weapons 查归属）→ 进 10 族清单、
  补 `volume`、`_refs` 正确映射；④ **静态架构守卫不在门禁里** → `run_all_tests.ps1` 现在输出 `ARCH_GUARD=PASS|FAIL`。
  另加**元守卫 V9**：`data/` 下出现未登记的内容族目录 → 门禁红。守卫 `test_volume_fingerprints` 9→20 项、
  `test_volume_audit` 7→14 项；端到端红证：共享层写一行关卡字面量 → `ARCH_GUARD=FAIL`。
- **监视唯一触发（2026-12-07，用户报障第二轮）**：OVERWATCH 会「两颗子弹先后飞出去」。
  真因是公用的**反应管线**两处缺陷：① 每次按监视都新建并 append 一个模块、从不注销 →
  同一单位两个监视模块在同一个 `MOVE_TILE` 各开一枪（实测双倍伤害）；② `OVERWATCH_TRIGGERED`
  在结算之前广播 → 结算被拒时仍飞一枚没有伤害的子弹。
  修法：`BattleSession.register_reaction` 按 `(单位, 反应定义)` 唯一登记、重复开启 = 替换；
  触发事件改到 resolve 成功之后。守卫 `test_overwatch_single_trigger.gd`（26 项；旧代码 11 红），
  golden 10 局对拍 61/61 不变。

- **开火弹道门禁（2026-12-07，用户报障）**：我方开火有时先后飞**两枚子弹**、伤害不变。
  真因是 1.6s 开火演出窗口内再点一次会再走一遍 `try_attack`：第二枚子弹飞出去，第二次行动已是过期意图。
  新增 `BattleScene` 开火门禁（`begin/end_fire_presentation`，8s 看门狗），窗口内点击/按键/技能按钮一律拒绝并留痕；
  守卫 `test_fire_presentation_gate.gd`（12 项，真实鼠标事件；旧代码实测 2 枚子弹）。
- **意图离场清空（2026-12-07）**：撤退/被撤走/强制溃退以前只删视图、不清 `icons` 字典，
  陈旧图标会被 `ensure_missing()` 永久保留；现在离场与死亡同一条清空（`test_enemy_intent_icon` 48 项）。

- **敌人意图（简化版，第四轮）**：删掉整套意图线（蓝/黄/红），改成**血条左侧的一个图标**（move/shoot/wait/other），
  只表示「下一手」；完全透明底+边缘阴影；大回合开始算一次、玩家回合内不变、自己行动时依次更新、行动结束清空；
  本轮不在行动轴上的敌人按「下一轮首次行动」预判；公示与执行同源（`AiDriver.preview_inputs`）、
  TURN_START 强制重算、剪断/红虚线跟着**小人**逐格走、多格走位不再往回弹；
  守卫 `test_enemy_intent_icon.gd`（48 项，含「离场也清空图标」）。
- **HUD 浮层不再偷点击**：右侧 INFO 只挡「卡片实际覆盖」的地方，卡片下方的棋盘格可正常点击/悬停。
- **存档管理**：搜索（名字/时间/章节）、按时间/按名排序、改名（不动保存时间）、删除；守卫 `test_saves_manage.gd`（24 项）。
- **20 局随机进度对拍**：`test_save_random_parity.gd` 20/20 一致；顺带修掉「读档技能 CD 白减 1 轮」与计数类型漂移。

- **存档系统**：`SaveService`（Autoload `Save`）为唯一持有者；`SaveData/SaveStore/CampaignProgress`
  分工读写；自动存档、ESC「保存/读取存档」、主页「继续游戏」=**存档页**（50 槽；战斗内保存选择 10 槽；2026-12-06 撤销了「直读最近一档」）；
  读档回填顺序修了三个真 bug（AP 被 begin_round 刷满 / 第一波被重刷 / 未落位单位站位非法）。
- **战斗快照**：新增 `turn` 段（大回合/行动轴/等待标记），`TurnManager.to_snapshot/restore_snapshot`；
  尸体、倒地倒计时、波次登记全部随档还原。
- **UI**：单位血条六段重做（银色金属框 + 低对比条纹 + 护盾段 + 外置护甲 + 金色数字，shader 实现）；
  HUD 生命/意志/弹匣三条统一外观；敌人意图压到小人下面、技能名改用文档中文名。
- 详细见 [SAVE_SYSTEM.md](SAVE_SYSTEM.md) 与 [DECISIONS.md](DECISIONS.md) 第 28~47 条。

## 四、之前那轮做完的（详见 CHANGELOG）

- **角色技能全落地**：沃雅妮莎（伴尔共沦/加冕/与海为敌）、阿廖莎（精确瞄准/地形战术/居高临下）、
  维萨戈（分裂人/枭首/颅具链枷）、帕拉萨提（双翼复仇者/血脉相连/以牙还牙）、薇斯纳（起飞/意志如钢/冬之凯风）；
  飞行「穿人不穿墙」、尸体、心控、技能特效均已接通。
- **敌方主动技能**：AI 会精确瞄准、防御强化、纵火狂（燃烧 Hediff、AP/CD、目标选择）。
- **失败重试**：章节开始抓 `BattleSnapshot`，战败出现「重试本章」，回填单位/靶子/波次后从本章开头重播；
  顺带修复「我方全灭时还有待刷波次就不判负」的真实缺陷。
- **妖精村剧本**：教学一拜师对白 14 句 + 去训练场；教学二四个专属靶（间距 3 格）+ 移动后副/主武器演示；
  教学三补台词与靶数；wave_3 去掉与 wave_2 重复的撤退台词；尾声加「完」。
- **图鉴**：主页入口；角色 / NPC / 敌人三页签；2026-12-26 起改为 Galgame 式只读档案页（左书脊、正面矩形舞台/卷宗/技能条、底部头像索引、技能展开抽屉、无技能 `NO SKILL`、敌人血霜、立绘/模型霜融切换）；
  数据改为单位 JSON 的 `codex` 块并扫描 `data/units`，技能用 `ContentRegistry.expand_skills()` 展开；3 位文档 NPC 已迁为正式单位，旧 `data/codex/npc_docs.json` 与静态清单退役。
- **NPC 立绘/头像**：用户手动抠透明底；8 张头部头像；`StoryView.SPEAKER_ART` 接入剧情 NPC；
  全身立绘只在出战选择使用。

## 五、文档索引（本目录 7 份）

| 文档 | 内容 |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | 分层/依赖方向/模块表/状态所有者/剧本管线/验证命令 |
| [DECISIONS.md](DECISIONS.md) | 当前有效裁决（战斗规则、单文件关卡、剧本、技能、失败重试、图鉴） |
| [CONVENTIONS.md](CONVENTIONS.md) | 目录/编码/测试/命令预算/文档/Git 约定 |
| [CHANGELOG.md](CHANGELOG.md) | 2026-11-24 至今的变更（精简） |
| [REGRESSIONS.md](REGRESSIONS.md) | 仍然生效的坑（流程/UI/数据/编辑器） |
| [SAVE_SYSTEM.md](SAVE_SYSTEM.md) | 存档系统：槽位/快照内容/自动存档/读档回填顺序/验证 |
| [README.md](README.md) | 本页：状态 + 索引 |

> 2026-11-29 及之前的详细文档（DECISIONS 历史、RULE 规则详表、SCRIPT 脚本档案、TASKS、BIGMAP_REPORT、AUDIT）
> 归档在 `doc/文档历史/20281129_2227_详细/`，只在对旧决策有疑问时查。

## 六、下一步

1. **读档精确到台词**：对话中存档目前从本章开头重播（状态精确、台词重听）；
2. 第二关内容（`fairy_village_02` 数据占位）与选关流程图扩展；
3. **P0-5 最终签收**：最终单文件从游戏入口实进、性能 <3s、截图、计数对拍；
4. **编辑器侧**：剧本时间轴编辑（目前手写 JSON）；
5. 可选：音效/BGM、图鉴排序筛选、读档后暂停等玩家操作。