# PROJECT_STATE.md — 当前进度与下一步

> 快照时间：**2026-11-24 22:55（地基加固 + 回归清理轮：单一 driver、生产场景唯一、连击/绷带/静默失败收口）**
> 工程根：`D:\Genshin_chess`
> Godot 版本：**4.7.2 stable mono**（`D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`）
> 版本管理：**Gitee 公开仓库** <https://gitee.com/toasteroid/Genshin_Chess>；基线标签 `v0.1.0-combat-core`（542 断言状态），最新提交见 `git log -1`（每轮结束都会推送）

---

## 1. 项目一句话

**《The Silent Spring / 寂静的春天》** —— 2D 平面网格战棋，单机 PC。
视觉与交互参考 Rimworld 的棋盘信息呈现 + X-COM 的操作节奏；
叙事与战斗并重；自定义伤害/命中公式 + 简化 Hediff 系统。

---

## 2. 现在做到哪

### 2.1 已完成

| 模块 | 状态 | 说明 |
|---|---|---|
| 欢迎页 | ✅ | 24 秒滚动背景、四行开场白、雪花消散、黑边字幕、SKIP |
| 首页 | ✅ | 标题、6 个菜单项、雪花、冰晶质感的 SubBar |
| 存档页 / 设置页 | ✅ | 50 槽位、两档分辨率（2560×1440 / 1920×1080） |
| 战斗公式层 | ✅ | 命中 / 闪避 / 伤害 / 护盾 / 士气 / 碎甲，全部纯函数 + 配置驱动 |
| 棋盘与视线层 | ✅ | 格子类型、占用、Bresenham LoS、可选中性、掩体加成 |
| 属性与状态层 | ✅ | 三层属性 + 三种修饰聚合、单位状态、Hediff、可存档 RNG |
| 武器与开火结算 | ✅ | 武器定义/实例/注册表、一次开火的完整编排 |
| 行动栈与插入点 | ✅ | 回合外插入行动、反应模块化、嵌套保护 |
| 回合流转 | ✅ | 大回合 / 行动轴 / AP / 等待 / 倒地占位 / 胜负 |
| 战斗编排层 | ✅ | `BattleSession` 端到端跑通「两人互射 + 监视插队」 |
| **寻路（AStarGrid2D）** | ✅ **第二轮** | `BattlePathfinder`：读 `GridState`、改障碍必 `update()`、倒地者不阻挡（R-16） |
| **战斗装配（配置 → 会话）** | ✅ **第二轮** | `BattleScenario` + `data/battles/skirmish_3v3.json`（3 对 3） |
| **行动经济补全** | ✅ **第二轮** | 移动 AP 三档计价真正接线（R-27）、新增通用技能 `ReloadAction` |
| **倒地倒计时** | ✅ **第二轮** | `DownedTimer`：随机 4~8 回合后死亡，边界值来自 `balance.json` |
| **敌人 AI（v1）** | ✅ **第二轮** | 能打就打 → 空弹匣换弹 → 移动到更好落点 → 开监视；只产出 `BattleAction` |
| **手绘 TileMap 地形** | ✅ **第三轮** | 用户亲手画的 16×10 地图（160 格：空地 112 / 可通过掩体 28 / 不可通过掩体 16 / 纯障碍 4）；材质压到 32×32 实现无缝 |
| **手绘地图 → 逻辑棋盘** | ✅ **第三轮** | `TileMapBoardBuilder`：TileMapLayer 一次性读成 `GridState`（按贴图文件名映射地形） |
| **战斗场景可视化（自动演示）** | ✅ **第三轮** | `scenes/battle/battle_3v3.tscn`：单位/血条/倒地/阵亡/HUD；AI 对 AI 实测 6 回合打完 |
| **战斗界面（UI-01 → UI-14）** | ✅ **第四轮** | 选中/移动范围（XCOM 式圆角荧光描边）/ 技能栏 / 开火预判与提交 / 探身箭头 / 伤害飘字 / 上方角色栏 / 右方信息面板（含数值来源）/ 左方行动轴（星铁式）/ 回合横幅 |
| **战斗界面（UI-20/21/22/24）** | ✅ **第五轮** | 蹲伏 / 协助撤退 / 副武器开火 / 悔棋（含寻路缓存修复） |
| **表现层时序** | ✅ **第五轮** | 准星→瞄准虚线→飘字的时间轴（敌我双方同款）、走位动画播完才继续推进 |
| **素材类型与占地声明** | ✅ **第七轮** | `data/ui/asset_declarations.json` 覆盖 264 个素材（地表/半身/全身/岩浆墙/装饰）+ `TileMapBoardBuilder` 双层读取 + 旧地图掩体无缝迁到 `Props` 层 |
| 叙事系统（台词气泡） | ❌ | 未开始（`LINE_TRIGGER` 事件通道已就绪） |
| ~~素材接入（UI-15 / UI-16b / UI-17 / UI-18 / UI-19）~~ | ✅ **第八轮** | 地形 32×32 / 掩体占地 / **六人分层小人 + 离线调参页** / 子弹贴图与朝向 / RimWorld 口径状态图标 |
| 素材接入（UI-23 元素技能） | ❌ | 阻塞于 T-107（用户定「最后做」） |

### 2.2 硬指标

```
测试套件：59 个（全部为 -s 脚本套件）
断言总数：4,733 项，全部通过（70 套件）
主场景启动：--quit-after 60，exit=0，0 个脚本错误
战斗相关脚本：shared 5 / systems/combat 18 / systems/rng 1 / **systems/conditions 2** / core 34（+ 2 个既有）/ core/ai 6（913 行）/ ui/battle 38
测试脚本：60 个（+ tests/support/ 共享辅助）
离线工具：1 个（tools/pawn_tuner.html 小人分层调参页，非运行时、不进游戏包）
数据文件：30 份 JSON（combat 1 / ai 1 / battles 2 / weapons 5 / hediffs 4 / units 6 / ui 6 / reactions 2 / **equipments 3**）+ 1 份 .tres（data/fx/snowflake.tres）
```

> **素材入库口径（2026-11-23 用户裁决「可以入库」）**：运行时必需的分层小人素材已提交
> —— `assets/ui/pawns/preset/` + `game_char_{body,hair,headgear}/`，共 **666 个文件（333 png + 333 `.import`）/ 约 2.1 MB**。
> **不入库**：`ALL_CHARACTERS/`（3250 个 raw 素材）与 `Assets.zip` —— 它们是烘图用的原始素材源，
> 与 `textures/` / `cosplay_appreal/` 同类，运行时不需要（见 CONVENTIONS §8.5.1 烘焙口径）。
> 同样不入库的还有：`assets/filth`（18 张）、`assets/gas`（1 张）—— 用户 2026-11-22 已定「现在什么都不做」；
> `assets/scaled/`（只剩 layla 的 18 个中间产物，已无引用）。
>
> **连击 0 AP 发不出去（2026-11-24，A-49）**：AP 0 且面板写着「可额外追击」时，点主武器却提示 AP 不足 ——
> 预览按 `all_remaining()`（要求 AP>=1）算，没把连击的 `free_action()` 传进去。
> 修法：`try_attack` 用**同一份代价**同时喂预览与构造；`show_attack_preview` 同步；预览首行标「连击射击：0 AP」。
> 守卫：`test_combo_shot` 45 项（含场景级「AP 0 + 欠连击真的打出去」，旧代码红）。
>
> **连击上信息面板 + 全员绷带（2026-11-24，A-48）**：
> 连击来自**武器效果**（`bow_01` 的 combo 效果）：命中且还有弹药 -> 授予一次 0 AP 追击 ->
> R-10 让回合保持开启（这是「AP 耗尽不结束回合」的唯一来源）。
> 信息面板「当前角色」块新增一行 `<角色名>（u<id>）：可额外追击敌人 N 次`，用掉连击或切人后消失。
> 六个单位配置全部 `equipment.gear = bandage`（断言查装配结果，不查文本）。
> 真机复核：Vesna 面板显示「可额外追击敌人 1 次」，消费后消失。
>
> **绷带不加血 + AP 耗尽不结束回合根因修复（2026-11-24，A-47）**：
> `play_events` 补 `HEALED` 分支（视图 + 飘字 + 顶栏/面板 + 日志）；`BattleFx.handled_kinds` 让「事件被处理」可断言；
> 连击欠账时 HUD 明确写「AP 已耗尽…点结束回合放弃」。
>
> **绷带「点击后不加血」第三次查明并根治（2026-11-24，A-45）**：
> 根因是**可用性有两个所有者**：`SkillSlot` 把 `_available` 缓存在按钮上，点击时不可用就 `push_warning` 后 return；
> `BattleIntents` 完全信任它 —— 缓存一过期（技能栏只在换人时刷新），点击被**静默吞掉**（实测 `9 -> 9`）。
> 修法：按钮只发信号；`BattleIntents` 用 `availability_of(...)` **实时**判定，拒绝时写 HUD 文案。
> 守卫：`test_ui_battle_bandage` 扩到 34 项（3 条新断言在旧代码上红）。
> 另记一条工作流坑：编辑器会把「已删但仍开在标签页」的场景写回磁盘（`battle_3v3.tscn` 复活过一次）。
>
> **S2 完成（2026-11-24，A-44）**：
> · `ShotPresentation` 独立（我方/敌方/监视三条时间轴 + 弹道），presenter 391 → ~220 行；
> · 推进三件套定型：`BattleDriver`（唯一入口）→ `advance_once`（跑一轮）→ `ShotPresentation`（表现时序）；
> · 生产场景唯一化：`scenes/battle/battle.tscn` + `battle_scene.gd`（原 innertest 改名），测试直接驱动它；
> · 关卡由 `level_id` 启动（`data/battles/<id>.json`），`scenario_path` 保留给调试；
> · `test_battle_scene_model` 扩到 15 项：唯一生产场景 / 防 `battle_*.tscn` fork / 关卡可装配 / 不含规则数值 / **只给 id 就能开战**。
> · **待办**：妖精村 150×250 的性能压测（建盘/寻路/可达范围）列入下一批。
>
> **S2-1 关卡模型落地（2026-11-24，见 SCENE_MODEL.md）**：
> 回答「几十个战斗关卡里哪些公用、哪些私有」并把边界变成结构断言：
> · 公用：规则（core/systems）、流程与表现（driver/presenter/HUD/FX/输入）、平衡与 AI 数值（data/combat、data/ai）；
> · 私有：**关卡数据**（`data/battles/<level>.json`：部队/出生格/目标/叙事）、**地图**（`scenes/maps/<map>.tscn`）、
>   可选 `levels/<level>_hook.gd`（关卡特有机制，禁止复制场景）；
> · 删除 forked 的 `battle_3v3.tscn` + `battle_3v3_scene.gd`（170 行），现在**只有一个战斗场景**；
> · 新增 `test_battle_scene_model`（11 项）：只有一份战斗场景 / 每份关卡 JSON 都能被公用装配器读通 /
>   关卡数据不得出现规则或 AI 数值键。
>
> **地基加固 S0 + S1 完成（2026-11-24，A-43）**：
> **S0 护栏**：`test_ui_structure`（31 项：HUD 部件 / 技能槽 / 悔棋挂件 / 重建不残留）、
> `test_pacing_timing`（20 项：**pacing=true** 下进场 / 双击 / 三连点 / 敌方往返 / 开火表现都不卡）、
> `test_battle_driver`（10 项：重入只补跑、force_busy 不真跑）。
> **S1 单一 driver**：`BattleDriver.kick()` 成为唯一推进入口；`advance_busy` 变只读镜像；
> 结束回合请求绑定「界面正在等输入的单位」（`scene.input_unit_id`），过期请求丢弃。
> 顺带撤掉上一版「过渡期忽略点击」的错误修法与「防抖」补丁 —— 双击语义定为「两次点击 = 两个回合」，
> 只保证不卡死、不残留、不连环跳过。
> **下一步 S2**（拆分 TurnFlow / ShotPresentation / HudState + 删除 forked 3v3 场景）待批。
>
> **「悔棋按钮没了」查明并修复（2026-11-24 用户实机报，A-42）**：`SkillBar.build()` 原来把
> `get_children()` **全量** `queue_free()`，而悔棋按钮是 BattleHud 挂在这一排末尾的外部控件 ——
> 切换单位（授予技能集合变化）触发重建，按钮就被一起删了。修法：只删 `SkillSlot`，
> 并把外部挂件 `move_child(..., -1)` 移回末尾。悔棋套件新增 8 项防回归；
> 老写法下该套件会**直接挂死**（作用在已释放节点上），属于会炸的 bug。
>
> **「结束回合有时不结算 / 卡住 / 要右键一次」查明并修复（2026-11-24 用户实机报，A-41）**：
> 两条真 bug —— ① `request_end_turn()` 自己再 await 一次推进，导致**两个推进循环并行**抢 `advance()`
> （双击会连下一个队友的回合一起吃掉）；② `PlayerActionSource` 结束回合时没清**已排队的行动**
> （那一发留给下一个单位）。修法：推进**单飞**、过渡期间的 END_TURN 点击忽略、
> 结束回合丢弃排队意图、停到等输入前**复查一次**排队意图。新套件 `test_end_turn_flow`（16 项）。
>
> **监视开火的表现序列按用户规格落地（2026-11-24，A-40）**：脚底蓝圈 -> 走到有 LoS 的格子停下 ->
> 敌人身上套**我方**准星（`overwatch.png`，与我方开火同款）-> 我方瞄准线（判定格，含探身箭头）+ 子弹飞出 ->
> 我方**头顶血条上方**「OVERWATCH」-> 扣血/MISS -> 敌人继续行动。六步缺一不可，
> 表现步骤**不受 pacing 影响**（只有时长受影响），步骤名进 `presentation_log` 供按序断言；
> `test_overwatch_scene` 扩到 **32 项**（新增 12 项专测表现顺序与清场）。
>
> **监视「莫名其妙自动取消」查明并修复（2026-11-24 用户实机报）**：实测真相是**监视确实开了枪**
> （3 发齐射，全打空 `dmg=0`），但当时监视射击**没有任何「谁在打谁」的表现、也没有开火日志**，
> 于是玩家看到的就是「圈没了、什么都没发生」。修法见 **A-39 / ARCHITECTURE §13**：
> 触发先发 `OVERWATCH_TRIGGERED`（这个 Kind 以前**没人发**）→ 表现层画准星 + 虚线 + HUD 文案（时长可配）→
> 逐发飘字；监视齐射与普通开火共用同一份 `VolleyReport` 日志；**结算被拒时不再吃掉监视**（改为告警 + 事件保留）。
> 新套件 `test_overwatch_scene`（20 项端到端）钉住：开监视生效 / **别的单位回合不清我的监视** /
> 门禁放行 -> 真结算 -> 耗弹 -> 清空 -> 事件齐全。
>
> **治疗目标选择 + AI 用绷带（2026-11-24，用户口径）**：绷带不再默认自疗 ——
> 玩家点按钮后进入 `SelectionState.Mode.HEAL_TARGET`，**点谁治谁**（友方或自己；点敌人明确提示「不能治疗敌人」）；
> AI 按 `data/ai/weights.json` 的 `heal` 段行动（自己 <50% 自救；否则救 8 格内「绷带已用掉」的残血队友），
> 技能按 `kind=heal` 查找（不写死名字）。新套件 `test_heal_targeting`（27 项）+ 场景测试扩到 27 项。
> 连带：两名敌人（vesna / vodyanitsa）配了绷带，让 AI 治疗路径在 3v3 里真的可触发；
> 护具改成「DEF +10%」（按百分比平摊，避免低 DEF 单位相对收益过大）。
> ⚠️ **3v3 演示基线因此变为 `defeat / 回合 3`**（原 victory/9）—— 见下方「关于 3v3 基线的提醒」。
>
> **T-109 装备 + T-108 绷带（2026-11-24）**：`data/equipments/*.json`（`slot=armor` 折属性 / `slot=gear` 授予技能）；
> 护具以「来源」整份登记进 `AttributeSet`（A-09）；绷带授予「使用绷带」（+2HP、一场一次、1 AP 不结束回合）；
> 技能栏改为「通用 10 项 + 装备授予」，用完按钮灰且文案「技能已耗尽：不可用」（次数从 `UnitState` 现读）；
> `HealAction` 走先验后扣、拒绝不产生副作用；治疗目标 **v1 = 自己**（A-38）。新套件 `test_equipment`（42 项）。
>
> **监视 + 探身门禁修复（2026-11-24，用户实机报）**：`OverwatchModule.can_trigger()` 以前只按监视者真实格子判视线，
> 而结算会探身 —— 于是「探身后才看得见的格子」永远不开枪。现在门禁直接调 `CombatPeek.resolve_positions()`，
> 与结算共用同一份判定位置（**A-37**）；同时修掉 `OverwatchAttackAction` 把 `defender_is_exposed` 硬编码 true
> 的坑（那等于给移动者凭空造探身格 ⇒ 目标躲掩体后也会被隔墙打中）。新套件 `test_overwatch_peek`（16 项）。
> 连带 `battle_3v3` 基线：回合 10 → **9**。
>
> **T-106 连击全部落地（2026-11-23）**：`UnitState` 记「欠一次免费射击」（`grant/has/consume/clear_combo_shot`），
> `ComboShotAction` = 0 AP + 不结束回合 + **不能循环**（内层 `allow_combo=false`），结算链路完全复用 `AttackAction`；
> `UnitTurnAction` 在「AP=0 但还有欠账」时**不结束回合**；R-10「弹药耗尽时不触发」补进 `AttackResolver`；
> 玩家点敌人即触发连击（技能栏主武器按钮在 AP=0 但有欠账时保持可点并注明「可连击（0 AP）」）。
> `battle_3v3` 基线随之变为 **victory / 回合 10**（旧 12）；headless `skirmish_3v3` 为 victory / 8（决策里出现 7 次连击）。
>
> **逐发飘字已落地（2026-11-23，T-106 表现层部分）**：新增 `SHOT_RESOLVED`（一发一条，`VolleyEvents` 统一发射）+ `HEDIFF_DAMAGE`；
> `BattleFx` 按发跳数字、打空跳 MISS、逐发之间间隔可配（`shot_popup_seconds`）；`DAMAGE_DEALT` 仍是「整次开火一次受伤事件」（R-08），
> 但**不再出数字**，避免「三连发 + 一个总数」。监视开火也走同一条逐发链路（以前它一条事件都不发）。
> 仍未做：连击的「选目标再压一次」挂起流程（R-10 的那一半）。
>
> **关于 3v3 演示基线的提醒（2026-11-24 实测）**：`skirmish_3v3` 的胜负对**任何**数值微调都极其敏感 ——
> 护具从「无加成」改成「DEF +10%」就把结果从 `victory/回合 8` 翻成 `defeat/回合 3`
> （确定性 RNG 级联：命中率一动，后续所有掷骰序列全变）。所以这个演示**只能当「能跑完、不崩」的回归**，
> 不能当平衡指标；平衡结论必须等 T-953 用统计口径（多 seed / 期望 TTK）来判。
>
> **条件语言底座已就位（2026-11-23，P4-b / ARCHITECTURE §10）**：`shared/condition_facts.gd`（单位事实 21 项）+
> `shared/condition_context.gd`（**self / source / target 三槽位 + 事件上下文**）+
> `systems/conditions/{condition_rule, condition_eval}` + `tests/test_conditions.gd`（61 项）。
> 角色技能的条件从此**写配置不改代码**；事件驱动技能与「按钮能不能点」共用同一个求值器。
> 三个消费点（技能可用性 / 反应模块闸门 / 台词触发）尚未接入，分别落在 T-103、T-108、T-003。
>
> **轮次编号说明**：下文「第 N 轮」沿用当时的实时叫法，与 `doc/<时间戳>/` 目录名**并不一一对应**；
> 引用时**以任务编号为准**（`D-xxx` / `UI-xx` / `TECH-01` / `R-xx` / `A-xx`）。

> **第十轮增量（2026-11-22，用户实机报的两个 bug）**：
> ① **R-51**：站在掩体格上的人不能探身（半身掩体可通行是 R-12 允许的，但「站在掩体上」≠「处在掩体后」）——
>    `CombatPeek.find_cell` 加一条前置，攻防两侧共用；
> ② 开火时间轴的收尾补回「清探身箭头」（TECH-01 搬移时漏搬了一行，实机表现为箭头残留）；
> ③ **R-52**：探身还要求本人与掩体**正交相邻**（用户实机报「Vesna 与掩体斜对角却探身」）——
>    `find_cell` 记录「本人是否正交贴着射线上的某堵掩体」，否则 `NO_CELL`；
> ④ **R-14 实现修正**：探身不给「隔墙打」豁免（`can_be_targeted` 以前只要「在监视中」就返回 true，
>    现在只判「到判定位置有没有 LoS」）—— 这是用户第三次报的「红线却打中」的真凶；
> ⑤ 断言 2342 → **2353**；三处修复都验过「注掉修复则断言变红」；
> ⑥ **全盘不变量扫描**：每个单位 × 每格 × 每个敌人 × 监视开/关 = 1970 次合法开火（166 次探身），
>    **合法开火里出现红线 = 0**；
> ⑦ **A-33 战斗结束的表现契约**：结果横幅**常驻不淡出**（胜利金 / 失败红）+ **结束后冻结输入**
>    （以前点一下棋盘就把「战斗结束：defeat」覆盖成「选中 u…」，玩家看到的就是「什么都没显示」）；
> ⑧ 断言 2353 → **2367**（banner +7 / scene_flow +7）；
> ⑩ **UI-18 子弹贴图 / UI-19 状态图标**：弹道素材由武器定义 `projectile` 驱动（近战为空不画），
>    状态图标 4 种映射 + 素材缺失自绘兜底；
> ⑩.1 用户复验报「子弹竖着平移」：素材朝上画、`angle()` 以朝右为 0，漏了 +90°；**旧断言还把这个 bug 当成正确行为**
>    （只测了「右飞 rotation≈0」）。已改成 `angle()+PI/2`，并把 右/下/左/上/斜向 五个方向钉死；
> ⑩.2 Spine 插件决定**不进版本库**（第三方商业运行时 + 53MB 二进制），已写进 `.gitignore`；残留的半个 DLL 已删，导入不再报错；
> ⑩.3 断言 2367 → **2417**；
> ⑫ **T-111 AI 走位换射击位**：`AiMovePlanner.best_firing_spot()` + `AiBrain._decide_reposition()`，
>    门槛 `reposition_margin`=15%，要求 ≥2 AP 且走完仍能开火；3v3 **25 → 12 回合**；
>    验收：`reposition_to_fire` 4 次、连续移动最长 2 次、空转 0 次；
> ⑫.1 **UI-19 按 RimWorld 口径重做**（用户 2026-11-23 实机复验）：阵亡的叉**打在身上**、其余状态在**本格右上角 + 上下晃动**、
>    **不垫黑底**、**不越出本格**（`status_icon_rect()` 唯一摆位入口，测试在所有晃动相位下断言不越格）；
> ⑭ **UI-17 竖直切片：Layla 换成真小人**（`PawnSprite`）：**5 层**拼装、3 向 + 西向翻转、
>    高 1.6 格（宽随素材≈1.2 格）× 按内容包围盒缩放 × 脚底 +6px；血条挂头顶；没配素材的角色退回圆点；
>    修正：第一次漏了**通用身体 + 通用头部**（把 `game_char_body` 当身体，其实是衣物）导致没脸没身体 ——
>    通用层是 128 画布用 front/side/back、角色层是 256 画布用 south/east/north，**每层铺进同一矩形**即对齐；
>    hair 上移 5%、headgear 上移 7% 露脸；
>    第二次纠正：**层间偏移量 = 0**（参考图就是平铺合成）；之前太宽/看不见脸的真因是三处画法错误：
>    按身体定尺度（放大 33%）、照搬 RimWorld 的头部 1.5×（兜帽撑到 1.4 格）、**把整张画布压进内容包围盒**（图层错位）；
>    现在取「宽 ≤1 格 / 高 ≤1.6 格」更紧者（实际 1.00×1.47 格），顺序 body→head→hair→apparel→headgear；
>    第三次（用户用 `tools/pawn_tuner.html` 摆定）：**头部系整体上移 25% 画布**，身体/衣物不动 → 脸终于露出来；
>    Layla 实际尺寸 **0.88 格宽 × 1.60 格高**（合「宽 0.8 / 高 1.6」）；
>    第四次：小人**转向**修复（朝向变了必须 `queue_redraw()`，否则补间在动、`_draw` 不重跑 = 机械平移）；
>    新套件 `test_ui_battle_pawn_sprite` 26 → **52 项**；套件 43 → **44**，断言 2440 → **2492**；
> ⑯ **Vodyanitsa 接入**：AI 生成的白底 JPG → 去白底/去水印/按 Layla 归一化（衣物高 137 底 238、头发高 139 底 209）→ 256² PNG；
>    新增单位开关 `show_body`（她的衣物自带四肢）、`head_scale: 0.6`；并修掉「`draw_into` 没应用每层 scale/dx」的真 bug；
> ⑰ **调参器 v2**：每层可框选拉伸（8 把手 + 独立 sx/sy），导出带反向烘图参数；
> ⑱ **调参器 v3（分方向）**：正面/侧面/背面各存一套，导出 `directions.{south,east,north}`；
>    同时修了四个坑：输入框乱跳、没点把手也被拉伸/图层飞走、「拉大一层反而全体缩小」、**网页与游戏整体错位 13px**；
> ⑲ **八个数据开关/口径落地**：`show_body` / `head_scale` / `layer_order` / **按朝向的 `layer_fit`** /
>    侧视不限宽（正背仍 ≤1 格）/ 官方素材「512→256 等比」/ AI 素材「逐层归一化」/ 头冠 135×110 框；
> ⑳ **六个小人全部组装完成**：Layla .88×1.60 / Vodyanitsa .95×1.60 / Nicole 1.00×1.60 /
>    Vesna .99×1.60 / Linnea 1.00×1.39 / Sandrone .95×1.60；断言 2484 → **2492**；
> ⑮ `battle_3v3` 基线：`victory/回合6` →（R-52）`defeat/回合28` →（R-14 修正）`victory/回合25`
>    →（T-111）**`victory/回合12`**。回合数砍半正是 T-111 想要的效果。

> **第九轮增量（2026-11-22 23:10，TECH-01 场景脚本拆分）**：
> `battle_scene.gd` **1169 → 357 行**，拆出 6 个**地图级通用组件**：
> `battle_hud`(246) / `battle_unit_views`(183) / `battle_board_presenter`(137) / `battle_presenter`(269) /
> `battle_intents`(308) / `battle_undo_controller`(106)。
> 依赖图是 DAG（叶子 ← presenter ← intents ← 场景），组件间零类型依赖、**无解析环**；
> 场景保留同名 facade，**87 项场景断言一条未改**，43 套件 / 2342 断言全绿；
> `battle_3v3` 仍 `victory, 回合 6`、`battle` 9 个约定节点全命中。

> **第八轮增量（2026-11-22，树/家具/植物入 TileSet + 切图 + 掩体贴图口径）**：
> ① **家具 46 → 112 块 32×32**（`<原名>_r{行}c{列}.png`），原物件整体尺寸记在声明表 `sliced_objects`（36 条）；
> ② **树不切**：64×64 单 tile + `texture_origin=(0,16)`，根部占本格、树冠上溢一格（SubViewport 1:1 实测）；
> ③ 三个物件 TileSet：`wall_tileset`(128) / `furniture_tileset`(112) / `plant_tileset`(55)；
>    场景的 `Props` 拆成 **`PropsWall` / `PropsFurniture` / `PropsPlant`** 三层（排在 Terrain 之后、单位之前）；
> ④ 两个战斗场景的墙与沙袋统一换成 **`r3c0.png`**（单格孤立掩体；`r0c3` 是十字路口连接件）；
> ⑤ 断言 1994 → **2342**，43 套件全绿；3v3 回归仍 `victory, 回合 6`，棋盘类型逐格不变。

> **第七轮增量（2026-11-22 21:10，UI-15 + UI-16 + UI-16b 合并交付）**：
> 套件 42 → **43**（新增 `test_asset_declarations` 129 项），断言 1560 → **1994**；
> ① **所有地表贴图一律 OPEN** —— 以前拿 gravel/roughhewnrock/roughstone 冒充掩体，是素材不足时的测试手段；
> ② 新增**声明表**（唯一真相）：tiles=地表、furniture=半身、wall 六种=全身 / `rockflecked_atlas_m` 红=岩浆墙(纯障碍) / sandbags=半身、
>    plant 32×32=装饰(OPEN) / 64×64 树=全身且只占 1×1（向上溢出 1 格）；
> ③ `TileMapBoardBuilder` 改为**读表 + 多层**（Terrain 地表 → Props 物件，后层覆盖前层，多格按锚点展开）；
> ④ **旧地图无缝迁移**：原来 8/28 格「可通过掩体」→ 沙袋、10/16 格「不可通过掩体」→ 岩石墙、4 格「纯障碍」→ 岩浆墙；
>    `battle` 与 `battle_3v3` 的 `GridState` 与迁移前**逐格相同**，3v3 回归仍 `victory, 回合 6`；
> ⑤ 删掉 1×1 像素的破损图 `tiles/underwall.png`；8 张图集原图移出项目到 `_vendor/wall_atlas/`；
> ⑥ 新增 `assets/ui/wall/wall_tileset.tres`（128 源），`battle_tileset.tres` 扩到 35 源（source 0..3 顺序不变）。

> **第六轮增量（2026-11-22 19:55，文档对齐 + 技术债立项，无代码改动）**：
> ① `battle_3v3` 回归基线由 `defeat` 更正为 **`victory, 回合 6`**（代码与 CHANGELOG 已经是 victory，文档滞后）；
> ② **UI-16 澄清为「切分已完成」**，真缺口是**多格障碍占地声明** → 新任务 **UI-16b**（A-31，方案 B 切分）；
> ③ **TECH-01 立项**：`battle_scene.gd` 1169 行按「通用 / 剧本」拆分（A-32）；
> ④ 修正文件计数漂移（`systems/combat` 14→16、`ui/battle` 4→31、`core` 25→28+2）；
> ⑤ 652 个未跟踪素材按用户裁决**不提交**（raw 未归一化；当前没有换机器需求）；
> ⑥ 实测复核：42 套件 / **1560 项断言全绿**、主场景 `--quit-after 60` exit=0。

> **第五轮增量（2026-11-22，战斗界面收口 + 规则修订）**：
> 套件 19 → **42**，断言 952 → **1560**；
> 新增 `ui/battle/` 11 个表现层模块（`board_view` 圆角描边、`aim_line`、`range_outline`、`info_panel`、`hero_portrait`、`vitals_bars`、`skill_slot`/`skill_bar`、`attack_preview`、`fx`/`damage_popup`、`turn_order_bar`、`turn_banner`、`undo_button`、`retreat_marker`）；
> 新增 core/表现层行动：`UndoMoveAction` / `CrouchAction` / `AssistRetreatAction`；
> **规则修订**：R-48 LoS 改 supercover（对称、红段 ⇔ 判定）、R-49 悔棋条件、R-50 撤退离场与 `>>` 标记；
> 数值：单位配置拆成一人一份（HP 9~16 的 XCOM 尺度），武器伤害重标定（弓 4 / 连发 2×3 / 狙击 8 / 剑 7）；
> 行动顺序改为**完全由各角色 MOTIVE 决定**（删掉 arena 里的 `level1_override`）。

> **第四轮增量（2026-11-21，战斗界面专题开工）**：
> 套件 18 → **19**（新增 `test_resource_refs` **171** 项，UI-00 资源引用守护），
> 断言 781 → **952**；新增 `scenes/battle/battle.tscn`（A-28）+ `ui/battle/battle_scene.gd`；
> 素材第一批「直接放缩」产出 189 个 png 到 `game/assets/scaled/`（原图未动）。

### 2.3 能做什么 / 不能做什么

**现在能**（有画面，玩家可操作）：
- F6 打开 `scenes/battle/battle.tscn`：**完整玩家操作** —— 左键走 / 点敌人锁定 → 再点确认开火 / 右键或 Esc 结束回合；
- 棋盘：蓝黄两档行棋范围（连通区域圆角荧光描边，含本单位所在格）、探身箭头、瞄准虚线（与阻挡格重合段变红）；
- 上方角色栏（头像框按定位 + 大头照 + HP/WILL 双条）、左方行动轴（横向头部裁切头像 + 阵营边框 + 局内 UID + 当前行动者高亮）、右方信息面板（当前角色/选中目标 + 武器/装备/Hediff 折叠 + 开火预判 + 数值来源）；
- 技能栏 10 个按钮（移动/监视/主武器/副武器/近战/蹲伏/等待/协助撤退/换弹/结束回合）+ 悔棋按钮；
- 反馈：敌方开火前准星 → 瞄准虚线 → 飘字；我方开火同款；回合与单位横幅；撤退单位离场留 `>>`。

**现在能**（headless）：
- 从一份 JSON 场景配置装配出一场战斗（棋盘 + 双方部队 + 武器实例 + 确定性随机流）；
- **双方全由 AI 驱动，自动打完一场 3v3** 并产出战报（攻击 / 移动 / 换弹 / 监视 / 伤害 / 阵亡）；
- 按 MOTIVE 排出行动轴（每个大回合重排），提交开火 / 移动 / 换弹 / 监视 / 等待 / 蹲伏 / 协助撤退 / 副武器射击 / 悔棋 / 结束回合；
- 移动按 SPEED 分档扣 AP；监视在敌方回合内插队开火；士气广播；倒地随机 4~8 回合后死亡；
- 寻路（AStarGrid2D）+ 无路径判定 + 倒地者不阻挡；全状态 JSON 往返（棋盘 / 单位 / RNG）。

**现在不能**：
- 台词气泡无消费者（`LINE_TRIGGER` 事件没人听）→ T-003；
- 连击的「选目标再压一次」挂起流程未做（T-106）；治疗 / 护具加成 / 战斗中存档组装未接（T-105/T-108/T-109）；
- 小人还缺 **服装层（`preset/apparel`）、武器层、Spine 骨骼动画**（无素材，A-36 只做到 body/head/hair/角色衣物/headgear 五层）；
- 角色独有元素技能缺数据通道（T-107 → UI-23）。

---

### 2.4 2026-11-24 收口状态（战斗层已跑通：当前范围 = 无插队技能）

用户结论：**“战斗层至少在现在，在一个没有多少插队技能的状态下跑通了。”**

| 项 | 状态 | 证据 |
|---|---|---|
| 单一推进者 | ✅ | `BattleDriver.kick()` 唯一入口（A-43），并行/重入全部由 driver 挡 |
| 生产战斗场景唯一 | ✅ | `scenes/battle/battle.tscn` + `level_id` 启动（A-44）；`test_battle_scene_model` 防 fork |
| 开火时间轴独立 | ✅ | `ShotPresentation`（A-44），监视六步实测通过（A-40） |
| 装备 / 绷带 | ✅ | 六角色全部 `gear=bandage`（A-48）；治疗链路 + 视图/飘字断言（A-47） |
| 连击 | ✅ | 来自武器效果 `bow_01`，0 AP、命中触发、可追击一次；面板显示来源与欠账（A-48/A-49/A-50） |
| 小人武器贴图 | ✅ | 武器定义 `sprite` 驱动；锚定头部下巴、最上层、斜放（A-52）；调参器 v4 |
| 静默失败 | ✅ 已封 | 所有拒绝走 `Reject.warn`（控制台 + HUD 双通道），`test_reject_log` 7 项守护（A-46） |
| 回归效率 | ✅ | 全量 74 套件 / 4,733 断言，**并行约 16 秒**（`game/tools/run_all_tests.ps1`，AGENTS §0.1） |

**没做的（明确留到下一阶段）**：插队/回合外技能的通用编排（只有监视一个特例）、几十个关卡的数据化、大地图（150×250）压测。

---

## 3. 下一步（2026-11-24 重写：三件事，见 `TASKS.md` 的「规划」章节）

| 顺序 | 做什么 | 为什么现在做 | 任务 |
|---|---|---|---|
| 1 | ~~大地图压测~~ + ~~`MoveRange` 改 BFS~~ **均已完成** | 150×250 上 `MoveRange.compute` **977.5ms → 2.3ms**；等价性 1,440 项；真机 10 局带动画验收通过 | T-221 ✅ / T-222 ✅ |
| 2 | **关卡数据化 v2**（`map` / `objectives` / `narrative` / `hooks` + `_index.json`） | 几十个关卡靠它复用，不是靠 fork 场景 | T-201 / T-202 |
| 3 | **插队模板**（触发 → 转移回合权 → 插队者行动 → 归还） | 大量回合外技能靠它批量实现；一个技能一套代码是灾难 | T-211 ~ T-215 |

> 完整方案（文件规划、JSON schema、验收指标、风险对策）见 `TASKS.md` →「规划（2026-11-24 第五轮结束时）」。

### 3.0 保留的历史裁决（2026-11-23 用户裁决后重写，供追溯）


> 本节做口径校正时重写：原文停在「第 0 步 = UI-16b → 下一步 TECH-01、第 1 步 = M5 素材接入」，
> 而这两批**早已交付**。判断依据是任务编号与断言，不是叙述。

### 已经不是「下一步」的东西

UI-15 / UI-16 / **UI-16b** / **UI-17** / **UI-18** / **UI-19**（M5 全部）、UI-01~UI-14、UI-20/21/22/24、
**TECH-01**（A-32，场景 1169 → 357 行 + 6 个地图级组件）、**T-111**（AI 走位换射击位，3v3 25 → 12 回合）。

### 剩下的东西 + 用户 2026-11-23 定下的顺序

| 顺序 | 项 | 状态 | 说明 |
|---|---|---|---|
| **1** | **T-003 叙事系统（台词气泡）** | 待裁决 | `LINE_TRIGGER` 只发不收、`BubbleLayer` 是空壳。**开工前必须先定通道**：订阅 `BattleEvent` 队列，还是新增 `EventBus` Autoload（后者须在 ARCHITECTURE §7 登记） |
| **2** | **逻辑债四件套**：T-105 存档组装 / T-109 护具加成 / T-106 连击挂起 / T-108 治疗 | 待做 | 只动 `core/`，依赖方向不变；四个各自独立、可单独验收 |
| **3** | **T-103 + T-101**：反应模块改「角色配置 + 装备」装配；`HEDIFF_TICK` / `DAMAGE_DEALT` 插入点真正产生 | 待做 | T-103 是 A-04 的欠账（现在靠代码注册） |
| **4** | **T-953 平衡校准** | **用户定「最后做」** | DEF 3 只给 7% 闪避、全场 ARMOR=0（减伤链空转）、`free_range=4` 让 4 格内必中；只改 `data/`，不动公式 |
| **5** | **UI-23 元素技能** | **用户定「最后做」** | 阻塞于 T-107（技能改三级属性的数据通道）；涉及小人精灵动画 |

> 1~3 都落在 `core/`，**按 1 → 2 → 3 串行**（并行会抢同一批文件）。每一批的做法与验收在动手前先写进 `TASKS.md`。

---

## 4. 已知约束（不要踩）

| 约束 | 出处 |
|---|---|
| 禁止在战斗流程里为某类反应写特例分支 | A-02 |
| 禁止按角色 ID 在代码里硬编码技能 | A-04 |
| 逻辑层禁止出现 `await` | A-05 |
| 公式只在 `systems/combat/`，编排在 `core/` | A-13 |
| 依赖方向只能是 `shared ← systems/* ← core` | A-12 |
| 每份可变状态只有一个所有者 | A-17 |
| 整次开火是一个原子步，多发之间不插队 | R-09 |
| AP 在**大回合**开始时刷新，不是每个单位回合 | R-29 |
| `on_overwatch` 不能在 `end_turn` 清除 | `turn_manager.gd` 注释 |
| RNG 的 seed/state 必须存字符串 | R-34 |
| 移动 AP 必须走 `ApEconomy.move_cost()` + 状态所有者的 `spend_ap()`（先验后扣） | R-27 / §3.4 |
| 倒地倒计时只能经 `DownedTimer` roll（不要在别处写 `4~8`） | R-15 |
| 棋盘寻路必须用 `AStarGrid2D`，改障碍后必须 `update()` | AGENTS §3.3 |
| `textures/`、`cosplay_appreal/` 是外部资源源目录，Agent 不得写入 | AGENTS §2 |

---

## 5. 运行与验证

```powershell
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj  = 'D:\Genshin_chess\game'

# 新增 class_name 或移动脚本后必须重建类缓存，否则会出现「Identifier not declared」
& $godot --headless --path $proj --import

# 跑全部 74 个套件（4,733 项断言）—— 自动发现 tests/*.gd，不用手写列表
$total = 0
Get-ChildItem "$proj\tests" -Filter 'test_*.gd' | ForEach-Object {
    $out = & $godot --headless --path $proj -s "res://tests/$($_.Name)" 2>&1
    $line = ($out | Select-String '^检查' | Select-Object -Last 1)
    if ($line -match '检查 (\d+) 项') { $total += [int]$Matches[1] }
    "$($_.Name) :: $line"
    $out | Select-String '\[FAIL\]|Parse Error'
}
"TOTAL=$total"

# 看一场双方全 AI 的 3v3 战报
& $godot --headless --path $proj -s res://tests/test_battle_ai_3v3.gd

# 验证主场景不被破坏（F5 等价）
& $godot --headless --path $proj --quit-after 60
```

> **主场景启动时会打印 `2 resources still in use` 的警告 —— 这是欢迎页背景音乐在 headless 下
> 未干净释放的既有现象，与战斗核心无关，不要当成回归。**
>
> 项目自身**没有任何 Autoload**（示例背包包已整体移出 `game/`，ARCHITECTURE §7.2）。

---

## 2026-11-25 更新：大地图管线打通 + 地图编辑器可用

### 本期完成的阶段
| 阶段 | 状态 | 证据 |
|---|---|---|
| T-222 MoveRange 改 BFS | ✅ | 150×250 上 977.5ms → 2.3ms；等价性 1,440 项 |
| P3 地图数据 → GridState → TileMapLayer | ✅ | `MapData` / `MapLoader` / `MapView`；sample_map 220×180 载入 23ms |
| P5 相机 | ✅ | 缩放 0.5–2.0、右键/拖拽平移、边界钳制、跟随我方单位（`test_camera` 19 项） |
| P4 编辑器第一步：多格家具还原 | ✅ | 112 块 → 46 件（36 件多格），拖放整件落位 |
| P4 编辑器第二步：区域/湖笔刷 + 一键生成 | ✅ | 9 个预置区域、湖区笔刷、参数面板、导出完整地图 JSON |
| P4 编辑器第三步：手绘层 + 分类页签 | ✅ | 8 个页签 291 件；墙/草/树/碎石/污渍手绘；门拆出并烘焙 32×32 |
| 树层回归修复 | ✅ | 文档只对草/碎石要求成簇 → 树改单格散布 |
| 水体底色层 | ✅ | 半透明水贴图先垫 ocean 底（11,494 格） |

### 计数
- Godot：**74 套件 / 4,733 断言**（并行约 16s），主场景 smoke exit=0；
- 工具：`test_mapgen` 92、`test_editor_core` 35、`test_furniture_catalog` 25、`test_map_editor_dom` 48、`test_pawn_tuner` 48。

### 下一步
1. 编辑器里用 250×175 / 90×115 生成真图，验收「4~7 大块」观感；
2. 妖精村：画区域 → 生成 → 手修墙/家具 → 关卡 JSON（6 单位）→ Godot 里跑 10 局带动画对局（`tools/verify_10_games.gd`）。

---

## 2026-11-26 收口

| 项 | 当前值 |
|---|---|
| Godot 全量 | **75 套件 / 4,750 断言**（并行约 16s），suites 全绿，smoke exit=0 |
| 业务代码 | 137 文件 / 18,550 行（不含 addons） |
| 测试 | 76 文件 / 14,990 行；合计 213 文件 / 33,540 行 |
| 工具脚本 | 56 文件 / 18,331 行（按类分目录） |
| 资产 | 2,471 张贴图、56 份 JSON 配置、9 个场景 |
| P1 契约 | 存档 / 编队 / 技能元数据 / 关卡 v2 / 波次底层 全部完成 |
| P2 选人 | 阿廖莎自动 + 沃雅妮莎必选、立绘侧栏、六栏位编辑器分类 |
| 编辑器 | 底图预置、单位读文件、盟友/敌人/第三方、波次、导入导出 |

**下一步**：明天手绘妖精村（载入 115×90 底图 → 加波次 → 放敌我出生格）；随后 P4 波次适配器与 WAVE3 过场、P3 台词气泡。core 精简与架构守卫已完成（A-93）。
