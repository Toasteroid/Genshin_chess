# 贝特佳勒湖战役（vol2）开工清单

> 状态：**待你点头**。本文只是执行计划，未动任何代码/数据。
> 输入文档：`贝特佳勒湖剧本.md`（110 行）、`地图.md`（21 行）。
> 口径来源：2026-12-07 三轮问答（共 15 项），下表的结论已敲定，不再反复。

## 0. 已敲定口径

| # | 项 | 结论 |
|---|---|---|
| 1 | 卷 / 关卡 | `vol2` / `betegale_lake_01`；地图 `game/data/maps/betegale_lake_01.json`；文档 `doc/关卡说明/贝特佳勒湖战役/` |
| 2 | 地图产出 | 固定 seed 生成脚本，**一次落盘冻结**（seed 写进 JSON），不进运行期随机 |
| 3 | 移动力 | 本关阿廖莎 **SPEED 6 → 36**（每回合 2 AP × 36 = 72 格）；撤离点仍在右下角 7×7 |
| 4 | 抱起 | **0 AP**、只抱 1 名、可放下、被抱者倒计时**冻结**、到撤离区自动撤走不额外扣 AP |
| 5 | 阵营 | 幸存者 = PLAYER 侧倒地、**不排行动轴**；线列军 = ENEMY 侧**无害**（永不攻击/不阻塞/不参与胜负） |
| 6 | 禁用行动 | 新增**公用「关卡级单位限制」**数据（禁武器槽 + 技能白名单/禁用），不复制单位 JSON |
| 7 | 结算页 | 新建**公用**结算页（数据驱动）；救出 <3 视为未通关，只给「重玩」 |
| 8 | 结算触发 | 幸存者全灭 **或** 救满 9 名立刻结算；不做「主动结束按钮」 |
| 9 | 任务栏 | **实时计数 + 三档标记**（已救 X / 9 ｜ 通关 3 ｜ 优秀 6 ｜ 完美 9） |
| 10 | 幸存者计时 | 每名独立随机 8–16，**生成地图时 roll 好写进 JSON**，按**大回合**递减 |
| 11 | 剧本章节 | **9 章**：①日记本 ②湖中记忆 ③湖畔开场 ④F 交互 ⑤营救（战斗）⑥搬尸 ⑦村中 ⑧教书 ⑨薇斯纳 |
| 12 | 说话人 | vol1 全名（马克西姆·科兹耶夫十世 / 安妮西娅·戈布诺夫五世），`SPEAKER_ART` 已含 7 人头像 |
| 13 | 背景资产 | 由我把 5 张拷进 `game/assets/ui/story/`，登记 `volumes.vol2` 归属 |
| 14 | 章内落点 | 战后 4 章仍在**同一个 battle 场景**里继续跑（不切场景），只有「重玩」才重载关卡 |
| 15 | 开工节奏 | 先出本清单 + 手测清单草稿，等你点头再写代码 |

## 1. 现有引擎对照（决定了"要动多少公用模块"）

**已经有的（不再造）**

| 能力 | 位置 |
|---|---|
| F 键交互 / 红色目标提示 | `scripts/ui/battle/story_world_adapter.gd:158` + 剧本 `interact` / `press_key` 触发器；`objective_set` + `beacon` 已可做 |
| 走进区域触发 | `region_entered` 触发器（`story_world_adapter.gd:174`），vol1 第三波已在用 |
| 7 位说话人头像 | `scripts/ui/battle/story_view.gd:33` `SPEAKER_ART` |
| 大地图渲染 | `bigmap_demo.json` 已经 220×180，90×60 无压力 |
| 倒地态与倒计时 | `scripts/core/downed_timer.gd`（但是"自己的回合"，且只 4~8） |
| 撤离 | `UnitState.evacuate()` + 行动轴/选中/AI 全部已认撤离态 |
| 演出抱人 | `CinematicRunner._do_carry` + `UnitView.carry()`（**只有演出，不是可玩技能**） |
| 失败重试 | `scripts/ui/battle/battle_retry_flow.gd` |
| 地形种类 | `watershallowramp` / `waterdeepramp` / snow 群系，mapgen 已在用 |

**缺的（本文第 2 节按批交付）**

1. **抱起**是公用战斗动作（不是演出原语）；
2. **关卡级单位限制**（禁武器/技能）；
3. **幸存者大回合计时**（现有倒地计时是"自己的回合"，幸存者不排轴，永远轮不到）；
4. **公用结算页 + 3/6/9 评级**（现在只有失败浮层）；
5. **任务栏计数**（`objective_set` 只有一段静态文字）；
6. **巡逻数据 + 无害 AI**（无 patrol 概念）；
7. **撤离区常驻高亮**（`regions` 字段在 vol1 是空数组，没有渲染方）；
8. **金血遮罩**（现有 4 个 shader 都在 `game/shaders/`，需要新写一个水域流动遮罩）。

## 2. 分 7 批（每批一个契约、一个 commit）

> 顺序不可换：公用能力先于内容，否则内容会被迫写地图私有分支（AGENTS §12）。
> 每批写完立刻单套件回读，**不跨批攒改动**。

### B0 抱起：演出原语 → 公用战斗动作（前置，最大风险）

- 新增 `scripts/core/carry_action.gd`：抱起/放下两条唯一入口；抱人关系写在 `UnitState`（唯一所有者），复制`_carried_by` 不落在视图上。
- `CharacterSkill.KNOWN_EFFECTS` 增 `carry`；`targets` 增 `downed_ally`；技能 `ap_cost: 0`、范围 = 正交 4 格。
- **合流**（§14.3）：`CinematicRunner._do_carry` 改为调用同一模块，不许留第二套抱人写法；`UnitView.carry/release` 继续用（那是纯表现）。
- 抱起时停被抱者倒地计时（数据：`carried` 为真则不递减）。
- **存档**：`BattleSnapshot` 必须带抱人关系，否则读档后手里的人消失（这是本批最容易漏的一条）。
- 守卫：`test_carry_action.gd` —— 0 AP、正交 4 格、绿框高亮、抱 1 名、重抱替换、放下归位、抱着移动、走到撤离区自动撤、计时冻结、读档后仍在怀里。
- 直接回验：读一次 `node_get_properties`/脚本回读 + 单套件绿。

### B1 关卡级单位限制（restrictions）

- 关卡 JSON 增可选 `restrictions`：`{禁武器槽: [main, side, melee, assist_retreat], 技能: {only|except}}`。
- `scripts/systems/campaign/level_contract.gd` 校验；装配期应用；`VolumeScope` 内容链认同一份字段（否则 vol2 会因"技能不在单位配置里"报错）。
- 技能栏按限制隐藏/置灰，点了必须有 `Reject.warn` 文案（§11）。
- 守卫：`test_content_pipeline` + 一条真入口断言「本关点主武器 → 不出绿框，且有 HUD 文案」。

### B2 幸存者计时 + 撤离区 + 巡逻 + 无害 AI

- 新增 `scripts/core/survivor_timer.gd`：按**大回合**递减，`dying_in` 来自地图数据；`battle_session` 每大回合 tick 一次（唯一 driver）。
- 撤离区：`regions` 落成数据（右下角 7×7）+ 常驻高亮渲染 + 走进即 `evacuate()` + 计数 +1。
- 巡逻：`patrol` 数据（路线点 + 每回合步数）由 battle 每大回合推进；`data/ai/profiles/harmless.json` 永不攻击。
- 守卫：计时递减到 0 即死亡、撤离进区即撤、巡逻位移可断言；「幸存者不占行动轴」「线列军不参与胜负」各一条。

### B3 结算页 + 任务栏计数

- 新增 `scripts/ui/battle/battle_result_layer.gd`（公用，数据驱动）：`objectives` 三档阈值 + 评级文案；按钮「重玩 / 继续」。
- `story_view.gd` 任务栏扩展 `show_objective_progress(done, tiers)`；**容器归属**：只改自己的目标节点，不 `get_children()` 全清（§9.3）。
- 触发点唯一：`battle_session` 报「结算原因」（全灭 / 满 9），UI 只读。
- 守卫：3/6/9/0 四档各一条 + 「重玩」「继续」两条真点击断言 + vol1 不配置即不出现。

### B4 地图生成器（vol2 内容）

- 新增 `game/tools/mapgen/lake_betegale.mjs`（复用 `tools/mapgen/village.mjs` 的 blob/道具管线）：90×60、雪原、中央大湖（**只有浅水**）、断壁残垣、80 名幸存者（独立 8–16 倒地计时）、6 条外围巡逻路线、右下角 7×7 撤离区、水域金血遮罩标记。
- 产出冻结进 `data/maps/betegale_lake_01.json`；生成器带 `--verify`：同 seed 必须逐字节复现。
- 不新增第二个战斗场景、不写 `if map_id`。

### B5 vol2 数据

- `data/units/fae_survivor.json`（`volume: vol2`）、`data/skills/alyosha_carry.json`、`data/ai/profiles/harmless.json`；
- 本关阿廖莎 SPEED 36 用**关卡级覆盖**（只覆盖 SPEED，不碰 MOTIVE —— `bigmap_demo.json` 的注释记着这个坑）；
- `data/content/asset_ownership.json` 增 `volumes.vol2`（5 张背景 + 遮罩 shader 若需要）；
- `data/content_manifest.json` 增 `volumes.vol2`：`title`、`levels`、`story_files`、`checklist`、`unlocks_from`。

### B6 vol2 剧本（9 章）+ 背景资产

- 拷 5 张背景进 `game/assets/ui/story/`（`Vodyanitsa_novel.png` / `Alyosha_1/2/3.png` / `Vesna_2.png`）+ 导入；
- 9 章剧本写进关卡 JSON 的 `script`；`retry: "chapter"`；第⑤章 `battle_start`，第⑥章由结算页「继续」放行。

### B7 门禁与基线

- `volume_fingerprints.json` / `volume_digest.json`（含 story digest）生成 vol2 基线；
- 补 `手测清单.md`（草稿已随本清单交付）；
- `check_volumes.ps1 -Scope content -Vol vol2` → `-Scope all` → `run_all_tests.ps1` → 10 局对拍 61/61。

## 3. 验收门禁（每批都要过）

| 门禁 | 命令 | 预算 |
|---|---|---|
| 单套件 | `godot --headless -s res://tests/<x>.gd` | 1–8s |
| 内容装配 | `test_content_pipeline` + `test_character_skills` | ≤30s |
| 章节隔离 | `check_volumes.ps1 -Scope content -Vol vol2` | ~13s |
| 全量 | `run_all_tests.ps1` | ~90s（后台 + 轮询 120s） |
| 对拍 | `flow_snapshot.gd compare` | 30s |

## 3.5 距离与回合预算（实测口径，别再按曼哈顿距离算）

- 移动是 **8 方向**（`scripts/core/battle_pathfinder.gd:41` `DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`），距离取 Chebyshev。
- 湖心（约 45,30）→ 右下角撤离区最近格（约 83,53）：**≈ 38 格单程 / 76 格往返**（不是 61/122）。
- AP 恒为 2（`data/combat/balance.json` `ap.max = 2`）：`d ≤ SPEED` 收 1 AP；`SPEED < d ≤ 2×SPEED` 收全部 AP 并结束回合。
- 原 SPEED 6：每回合 12 格 → 往返 ≈ 6.3 回合 → 救 3 名要 ≈ 19 回合，**在 8–16 回合窗口内不可能**（这就是要提移动力的原因）。
- 新 SPEED 36：每回合 72 格 → 往返 ≈ 1.1 回合 → 救 9 名 ≈ 10–12 回合（含走向远处幸存者），**落在窗口内**，9 档可达。
- 落地时会把这条写成断言：救满 9 名必须在幸存者全灭之前可完成（`test_betegale_budget.gd` 用纯网格距离算，不做实时模拟）。

## 4. 已知风险（会写进 commit 正文）

1. **抱人关系跨存档**：快照不含 `carried` 就会"读档丢人"。
2. **0 AP 行动**：不结束回合，可能被反应/连击/AI 反复触发 —— 需要一条断言证明不会自锁。
3. **80 单位 + 90×60**：全量并行里新套件必须单测 <8s，否则拖慢门禁。
4. **金血遮罩**：整湖面积一个 shader，需要确认没有掉帧（用 `editor_state` 的 FPS 监视一次）。
5. **章节隔离基线**：vol2 首次生成基线属于"新增"，不算掩盖 diff；提交正文要写明。
6. **评分阈值**：3/6/9 由数据给，公式不写死在 UI。

## 5. 本清单之外、我不会擅自动的

- 不改 vol1 的任何数据/基线（除共享层升级带来的正常 diff，且逐卷写进提交正文）；
- 不动 `backgrounds/` 源目录里的原图（只复制，不移动/不改名）；
- 不清理你未提交的资产与探针文件。
