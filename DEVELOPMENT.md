# DEVELOPMENT.md — 章节隔离与内容编辑守则

> 本文件管**两件事**：① 一章的内容怎么加、怎么改，才不串到别的章；② 改共享底层（战斗 / UI / 逻辑 / 剧本 / 内容管线）时，怎么保证「为 A 章做的改动」不会在 B 章出事。
> **优先级**：用户直接指令 > `AGENTS.md`（通用硬规则）> 本文件（章节与内容守则）> 其它 `doc/`。
> 本文件里每一条都对应一个**可执行的门禁**；没有门禁的条款不许停留在口号阶段。

## 1. 铁律

```
一章一孤岛；共享要登记；
跨章内容引用是错误，共享层里的章差异也是错误。
```

- **孤岛**：vol2 的 map / 剧本 / 私有单位 / 技能 / 武器 / 美术 / 文档，改动只影响 vol2。
- **登记**：任何要到 `data/` 与全局的地方，必须在 `content_manifest.json` 的 `volumes` 下声明，否则校验器拒绝。
- **跨章引用 = 错误**：vol2 内容引用 vol1 私有 id，或共享池引用某章私有 id，都是**编译期错误**（`VolumeAudit` 拦）。
- **共享层不许知道章**：`scripts/core/`、`scripts/systems/`、`scripts/ui/`、`scripts/shared/` 里出现 `vol1` / 关卡 id / `if volume ==` 一律红。章差异只能落在**数据与配置**里。

## 2. 名词表（四个词不许混用）

| 词 | 机器名 | 含义 | 在哪 |
|---|---|---|---|
| **章** | `volume`（`vol1`…`vol8`） | 玩家语境的一章：《妖精村的日常》= vol1，《金血与银铁》= vol2 | `content_manifest.json` 的 `volumes`；每个内容 JSON 的 `volume` 字段 |
| **关卡** | `level` / `level_id` | 一张可打的地图（`data/maps/<id>.json`） | `campaign.json` 的 `nodes` |
| **剧本段落** | `script chapter`（`tutorial_1`、`wave_2`…） | 关卡内剧本的分段；**不是章**。存档里 `BattleSnapshot.chapter` 存的是它 | map 的 `script.chapters[]`；`data/story/*.json` |
| **共享** | `shared` | 被多章引用、或不属于任何一章的内容 | `volume: "shared"` |

> 为什么不用 `chapter` 表示章：仓库里 `chapter` 已经表示**剧本段落**。同一个词两个意思，就是复盘里第一号成因（同名两义）。

## 3. 归属三态与判定流程

每个内容文件必须显式写一个：

```json
"volume": "vol1"    // 只服务第一章（本章私有）
"volume": "vol2"    // 只服务第二章
"volume": "shared"  // 多章共用 / 基础设施
```

**缺失 = 校验错误**，不默认 `shared`（静默默认就是挖坑）。

判定流程（新内容落地前先回答）：

1. **只服务一章吗？** → 是：私有（`volN`）；否：下一步。
2. **两章都要用它，且数值/行为完全一致吗？** → 是：`shared`，并在 `volumes.shared` 说明用途。
3. **两章都要用但数值/行为不同吗？** → **不要**做成 `shared` + 分支；用**章私有副本**（不同 id）或**配置化参数**（见 §7.3）。

## 4. 归属表（默认值）

| 路径 | 默认归属 | 允许跨章 |
|---|---|---|
| `data/maps/<level>.json` | 由 `campaign.json` 节点的 `volume` 决定 | 否 |
| `data/story/*.json` | 引用它的场景/关卡所属章 | 否（必须登记 `volumes[].story_files`） |
| `data/units/*.json` | 新增默认**本章私有**；通用敌人/NPC 走 `shared` 并登记 | 仅 `shared` |
| `data/skills/*.json` | 同上 | 仅 `shared` |
| `data/weapons/` | `shared`（武器是基础设施）；章专属武器标章 | 仅 `shared` |
| `data/equipments/`（护甲/小道具） | `shared`；章专属装备标章 | 仅 `shared` |
| `data/reactions/`（回合外行动定义） | `shared`；章专属反应标章 | 仅 `shared` |
| `data/hediffs/`、`data/ai/profiles/`、`data/combat/target_profiles/` | `shared`，章专属版本标章 | 仅 `shared` |
| 全局共享数据：`data/ui/`、`data/fx/`、`data/skill_effects.json`、`data/ai/weights.json` | **不属于任何一章**（所有章都可能用到） | 全局：改它 → **每一卷**指纹都变。图鉴不再有独立数据族：`codex` 块属于单位 JSON，随单位内容进指纹 |
| 内容族索引 `data/{weapons,hediffs,equipments,reactions}/_index.json` | **加载驱动**（决定注册表里有哪些 id） | 全局：改它 → `shared` 指纹变 |
| `assets/`（美术 / 音频） | 归属写在 **`data/content/asset_ownership.json`**（目录前缀或通配符 → `shared` / `volN`）；未声明 = 允许单卷使用 | 一卷只能引用「本卷 or shared」；多卷共用必须声明 shared（V10） |
| `data/balance/`、武器数值 | `shared`（改 = L3，见 §7） | 全局 |

> **归属是机器校验的**：`ContentValidator` 要求上面前 10 个内容族**每个文件**都显式写 `volume`；
> `VolumeAudit` 的 V9 还要求 `data/` 下**不允许出现没登记的新目录** ——
> 新开一个内容族却没人想起章节归属，会在门禁里直接红（2026-12-07 补：`equipments`/`reactions` 就是这么漏的）。
| `scripts/**`（除 `scripts/testing/`） | **共享层**，不写章差异 | 全局（按 §7 门禁） |
| `assets/`（章专属立绘、地图素材、BGM） | 按内容所属章 | 引用则须 `shared` |
| `doc/关卡说明/<卷>/` | 该章私有 | 否 |

## 5. 新开一章：8 步

1. **manifest 登记**：`content_manifest.json` → `volumes.volN = {title, levels[], story_files[], unlocks_from[]}`。
2. **建关卡文件**：`data/maps/<level>.json`，带 `volume: "volN"`、`level_id`、`schema_version`。
3. **进流程图**：`campaign.json` 加节点（`id` / `line` / `title` / `level_path` / `volume` / `requires` / `next`）。跨章 `requires` 必须写进 `unlocks_from`。
4. **剧本**：写进 map 的 `script.chapters[]`（或独立 `data/story/*.json` 并登记）；段落 id 用 `volN_` 前缀避免跨章撞名。
5. **内容**：新增单位/技能/武器逐个标 `volume`；要在别的章复用就登记成 `shared`。
6. **静态门禁**：`powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope content -Vol volN` → 0 违规。
7. **基线**：生成该章内容指纹与战斗 digest（`check_volumes.ps1` 的 `save` 模式），**只提交本章的基线**。
8. **全量**：`run_all_tests.ps1` 绿 + 该章真实可玩（点完一条主线路径）+ 手测清单落盘。

## 6. 编辑已有章：允许 / 禁止

**允许（L0）**
- 本章 map（地形/家具/出生点/波次/剧本段落/目标点）。
- 本章私有 units / skills / weapons / hediffs（新 id，不与他人共用）。
- 本章美术与 `doc/关卡说明/<卷>/`。
- 本章的指纹与 digest 基线（**必须**在同一次提交里更新，并说明原因）。

**禁止**
- ❌ 改共享层代码（战斗/UI/逻辑/管线）——要走 §7 的 L2/L3 门禁，单独提交。
- ❌ 改 `shared` 内容的数值/行为而未声明（指纹会同时变，`check_volumes -Scope all` 会列出来）。
- ❌ 改其它章的 map / 剧本 / 私有内容 / 基线。
- ❌ 改 `campaign.json` 里其它章节点（除本章的 next/requires，且必须声明）。
- ❌ 在共享层写 `if level_id ==` / `if volume ==` / 硬编码章节名。
- ❌ 直接改对拍基线来「让测试变绿」（改基线必须与触发它的内容改动同提交）。

## 7. 改共享底层：怎么保证别的章不出事

### 7.0 共享层的五个层（每层有自己的 oracle）

| 层 | 目录 | 守卫套件（示例） | 用来看「别章有没有坏」的 oracle |
|---|---|---|---|
| **L-公式** | `scripts/systems/combat/`、`scripts/core/` 的战斗部分 | `test_combat_*`、`test_bigmap_combat_parity`、`test_save_random_parity` | 每章 battle digest + `battle_flow_10` |
| **L-逻辑** | 回合/行动/存档/进度 | `test_turn_*`、`test_save_*`、`test_campaign_progress` | 每章 digest 终态 + 存档快照 parity |
| **L-UI 通用** | `scripts/ui/`（非章私有面板） | `test_ui_hud_layout`、`test_ui_battle_click_router`、`test_ui_battle_scene_flow`、`test_ui_click_verify` | e2e 点击 + 每章手测清单 |
| **L-剧本** | `scripts/systems/script/`、`story_*` | `test_story_runner`、`test_story_actions`、`test_story_skip_*`、`test_story_digest` | 每章剧本控制流 digest（动作序列/等待/SKIP 补跑）+ 内容校验 |
| **L-管线** | `scripts/systems/assembly/` | `test_content_pipeline`、`test_volume_audit`、`test_volume_fingerprints`、`test_volume_scope`、`test_volume_baselines`、`test_layer_matrix` | 全库静态审计 + 每章指纹（含资产/全局数据）+ 每章 digest |

层与套件的对应关系写在 [`game/data/dev/layer_matrix.json`](game/data/dev/layer_matrix.json)，由 [`test_layer_matrix.gd`](game/tests/test_layer_matrix.gd) 保证**不腐烂**（覆盖 100%、套件文件存在、每层有 oracle）。

### 7.1 影响面分级 = 提交前必跑的门禁

| 级别 | 改了什么 | 必跑 | 通过标准 |
|---|---|---|---|
| **L0** | 只动本章私有内容 | `check_volumes -Scope content -Vol volN` | 本章指纹/digest 更新且有说明；**其它章一个字节不变** |
| **L1** | `shared` 内容（数值/台词/图标/配置） | `check_volumes -Scope all` | **所有引用它的章**指纹+digest 同步变化，并在提交正文逐卷列出 |
| **L2** | 共享逻辑 / 通用 UI / 剧本运行时 | `check_shared`（= 全卷 digest + `battle_flow_10` + 层守卫套件 + 全量） | 各卷 digest **要么不变**（行为等价证明），**要么 diff 被逐卷解释** |
| **L3** | 战斗公式 / 平衡数值 | L2 + `test_save_random_parity`（20 局）+ `test_bigmap_combat_parity` | 同上 + 存档 parity 全过 |

**L2/L3 的硬规则**
1. **单独成 commit**（对齐 `AGENTS.md` §9.2）。禁止「改共享层 + 改某章内容」混在一个提交里——否则回滚会连带删掉章内容。
2. 提交正文必须写：**影响层 / 影响卷 / 每卷 digest 前后值 / 未验证项**。
3. 打 tag `shared-<layer>-<date>`；出问题 `git revert` 单个 commit 即恢复所有卷。
4. 先跑**最脆的卷**（内容最多的 vol1）再跑全量——快失败，早暴露。

### 7.2 四道防线（缺一不可）

1. **静态**：
   - `VolumeAudit`：V2 跨章内容引用 / V3 shared 只依赖 shared / V4 campaign↔map 归属一致 /
     V5 声明关卡有节点 / V6 剧本登记 / V8 跨章 requires 声明 / **V9 `data/` 下不允许出现未登记的内容族** /
     **V10 资产归属**（跨卷资产引用、多卷共用未声明 shared）。
     覆盖 **10 个内容族**：units / skills / weapons / hediffs / ai / target_profiles / **equipments** / **reactions** / maps / story。
     内容族只在一处登记：`systems/assembly/content_families.gd`（审计/指纹/校验器/运行时查表/V9 白名单全部由它派生）。
   - `ContentValidator`：上面 10 个内容族每个文件必须显式 `volume`（缺失 = 错误，不默认 shared）。
   - `tools/tests/test_architecture.mjs`（node）：依赖方向（core 不引 ui、systems 不引 core / 不引 ui、core/systems 不持有 UI 素材路径 assets/ui、shared 零出边）+
     **共享层禁章/关卡字面量**（`volN` / 关卡 id）+ 改动过的逻辑文件必须有测试引用。
     **2026-12-07 起并入全量门禁**：`run_all_tests.ps1` 会输出 `ARCH_GUARD=PASS|FAIL`，
     以前它只在文档里"存在"，没人自动跑（等于没有）。
   - `test_layer_matrix`：层矩阵覆盖 100%、每层至少一个套件、每层有 oracle；`test_volume_baselines`：每章都有指纹/digest/手测清单。
2. **数据**：每章**内容指纹** + 每章**战斗 digest**。
   - 指纹 = 本章私有内容 + 本章 campaign 节点 + 引用闭包（含 shared）+ **引用到的资产字节**（美术/音频，
     按文件 sha256；小人贴图这类前缀式路径会展开成 `_front/_back/_side`）+ **全局共享数据**（`data/` 下
     不属于任何一章的 11 条 JSON）+ **内容族索引**（只进 `shared`）。
   - digest = 该章真实地图 + 固定 seed 的 3 局自动对局（事件序列/AI 决策/终态 → sha256）
     **+ 剧本控制流**（`story_digest.gd`：桩世界走完 StoryRunner，记录章节边界/动作序列/等待条件/SKIP 补跑 → sha256）。
     缺 story 段的旧基线直接红（不允许「只对战斗、剧本随便改」）。
3. **运行时**：`VolumeScope` 只放行「本章 + shared」；越界**拒绝开战** + 控制台 + HUD + `Reject.recent()`，绝不静默跳过。
   **两层**：`check_level`（关卡直接引用的 unit/weapon）+ `check_content_chain`（单位→技能/主副武器/护甲·小道具/
   反应/AI profile→技能 Hediff）。引用链与静态审计用同一套归属查询（`ContentRegistry.volume_of`），不另写真相。
4. **流程**：L0–L3 分级门禁 + 独立提交 + 提交声明 + tag 回滚。

### 7.3 能力化改造：章差异只许落在数据里

要「A 章和 B 章行为不同」时，**不要**在共享层加分支。按顺序选：

1. **参数化**：把差异提成配置（`data/balance/*.json`、`volumes.volN.overrides`），共享层只读配置。
2. **私有副本**：给该章一份独立 id 的单位/技能/武器（数值不同就不同 id）。
3. **策略注册**：确属新机制 → 在 `scripts/systems/` 加**公用**策略并在内容里启用（`AGENTS.md` §12 / §13.6）。

任何一步都要在 `content_manifest.json` 登记，并跑 §7.1 的门禁。

## 8. 每章的可执行基线

| 基线 | 文件 | 作用 | 谁更新 |
|---|---|---|---|
| 内容指纹 | `tests/fixtures/volume_fingerprints.json` | 只改本章 → 本章指纹变、别章不变；改 `shared` / **资产字节** / **全局共享数据** → 相关章全变 | 改本章内容或资产的人（同提交） |
| 战斗 + 剧本 digest | `tests/fixtures/volume_digest.json` | 真实地图 + 固定 seed 的自动对局摘要 + 剧本控制流（动作/等待/SKIP 补跑）；战斗/逻辑/剧本层改动的逐章对照 | 同上；L2/L3 必须逐卷解释 diff |
| 战斗核心对拍 | `tests/fixtures/battle_flow_10.json` | 与章节无关的战斗核心等价性（10 局 3v3） | 只有 **确认行为变更** 时才更新，并写明理由 |
| 手测清单 | `doc/关卡说明/<卷>/手测清单.md` | digest 覆盖不到的演出/观感/交互手感 | 每次 L2/L3 提交必须按清单过一遍 |

**基线纪律**：基线是**结论**，不是**输入**。先让实现正确，再更新基线；更新基线必须与触发它的改动**同一个提交**，并在正文写「为什么这个 diff 是对的」。

## 9. 每次提交必跑的三条命令

```powershell
# 1) 章节隔离（内容 / 共享 / 全量，按影响面选）
powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope content -Vol vol2
powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope all
powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope shared   # = 全卷 digest + flow + 层套件

# 2) 全量回归（默认按 CPU 自动并发 + 慢套件优先，唯一允许的全量入口）
powershell -NoProfile -File game/tools/run_all_tests.ps1

# 3) 文档完整性
node game/tools/tests/test_doc_integrity.mjs
```

通过标准：三条全绿；`check_volumes` 输出**逐卷一行**，任何一卷 FAIL 即不许合入。
另外 `run_all_tests.ps1` 现在还会打印 `ARCH_GUARD=PASS|FAIL`（依赖方向 + 共享层禁章字面量）；
如果那台机器没有 `node`，会打印 `ARCH_GUARD=SKIPPED(...)` —— 那就是**这道守卫没生效**，不许当绿。

### 红牌清单（出现即停手）

| 红牌 | 为什么 | 正确做法 |
|---|---|---|
| 共享层出现 `if volume` / 关卡 id / 章节名 | 把章差异塞进公共代码，A 章改动必炸 B 章 | §7.3 能力化 |
| 改 `shared` 内容没跑 `-Scope all` | 只测了本章，别章静默改变 | 跑 all，逐卷解释 |
| 复用他章私有 id | 一处改动两处生效，回滚即双改 | 私有副本或登记为 `shared` |
| 缺 `volume` 字段 | 静默默认会让内容归属失控 | 显式写上 |
| 直接改基线让测试变绿 | 基线变成「掩盖差异」的工具 | 先修行为，再更新基线并说明 |
| 把章节差异写进 `campaign.json` 之外的代码 | 同上 | 数据驱动 |

## 10. 提交模板

```text
<type>(<volN|shared>): 一句话说清改了什么

影响面：
  层：L0 内容 / L1 共享内容 / L2 共享逻辑 / L3 战斗公式
  卷：vol1（不变） / vol2（更新指纹+digest）
  写：<文件:行 或 模块>
  读：<谁依赖它>
  用户路径：<点哪里 → 看到什么>

基线：volume_fingerprints.json（vol2 变）/ volume_digest_vol2.json（变）/ battle_flow_10（不变）
未验证项：<没有就写 无>
```

## 11. 冲突与回滚

- **回滚单元**：L0 = 单章内容提交；L2/L3 = 单次共享层提交 + 其数据声明。两者不混。
- **回滚顺序**：先 revert 共享层 commit（恢复所有卷），再 revert 内容 commit；顺序反了会留下「内容引用已回滚字段」。
- **基线回滚**：基线随改动同提交，因此 revert 代码即 revert 基线；禁止单独手改基线。
- **入账**：任何跨章事故按 `AGENTS.md` §9.6 写进 `doc/20261130_2251/REGRESSIONS.md`（现象/根因/引入 commit/守卫），并写明违反了本文哪一条。

## 12. 开工前的一页纸（10 问）

1. 我要改的东西属于**哪一章**？还是共享？
2. 需要动 `shared` 吗？动了之后**哪几章的指纹/digest 会变**？
3. 我的改动属于 **L0 / L1 / L2 / L3** 哪一级？对应门禁跑了吗？
4. 共享层里有没有为了本章方便而加的**分支/字面量**？（有就是错）
5. 有没有引用别的章的私有 id？
6. 这条改动会让**哪条用户路径**第一次被真实走到？
7. 我的断言**换回旧代码会红吗**？覆盖的是**玩家点得到**的路径吗？
8. 基线 diff 是**预期内的**吗？能在提交正文解释每一处 diff 吗？
9. 手测清单过完了吗（演出/镜头/音乐/手感）？
10. 如果出问题，**回滚单元**是什么？tag 打了吗？

---

> 配套工具与守卫：`VolumeAudit`、`VolumeScope`、`volume_fingerprints.json`、`volume_digest.json`、
> `game/tools/check_volumes.ps1`、`game/data/dev/layer_matrix.json`、`tests/test_volume_*.gd`、`tests/test_layer_matrix.gd`。
> 这些工具的**存在性与覆盖度**由 `test_layer_matrix` 与 `test_doc_integrity` 守着，防止守则变成过期文档。

## 13. 已知边界（写清，不假装）与补齐记录

### 13.1 2026-12-07 第一批：四个「不改共享代码却影响旧章」的洞

| # | 漏洞 | 不改就怎样 | 现在怎么拦 |
|---|---|---|---|
| 1 | **资产字节不在指纹里** | 为了新章改一张共享贴图/音频 → 旧章画面变了，指纹一声不响 | 指纹增加「引用到的资产字节」（章引用的 `res://assets/…` 全量 sha256；前缀式小人贴图展开到 `_front/_back/_side`） |
| 2 | **全局共享数据不在指纹里** | 往 `data/ui`、`skill_effects` 里加新章的东西 → 旧章行为/图鉴可能变，无人复核 | 指纹增加「全局共享数据」（`data/` 下不属于任何一章的 JSON）；内容族索引 `_index.json` 进 `shared` 指纹 |
| 3 | **两个内容族整族漏审计** | `equipments`（护甲/小道具）、`reactions`（回合外行动）没有 `volume`、不在审计表里：`vol1 单位装备 vol2 私有护甲` 永远不报错；shared 内容可以偷偷引用某章私有反应；`armor/gear` 还被错误地当成 `weapons` 查归属 | 两个族进 10 族清单 + 数据补 `volume: shared` + `_refs` 正确映射 + V9 元守卫 |
| 4 | **静态架构守卫不在门禁里** | 文档写「`test_architecture` 有 R2」但它是靠人手跑的 node 脚本：共享层里写死 `vol2`/`fairy_village_01` 没有任何自动流程会红 | `run_all_tests.ps1` 并入门禁并输出 `ARCH_GUARD=PASS|FAIL`（实测：共享层加一行关卡字面量 → `ARCH_GUARD=FAIL` + `FAILSUITES=1`） |

### 13.2 2026-12-07 第二批：四个边界缺陷（为 vol2「Betegale」开工前补齐）

| # | 缺陷 | 以前会怎样 | 现在怎么拦（守卫） |
|---|---|---|---|
| ① | **资产没有归属三态** | `assets/` 没有归属：vol2 可以直接引用 vol1 私有立绘/BGM；两章共用一张图也没人要求声明 shared | 新增声明表 `data/content/asset_ownership.json`（目录前缀 / 通配符 → `shared` 或 `volN`）+ **V10**：跨卷资产引用报错、多卷共用未声明 shared 报错、规则非法报错。守卫 `test_volume_audit`（V10 三条） |
| ② | **运行期 scope 只核第一层** | `VolumeScope` 只看关卡 JSON 的 unit/main_weapon：shared 单位挂了 vol2 私有技能/护甲/反应/Hediff，运行期看不出来 | `VolumeScope.check_content_chain()` 沿「单位 → 技能 / 主副武器 / 护甲·小道具 / 反应 / AI profile → Hediff」核一遍，越界仍**拒绝开战**（HUD + Reject + 控制台）；`BattleScene` 接线，测试可注入归属。守卫 `test_volume_scope`（5 类深引用 + 真实场景拒绝开战 5 项） |
| ③ | **digest 不跑剧本演出** | 战斗 digest 把 `script` 整段删掉：改台词/漏 spawn/等待条件写错/SKIP 该补跑没补，自己的门禁全看不见 | `story_digest.gd`：桩世界把 `StoryRunner` 完整走一遍，记录章节边界 + 每条动作/等待 + 每章 SKIP 补跑摘要 → 并入 `volume_digest.json` 基线（缺 story 段直接红；改台词/改等待/删一步都红）。守卫 `test_story_digest` + 每章 digest |
| ④ | **新内容族要四处登记** | 一族要手填 4 张表 + V9 白名单；`equipments`/`reactions` 就是这么整族漏掉的 | 单一登记表 `systems/assembly/content_families.gd`：`DIR_KINDS` / `CONTENT_KINDS` / `VOLUME_CONTENT_DIRS` / `VOLUME_DIRS` / V9 白名单 / 全局数据排除清单**全部由它派生**；一致性守卫（派生表漂移 = 红） |

### 13.3 仍然存在的边界（知道就好，不许当已覆盖）

1. **画面/观感仍不在机械门禁里**：story digest 覆盖的是剧本**控制流**（章节/动作/等待/SKIP 补跑），
   不渲染镜头、立绘、CG 时长、音效观感；这些由每章手测清单（`doc/关卡说明/<卷>/手测清单.md`）兜底。
2. **资产归属是「声明 + 使用」两级**：未声明的资产允许单一卷使用（第二卷引用时 V10 会要求声明）；
   改共享资产文件本身由指纹兜底（引用它的章全变），不是「谁都不能改」。
3. **精确计数断言是测试耦合**：新增一章的图鉴/资产/规则会让 `test_asset_declarations`、`test_codex_page` 这类
   「等于 N」的断言变红。**那不是运行时回归**，是测试要同步；遇到先确认是计数还是行为。
4. ~~真实第二关还没走过一遍~~ → **2026-12-07 已走通**（见 §13.4）：vol2 从 manifest / campaign / 关卡 volume
   到指纹 + 战斗 digest + 剧本 digest + 手测清单基线全齐，并有真实像素点击验收（`test_betegale_click`）。

### 13.4 2026-12-07 第三批：第二关（vol2「贝特佳勒湖」）落地

| 步 | 内容 | 证据 |
|---|---|---|
| 1 | 地图生成器 `tools/mapgen/lake_betegale.mjs`：90×60 雪原 + 中央大湖（只有浅水）、80 名幸存者（位置 + 8~16 大回合倒计时 roll 好落盘）、6 名绕场巡逻、右下角 7×7 撤离区、稀疏断墙；固定 seed **一次落盘冻结**，`--verify` 逐字节复现 | `node …/lake_betegale.mjs --verify` → ✓ 一致 |
| 2 | 剧本 9 章以 `tools/mapgen/betegale_story.mjs` 为唯一数据源，生成时嵌入关卡 `script`；第⑤章 `battle_start` + `wait flag battle_result_continue` | `check_volumes -Scope content -Vol vol2` → 剧本 9 章 124 条动作/等待可走完 |
| 3 | 公用模块承载全部新玩法：抱起（0 AP / 正交 4 格 / 可放下 / 倒计时冻结）、关卡级限制、幸存者计时、撤离区、巡逻驱动、结算页（3/6/9 档） | `test_carry_action` 23 / `test_level_restrictions` 16 / `test_survivor_timer` 24 / `test_battle_result` 28 |
| 4 | 登记：`content_manifest.volumes.vol2`、`campaign.json` 节点 + vol1→vol2 解锁、`asset_ownership.volumes.vol2`（5 张背景） | `check_volumes -Scope content -Vol vol2` PASS（原子检查全齐） |
| 5 | 基线：`volume_fingerprints.json` / `volume_digest.json` 新增 vol2（vol1 三个 seed 与剧本 digest 一字未变） | 同上 + 全量套件 |
| 6 | 真实入口验收：`test_betegale_click`（选关 → 9 章 → 抱人营救 3 趟 → 结算页 → 继续 → 结局，全程真实像素点击/按键） | 38 项 / 0 失败 / 60.9s（进 heavy budget = 150） |
