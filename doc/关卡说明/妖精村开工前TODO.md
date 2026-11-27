# 妖精村开工前 TODO（关卡接入）

> 目的：在正式开画 115×90 妖精村之前，把「编辑器导出的东西 → Godot 能完整玩」这条链补齐。
> 这份文档是施工顺序与验收标准，不是设计稿。完成一项就勾一项；四项全部通过 115×90 端到端，才算具备开工条件。

---

## 0. 当前结论（先看清差距）

### 已经能确认的

- 编辑器可以把 115×90 地图导出成单文件 JSON：地形 / 草 / 树 / 碎石 / 墙 / 污渍 / 家具 / 染色 / 出生单位在同一份文件；
- Godot `MapData.from_json` 能解析地图字段；
- `MapView` 能画出地形、墙、树、家具与染色覆盖层；
- `BattleScenario` 能读 `grid_size / units` 并装配初始单位；
- 60×40 的「编辑器真实导出按钮 → Godot」E2E 已跑通（17 项）。

### 还不能确认、会直接影响妖精村的

| 缺口 | 代码现状 | 后果 |
|---|---|---|
| 家具占格/掩体/通行 | `MapLoader` 只读 terrain/trees/walls，完全不读 `props` | 家具只是贴图，寻路会穿过去 |
| 波次刷怪 | `WaveDirector` / `LevelContract` 在 `scripts/` 没有运行时引用；`BattleScenario` 不读 `waves` | 编辑器里配的 WAVE 1~3 不会刷 |
| 关卡脚本 | 编辑器导出 `scripted` 字段，`LevelContract` 只解析，没有执行器 | WAVE 3 的撤退/自杀演出无法跑 |
| 115×90 全量 | 现有 E2E 是 60×40、1 墙、1 家具、1 单位 | 大地图、多层资产、多波次没有任何端到端证明 |
| 素材语义完整性 | 认不出的贴图按 OPEN 处理并 push_warning | 「一字不差」无法保证 |

**结论：四项（P0-1 ~ P0-4）完成前，不开始画妖精村。**

---

## P0-1 导出契约与校验（先让错误在导出时暴露）

### 目标

编辑器导出的单文件必须是**逻辑完整的关卡数据**，而不是只有视觉信息的贴图集合。

### 要做

1. **道具逻辑字段**
   - 每个家具/道具在素材目录里声明：
     - `footprint`：占几格（多格家具不能只靠 pieces 推）；
     - `cover`：none / half / full；
     - `passable`：是否阻挡通行；
     - `door`：是否门（开门后的通行规则）。
   - 导出 `props[]` 增加 `w/h`、`kind`（或 `cover/passable`）、`rotated`；不要只导出 `pieces`。
   - 旋转后的 footprint 必须按 `rotated` 交换宽高。

2. **地图层语义声明**
   - 导出前逐项检查 palette 里每个文件：
     - tiles 必须能解析成 CellKind；
     - 墙/门必须有掩体/通行声明；
     - 树必须全身掩体；
     - 草/碎石/污渍不改变通行。
   - 任何一个素材无法解析：**导出失败并列出文件路径**，禁止默认 OPEN。
   - 校验家具是否与墙/树重叠（或明确允许重叠的规则）。

3. **关卡脚本/波次 schema**
   - 单文件顶层固定字段：
     - `waves[]`：`id / trigger / scripted / units[]`
     - `scripts[]`：`id / trigger / actions[]`
   - trigger 至少支持：`start`、`wave_cleared`、`turn`、`unit_died`、`enter_cell`。
   - action 至少支持：`dialogue`、`spawn`、`suicide`、`retreat`、`wait`。
   - 编辑器导出时必须先通过 schema 校验。

### 验收

- 一份故意写错素材路径的地图，导出被拒绝，错误里包含具体文件与层；
- 多格家具（含旋转 90°/180°/270°）导出后有正确的 `w/h/footprint`；
- 单文件 JSON 有稳定的 `schema_version`，Godot 读取时校验版本。

### 守卫

- Node：`test_editor_core` / `test_map_editor_dom` 增加“非法素材导出失败”“旋转 footprint”断言；
- Godot：`test_map_data` 增加“缺语义声明必须报错”。

---

## P0-2 MapLoader：家具与门的占格/掩体/通行

### 目标

`GridState` 与画面一致：家具、门、墙、树该挡的挡、该掩体的掩体。

### 要做

1. `MapData` 解析 `props` 的 footprint / cover / passable / rotated；缺字段时按声明表补，不静默。
2. `MapLoader.load_grid` 在 terrain/trees/walls 之后应用 props：
   - 多格家具按 footprint 逐格写入 CellKind；
   - 门：关闭时阻挡，打开后通行（先定最小规则：关卡里给门一个初始 open 状态）；
   - 可通行装饰家具不改 CellKind（只画）。
3. 冲突处理：
   - 家具盖在墙/树上时，以更严格者为准，并 push_warning 列出坐标；
   - 单位出生格不允许落在阻挡格，加载时校验并报错。
4. 性能：115×90 全图 + 500 件家具，`load_grid` 目标 < 1 秒（headless 实测写入文档）。
5. MapView 的渲染顺序与逻辑层一致：家具在墙下/树上，染色覆盖不改变逻辑。

### 验收

- 多格床/柜台旋转后，寻路不能穿过任何 footprint 格；
- 半掩体家具给出掩体加成，不阻挡通行；
- 门关闭不可走，打开可走；
- 出生点在家具里时加载失败并指出坐标。

### 守卫

- Godot：新增 `test_map_props_logic.gd`，覆盖 1×1、2×1、旋转、门、半掩体、重叠冲突；
- 现有 `test_map_view` 不回归。

---

## P0-3 波次与刷怪接入战斗流程（进行中）

- [x] WaveDirector → WaveSpawner → BattleScenario.spawn_unit
- [x] 8 邻逐圈找空格；失败不 mark_spawned
- [x] start / wave_cleared / turn 三种触发（适配器测试）
- [ ] 真实 BattleScene + 妖精村波次端到端
- [ ] 运行时波次单位 UI 刷新/胜负条件

### 目标

编辑器里配的 WAVE 1/2/3 能在 Godot 战斗里按触发条件刷出，且与阵营/位阶/出生格一致。

### 要做

1. 战斗入口从 `LevelContract` 读 `grid_size / map / units / waves`；
2. 地图加载改为由 `LevelContract.map_res` 指向（合并单文件时就是文件自身）；
3. 初始单位用 `BattleScenario` 装配；`WaveDirector` 用 `LevelContract.waves` 初始化；
4. 接入触发：
   - `start`：战斗开始刷；
   - `wave_cleared`：上一波全灭后刷；
   - `turn`：指定回合刷；
   - 每次 `wave_spawn_requested` → 真正生成单位 → 成功后 `mark_spawned`；失败必须报错且不推进波次。
5. 胜利/失败条件：最后一波清空、玩家全灭；HUD 显示当前波次；
6. 刷怪失败（出生格被占/越界/配置不存在）时：控制台 + HUD 双通道报错。

### 验收

- 3 波敌人按顺序刷出，数量/位阶/出生格与编辑器一致；
- 同 seed 重开，刷怪顺序与位置一致；
- 出生格被占时不静默跳过。

### 守卫

- 新增 `test_wave_runtime.gd`：start / wave_cleared / turn 三种触发、重复触发不重复刷、失败留痕；
- `test_battle_scenario` 现有初始单位测试不回归。

---

## P0-4 关卡脚本运行时（先数据驱动，后可编辑）

### 目标

WAVE 3 的“沃雅妮莎让阿廖莎后撤，随后施放技能令 3 名精英自杀”能由数据触发；后续可以在编辑器里改，不需要改 GDScript。

### 要做

1. 定义 `scripts[]` 的运行时协议：
   - 触发 → 动作队列 → 事件总线；
   - 对话走现有 bubble overlay；逻辑层不直接碰 UI；
   - 动作执行失败必须 push_error + HUD。
2. 实现第一批 action：
   - `dialogue`（speaker/text）
   - `retreat`（单位撤离）
   - `suicide`（对指定单位结算死亡）
   - `spawn`（复用 P0-3 生成）
   - `wait`（演出节奏）
3. 编辑器要能编辑：
   - 至少能编辑 trigger、speaker/text、目标单位/波次；
   - 第一版用表单，不要求可视化节点图。
4. WAVE 3 专用脚本先在数据里落地，再写守卫测试。

### 验收

- WAVE 2 清空后自动播放 WAVE 3 脚本：对话 → 后撤 → 3 名精英死亡 → 战斗结束；
- 脚本可在编辑器里改文字/目标并重新导出，Godot 不改代码即可生效；
- 脚本动作失败不会卡死战斗，有错误日志与 HUD 提示。

### 守卫

- 新增 `test_level_scripts.gd`：触发顺序、对话事件、自杀目标、失败路径；
- Node/DOM：编辑器脚本表单导出字段正确。

---

## P0-5 115×90 全量端到端（最终闸门）

### 目标

用**最终妖精村单文件**证明：不是 60×40 的玩具地图能跑，而是这张大地图能完整进 Godot。

### 要做

1. 用最终单文件跑：
   - `MapData` 解析：尺寸、每层格数、props 数、tints 数；
   - `MapLoader`：地形/墙/树/家具/门逐格 CellKind 与编辑器预期对比；
   - `MapView`：层节点、家具 footprint、染色覆盖；
   - `BattleScenario`：初始单位数量/位置/阵营；
   - `WaveDirector`：3 波触发与刷怪；
   - `LevelContract`：地图自引用、脚本字段。
2. 输出一份**对拍报告**：各类资产数量、CellKind 统计、单位/波次/脚本摘要；
3. 性能：headless 全链路加载目标 < 3 秒，记入报告；
4. 截图：Godot 实际画面与编辑器同区域对比。

### 验收

- 所有计数与编辑器导出完全一致；
- 无未声明素材、无静默 fallback；
- 3 波 + WAVE 3 脚本完整跑通；
- 用户能在游戏里从关卡入口实际进入这张图。

**在 P0-5 通过前，不把妖精村标成“可玩”。**

---

## 施工顺序（建议）

```
P0-1 导出契约/校验
   ↓
P0-2 家具/门占格 → 寻路
   ↓
P0-3 波次刷怪
   ↓
P0-4 脚本运行时
   ↓
P0-5 115×90 全量 E2E + 对拍报告
```

P0-1 必须最先做：否则后面所有测试都是在猜“这份导出到底代表什么”。

### 进度（2026-11-27）

- [x] props 逻辑字段 w/h/rotated/kind
- [x] 单文件 schema_version=2
- [x] 导出前未登记素材校验（拒绝导出）
- [x] 门默认全身掩体声明（door=true）
- [ ] 波次/脚本 schema + 时间轴（与 P0-4 一起）
- [x] MapLoader 读家具 footprint/kind 进 GridState
- [x] 门状态唯一归 GridState；开门/关门技能（8 邻、0 AP、不结束回合）
- [x] 半掩体只认 4 邻；对角反例
- [x] MapView 开门半透明 + 寻路缓存同步
- [x] Godot 侧逐素材语义完整性校验（缺声明即拒绝加载）
- [x] 出生点被家具/墙占用时加载报错（adopt_grid）

---

## 开工验收清单（勾完才开画）

- [ ] 非法素材导出会被拒绝，不静默 OPEN
- [ ] 多格家具/门/半掩体在 `GridState` 与画面一致
- [ ] 出生点被家具/墙占用时加载报错
- [ ] WAVE 1/2/3 按触发刷出，失败有日志与 HUD
- [ ] WAVE 3 脚本可在编辑器编辑并由 Godot 执行
- [ ] 最终 115×90 单文件全量 E2E 通过，计数完全一致
- [ ] 全量测试绿（Godot 套件 + Node DOM + 跨端 E2E）

---

## 已确认的设计决策（2026-11-28）

1. **家具掩体规则**：半掩体给**周围 4 格**（正上/下/左/右）的单位提供掩体；多格家具必须与单位所在格**紧贴**，对角贴不算。
2. **门**：允许玩家开关。使用「开门」技能：不耗 AP、不结束回合；对**周围 8 格**（含对角）的门可用。图标 `assets/ui/button/open_door.png` 重新烘培为 36×36。门打开时半透明、CellKind 变 OPEN 可通行；再次使用为关门，恢复全身掩体、不可通行。
3. **波次出生格搜索**：先查目标格周围 8 格；仍被占则向外扩一圈，逐圈搜索，直到找到空格。
4. **脚本编辑**：需要**时间轴**；不能只做触发表单。
5. **文件格式**：网页编辑器导出的**单 JSON 文件**，地图与关卡/脚本都在这一个文件里。

### 补充：本阶段架构纪律

- 依赖方向：`ui → core → systems/* → shared`；
- `core/systems` 不得引用 `scripts/ui/`；
- 跨系统只走信号/事件总线；payload 必须固定字段或 Resource；
- 状态所有权唯一（GridState / UnitState / BattleSession 各归其主）；
- Autoload 白名单不扩；新增走已有 `EventBus`，不建新全局管理器；
- 每完成一块：守卫断言 + 全量测试 + 文档同步，再进下一块。

---

## 已确认决策对应的实现口径

### 1. 半掩体与家具掩体

- 半掩体只对**周围 4 格**（上/下/左/右）的单位生效，不对角。
- 多格家具：单位所在格必须与家具 footprint **直接相邻**（共享一条边）；对角贴不算。
- 掩体值来源：家具/墙的声明（`PASSABLE_COVER` 或单独的 cover 字段）。
- 判定放在战斗逻辑层，不放在 UI；`MapView` 只负责画。

### 2. 门

- 门属于墙层（`walls`），初始为**全身掩体、不可通行**；`asset_declarations` 的门规则必须从 `OPEN` 改为 `IMPASSABLE_COVER`，并增加 `door: true`。
- 技能「开门」：
  - 不耗 AP，不结束回合；
  - 对相邻 8 格（含对角）的门可用；
  - 图标 `assets/ui/button/open_door.png`，重新烘培为 **36×36**；
  - 打开后门格变 `OPEN`、可通行，贴图半透明；
  - 再次使用变为「关门」：恢复全身掩体、不可通行、取消半透明。
- 数据/状态：门的开合状态只能有一个所有者（建议 GridState 的 door 状态表），技能只发请求；禁止 UI 直接改格子。
- 跨系统：技能 button → EventBus/skill request → 战斗逻辑校验 → GridState 改状态 → 信号驱动 MapView 改透明度。

### 3. 波次出生格搜索

- 目标格被占时，按 **8 邻域一圈一圈向外扩**：半径 1 → 2 → …；
- 同一圈内有空格时选最近的（距离相同用固定顺序，保证确定性）；
- 整张图都找不到空格：本波刷怪失败，控制台 + HUD 报错，不静默跳过。

### 4. 脚本时间轴

- 编辑器需要时间轴：轨道 + 时间点 + 动作；
- 动作第一版：`dialogue / retreat / suicide / spawn / wait / camera`；
- 触发：`start / wave_cleared / turn / unit_died / enter_cell`；
- 导出的 `scripts[]` 必须有稳定 id、trigger、timeline 事件；
- Godot 侧 runtime 只读数据、发事件，不引用 UI；对话由 bubble overlay 订阅事件播放。

### 5. 文件与读取

- 唯一交付物：网页编辑器导出的**单 JSON**；
- 顶层同时含地图字段与 `grid_size/units/waves/scripts`；
- 不再拆地图/关卡两个文件。

---

## 本阶段架构边界（硬约束）

| 新增能力 | 放置位置 | 禁止 |
|---|---|---|
| 家具/门占格 | `scripts/core/map_loader.gd` + `GridState` | core 引用 ui |
| 半掩体判定 | `scripts/systems/combat/` | UI 里算掩体 |
| 开门技能 | `scripts/core/` action + `systems/combat/` 校验 | UI 直接改 GridState |
| 波次刷怪 | `scripts/systems/campaign/` | systems 引用 ui |
| 时间轴执行 | `scripts/systems/narrative/` 或 campaign 内事件调度 | 直接 await UI 动画 |
| 门/波次/对话事件 | 复用 `EventBus`（已有白名单） | 新增全局 Manager/Autoload |

- 依赖方向：`ui → core → systems/* → shared`；
- 状态所有：GridState 管格子/门，UnitState 管单位，BattleSession 管回合；其他系统只读；
- 跨系统只走信号/EventBus，payload 固定字段；
- 每个 P0 子项单独 commit + 守卫断言，不把多个契约混在一个提交里。
