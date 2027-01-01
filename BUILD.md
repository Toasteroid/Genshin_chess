# BUILD — 项目结构地图（新会话从这里开始）

> **用途**：看图就知道项目由什么组成、谁依赖谁、哪些是各章公用、哪些是某章私有。
> 开工前先读这些图，再读 [`AGENTS.md`](AGENTS.md) 的 **§15 禁止平行系统** 与 **§16 血泪教训**。
> **维护**：目录职责或依赖方向变了，必须在同一个提交里更新本文件与 `doc/build/*.svg`。

**实测数字**：脚本 290 个 gd（shared 7 / core 100 / systems 57 / ui 124 / testing 2）、场景 24 个 tscn、
内容数据 320 个 json、回归 368 个测试脚本（**368 套件 / 12,511 断言 / 0 失败 / 约 108 秒**）、Godot 4.7.2 .NET。

> 图是 `doc/build/*.svg`（矢量，点开可无损放大）。每张图下面另配 Mermaid 源码与文字表格；
> 如果你的 Markdown 查看器不支持 Mermaid，以 SVG 与表格为准。

---

## 一、顶层：仓库根 → 工程 → 一级目录

<img src="doc/build/tree_top.svg" width="980" alt="顶层结构">

| 目录 | 职责 | 依赖 |
|---|---|---|
| `scripts/` | 全部游戏逻辑，分五层（见第二节） | 向下 |
| `data/` | 地图 / 关卡 / 剧本 / 单位 / 技能 / 武器 / Hediff / AI / 战役图 / 资产归属（纯数据） | 不依赖代码 |
| `scenes/` | 场景装配器：只接线，不写规则 | scripts + data |
| `assets/` `textures/` `cosplay_appreal/` | 美术与音频；外部源目录，不得由 Agent 重排 | — |
| `tools/` | `run_all_tests.ps1`（唯一全量入口）/ `mapgen/` 生成器 / `tests/` 静态守卫 | — |
| `addons/` | 第三方：spine / better-terrain / godot_ai | — |

---

## 二、scripts 五层（依赖只能向下）

<img src="doc/build/tree_scripts.svg" width="980" alt="scripts 五层">

| 层 | 主要内容 | 硬约束 |
|---|---|---|
| `ui/` 108 | `battle/` 79：battle_scene 装配器 / presenter / intents / hud / story_host / save_coordinator / unit_view / **float_text_layer（一过性文字唯一所有者）+ float_text_components（组件目录，9 个组件）**；另有选关、选人、存档、主页、尾声页、bgm_player | **禁止被 core / systems 引用** |
| `systems/` 57 | `combat/` 23（命中 / 伤害 / Hediff / 武器装备）、`script/` 6（runner / 动作词表 / 跳过规划 / digest）、`save/` 5（save_service 是唯一写入口）、`campaign/`（解锁唯一判据）、`assembly/` 9（校验 / 卷隔离）、`session/` `map/` `rng/` | **禁止依赖 core** |
| `core/` 100 | 状态（grid / unit / turn / session）、动作栈 21 个 Action、唯一开火链、`level_clear_rule`、寻路 / 快照 / 幸存者计时 / 巡逻 / 撤离、`ai/` 23 | **禁止依赖 ui**；状态只经自己的方法修改 |
| `shared/` 7 | config_loader、level_clear_rule、board_metrics、cell_kind、condition_*、asset_declarations | **出边必须为零** |
| `testing/` 2 | 全流程点击驱动（真实像素事件） | — |

---

## 三、公用底层 vs 各章私有

<img src="doc/build/shared_vs_private.svg" width="980" alt="公用与私有">

- **公用块（蓝）**：`shared → core → systems → ui → scenes` 五级；共用资产必须在 `data/content/asset_ownership.json` 声明 `shared`。
- **私有块**：金色 = vol1 妖精村，紫色 = vol2 贝特佳勒湖；关卡 JSON / 剧本 / 私有资产 / 生成器只影响自己那一章。
- 图里那条虚线 = **跨卷唯一通道**：`data/campaign/campaign.json` 的 `next` 与 `requires`（解锁唯一判据）。

| 分区 | 具体文件 | 改动影响 |
|---|---|---|
| 公用：规则 | `scripts/shared/`、`scripts/core/`、`scripts/systems/` | 两章都变，跑全量 + 跨卷指纹 |
| 公用：表现 | `scripts/ui/`、`scenes/`、`data/ui` | 两章都变，跑全量 |
| vol1 私有 | `data/maps/fairy_village_01.json`、`data/story/fairy_village_epilogue.json`、妖精村私有资产、`doc/关卡说明/妖精村/` | 只有 vol1 变 |
| vol2 私有 | `data/maps/betegale_lake_01.json`、`tools/mapgen/lake_betegale.mjs` 与 `betegale_story.mjs`、湖泊私有资产、`doc/关卡说明/贝特佳勒湖战役/` | 只有 vol2 变 |

---

## 四、门禁：四道机器检查

<img src="doc/build/guards.svg" width="980" alt="四道门禁">

| 门禁 | 抓什么 | 在哪 |
|---|---|---|
| ARCH_GUARD | 反向依赖（core 不引 ui、systems 不引 core / 不引 ui、core/systems 不持有 UI 素材路径 assets/ui）、shared 出边、共享层章 / 关卡字面量、平行系统禁令（关卡 bgm 段、关卡级 BGM 切换、界面自写通关、战斗场景自建进度对象） | `game/tools/tests/test_architecture.mjs` |
| VolumeAudit | 内容卷归属、跨卷引用、资产三态、内容族单一登记 | `game/scripts/systems/assembly/volume_audit.gd` |
| 指纹与 digest | 每卷资产 sha256、战斗与剧情控制流 hash | `game/tools/godot_tools/volume_fingerprint.gd` / `volume_digest.gd` |
| 全量套件 | 368 套件 / 12,511 断言，含 20 局存档对拍与真实点击验收 | `game/tools/run_all_tests.ps1` |

---

## 五、战斗主链路（两条不变量）

<img src="doc/build/battle_pipeline.svg" width="980" alt="战斗主链路">

- **开火只有一条链**：`BattleAction → CombatFireService → CombatTarget → AttackResolver`；UI 不算命中 / 伤害，只发意图。
- **结束条件只有一份判据**：关卡 JSON 顶层 `clear`（annihilation / rescue / defense / survival + `gate` 剧本闸门）；
  场景与剧本不许自己写「敌人全灭 = 胜利」；表现按类型分派（营救出结算页，歼灭弹胜负横幅）。

---

## 六、新增内容改哪里（对照表）

| 要做的事 | 只改这里 | 不用碰 |
|---|---|---|
| 加新地图 / 新关卡 | `data/maps/*.json` + `data/content_manifest.json` 登记卷归属 | 任何 gd |
| 加新角色 | `data/units/*.json` + `data/skills/*.json` + 头像与小人资产 | 战斗代码 |
| 加新敌人 / NPC | `data/units/*.json` 的 `ai_profile` + 关卡 `units` 与 `waves` | 战斗代码 |
| 加一段剧情 | 关卡 JSON 的 `script.chapters`（词表在 `systems/script/story_actions.gd`） | 剧本运行时 |
| 改结束条件 | 关卡 JSON 顶层 `clear` | 会话与场景 |
| 加一种结束类型 | `shared/level_clear_rule.gd` 加一个策略 + `test_level_clear_rule` | 场景里的 if |
| 改解锁关系 | `data/campaign/campaign.json` 的 `next` 与 `requires` | 结算代码 |
| 改数值平衡 | `data/balance/*.json`、单位与武器 JSON | 战斗公式 |

---

## 七、改共享底层时照做

1. 读 `AGENTS.md` §15 与 §16，以及 `doc/20261130_2251/STATE_OWNERS.md`（这份状态属于谁）；
2. 找「谁把这个判定或数据呈现出来」，给它补一条**真实入口**断言（§14.4）；
3. 新数据面 / 新写入口，就在 `BANNED_SURFACES` 或 `VolumeAudit` 加一条机械守卫；
4. 跑 `game/tools/run_all_tests.ps1`，确认套件数与断言数和上面数字对得上；
5. 数据形状变了要重算指纹与 digest；同步 DECISIONS / CHANGELOG / REGRESSIONS / 本文件；打回滚点。

---

## 附：Mermaid 源码（不支持 SVG 的查看器用）

> 只用了老版本 Mermaid（7/8）也认的保守语法：`graph` + 方括号标签 + 简单箭头，
> **不要**改成 `flowchart`、也不要在标签里加括号/冒号/引号 —— Gitee 的 Mermaid 版本较旧，会直接 parse error。

### 顶层结构

```mermaid
graph TD
  A[Game 仓库根] --> B[game 工程]
  B --> C[scripts 236 gd]
  B --> D[data 115 json]
  B --> E[scenes 19 tscn]
  B --> F[assets 与美术源]
  B --> G[tools 跑测与生成器]
```

### scripts 五层

```mermaid
graph TD
  S[scripts] --> UI[ui 93]
  S --> SYS[systems 55]
  S --> CORE[core 79]
  S --> SH[shared 7]
  UI --> SYS
  SYS --> CORE
  CORE --> SH
```

### 公用与私有

```mermaid
graph TD
  SH[shared] --> CORE[core]
  CORE --> SYS[systems]
  SYS --> UI[ui]
  UI --> SC[scenes]
  SC --> V1[vol1 妖精村 私有]
  SC --> V2[vol2 贝特佳勒湖 私有]
  V1 -.-> V2
```

### 战斗主链路

```mermaid
graph LR
  A[点击或 AI 决策] --> B[BattleAction]
  B --> C[CombatFireService]
  C --> D[CombatTarget]
  D --> E[AttackResolver]
  E --> F[BattleEvent]
  F --> G[表现层]
  H[LevelClearRule] --> I[BattleSession]
  I --> J[按类型分派结束表现]
```

> 分层规则细节见 `DEVELOPMENT.md`；决策与踩坑账本见 `doc/20261130_2251/` 下的 DECISIONS / REGRESSIONS / POSTMORTEM。