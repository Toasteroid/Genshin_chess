# BUILD — 项目结构地图（新会话从这里开始）

> **用途**：一张图看懂「项目由什么组成、谁依赖谁、哪些是各章公用、哪些是某一章私有」。
> 开工前先读这张图，再读 [`AGENTS.md`](AGENTS.md)（尤其 §15 禁止平行系统 / §16 血泪教训）。
> **维护**：目录职责或依赖方向变了，必须同一个提交里更新本文件（与 DECISIONS 同级）。

**当前实测数字**：游戏脚本 236 个 `.gd`（shared 7 / core 79〔含 ai 19〕/ systems 55 / ui 93 / testing 2）、
场景 19 个 `.tscn`、内容数据 115 个 `.json`、回归套件 215 个测试脚本（**212 套件 / 7,232 断言 / 0 失败 / ~102s**）、
Godot **4.7.2**（.NET 版）。

---

## 一、依赖树（从根往下逐级展开）

依赖方向**只能向下**：`ui → systems → core → shared`，加上横向的 `data`（纯数据，谁都能读，它不依赖任何人）。
`shared/` 的出边必须为零（ARCH_GUARD 强制）。

```mermaid
graph TD
  Game["Game 仓库根<br/>AGENTS.md · DEVELOPMENT.md · BUILD.md · doc/"]
  Proj["game/  Godot 工程根<br/>project.godot · 4.7.2 mono"]
  Game --> Proj

  Proj --> Scenes["scenes/  19 个 .tscn<br/>装配器：只接线，不写规则"]
  Proj --> Scripts["scripts/  236 个 .gd"]
  Proj --> Data["data/  115 个 .json<br/>地图·关卡·剧本·单位·技能·武器·Hediff·AI·战役图·资产归属"]
  Proj --> Assets["assets/ · textures/ · cosplay_appreal/<br/>美术与音频资源"]
  Proj --> Tools["tools/  run_all_tests.ps1 · mapgen/ · godot_tools/ · tests/"]
  Proj --> Addons["addons/  spine · better-terrain · godot_ai"]

  Scripts --> UI["ui/  93 个 .gd<br/>表现层（可依赖 systems/core/shared）"]
  Scripts --> Systems["systems/  55 个 .gd<br/>领域服务（禁止依赖 core）"]
  Scripts --> Core["core/  79 个 .gd（含 ai/ 19）<br/>战斗规则真相层（禁止依赖 ui）"]
  Scripts --> Shared["shared/  7 个 .gd<br/>零出边：谁都能依赖它"]
  Scripts --> Testing["testing/  2 个 .gd<br/>全流程点击驱动"]

  UI --> UIBattle["battle/  74 个 .gd<br/>battle_scene（装配器）· battle_presenter · battle_intents<br/>battle_hud · battle_story_host · battle_save_coordinator · unit_view"]
  UI --> UIScreens["选关/选人/存档/主页/尾声<br/>level_select_page · party_select_page · saves_page · house_scene"]
  UI --> UIAudio["audio/  bgm_player<br/>当前音乐的唯一所有者"]

  Systems --> SysCombat["combat/  22 个<br/>命中·闪避·伤害·护甲·盾·Hediff·武器·装备·被动·视线"]
  Systems --> SysScript["script/  6 个<br/>script_definition · story_runner · story_actions（唯一词表）<br/>story_skip_planner · story_digest · script_world"]
  Systems --> SysSave["save/  5 个<br/>save_service（唯一写入口）· save_store · save_data<br/>campaign_progress · save_search"]
  Systems --> SysCampaign["campaign/  2 类<br/>campaign_graph（解锁唯一判据）· mission_objectives"]
  Systems --> SysAssembly["assembly/  9 个<br/>content_validator · volume_audit · volume_scope · content_families"]
  Systems --> SysSession["session/ · map/ · rng/<br/>battle_request · map_data · deterministic_rng"]

  Core --> CoreState["状态与回合<br/>grid_state · unit_state · turn_manager · battle_session"]
  Core --> CoreActions["行动栈<br/>battle_action（基类）· battle_director<br/>move/attack/carry/heal/turn_* 等 21 个子类"]
  Core --> CoreCombat["唯一开火链<br/>combat_fire_service → combat_target → attack_resolver"]
  Core --> CoreRules["规则件<br/>level_clear_rule（关卡怎么结束）· ap_economy<br/>battle_pathfinder · battle_snapshot · survivor_timer<br/>extraction_zone · patrol_driver"]
  Core --> CoreAI["ai/  19 个<br/>tactical_ai · ai_driver · ai_eval_context · danger_map"]

  Shared --> SharedList["config_loader · level_clear_rule · board_metrics<br/>cell_kind · condition_context · condition_facts · asset_declarations"]
```

---

## 二、公用底层 vs 各章私有（谁可以动、谁会受影响）

> 一句话：**规则公用，内容私用**。左半边改一次所有章都受影响，右半边只影响自己那一章。

```mermaid
flowchart TB
  subgraph SHARED["① 各章公用：底层逻辑（改动要跑全量 + 跨卷指纹）"]
    direction TB
    S1["shared/  纯数据与常量<br/>config_loader · level_clear_rule · board_metrics"]
    S2["core/  战斗规则真相<br/>回合·行动栈·开火链·结束条件·寻路·快照"]
    S3["systems/  领域服务<br/>combat 公式 · script 剧本运行时 · save 存档 · assembly 校验"]
    S4["ui/  公用表现<br/>battle_scene/presenter/hud/intents · 选关/选人/存档页 · bgm_player"]
    S5["scenes/  公用场景<br/>battle.tscn · house.tscn · 主页/选关/选人/存档"]
    S6["shared 资产<br/>data/content/asset_ownership.json 声明为 shared 的图与音频"]
    S1 --> S2 --> S3 --> S4 --> S5
  end

  subgraph GUARD["② 门禁：跨卷不外溢的机器检查（跑全量时强制）"]
    direction LR
    G1["ARCH_GUARD<br/>依赖方向 · shared 零出边 · 无章/关卡字面量<br/>禁止平行系统禁令表"]
    G2["VolumeAudit<br/>V0–V10：内容归属 · 跨卷引用 · 资产三态"]
    G3["指纹 + digest<br/>每卷资产/数据 hash + 战斗/剧情控制流 hash"]
    G4["212 套件 / 7,232 断言<br/>含 20 局存档对拍 + 真实点击验收"]
  end

  subgraph V1["③ vol1 私有：妖精村的日常"]
    direction TB
    V1A["data/maps/fairy_village_01.json<br/>115×90 地图 + 单位 + 3 波敌人 + 6 章剧本<br/>clear = annihilation / gate = story_end"]
    V1B["data/story/fairy_village_epilogue.json<br/>尾声（只声明 level_id，不再自带 unlocks）"]
    V1C["章节私有资产<br/>妖精村人物/场景图（未声明 shared 的部分）"]
    V1D["关卡说明/妖精村/*.md<br/>剧本·手测清单"]
  end

  subgraph V2["④ vol2 私有：贝特佳勒湖战役"]
    direction TB
    V2A["data/maps/betegale_lake_01.json（生成器 tools/mapgen/lake_betegale.mjs 产出）<br/>90×60 湖 + 80 幸存者 + 6 巡逻兵 + 9 章剧本 + 金色湖面遮罩<br/>clear = rescue / required 3 / tiers 3·6·9"]
    V2B["地图生成器与冻结<br/>lake_betegale.mjs · betegale_story.mjs（--verify 逐字节复现）"]
    V2C["章节私有资产<br/>湖/金血/幸存者小人（未声明 shared 的部分）"]
    V2D["关卡说明/贝特佳勒湖战役/*.md<br/>地图·剧本·手测清单"]
  end

  S5 --> V1A
  S5 --> V2A
  S2 --> V1A
  S2 --> V2A
  V1A -.->|"campaign.json: vol1.next"| V2A
  V2A -.->|"requires: fairy_village_01"| V1A
  GUARD -. 守护 .-> SHARED
  GUARD -. 守护 .-> V1
  GUARD -. 守护 .-> V2
```

**读法**：

- **左（公用）改一行 → 两章都变**：必须跑全量 + 跨卷指纹；改共享组件要单独提交 + 守卫断言（AGENTS §9.2）。
- **右（私有）改一行 → 只有自己变**：关卡 JSON / 剧本 / 私有资产 / 生成器，随便改，只要 `VolumeAudit` 与指纹对得上。
- **跨卷的唯一通道**：`data/campaign/campaign.json` 的 `next` / `requires`（解锁唯一判据），以及
  `data/content/asset_ownership.json` 里显式声明为 `shared` 的资产。除此之外不许跨卷引用。

---

## 三、战斗主链路（一句话版的真相入口）

```mermaid
flowchart LR
  In["玩家点击 / AI 决策<br/>battle_intents · ai_action_source"] --> Act["BattleAction 薄适配器<br/>core/*_action.gd"]
  Act --> Fire["CombatFireService<br/>唯一开火入口"]
  Fire --> Target["CombatTarget<br/>UnitState / TargetState"]
  Target --> Resolve["AttackResolver<br/>射程·LoS·探身·掩体·命中·闪避·减伤·护甲·护盾·HP"]
  Resolve --> Evt["BattleEvent 事件流"]
  Evt --> Present["表现层<br/>battle_presenter · unit_view · damage_popup · fx"]
  End["LevelClearRule<br/>关卡 JSON 的 clear 段"] --> Sess["BattleSession<br/>唯一的结束判定"]
  Sess --> Present2["按类型分派结束表现<br/>rescue → 结算页 / annihilation → 胜负横幅"]
```

两条硬不变量：**开火只有一条链**、**结束条件只有一份判据**（场景/剧本不许自己写「敌人全灭 = 胜利」）。

---

## 四、新增内容时改哪里（对照表）

| 我要做的事 | 只改这里 | 不用碰 |
|---|---|---|
| 加一张新地图/新关卡 | `data/maps/*.json`（+ `data/content_manifest.json` 登记卷归属） | 任何 `.gd` |
| 加一个新角色 | `data/units/*.json` + `data/skills/*.json` + 头像/小人资产 | 战斗代码 |
| 加一个新敌人 | `data/units/*.json`（`ai_profile`）+ 关卡 `units/waves` | 战斗代码 |
| 加一段剧情 | 关卡 JSON 的 `script.chapters`（词表见 `systems/script/story_actions.gd`） | 剧本运行时 |
| 改关卡结束条件 | 关卡 JSON 顶层 `clear`（annihilation / rescue / defense / survival + `gate`） | 会话与场景 |
| 加一种新结束类型 | `shared/level_clear_rule.gd` 加一个策略 + `test_level_clear_rule` | 场景里的 if |
| 改解锁关系 | `data/campaign/campaign.json` 的 `next` / `requires` | 结算代码 |
| 改数值平衡 | `data/balance/*.json` · 单位/武器 JSON | 战斗公式 |

---

## 五、改共享底层的清单（每次照做）

1. 先读 `AGENTS.md` §15（禁止平行系统）+ §16（血律）+ `doc/20261130_2251/STATE_OWNERS.md`（谁拥有这份状态）；
2. 找「谁会把这个判定/数据呈现出来」，给它补一条**真实入口**断言（§14.4）；
3. 新数据面/新写入口 → 在 `test_architecture.mjs` 的 `BANNED_SURFACES` 或 `VolumeAudit` 加一条守卫；
4. 跑 `game/tools/run_all_tests.ps1`（并行 8 路，预算 120s），确认套件数/断言数与上面数字对得上；
5. 数据形状变了就重算指纹与 digest；文档（DECISIONS / CHANGELOG / REGRESSIONS / 本文件）同步；打回滚点。

> 更细的分层规则见 `DEVELOPMENT.md`（章节隔离与内容编辑守则）；
> 历史决策与踩坑账本见 `doc/20261130_2251/DECISIONS.md` / `REGRESSIONS.md` / `POSTMORTEM.md`。
