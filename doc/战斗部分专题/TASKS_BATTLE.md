# TASKS_BATTLE.md — 战斗界面拆解与实施方案

> 版本：**v1**（2026-11-21 第四轮开工文档）
> 上游需求：[doc/玩家操控UI.md](../玩家操控UI.md)
> 布局唯一准绳：[CONVENTIONS.md §4.2](../20261121_1452/CONVENTIONS.md)（用户 2026-11-21 明确裁决）
> 规则来源：[DECISIONS.md](../20261121_1452/DECISIONS.md) / [RULE.md](../20261121_1452/RULE.md) —— 本文档**只引用编号，不复述规则**

---

## 0. 怎么读本文档

1. **每个任务都能单独验收、单独提交**。上一个没验收，不开始下一个。
2. 标了 `core 改动：无` 的任务，**不得**碰 `scripts/core/` 与 `scripts/systems/`。
   确实需要动的，必须先在本文档登记，并说明新增的依赖边（AGENTS §8.9）。
3. 「置灰」的用户口径（2026-11-21 已定）：**按钮先全部摆齐，不可用的置灰**，
   但点击时**必须打一条日志说明缺哪个 Action / 哪个任务**，禁止静默失败。
4. 本文档的任务编号 `UI-xx` 与 [TASKS.md](../20261121_1452/TASKS.md) 的 `T-xxx` 并列使用：
   T-002 在本文档被拆成 `UI-01 ~ UI-14`。

---

## 1. 布局：唯一准绳的落地

用户裁决（2026-11-21）：**「上角色栏 / 下技能栏 / 右信息栏」本质上都是 BattleHUD 这一层**，
以 CONVENTIONS §4.2 为唯一准绳，新需求向它映射。

本文档生效后，**战斗场景的唯一形状**如下（新增节点一律在此登记）：

```
BattleSceneInnertest (Node2D)      # scenes/battle/battle_scene_innertest.tscn
├── Camera2D                         # position (256,160) / zoom 2
├── Terrain          (TileMapLayer)  # 美术底图（手绘地形），只做显示
├── BoardView        (Node2D)        # 交互层：悬停/选中/移动范围/掩体标记；只读 GridState
├── UnitViewLayer    (Node2D)        # 每个单位一个 UnitView（现有 UnitLayer 改名对齐 §4.2）
├── FxLayer          (Node2D)        # 子弹 / 命中 / 伤害飘字
├── BubbleLayer      (Node2D)        # 台词气泡（T-003 用；本轮只建空节点占位）
└── BattleHUD (CanvasLayer)
    ├── TopBar       (Panel)  # 上：宽 100% / 高 120  ← 玩家操控UI.md §1.1「上方当前操控角色栏」
    ├── TurnOrderBar (Panel)  # 左：宽 210 / 纵向满高 ← §4.2 行动轴（用户指定：左侧纵向，宽度取右侧一半）
    ├── SkillBar     (Panel)  # 下：宽 100% / 高 110  ← §1.2「下方技能面板栏」
    └── InfoPanel    (Panel)  # 右：宽 420 / 纵向满高 ← §1.3「右方信息辅助栏」
```

三条边界说明：

| 说明 | 依据 |
|---|---|
| `Terrain`（像素）与 `BoardView`（逻辑高亮）是**两个节点**；任何地形判定都读 `GridState`，不读瓦片层 | R-43 |
| `UnitLayer` → `UnitViewLayer` 只是改名，不改父子关系、不改 `battle_3v3_scene.gd` 的绑定语义 | CONVENTIONS §4.2 |
| **行动轴在左侧、纵向排列**，宽度 210 = `InfoPanel`(420) 的一半；不横跨顶部 | 用户 2026-11-21 指定 |
| 四条 HUD 边栏都避让 `TopBar`(120) 与 `SkillBar`(110)，纵向边栏的可用高度 = 视口高 − 230 | A-26 |
| `BubbleLayer` 本轮只建节点、不写一行逻辑（T-003 才动） | A-06 / T-003 |

---

## 2. 现状盘点（开工前的真实账）

| 能力 | 现状 | 结论 |
|---|---|---|
| 逻辑层能自动打完一场 3v3 | ✅ 实测 `[Battle3v3] 结束: defeat, 回合 6` | 可直接当回归基线 |
| 棋盘状态唯一所有者 | ✅ `GridState`（`TileMapBoardBuilder` 一次性读入） | UI 只读 |
| 寻路 | ✅ `BattlePathfinder.find_path / is_reachable / steps_between` | **没有**「N 步内可达格集合」API，见 UI-04 |
| 命中/伤害预判 | ✅ `AttackResolver.preview_volley()` → `VolleyPreview` | 已含逐项因子，缺「来源标注」，见 UI-11 |
| 移动/开火/监视/换弹/等待/结束回合 | ✅ Action 齐备 | 只缺「谁来点」 |
| 玩家输入 | ❌ 无 | `BattleFlow` 里**硬编码**了 `AiDriver` |
| 技能栏 / 角色栏 / 信息栏 | ❌ 无 | 本专题主体 |
| 蹲伏 / 协助撤退 / 副武器开火 | ❌ 只有规则与数据，**没有 Action** | 见 M6 |
| 地形/掩体/小人/子弹贴图 | 素材已就位，未接入 | 见 M5 |
| 「结束回合」图标 | ✅ **有**（`endturn.png`，已处理 36×36） | §3.3 |

---

## 3. 素材实测（2026-11-21 用 Pillow 逐张量过，不是猜的）

| 目录 | 张数 | 实测尺寸分布 | 与 32 网格的关系 |
|---|---|---|---|
| `ui/button` 通用技能 | 10 | move 85×67 / squatdown 81×81 / reload 48×48 / **endturn 52×64** / 其余 5 张 64×64 | **已就地覆盖为 36×36**（见 §3.3） |
| `ui/button` 头像框 | 3 | shield 244×244 / strike 172×172 / support 192×192 | **不压缩**（左上角 UI，按原尺寸用，见 §3.3） |
| `ui/button` 血量条 | 4 | HPBar 256×24 / Boss 160×44 / Elite 320×48 / Inscribe 510×48 | **不压缩**（单位头顶 UI，按原尺寸做 9-slice，见 §3.3） |
| `ui/button` 元素技能图标 | 14 | 全部 128×128 | 显示缩到 36×36 |
| `ui/button` 状态指示器 | 4 | pawnisdead/down/fleeing/stun 全部 128×128 | 显示约 16~24px |
| `ui/wall` | 14 | **7 张 320×320 图集** + sandbags 640×640 + 1 张 128×128 + 5 张 64×64 menuicon | 图集行列数**待确认**，见 §8 未决 1 |
| `ui/furniture` | 46 | 256×256(13) / 256×128(14) / 128×256(11) / 64×64(3) / 128×64(2) / 64×128(1) / 256×512(1) / 512×256(1) | **全是 64 的倍数**，0.5× 即得 32 网格尺寸 |
| `ui/plant` | 55 | 主流 64×64；树 128×128；dandelion 32×32 | 0.5× / 已达标 |
| `equipment` | 30 | ranged 23 + melee 7，全部 64×64 | 0.5× |
| `projectile` | 18 | 全部 64×64 | 0.5× |
| `ui/pawns` | 297 | bodies 15 / hairs 72 / heads 42 → 全 128×128；apparel 141×128 + 18×64；game_char_* 各 3 张 **256×256** | 分层叠加，见 UI-17 |
| `assets/tiles` | 36 | 在用 4 张 32×32；新增 12×512×512、17×1024×1024、2×64×64、1×1×1 | **必须压到 32×32**（R-42） |

### 三条必须提前说清的素材提醒

**① 按钮尺寸不统一 → 禁止直接「重放缩至 36×36」。**
`move.png` 是 85×67（非正方形），直接缩成 36×36 会被压扁。
本文档统一采用：**按 alpha 裁掉透明边 → 等比缩放到 ≤36×36 → 居中贴到 36×36 画布**。

**② 家具尺寸与 UI 文档的描述不一致。**
[玩家操控UI.md](../玩家操控UI.md) 写「有些图实际上是 32×96or64，或者 96or64×32px」，
但**实测没有任何 96 或 32 尺寸**，全部是 64 / 128 / 256 / 512。
判断：UI 文档写的是「目标网格尺寸」，素材是 2 倍图。→ 按 0.5× 缩放即可对齐（256×256 → 128×128 = 4×4 格）。
**这一条请你在动 M5 前确认一次**，以免按错误倍率处理 46 张家具。

**③ 小人素材不受 R-42 约束。**
R-42「材质像素 = 格子像素」的**理由是地形无缝**，只对地形成立。
小人是「128×128 分层叠加后整体缩放显示」，强行压成 32×32 会把五官压没。
故：**小人保持原尺寸，用显示 scale ≈ 0.25 处理**（见 UI-17）。

### 3.1 第一阶段「直接放缩」处理记录（2026-11-21 已完成）

**产物约定**：原图**一个字节都没动**，处理结果全部写到 `game/assets/scaled/<原相对路径>`。

为什么另开输出目录：`ui/button` 与 `ui/pawns` 的素材**在仓库外没有第二份**（只有 `textures/` 里有
wall 图集与地表图的原始副本），原地覆盖 = 不可逆。分开放之后，哪张是原图、哪张是处理品一目了然，
体积代价也只有 **0.47 MB / 189 个 png**。

| 源目录 | 规则 | 输出数 | 结果尺寸 |
|---|---|---|---|
| `equipment/weaponranged` | 0.5× | 23 | 全 32×32 |
| `equipment/weaponmelee` | 0.5× | 7 | 全 32×32 |
| `projectile` | 0.5× | 18 | 全 32×32 |
| `ui/plant`（含子目录） | 0.5×，**边长下限 32** | 55 | 41×32×32（草花）/ 14×64×64（树） |
| `ui/furniture` | **先裁透明边 → 再按尺寸表拉伸** | 46 | 见 §3.2（32×32 / 32×64 / 64×32 / 64×64） |
| `ui/pawns/game_char_*` | 0.5×（256→128） | 9 | 全 128×128，与 preset 小人齐平 |
| `tiles` | 直接缩到 **32×32**（R-42） | 31 | 全 32×32 |
| **合计** | | **189** | 0.47 MB |

**跳过 5 个**（符合预期，不是漏做）：`tiles/` 里 4 张**已经是 32×32** 的在用地表（pavedtile / gravel /
roughhewnrock / roughstone —— 你手绘地图正在用它们，不碰）+ `tiles/underwall.png`（源 1×1，疑似占位图）。

> **踩的坑**：第一版规则只看「0.5×」，把 `ui/plant/dandelion`（源 32×32）缩成了 **16×16** ——
> 比一个格子还小。已改为「0.5× 但边长不低于 32」，并重跑该目录（修正 3 个文件）。
> **任何新的缩放规则都要先问一句：缩完还占得满一格吗？**

**验证方式**：① 处理脚本输出清单；② **用 Pillow 重新打开 189 个输出文件逐一量尺寸**，
与清单声明比对 **0 处不符**；③ 跑 `--import` 让 Godot 全部导入，`exit=0`。


### 3.2 家具的第二轮：裁边 + 按尺寸表定尺寸（2026-11-21 已完成）

第一轮对家具只做了 0.5×，但源图 256×256 里真正的内容只占中间一小块，
结果每张家具四周都留着**成片的透明边框** —— 铺到棋盘上会「比格子小一圈」。
用户给出的规则是：**先裁掉四周透明边，再拉伸/放缩到指定尺寸**。

**目标尺寸表（用户给定，按「去掉 `_back/_front/_side` 后的基名」匹配）**：

| 基名 | 目标 |
|---|---|
| `armchair` / `chesstable` / `diningchair` / `stool` / `tableshort` | 32×32 |
| `doublebed` | 64×64 |
| `bed` / `flatscreentelevision` / `shelf` | 32×64 或 64×32 |
| `tablebutcher` / `tablelong` / `tablemachining` / `tablesculpting` / `tablesmithingelectric` / `tablesmithingfueled` / `tablestonecutter` / `tablestoveelectric` / `tablestovefueled` / `tabletailorelectric` / `tabletailorhand` | **96×32 或 32×96**（3 格，用户 2026-11-21 追加要求） |

**「或」怎么定**：按**裁剪后**的宽高比决定 —— 宽 ≥ 高 → 64×32，否则 32×64。
这条规则是确定性的，不靠人眼逐张挑；判定结果已随脚本输出记录，若某张朝向不对，改表即可。

**处理流程**：`alpha 通道取 bbox（阈值 8，忽略极淡噪点）→ crop → LANCZOS 拉到目标尺寸`。

**实测结果**：46 个文件（20 个基名 × 朝向变体）全部处理，0 个遗留。裁边幅度很大，例如：
`armchair_back` 256×256 → 实际内容只有 **104×75**；`bed_front` 内容 **88×139**（竖长）→ 32×64；
`bed_side` 内容 **131×98**（横长）→ 64×32 —— **朝向判定与语义一致**。

**第二轮追加（用户 2026-11-21）**：11 个长桌族从「2 格」改成「**3 格**」（`96×32` / `32×96`），
理由是 2 格看着太扁。`tableshort` 保持 `32×32`（它的语义就是「短桌」）。

**最终尺寸分布（46 个实测）**：

| 组 | 尺寸 | 数量 |
|---|---|---|
| 单格家具（armchair / chesstable / diningchair / stool / tableshort） | 32×32 | 10 |
| 大件（doublebed） | 64×64 | 3 |
| 长桌族（11 个基名） | 96×32 或 32×96 | 24 |
| 床 / 电视 / 货架（bed、flatscreentelevision、shelf） | 32×64 或 64×32 | 9 |

**验证方式**：独立回读 46 个输出文件 —— ① 尺寸与目标表逐条比对 **0 处不符**；
② 用 alpha bbox（阈值 0）检查内容是否贴满四边，**0 个残留透明边**（证明裁边真的生效，不是只改了尺寸）。

**后续批次状态**：`ui/wall` 与 `ui/button` 已在 §3.3 处理完毕；`ui/pawns` 其余 288 张按 §3 提醒 ③
保持原尺寸（不需要处理）。

---


### 3.3 第三批：图集切分（wall）+ 按钮（2026-11-21 已完成）

#### `ui/wall` —— 4×4 图集切分

用户给的规格：**横向、纵向各四等分 → 16 个子图块，每块代表墙壁的一种拐角状态**；
**图集本身没有透明边，所以切出来的子图块直接缩放即可**。

| 图集 | 源尺寸 | 单格 | 输出 |
|---|---|---|---|
| `compactedmachinery_atlas` / `rock_atlas` / `rockflecked_atlas` / `rockflecked_atlas_m` / `wall_atlas_bricks` / `wall_atlas_planks` / `wall_atlas_smooth` | 320×320 | 80×80 | 各 16 块 |
| `sandbags_atlas` | 640×640 | 160×160 | 16 块 |
| **合计 8 张图集** | | | **128 块 32×32** |

**输出位置与命名**：`game/assets/scaled/ui/wall/<图集名>/r{行}c{列}.png`（行/列 0~3，行优先），
例如 `wall_atlas_bricks/r0c3.png`。带上图集名是为了**保留出处**，将来做 TileSet 时能反查。

**跳过 6 个非图集文件**：`autodoor_menuicon` / `doorsimple_menuicon` / `sandbags_menuicon` /
`wallbricks_menuicon` / `wallplanks_menuicon` / `wallsmooth_menuicon` —— 它们是建造菜单图标，不是 4×4 图集。

**验证**：独立回读 128 块 —— 尺寸全为 32×32、**无一块全透明**、
且**每张图集的 16 块互不相同**（16/16 唯一哈希）→ 说明确实切了 16 种不同拐角，而不是重复同一格。

#### `ui/button` —— 就地覆盖为 36×36（7 个例外不动）

用户给定两轮口径：
1. 「可以直接缩放成 36×36」（不需要先裁透明边）；
2. 「avatar frame 和 hpbar 系列的几个**不用压缩**，因为这些是**页面左上角和单位头上**的 UI。
   其他的都可以**覆盖回去**」。

**做法**：原件就地覆盖到 `game/assets/ui/button/`，**不再保留 `scaled/ui/button` 副本**
（原件已备份到 `_vendor/originals/ui_button/`，该目录被 gitignore）。

| 分组 | 数量 | 处理 | 结果 |
|---|---|---|---|
| `avatar_frame_{shield,strike,support}` | 3 | **不压缩** | 244×244 / 172×172 / 192×192 原样保留 |
| `HPBar` / `_Boss` / `_Elite` / `_Inscribe` | 4 | **不压缩** | 256×24 / 160×44 / 320×48 / 510×48 原样保留 |
| 其余（10 个通用技能 + 14 元素图标 + 4 状态指示器） | 28 | 直接拉伸 36×36 并覆盖 | 全部 36×36 |

**为什么头像框和血量条不能压**：它们属于「按原尺寸使用的 UI 元件」——
头像框是三套不同尺寸的装饰框，压成 36×36 会毁掉边框细节；
HPBar 是长条（最宽 510×48），压成方块就**彻底不能当进度条**了。
这推翻了本节早先「35 个全压 36×36」的做法。

**验证**：覆盖后独立回读 35 个文件 —— 保留的 7 个尺寸与原图逐一对上，其余 28 个全部 `36x36`（0 例外）。

**意外收获**：素材里已经有了 `endturn.png`（52×64，已压成 36×36），
**§8 未决 2「结束回合没有图标」自动解决**。

## 4. 任务清单

> 优先级：P0 = 阻塞后续，P1 = 本轮主线，P2 = 可延后，P3 = 锦上添花。

### M1 · 看得见、点得动（先把「玩家接管」这条路打通）

#### UI-01 表现层输入插口 `ActionSource` ✅ **已完成（2026-11-21）** · P0 · core 改动：无

- **目标**：把 `BattleFlow` 里**硬编码**的 `AiDriver` 换成一个可替换的插口，
  之后每做一个技能都只需接一个新 `ActionSource` 分支，不用再改循环。
- **交付物（新增，全部在 `scripts/ui/battle/`）**：
  - `action_source.gd`：`RefCounted`，接口 `submit_next(session, scenario, pathfinder) -> bool`（true = 已提交一个行动）
  - `ai_action_source.gd`：把现有 `AiDriver.submit_one` 的逻辑搬进来
  - `player_action_source.gd`：等玩家确认；**await 允许出现在这一层**（A-05）
- **改动**：`battle_flow.gd`（`setup(..., source)` 取代 `ai`）、`battle_3v3_scene.gd`（装配 `AiActionSource`）
- **验收**：
  1. 新增 `tests/test_ui_battle_action_source.gd`：断言「玩家未提交时不推进」「提交后推进一次」「`BATTLE_OVER` 后不再请求」
  2. **回归**：headless 跑 `battle_3v3.tscn` 仍打印 `[Battle3v3] 结束: defeat, 回合 6`
- **不做**：不改 `core/ai/` 的任何一行（`AiDriver` 原样保留，只被 `AiActionSource` 包一层）

**实际交付（与计划的差异都记在这里）**：

| 文件 | 结果 |
|---|---|
| `ui/battle/action_source.gd` | ✅ 契约：`submit_next(...) -> bool`，**true = 已压入一个行动，false = 本回合无行动**（由 BattleFlow 调 `end_turn`） |
| `ui/battle/ai_action_source.gd` | ✅ 薄适配器，额外暴露 `last_decision` 便于断言；`END_TURN` 映射为 `false` |
| `ui/battle/player_action_source.gd` | ✅ `push_action()` / `request_end_turn()` / `has_pending_action()`；**无待提交意图时返回 false**（不会在无 UI 时卡死） |
| `ui/battle/battle_flow.gd` | ✅ `ai: AiDriver` → `source: BattleActionSource`，循环只认插口 |
| `ui/battle/battle_3v3_scene.gd` | ✅ 改成 `AiActionSource.new(ai)`，行为不变 |
| `tests/test_ui_battle_action_source.gd` | ✅ **17 项断言** |

**一处与计划的偏差（要记住）**：计划里 `PlayerActionSource` 写的是「等玩家；await 允许出现在这一层」。
实际实现**先不做 await**：没有玩家 UI 可等时，await 会把 `BattleFlow.run()` 永久挂住。
所以现在的契约是「没意图 → 返回 false → 结束当前单位回合」，确定且可测。
真正的「挂起等玩家」等 UI-03/UI-06 有界面可等了再在那层用 await，**不要在插口里猜 UI 存在**。

**验证**：
1. `test_ui_battle_action_source.gd` 17 项全过（含「无意图不推进」「消费一次」「AI 的 END_TURN 映射」）
2. **回归**：`battle_3v3.tscn` 仍打印 `[Battle3v3] 结束: defeat, 回合 6` → 重构行为中性

#### 屏幕坐标 ↔ 棋盘格 ✅ **已完成（2026-11-21）** · P0 · core 改动：无

- **交付物**：`ui/battle/board_interaction.gd`（**21 项断言**的 `tests/test_ui_battle_board_interaction.gd`）
- **搬移**：`battle_3v3_scene` 的 `CELL_SIZE` 与 `cell_center()` **已删除**，改为调 `BoardInteraction`（不复制）

**实际 API（与计划略有扩展）**：

| 函数 | 用途 |
|---|---|
| `cell_center(cell) -> Vector2` | 格子中心世界坐标（`(0,0)` → `(16,16)`） |
| `cell_rect(cell) -> Rect2` | 格子矩形，给高亮/拾取框用 |
| `cell_of(world) -> Vector2i` | 世界 → 格，**不做边界检查**（可能负数） |
| `cell_at(world, grid_size) -> Vector2i` | 世界 → 格 + 边界检查，越界返回 `OUT_OF_BOUNDS` |
| `screen_to_world(screen, canvas_transform)` | 屏幕 → 世界（纯函数） |
| `world_to_screen(world, canvas_transform)` | 世界 → 屏幕（逆变换，UI 定位用） |

**两个设计决定（要记住）**：

1. **屏幕↔世界只接受 `Transform2D`，不接受 `Camera2D`**。
   这样它是纯函数，headless 下用构造出来的变换就能断言缩放/偏移；
   调用方从相机取 `cam.get_canvas_transform()` 传进来即可。
2. **`OUT_OF_BOUNDS = Vector2i(-1,-1)` 与 `BattlePathfinder.OUT_OF_BOUNDS` 取同一个值**，
   测试里有一条断言专门守这个一致性 —— 免得「拾取到哪格」和「寻路找不到」出现两套越界表示。

**验证**：21 项断言（中心/边界/负坐标/越界哨兵/矩形/identity 变换/zoom=2 变换/往返稳定性），
另加 `battle_3v3.tscn` 端到端回归（`defeat / 回合 6`）证明搬移没有破坏演示场景。

#### UI-03 选中 / 取消选中 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/selection_state.gd`（纯值对象）+ `tests/test_ui_battle_selection_state.gd`（**32 项断言**）

**四条转移（原文规则未改）**：点我方单位 → `UNIT`；点敌人 → `ATTACK_TARGET`（仅当已有 `UNIT`）；
点可达空地 → `MOVE_TARGET`（仅当已有 `UNIT`）；点其他 → 清空回 `NONE`。

**实际 API**：

| 成员 | 作用 |
|---|---|
| `mode` / `selected_unit_id` / `target_unit_id` / `hover_cell` | 状态字段 |
| `pick_unit(unit)` / `pick_enemy(unit)` / `pick_reachable_cell(cell)` / `clear()` | 四条转移 |
| `set_hover(cell)` | 只记录鼠标悬停格（高亮用），不参与判定 |
| `is_empty()` / `mode_name()` | 查询（`mode_name()` 供日志与断言，不写裸数字） |
| `static can_select(unit)` | 我方 且 `is_active()`（倒地/死亡/撤离都不可选中） |
| `static can_attack(unit)` | 敌方 且 `can_be_targeted()` |

**两个关键取舍**：

1. **`can_select` 用 `is_active()`，`can_attack` 用 `can_be_targeted()`** —— 这两个方法**目前恰好同值**
   （`UnitState.can_be_targeted()` 直接返回 `is_active()`），但语义不同：前者问「能不能行动」，
   后者问「能不能挨打」。将来出现「蹲伏/掩体导致不可选中」时两者会分叉，
   **测试里对两者都做了断言**，防止有人图省事把它们合并成一个。
2. **`clear()` 不动 `hover_cell`**：悬停是鼠标位置，与选中无关（高亮还要用它）。这一点也写进了断言。

**纯度**：`SelectionState` **不读棋盘、不算可达性、不查某格有没有单位**。
「这一击打到了什么」由调用方（场景 + `BoardInteraction` + `BattlePathfinder`）先判定，
再把结论交给 `pick_*`。所以本类没有任何 core 依赖以外的东西，测试也不需要节点树。

**尚未接线**：本步只交付状态对象与断言；鼠标点击接线在 **UI-04**（要同时用到移动范围）。

#### UI-04 移动范围 + 移动提交 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/move_range.gd`（可达格 + AP 分档）+ `ui/battle/move_commit.gd`（构造 MoveAction）
  + `tests/test_ui_battle_move_range.gd`（**25 项断言**，含端到端「提交后真的走过去、AP 按档位扣」）

**实际 API**：

| 成员 | 作用 |
|---|---|
| `MoveRange.compute(pathfinder, from_cell, speed, ap)` | 一次算出可达集合（`Tier.UNREACHABLE / ONE_AP / ALL_AP`） |
| `is_reachable` / `tier_of` / `steps_of` / `cost_of` / `cells` / `cells_of_tier` | 查询 |
| `MoveCommit.build(unit, path, grid, pathfinder)` | 构造 MoveAction；空路径 / 超 2×SPEED → `null` |

**算法与红线（原文要求均已满足）**：
- 遍历每格问 `pathfinder.steps_between()`，**没有新增 core API**；
- 分档完全走 `ApEconomy.move_cost()` + `can_purchase()`，**UI 里没有写死 1/2**；
- 扣费只注入 `Callable(unit, "spend_ap")`，先验后扣由 `MoveAction` 第一步保证（R-27 / R-38 / §3.4）；
- 落格仍由 `GridState.place_unit` 完成，每次落格同步 `pathfinder.sync_cells()`。

**一处把计划里的断言改对了（重要）**：
计划写的是「断言可达集合 = 手算切比雪夫过滤集」，但实测**有墙时寻路要绕行**，
实际步数会**大于**切比雪夫距离（`BattlePathfinder` 注释里「步数恒等于切比雪夫」只在开阔地成立）。
所以断言改成：**每格步数 ≥ 切比雪夫（下界）** + **至少有一批格相等**。
AP 仍按**实际步数**计，与 R-27 的「移动按格数」一致。

**尚未接线**：本步仍只交付算法与提交器；把鼠标点击真正接进场景（需要场景持有 session + 单位视图）
建议作为 **UI-04b** 单独做，免得一个提交里混进「场景搭建」这种大改动。


#### UI-04b 鼠标接线（场景第一次真的能点）✅ **已完成（2026-11-21）** · P1 · core 改动：无

原计划里没有这一步，但 UI-04 只交付了算法，**点不出来**。所以拆出一个独立批次把链接上。

**交付物**：

| 文件 | 作用 |
|---|---|
| `ui/battle/click_router.gd` | **纯判定**：点这一格该做什么（`CLEAR` / `SELECT_UNIT` / `TARGET_ENEMY` / `MOVE_TO`）。不改状态，返回 `Result` 值对象 |
| `ui/battle/board_view.gd` | 高亮画布：可达格两色填充 + 悬停/选中/目标描边。**只画不读**，状态由场景推 |
| `ui/battle/battle_scene_innertest.gd` | 重写为真正的战斗场景：装配 session/场景/寻路、生成 `UnitView`、接鼠标、驱动推进到玩家回合 |
| `tests/test_ui_battle_click_router.gd` | **14 项断言**（点击语义路由，不模拟输入事件） |

**输入链路（单向，逐段可测）**：

```
鼠标 --screen_to_world--> 世界坐标 --cell_of--> 格子 --ClickRouter.decide--> 意图
  SELECT_UNIT  -> SelectionState.pick_unit + MoveRange.compute
  TARGET_ENEMY -> SelectionState.pick_enemy（开火留给 UI-05/06）
  MOVE_TO      -> pathfinder.find_path + MoveCommit.build + PlayerActionSource.push_action
  CLEAR        -> SelectionState.clear
```

**推进方式（表现层驱动，A-05）**：`_advance_until_player_turn()` 循环 `session.advance()`：
我方回合 → 自动选中当前单位并算移动范围后**停下来等点击**；敌方回合 → `AiActionSource` 行动，
没提交就 `end_turn()`。整个循环**没有 await 逻辑层**。

**已知边界（本步不做）**：
- 点击敌人只进入 `ATTACK_TARGET` 并显示红框，**开火**在 UI-06；
- 没有动画/飘字，移动是 `UnitView.move_to` 的 0.12s 补间；
- 只有一个我方单位能操作（当前行动单位），点别的我方单位只会切换选中、不会移交行动权。

**手动检测卡**（`F6` 运行 `res://scenes/battle/battle_scene_innertest.tscn`）：

| # | 操作 | 预期结果 |
|---|---|---|
| 1 | 进场不做任何操作 | 我方 u1 上有**黄框**；周围出现**蓝/橙两色格**；HUD 两行：`我方 u1 的回合（AP 2，速度 5）` / `第 1 大回合｜UNIT` |
| 2 | 鼠标划过棋盘 | 当前格出现**白色细框**跟随 |
| 3 | 点一个**蓝格** | 单位**真的平移过去**（贴图跟着动，不是只有框变了）；AP `2 → 1`；范围按剩余 AP 重算 |
| 4 | 点一个**橙格**（新回合里） | AP 归零并**结束回合**；随后敌方行动，再回到我方下一个回合 |
| 4b | 只剩 1 AP 时看范围 | **全部是黄色**（这一步会把 AP 用光），不再出现蓝格 —— 这是用户 2026-11-21 确认的语义 |
| 4c | **右键 或 Esc** | 放弃剩余 AP，当前单位回合结束，轮到下一个单位；配合上一条，剩 1 AP 也不会卡住 |
| 5 | 先点我方单位，再点敌人 | 敌人出现**红框**；HUD 显示 `目标 uX｜距离 … 命中 …%`；控制台打印 `[Innertest] 预判 u1 -> uX：…` |
| 6 | **反例**：连着点同一个敌人两次 | 第一次红框出现；**第二次清空选中**（红框消失）—— 证明「只在已选中我方时才能瞄」 |
| 7 | **反例**：点范围外的空地 | 黄框与范围**消失**（CLEAR） |

**已知边界**：本步**不能开火**（UI-06 才接），所以打不死人、也看不到伤害飘字；
敌人的倒地/死亡拦截只能靠 headless 断言（UI-03 的 32 项）验证。

**验证**：
1. `test_ui_battle_click_router.gd` 14 项全过（四条转移 + 越界 / 死者 / 没选中时的敌人 / 不可达空格）；
2. headless 跑 `battle_scene_innertest.tscn`：`[Innertest] 轮到我方 u1（AP 2，可达格 69）`，
   **证明「装配 → 推进到玩家回合 → 算出行棋范围」这条链是通的**（F6 打开即可点击）。

### 4.1 手动验收发现的两个真 bug（2026-11-21，已修 + 已加回归）

用户手动点测报：「点我方单位出黄框，再点蓝/橙色格子**无法行动**」。
先写场景级回归 `tests/test_ui_battle_scene_flow.gd` 复现（当时 10 项里 4 项红），再修。

| # | 根因 | 修法 |
|---|---|---|
| 1 | **玩家意图进了队列，但没人交给 session**。`_advance_until_player_turn()` 对我方回合只 `return` 去等点击，从不调 `player_source.submit_next()`，于是 `MoveAction` 永远躺在 `PlayerActionSource` 里 | 推进循环里增加一段：**我方回合若 `has_pending_action()` 或 `is_end_requested()`，先 `submit_next()` 再 `continue`**；只有真正没意图时才停下等点击 |
| 2 | **`MoveAction` 自己不产出 `MOVED` 事件**（AI 那边是 `AiDriver` 在提交后手动补发），所以玩家移动后视图收不到任何信号，画面不动 | 场景在推进结束（轮到我方 / 战斗结束）时调 `_sync_unit_positions()`，把逻辑位置对齐到 `UnitView` |

**教训**：这两个都属于「纯函数都对、接线断了」的错，只有**场景级**测试能抓到；
从此这类接线改动必须配一条「实例化真场景 + 调 `_on_click()` + 断言状态与视图」的回归。

### 4.2 手动验收第二轮的 2 个问题（2026-11-21，已修 + 已加回归）

用户反馈：「三个人都走完但不自动结束回合，像是卡死了」+「只剩 1 AP 时可达格全变黄、没有蓝格」。

| # | 现象 | 根因 | 修法 |
|---|---|---|---|
| 1 | **看起来卡死**：三个单位各走一步后就无事可做 | 每单位走蓝格只花 1 AP，**还剩 1 AP 所以回合不结束**（R-27/R-29 的正常行为）；但**当时没有任何「结束回合」入口**（那是 UI-08 的技能栏），只剩 1 AP 的单位若周围无可走格就真的无路可走 | 场景补临时入口：**右键 / Esc = 放弃剩余 AP 结束回合**（走 `PlayerActionSource.request_end_turn()`，推进循环已支持）；HUD 加操作提示；正式按钮留给 UI-08 |
| 2 | **颜色不直观**：只剩 1 AP 时可达格应全部是「会用光 AP」的颜色 | 分档原来按 `cost.ends_turn` 判，而「1 AP 短移动」并不结束回合，于是 AP=1 时仍显示蓝色 | 改为 **`drains_all_ap = cost.ends_turn or (cost.ap > 0 and cost.ap >= 当前AP)`** —— 颜色回答「这一步会不会把 AP 用光」（用户口径：对齐 XCOM），**`Tier.ALL_AP` 读作「用光 AP」而不是「结束回合」** |

> **要分清的两个概念**：AP=1 时走短格 → 颜色是黄（会用光）、但**仍不结束回合**（R-27）；
> 只有走 > SPEED 的格子才是「用光 + 结束回合」。测试里专门有一条断言守着这个区别。

**回归**：
- `test_ui_battle_move_range.gd` 加 3 条：AP=1 时**没有蓝格** / 全部黄 / 黄格的代价仍是 1 AP 且不结束回合；AP=2 时短移动仍是蓝；
- `test_ui_battle_scene_flow.gd` 加「结束回合」阶段（5 条）：结束前有 AP → 结束后**不再停在同一单位**、原单位 AP 归零、回到等我方输入。

### M2 · 能开火

#### UI-05 目标选择 + 命中/伤害预判 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/attack_preview.gd` + `tests/test_ui_battle_attack_preview.gd`（**23 项断言**）
  已接进场景：选中敌人时 HUD 显示预判首行，并打印完整分项

**三条纪律（都写进代码注释了）**：
1. **不复制公式**：唯一真相是 `AttackResolver._prepare()`（A-21），本类只调 `preview_volley()` 并摊平结果；
2. **探身推导只写一处**：`defender_is_exposed = defender.is_on_overwatch()`（R-13）；
3. **补上 preview 不管的那一项**：`preview_volley()` 只做合法性与数值链、**不看 AP**，
   本类补 `affordable = can_purchase(ap, all_remaining())`，付不起就把 `reject_reason` 置为 `no_ap`。
   （默认代价与 `AttackAction` 的默认值保持一致，不是自己拍的数字。）

**对外字段**：`legal / reject_reason / distance / is_melee / shots / hit_chance / evasion /
range_multiplier / damage_per_hit / armor_snapshot / expected_damage / ap_cost / affordable`，
另有 `describe()` 返回分行文本（UI-10 的信息面板会用它）。

**测试怎么构造受控局面（不靠手绘地图）**：

| 局面 | 断言 |
|---|---|
| 攻击者(1,1) → 目标(3,1)，全空地 | 合法，记下基线闪避 |
| 中间放**不可通过掩体**且目标未监视 | `no_line_of_sight`（R-12/R-14） |
| 同一局面、目标**正在监视**（探身） | 合法，且闪避恰好多出 `balance.cover_full`（≈R-12 的 40%） |
| AP=0 / AP=2 | `no_ap` / 可开火；`ap_cost.consumes_all == true` |
| 距离 39 格 | `out_of_range` |
| 倒地目标 | `target_invalid` |
| 近战相邻 / 近战隔一格 | 合法 / `out_of_range`；近战不吃掩体（R-11） |

**手动检测卡**（`F6` 运行 `res://scenes/battle/battle_scene_innertest.tscn`）：

| # | 操作 | 预期结果 |
|---|---|---|
| 1 | 先点我方单位（出黄框），再点一个**看得见**的敌人 | HUD 出现 `目标 uX｜距离 N 格｜命中 XX%｜发数 M`；控制台打印 `[Innertest] 预判 u1 -> uX：…` |
| 2 | 同一次选中后点**站在掩体后**的敌人（需要它在监视状态才会显示可打） | 若敌人不在监视且被不可通过掩体挡住 → HUD 显示 `不可开火：no_line_of_sight` |
| 3 | 把 AP 用光后 | 本回合再点敌人 → HUD 显示 `不可开火：no_ap`（AP 那一项由 AttackPreview 补，不是引擎给的） |
| 4 | **反例**：点一个**倒地队友**（当前打不出倒地，见已知边界） | 不可选中（本项只能靠 headless 断言） |

**已知边界**：现在还不能开火，所以「掩体后敌人探身才能打」「AP=0 → no_ap」这两条在自由游玩里**需要特定局面才能凑出来**；
它们的正确性由 `tests/test_ui_battle_attack_preview.gd` 的 23 项受控断言保证（那套用人工搭的棋盘，能稳定造出这些局面）。

**两个踩坑（值得记）**：
1. **裸造的单位 AP=0**（不在 `BattleSession` 里就没人给 AP），不先 `set_ap()` 会一律被判 `no_ap`；
2. **`enter_downed()` 对敌方是空操作**（R-15：敌人没有倒地），所以「倒地目标」的用例必须用**我方**单位造、
   攻击者换成敌方 —— 否则这个用例会假通过。

#### UI-06 开火提交 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/attack_commit.gd` + `tests/test_ui_battle_attack_commit.gd`（**26 项断言**）、
  场景接线「点敌人一次 = 选定并出红框；**再点同一敌人 = 确认开火**」（临时交互，UI-07 技能栏做好后改成点按钮）

**四条红线（写在代码注释里）**：
1. 合法性/命中链唯一真相是 `AttackResolver`（A-21），本类不算公式；
2. **`rng` 必须用 `session.rng`**（R-34 单一确定性流），缺 rng 直接返回 `null`；
3. AP 代价走 `ApEconomy`（`AttackAction` 默认 `all_remaining()`，R-27）；
4. 探身推导复用 `AttackPreview.defender_exposed()`（R-13 唯一处）。

另外两件必须做的：
- `allow_combo = false` —— **本轮不接连击**（R-10 的「选目标再压一次」流程 T-106 未做）；
- `on_damage` 挂 `session.broadcast_damage_will` —— 否则受伤不会掉队友意志（R-19/R-20）。

**手动检测卡**（`F6` 运行 `res://scenes/battle/battle_scene_innertest.tscn`）：

| # | 操作 | 预期结果 |
|---|---|---|
| 1 | 选中我方单位后点敌人 | 敌人红框；HUD 显示预判（或 `不可开火：<原因>`） |
| 2 | **再点同一个敌人** | 真的开火：敌人血条下降（命中时）；控制台打印 `[Innertest] 开火被拒/...` 之外的结算；我方 AP 归零、回合结束 |
| 3 | 打空的情况 | 敌人血条不变也算正常（一发子弹可能打空，R-08 每发独立判定）；但**没有**受伤事件（R-05） |
| 4 | **反例**：点「不可开火」的敌人再点一次 | HUD 显示拒绝原因（如 `no_line_of_sight` / `out_of_range` / `no_ap`）；**不会**提交行动，AP 不变、选中被清空 |

**开局打不到人不是 bug（重要）**：arena 的出生点是双方各占一侧 —— 我方 x=0、敌方 x=15，
**相距 15 格，而 `bow_01` 射程只有 12**；而且手绘地图上的 `roughhewnrock` / `roughstone` 会挡视线。
所以想手动试开火，得**先走近并找到有视线的位置**（通常 2~3 个回合）。
这是关卡配置（`data/battles/skirmish_3v3_arena.json` 的出生格）问题，不是代码问题。

**测试分两层（避免伪失败）**：

| 层 | 内容 | 断言 |
|---|---|---|
| A 受控局面 | 人工搭 8×8 棋盘 + 目标 `DEF=0` + `SHOOT=1`（命中率 100%） | 必然掉血 / 必出 `DAMAGE_DEALT` / AP 归零 / `shots_fired>=1` / `allow_combo=false` / 代价是 `consumes_all+ends_turn` |
| B 3v3 场景 | 真实数据提交一次开火 | 能构造能提交、AP 归零；**命中则掉血+有事件，打空则血量不变+无事件**（自洽，不强制命中） |
| C 场景接线 | 点敌人两次（`test_ui_battle_scene_flow.gd`） | 第一次只选定不伤害；第二次真开火（或走拒绝分支：不提交、不清 AP、目标不掉血） |

> 一开始把「必然掉血」写进了 3v3 用例，跑出假红 —— `bow_01` 只有 1 发、命中率约 90%，
> 打空是合法结果。**断言必须区分「命中」与「打空」两个分支**，这已写进 §5.4 的精神里（禁止假通过，也禁止假失败）。

#### UI-07 技能栏外壳 + 置灰接口 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/skill_catalog.gd`（**唯一**声明处）+ `skill_slot.gd` + `skill_bar.gd`
  + `tests/test_ui_battle_skill_catalog.gd`（**18 项断言**）

**目录契约（10 项）**：移动 / 监视 / 主武器射击 / 副武器射击 / 近战砍击 / 蹲伏 / 等待 / 救援倒地友军 / 换弹 / 结束回合。
声明字段：`id` / `label` / `icon_path` / `implemented` / `missing_task`。

**两类「不可用」必须分清**（这是本步的设计核心）：

| 情况 | 表现 | 例子 |
|---|---|---|
| `implemented = false`（**还没做**） | 可见但置灰，点击打日志说出缺哪个任务 | 蹲伏 → `UI-20`、救援 → `UI-21`、副武器 → `UI-22` |
| 已实现但**规则不允许** | 可见但置灰，tooltip 说原因 | 换弹（满弹匣）、监视（没弹药）、移动（AP=0） |
| **没有对应武器** | **隐藏**（不是置灰） | 近战按钮在只有弓时隐藏 |

**关键实现细节：不用 `Button.disabled`。**
禁用按钮**不会发出 `pressed`**，而用户明确要求「置灰点击必须打日志说明缺什么」（A-27）。
所以 `SkillSlot` 用「视觉置灰（`modulate.a = 0.35`）+ 内部 `available` 标志」：照样能点，
点下去若不可用就 `push_warning("[技能栏] 技能 X 当前不可用：未实现，见 TASKS_BATTLE UI-20")`。

**手动检测卡**（F6 运行 `res://scenes/battle/battle_scene_innertest.tscn`）：

| # | 操作 | 预期结果 |
|---|---|---|
| 1 | 进场看底部 | 一排 **10 个 36×36 图标**，从左到右：移动/监视/主武器/副武器/近战/蹲伏/等待/救援/换弹/结束回合 |
| 2 | 观察灰暗程度 | **副武器 / 蹲伏 / 救援** 三项明显变暗（未实现）；**近战**这一项**看不见**（拿的是弓） |
| 3 | 满弹匣时看换弹 | 换弹置灰；打出一发后（开火一次）换弹变亮 |
| 4 | 鼠标悬停在灰按钮上 | tooltip 写出原因，例如 `蹲伏 / 未实现，见 TASKS_BATTLE UI-20` |
| 5 | **点一个灰按钮** | 控制台出现 `WARNING: [技能栏] 技能 squatdown 当前不可用：…`；**不产生任何行动**（AP 不变） |

**已知边界**：技能栏是代码里 `SkillBar.new()` 建出来挂在 `BattleHUD/SkillBar` 下的（不是 .tscn 里的节点），
所以编辑器里看不到这排按钮，只能在运行后看到；等 UI-10 做正式 HUD 排版时可考虑挪进场景。


#### UI-08 已有 7 个技能接线 ✅ **已完成（2026-11-21）** · P1 · core 改动：无

- **交付物**：`ui/battle/skill_commit.gd`（监视 / 换弹的构造器）+ 场景分发 `_on_skill_pressed()`
  + `tests/test_ui_battle_skill_wiring.gd`（**16 项断言**）+ 场景级 `test_ui_battle_scene_flow.gd` 扩到 34 项

| 技能 | 接的是什么 | 验收断言 |
|---|---|---|
| 移动 | 重选当前单位并显示范围（移动提交本身走左键点格，UI-04） | 范围重算 |
| 监视 | `OverwatchModule.OverwatchAction` | 全 AP 付清 + 结束回合 + `is_on_overwatch()` 为真（R-32） |
| 主武器射击 | `AttackCommit` + `AttackAction`（需先选目标） | 走 UI-06 的链 |
| 近战砍击 | 同上，但用主/副里的**近战武器** | 走 UI-06 的链（R-11 无视掩体/LoS 由规则层保证） |
| 换弹 | `ReloadAction` | 1 AP、弹匣回满、**不结束回合**（R-39） |
| 等待 | `session.wait_current()` | 0 AP、行动轴前进（R-28） |
| 结束回合 | `session.end_turn()` | 行动轴前进 |

**手动检测卡**（接着上面）：

| # | 操作 | 预期结果 |
|---|---|---|
| 6 | 点**换弹**（先打一发让弹匣不满） | 弹匣回满；AP 只减 1；**回合没结束**（还能继续行动） |
| 7 | 点**监视** | 单位头顶出现监视环；AP 归零、本回合结束 |
| 8 | 点**等待** | 0 AP，本单位被推到本大回合行动轴最后（下一个行动的是别的单位） |
| 9 | 点**结束回合** | 立刻换下一个人；跟右键/Esc 等效 |
| 10 | 先左键点敌人（出红框）再点**主武器射击** | 真的开火（等同 UI-06 的「再点一次敌人」） |
| 11 | **反例**：没选目标就点主武器射击 | HUD 提示 `先用左键点一个敌人选定目标`，不提交任何行动 |

**为什么「等待」不能白赚 AP**：AP 在**大回合**开始统一刷新（R-29），单位回合结束不清零再刷，
所以等待只是把自己排到轴末，不会重置 AP。这条由 `test_ui_battle_skill_wiring.gd` 的等待用例守着。

### M3 · 信息可读

#### UI-09 上方角色栏 `TopBar` · P1 · core 改动：无

- **交付物**：`avatar_slot.gd`（三张不同尺寸头像框归一化到同一槽位）+ `bar_widget.gd`（HP 绿 / WILL 黄 + 黑边白字 `当前/最大`）
- **难点**：三套 avatar_frame 尺寸 244/172/192 各不相同 → 槽位尺寸固定，内部按各自比例缩放并留 inset；
  「量表与头像框结合处做遮挡」用 `clip_children`（或 `CanvasGroup`）+ 一层遮挡图形
- **验收**：断言 `bar_widget.set_values(hp, max, will, will_max)` 的填充比例正确；截图确认量表不溢出框外

#### UI-10 右方信息面板 `InfoPanel`（基础版）· P1 · core 改动：无

- **内容**：当前角色状态（HP/WILL/AP/武器/护甲/Hediff）/ 选中敌人状态 / 两段推导（我打他、他打我）
- **只读**：全部走 `UnitState` 的 getter 与 `VolleyPreview`
- **验收**：断言面板文本包含 HP/WILL/AP/武器 id；选中敌人时两段推导同时出现；Hediff 列表显示剩余回合（R-23）

#### UI-11 公式每一项的来源标注 · **P2（用户已定延后）** · core 改动：**有（需登记）**

- 用户 2026-11-21 裁决：「等到做到此处再扩展，登记进 TASKS.md」→ 已登记为 **T-112**
- 需要给 `VolleyPreview` 增加「来源元数据」（哪一格掩体、DEF 原值、武器穿透值），
  属于 `core/` 改动 → 开工前在此登记并说明依赖边
- 本轮只做 UI-10 的「数值分项显示」，不做「点击查看来源」

### M4 · 反馈与节奏

#### UI-12 伤害飘字 + 命中反馈 · P2 · core 改动：无
`FxLayer` 消费 `BattleEvent.DAMAGE_DEALT / UNIT_DOWNED / ARMOR_PIERCED` 播飘字与命中标记。
**逻辑层不 await**（A-05）；表现层可 await。验收：断言「0 伤害不发飘字」（R-05：0 伤害不算受伤事件）。

#### UI-13 行动轴条 `TurnOrderBar` · P2 · core 改动：无
只读 `TurnManager` 的行动轴。**只读**——行动轴所有权在 `TurnManager`（A-17）。
验收：断言渲出的顺序 = `TurnOrder` 给出的顺序（MOTIVE 降序 → 我方优先 → ID 升序，R-30）。

#### UI-14 回合/阶段横幅 · P3 · core 改动：无
消费 `ROUND_START` / `TURN_START` 播横幅。

### M5 · 素材接入（可独立推进，不阻塞操作）

| # | 任务 | 优先级 | 关键事实 / 验收 |
|---|---|---|---|
| UI-15 | 地形 32×32 化 | P2 | 新增 31 张地表图（512/1024）→ 32×32（R-42）；建「贴图名 → CellKind」映射表供 `TileMapBoardBuilder` 扩展 |
| UI-16 | 掩体 / 家具 / 植物切分 | P2 | **阻塞于图集行列数确认**（§8 未决 1）；家具按 0.5× 得 32 网格尺寸 |
| UI-17 | 小人分层拼装 | P3 | body/hair/head/apparel 128×128 叠加，显示 scale ≈0.25；**R-42 不适用**（§3 提醒 ③） |
| UI-18 | 子弹贴图 | P2 | projectile 18 张 64×64 → 显示 0.5× |
| UI-19 | 状态指示器图标 | P3 | 128×128 → 显示 16~24px；**保留现状自绘符号作为兜底**（现已验收） |

> M5 全部是**表现层替换**，不得改变任何逻辑判定。地形映射表变更后必须回归 `test_battle_board_builder`。

### M6 · 缺失的技能（都要动 core，开工前先登记依赖边）

| # | 任务 | 规则依据 | 现状 |
|---|---|---|---|
| UI-20 | 蹲伏 `CrouchAction` | R-26 | Hediff 数据已有（`crouch_shield.json` / `crouch_other.json`），**缺 Action** |
| UI-21 | 协助撤退 `AssistRetreatAction` | R-17 | 只有规则文字；注意「永久离场但算存活」与 R-18 的区别 |
| UI-22 | 副武器开火 | R-27 | 数据通道已有（`BattleScenario.side_weapon_of()`），缺「1 AP、不结束回合」的开火路径 |
| UI-23 | 角色独有元素技能 | — | 图标 14 张已就位；**阻塞于 T-107**（技能修改三级属性的数据通道），且需要给 `data/units/*.json` 加 `element` 字段（见 §8 未决 3） |

### UI-00 · 资源引用守护 ✅ **已完成（2026-11-21）** · P1

**交付物**：`game/tests/test_resource_refs.gd`（**171** 项断言：169 条既有引用 + 新场景的 2 条）

两条检查：
1. 每个 `[ext_resource ... path="res://..."]` 指向的物理文件必须存在；
2. 若该条目**声明了** uid，必须与磁盘真相一致（`.png.import` 的 `uid=` / `.gd.uid` sidecar / `.tres|.tscn` 头部 uid）。
   未声明 uid 的条目按「纯路径」处理，恒为合法（A-25 推荐写法）。

**实测结果**：扫描 41 个 `.tscn/.tres`、90 条 `ext_resource`，**发现并修掉 3 处既存失配**：

| 文件 | 引用 | 修法 |
|---|---|---|
| `scenes/quantity_selector.tscn` | `example/images/P_Red03.png` | 去掉过期 uid → path-only |
| `example/items/health_potion.tres` | 同上 | 同上 |
| `example/items/gold_coin.tres` | `example/images/I_GoldCoin.png` | 同上 |

> **踩的坑（重要）**：Godot 的 `RegEx` 默认**不是** multiline，而 `.import` 里的 `uid=` 不在首行。
> 第一版正则少了 `(?m)`，导致「扫到 41 个文件、却一条 uid 都没真正校验」—— **测试假通过**。
> 已写进测试注释里防止复发（CONVENTIONS §5.4「禁止假通过」）。

**关于 `battle_tileset.tres` 的 uid**：该文件由编辑器保存，uid 与磁盘 `.import` 自洽，
**无需**手工改成 path-only —— 手工去掉后，编辑器下次保存又会写回来，属于无效改动。
真正的长期保障是上面这个测试 + A-25 的「手写只写路径」纪律。

---

## 5. 技能栏接线表（10 项，本文档生效后的唯一口径）

| # | 图标 | 技能 | 逻辑层 | 初始状态 | 任务 |
|---|---|---|---|---|---|
| 1 | `move.png` (85×67) | 移动 | `MoveAction` ✅ | **可用**（UI-04 后） | UI-04 |
| 2 | `overwatch.png` (64×64) | 监视 | `OverwatchModule.OverwatchAction` ✅ | **可用** | UI-08 |
| 3 | `main_weapon_fire.png` (64×64) | 主武器射击 | `AttackAction` ✅ | **可用** | UI-06 |
| 4 | `sub_weapon_fire.png` (64×64) | 副武器射击 | ❌ 无 | 置灰 | UI-22 |
| 5 | `melee_fire.png` (64×64) | 近战砍击 | `AttackAction`(melee) ✅ | **可用**（未装备近战则隐藏） | UI-08 |
| 6 | `squatdown.png` (81×81) | 蹲伏 | ❌ 无 Action | 置灰 | UI-20 |
| 7 | `wait.png` (64×64) | 等待 | `wait_current()` ✅ | **可用** | UI-08 |
| 8 | `emergent_medical.png` (64×64) | 救援倒地友军 | ❌ 无 Action | 置灰 | UI-21 |
| 9 | `reload.png` (48×48) | 换弹 | `ReloadAction` ✅ | **可用** | UI-08 |
| 10 | `endturn.png` (36×36) | 结束回合 / 放弃剩余 AP | `end_turn()` ✅ | **可用** | UI-08 |

**终态断言**：**7 可用 / 3 置灰** —— 置灰 = 第 4（副武器）、第 6（蹲伏）、第 8（救援）；
第 10 项「结束回合」用 `endturn.png`（已处理为 36×36）。

---

## 6. 素材处理子方案（M5 通用流程）

固定五步，**每步都要能在编辑器里眼看确认**：

1. **量规格**：先用 Pillow 量原图尺寸与 alpha 包围盒，写进本文档 §3（已在做）
2. **确认切分**：图集（wall）先确认行列数；非图集（家具/植物）整体处理
3. **缩放对齐**：目标 32 网格 → 家具 0.5×、植物 0.5×、花草已达标；**小人例外**（§3 提醒 ③）
4. **命名映射**：`<原图名> → <用途>`，地形映射表集中在一个常量文件里（禁止散落在场景）
5. **导入设置**：贴图 Filter = **Nearest**（CONVENTIONS §9.2）；**导入设置由你在编辑器里确认**，
   Agent 不擅自写导入代码（AGENTS §6）

---

## 7. 本文档范围外（别顺手做）

- 叙事台词气泡的**逻辑**（T-003；本专题只建 `BubbleLayer` 空节点）
- 存档 / 读档 / 选关 / 装备与背包 UI 接入
- 元素技能系统本身（等 T-107）
- 连击挂起流程（T-106）、治疗（T-108）、护具加成（T-109）
- 音频
- 动画打磨（不加粒子、不调曲线，先保证「能操作、看得懂」）

---

## 8. 风险与未决（**需要你拍板**）

| # | 未决项 | 为什么必须你定 | 阻塞 |
|---|---|---|---|
| 1 | ~~`ui/wall` 图集的行列数~~ | **已决（2026-11-21）**：4×4，每块是一个墙壁拐角状态；已切出 128 块（见 §3.3） | ✅ 已解决 |
| 2 | ~~「结束回合」没有图标素材~~ | **已解决（2026-11-21）**：素材里已有 `endturn.png`（52×64，已处理为 36×36） | ✅ 已解决 |
| 3 | 角色是否需要 `element` 字段 | UI 文档要求「同元素共享一套独有技能图标」，但 `data/units/*.json` 没有元素字段 | UI-23 |
| 4 | 小人：继续自绘圆点，还是换分层精灵？ | 分层精灵工作量最大且**不改善操作体验**；建议排到最后 | UI-17 |
| 5 | ~~是否新建正式 `battle_scene.tscn`~~ | **已决（2026-11-21）**：新建 `scenes/battle/battle_scene_innertest.tscn` 作为正式测试场景；`battle_3v3.tscn` 保留为「AI 对 AI 回归演示」。见 **A-28** | ✅ 已解决 |

> 建议：第 5 项优先定。若沿用 `battle_3v3.tscn`，M1~M4 直接改它；
> 若新建正式场景，先把场景树按 §1 建好，再把演示场景留作 AI 回归用例。

---

## 9. 与其它文档的关系

| 文档 | 关系 |
|---|---|
| [TASKS.md](../20261121_1452/TASKS.md) | `T-002` 在本文件被拆为 `UI-01~UI-14`；新增 `T-112`（公式来源标注） |
| [DECISIONS.md](../20261121_1452/DECISIONS.md) | 本轮新增 **A-26**（三栏归 BattleHUD，§4.2 唯一准绳）、**A-27**（技能栏先摆齐后接线） |
| [CONVENTIONS.md](../20261121_1452/CONVENTIONS.md) | §4.2 场景树、§9.2 像素约定、§9.4 Godot 4.7 API 坑 |
| [玩家操控UI.md](../玩家操控UI.md) | 上游需求；其中「三栏布局」按 A-26 映射进 BattleHUD |
| [RULE.md](../20261121_1452/RULE.md) | 所有 R-xx 的详细数值 |

---

## 10. 验收总则（每步都要回答）

1. **能跑**：`--headless --quit-after 60` 无脚本错误。
2. **能测**：新增表现层逻辑必须有 headless 断言（CONVENTIONS §9.6）。
3. **不脏**：本次改动涉及哪些依赖边，方向是否仍是 `ui → core → systems → shared`，反向边 = 0。
4. **不假装**：不得以「代码看起来对」代替实际运行；截图 + 断言二者至少各一。
