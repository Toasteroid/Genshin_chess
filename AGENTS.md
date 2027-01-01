# AGENTS.md — Genshin_Chess（战棋项目）

> 本文件是 Agent 在每个会话中必须遵守的硬性规则。
> 设计细节不在此处展开，放在 `doc/` 下，由 Agent 按需读取。

## 0. 三条最高优先级（读其它任何内容之前先读这里）

> 这一段是**纲领**，下面所有章节都是它的展开。违反这里的任何一条，等同于交付失败。

### 0.1 并行跑测试：全量回归 ≈ 8 秒，禁止串行干等

- **唯一入口**：`game/tools/run_all_tests.ps1`（默认按 CPU 自动并发（本机 24 路）+ 慢套件优先；当前 **368 套件 / 12,511 断言 ≈ 108s（WALL 108.1s；含章节隔离门禁总约 115s；含 ARCH_GUARD / COMMIT_GUARD；`test_betegale_click` 是真实点击验收，已进 heavy budget = 150）**，其中 20 局存档对拍约占一半；Splash/诗篇轮新增 2 套件与真实输入/时间线守卫；战斗 UI 解耦轮新增 `test_battle_ui_decoupling` 135 项与资产解析/样式金标；`test_ui_aspect` 104 项（含选人/存档页与战斗内 HUD 4 档宽高比）；头像头部自动裁切轮新增 `test_avatar_head_crop` 13 项与 `test_enemy_default_skill_icon` 6 项（敌人默认图标，清单 177 key/207 文件，含局内深色三线迁移 17 类及其薇斯纳/奥黛塔变体）；局内战斗 UI 深色三线迁移完成：`test_battle_glass` 24 项（三线素材/遮罩/留边、按线映射与 17 类按线取图路径、固定技能条/悔棋/掩体/任务面板 + 8 类×3 线动态玻璃花边框/真实场景角色面板·WaveBar·VitalsGlassHost·INFO holder·台词框·结算宿主 + 波次条文字安全区）、`test_ui_asset_catalog` 42 项（177 key/207 文件 + 17 类×3 线检查 + 8 类动态玻璃 provenance/mask 检查 + 7 元素图标补齐/草岩后备）苍星霜轨轮新增 `test_tactical_overlay_style` 16 项（色板/几何金标、5 素材 provenance、缺图回退真实战斗不崩、源码边界）与战术高亮皮肤金标）。
- **禁止**再写 `foreach ($f in $tests) { & $godot ... }` 这类串行循环跑全量（那是 ~95s 的纯干等）。
- 前台 timeout **≤ 实测 × 2 且 ≤ 90s**；超过 90s 的任务必须后台跑 + 轮询（≤ 实测 × 2）。
- 排查顺序固定：**单套件复现（1–8s）→ 相关套件（≤30s）→ 全量并行（≈90s）**，不要一上来跑全量。
- 批前报预算、批后报实际（例：预计 8s，实际 8.1s）；时长未知就先量一次再定 timeout。

### 0.2 防回归：五条硬动作（每一条都对应一次真实事故）

| # | 动作 | 来自哪次事故 |
|---|---|---|
| 1 | **先红后绿**：先写会失败的断言，跑一次确认红，再改代码，交付时说明「它在旧代码上为什么红」 | 结束回合、绷带、连击各一次 |
| 2 | **一个 commit 一个契约**：改共享组件（HUD/技能栏/推进循环/事件）必须单独成 commit + 守卫断言 | 悔棋按钮消失（A-42） |
| 3 | **容器归属**：任何重建/清空只删自己创建的子节点，外部挂件保留并 `move_child(..., -1)` | 同上 |
| 4 | **禁止静默失败**：拒绝必须「控制台日志 + 玩家可见 HUD」双通道，测试要能断言（`Reject.recent()`） | 监视静默开火、结束回合被吞、绷带被拦 |
| 5 | **表现层断言**：玩家能感知的效果，断言**视图/飘字/HUD**，不能只断言模型值（`hp`/`bool`） | 绷带「加了血但屏幕没变」 |

> 展开条款见 **§9 回归纪律**、**§10 命令与等待预算**、**§11 严禁静默失败**。这三章是硬性约束。
>
> **第 6–8 条硬动作在 §14**（状态所有权 / 影响面 / 修复红旗）：改任何共享状态前必读，与上面五条同级。
>
> **第 9 条硬动作在 §15**（禁止平行系统）：新增/改动任何「数据面」或「触发者」之前必读 ——
> 同一个能力只允许一份数据面 + 一个触发者；换模型必须同一个提交里退役旧的；新面必须自带 ARCH_GUARD 守卫。
> 事故原型：vol1/vol2 两套 BGM 数据面（九十九 / 一〇〇）。


### 0.3 素材生图管线不可擅改：用提示词整图生成，禁止手拼（2026-12-25 事故，硬性）

> **事故**：用户要求把路线按钮做成“圆角平行四边形半透明 + 右上大六角雪花 + 四周优美曲线”。项目已有跑通的 `game_material` 图片生成管线（此前 B 晨雪玻璃套件的 U 系列按钮/焦点环/警告条等都是用它整图生成的），Agent 却擅自改用 Pillow 手动拼装几何底板、雪花、曲线，删掉旧按钮素材并开始接入页面。用户纠正是：“不是手动拼装”“您得写提示词直接生成整个按钮”“谁让你手动拼装了？……为什么要弃用已经跑通了的管线，私自做决定？”——**没有任何一条用户要求或历史请求让手动拼装**；这是 Agent 私自更换管线。

**硬规则（与 §0.1、§0.2 同级，违反即交付失败）**：

1. **已跑通的管线是用户资产，不是 Agent 的可选项**。已有生图管线（`game_material` image 模块：`createImageJob → saveImageJob → runImageJob → wait → 人工/自动审核 → keyImageJob/导出`）不得因为“几何更可控 / 更快 / 更便宜 / 想自己调”而擅自替换或弃用。
2. **插画性 UI 美术必须整图生成**：玻璃按钮、雪花、卷草曲线、纹章、画框、成套状态图等，用中文提示词直接生成整张美术图；**禁止**拆成底板/雪花/曲线等零件再用脚本拼装。只有用户明确指定（或任务本来就要求）的精确几何件（九宫格边距、切角线条、布局线、纯矢量小图标）才可用本地程序化绘制。
2.1 **禁止用现有资源生成新资源**（2026-12-25 追加，用户确认）：不得把既有按钮、边框、雪花、纹章、画框、立绘等素材裁切、拼贴、改色、重排后当新素材或“预览素材”；需要新 UI 美术就调用 `game_material` 图片管线整图生成新图，API 预算以用户授权为准。复用既有共享组件做页面布局不等于用旧素材拼新资源；装饰性新框必须来自管线新产物。上述规则也适用于“先用旧素材拼一个效果图给用户看”的预览阶段；预览若需新美术，同样走管线。
3. **不许先斩后奏**：更换素材生成方式、工具、来源，删除/覆盖既有素材，或把新美术替换进页面，都是方案决定，必须先向用户说明并得到确认。此前批准过“本地几何素材”不等于批准“手拼装饰性整图”。
4. **保留既有产物与备用候选**：旧按钮、旧素材、反向/备用候选都先保留；新方案未通过审核前不得删除，也不得擅自切换到页面。例：normal 候选 1 被选为主按钮，候选 2 反向保留作以后反方向按钮。
5. **人工审核模式每步停等**：生成候选后必须贴 `openUrl` 与候选图，等用户明确说通过/选择后，才能 approve 或进入下一步；不得自行选优、不得重复提交生成。
6. **违反即纠正并固化**：立即停手、回到原管线；手拼产物标记废弃或删除，不能冒充管线产物，也不能继续基于它扩大改动；同时把事故记入 `REGRESSIONS`、`DECISIONS`、`CHANGELOG`，并保留本规则。

> 实例记录：`doc/20261130_2251/REGRESSIONS.md` 十六、`DECISIONS.md` 一三七。后续 AI 生图按钮入库时，UI 素材清单必须登记 `game_material` 的 job id 与通过候选，由 `test_ui_asset_catalog.gd` 守卫。

### 0.4 大型任务拆分与子代理并行（2026-12-31 用户口径，硬性）

> 用户原话：“您以后在做大型任务的时候，可以先将任务拆分成相对独立的模块，然后每个模块派出一个子代理同时处理。这条规则可以写在AGENTS.md里面。”

- 大型任务（涉及多个相对独立模块、需要跨文件排查或大范围实现）开始前，先拆分为边界清晰、写入范围互不重叠的子模块；能并行时，为每个子模块派出一个子代理同时处理，主代理负责设计对齐、整合与最终验证。
- 拆分必须说明每个子代理的负责范围、可写文件边界和交付物；禁止多个子代理同时写同一文件或同一份共享状态。
- 子代理的产出仍需主代理按读、改、验闭环复核，不得把子代理口述结果当成已验证事实；最终准确性与门禁由主代理负责。
- 小型改动或存在强依赖顺序的步骤不必强行拆分；不要为了拆分而拆分。

## 1. 项目定位

- 2D 平面网格战棋，单机 PC。
- 视觉与交互参考：Rimworld 的棋盘信息呈现 + X-COM 的操作/UI 节奏。
- 叙事与战斗并重：存在选关，战斗前/中通过棋盘上的 **bubble pop-up overlay** 播放角色台词。
- 拥有自定义**伤害/命中公式**和**简化 Hediff（状态效果）系统**。

## 2. 项目结构约束

Godot 项目根目录为 `Genshin_Chess/game/`。
`cosplay_appreal/`（美术皮肤）和 `textures/`（地形/武器/特效）是**外部资源源目录**，
不得由 Agent 主动写入或重构；需要引用资源时，通过 Godot 的 `res://` 路径或导入管线接入。

禁止 Agent 在 `Genshin_Chess/` 根目录下创建或修改任何 Godot 项目文件（`project.godot`、
`.tscn`、`.gd` 等必须位于 `game/` 内）。

## 3. 架构红线（违反即回退）

### 3.1 数据与表现分离

- **单位属性、武器、Hediff 定义、伤害/命中参数，一律使用 `Resource` 或 JSON 配置**，
  禁止硬编码在单位脚本、UI 脚本或战斗逻辑中。
- `Node` 负责生命周期、信号和场景存在；纯数据使用 `Resource`，不要把 Node 当数据容器用。
- 单位脚本（如 `Unit.gd`）**只做编排（orchestration）**：接收状态、转发信号、
  协调子组件；不得内置伤害计算、命中判定或 Hediff 结算逻辑。

### 3.2 战斗公式集中化

- 所有伤害、命中、Hediff 施加的**公式代码**必须位于 `scripts/systems/combat/` 下，
  禁止散落在 UI、单位脚本或 AI 脚本中。
- 公式所需的参数（基础值、系数、上限等）从配置加载，公式函数本身只接受参数并返回结果。
  这样后续调平衡时，Agent 只改配置，不改公式代码。

### 3.3 网格与寻路

- 严格使用 **`AStarGrid2D`**，禁止对棋盘使用通用 `AStar2D`。
- 修改障碍/地形后，**必须调用 `update()`**，否则后续寻路会返回过期结果。
- 棋盘逻辑坐标以 **Dictionary（或独立 GridState 资源）** 为准，不得把 Node 层级
  当作棋盘状态的事实来源。

### 3.4 回合与行动经济

- 行动点（AP）扣除前**必须先做 `can_perform_action(cost)` 校验**，
  校验通过后再扣减，禁止先扣后验。
- 回合阶段使用 **enum + match 或专用状态机**，禁止硬编码 `if phase == 0` 这类魔法数字。
- 回合顺序每轮**只排序一次**，仅在主动性相关属性变化时重排；
  平局使用确定性的次级属性（如 ID/敏捷），禁止随机平局。

## 4. 叙事与战斗的边界

- 台词气泡（bubble overlay）属于**表现层**。战斗逻辑只发出“需要播放台词”的事件，
  不得直接操作 UI 节点或等待 UI 动画完成。
- 叙事系统（选关对话、战斗中气泡）与战斗结算系统通过**信号或事件总线**通信，
  一方崩溃不应阻塞另一方的核心流程。
- 台词触发条件（如“击杀敌人后”“血量低于 30%”）的数据放在配置中，
  禁止把触发逻辑写死在单位脚本或战斗公式里。

## 5. Godot 4 编码规则

- 禁止生成 Godot 3 写法（`export var` / `onready var`）。
- 类型标注尽可能完整：`var hp: int = 100`，`func take_damage(amount: int) -> void:`。
- 禁止编辑或提交 `.godot/` 目录。
- 每次改动后项目必须能通过 `F5` 运行；如果当前改动暂时破坏运行，必须在同一会话内修复
  或明确标注“临时不可运行”并说明原因。
- 场景树结构不得在未询问的情况下大规模重构；Agent 应先列出要触碰的场景和脚本，
  再动手修改。

### 5.1 点击输入必须使用事件坐标

- 禁止在点击/输入处理链中使用 get_global_mouse_position() 作为判定来源。
- 必须使用 InputEventMouseButton.position / global_position，并把点击交给
  BattleScene._unhandled_input → BattleIntents.on_input(event) 或 Control 的 GUI 事件。
- 原因：真实像素事件测试（全流程点击驱动）不会移动系统鼠标；读取全局鼠标位置会让
  “玩家点击”和“测试点击”产生两条不同输入真相。
- 新增输入入口必须遵守此条，否则视为 P0 违例。

## 6. 资源与目录约定

- `game/` 内部建议结构（Agent 新建文件时应优先放入对应目录）：
  - `scripts/core/` — GameState、TurnManager、GridState
  - `scripts/systems/combat/` — 伤害/命中/Hediff 公式
  - `scripts/systems/narrative/` — 台词触发、气泡调度
  - `scripts/unit/` — 单位编排脚本（不含公式）
  - `scripts/ui/` — 操作面板、选关 UI
  - `data/` — 单位、武器、Hediff、台词的 JSON/Resource
  - `scenes/` — 主场景、棋盘、UI 场景
- 引用美术资源时，优先使用 `res://` 路径；如果资源尚未导入 Godot，
  Agent 不得擅自编写导入代码或修改导入设置，应提示你先在编辑器中完成导入。

## 7. 验证要求

- 涉及战斗公式的改动：必须能说明“用哪些输入、期望输出什么”，并实际运行验证。
- 涉及网格/寻路的改动：必须验证至少一次“有障碍/无路径”的场景。
- 涉及叙事触发的改动：必须验证“触发前不出现、触发条件满足后出现”。
- Agent 不得仅凭“代码看起来对”就声称完成；必须描述实际验证方式和结果。

## 8. 高内聚，低耦合的编码风格

> 本章是硬性约束。任何新增或修改代码，都必须满足以下条款。
> 目标是：新增一个功能时，改动面可预测、可枚举；不得出现“改 A 导致 B 崩”的连锁反应。

### 8.1 依赖方向必须单向

- 依赖方向固定为：**表现层（UI/气泡/动画） → 逻辑层（回合/战斗/叙事调度） → 数据层（Resource/JSON/配置）**。
- **禁止反向依赖**：逻辑层不得 `preload`/`get_node` 任何 UI 脚本或场景；数据层不得引用逻辑层或表现层。
- `scripts/core/`、`scripts/systems/` 下的脚本，**禁止出现对 `scripts/ui/` 的任何引用**（包括类型标注、`preload`、信号连接）。
- 检查方式：Agent 每次改动后，必须说明“本次改动涉及的依赖方向”，并确认没有新增反向边。

### 8.2 跨系统只通过信号或事件总线通信

- 不同系统之间（战斗 ↔ 叙事 ↔ UI ↔ 存档）**禁止直接调用对方的方法**，只能通过：
  - Godot 信号，或
  - 项目内统一的事件总线（Autoload，如 `EventBus`）。
- 系统内部（同一模块的脚本之间）才允许直接方法调用。
- 事件必须携带**明确的 payload 结构**：禁止用无字段约定的 `Dictionary` 在系统间传数据；payload 应是具名参数、自定义 `Resource` 或至少是文档中列出的固定字段。
- 禁止 `await` 另一个系统的 UI 动画或表现流程来完成逻辑推进。

### 8.3 状态所有权唯一

- 每一份可变状态（棋盘格状态、单位 HP/AP、回合阶段、Hediff 列表）**只能有一个所有者**。
- 所有者负责提供修改入口（方法），其他任何脚本**只读**，不得直接写字段。
- 禁止多个脚本各自 `get_node` 到同一个节点后分别改它的属性；需要修改时调用所有者的方法。
- 快照/回滚（如果后续做）只能由所有者生成，禁止各系统自行拼装状态。

### 8.4 禁止脆弱寻址与隐式查找

- **禁止** `get_node("../../UI/CombatPanel/...")` 这类跨层级硬编码路径。
- **禁止**在 `_ready` 里用 `get_parent().get_parent()` 去猜结构。
- 依赖通过以下方式获取，优先级从高到低：
  1. `@export` 在编辑器中显式指定；
  2. 通过初始化方法/构造函数传入；
  3. 通过事件总线或分组（`get_tree().get_first_node_in_group()`，且组名集中定义为常量）。
- 需要跨场景引用时，用 Autoload 或信号，不得靠场景树位置。

### 8.5 Autoload 白名单制

- Autoload 只允许放**真正全局且无业务归属**的东西：`EventBus`、`GameState`（若确为全局唯一）、配置加载器。
- **禁止**把某个系统的内部逻辑塞进 Autoload 图省事；新增 Autoload 必须在 `AGENTS.md` 或 `doc/` 中登记用途。
- Autoload 之间不得互相直接调用形成隐式环；跨 Autoload 通信同样走信号。

### 8.6 文件与函数的粒度红线

- 一个脚本只承担**一个职责**。出现以下信号时必须拆分，不得继续往里加：
  - 脚本超过约 **800 行**，或
  - 同时处理“数据 + 逻辑 + 表现”中的两类以上，或
  - 函数名里出现 `And`（如 `calculate_damage_and_apply`）。
- 一个函数只做一件事；**禁止在已有函数里追加 `if 特殊情况` 来打补丁**。
  新需求应通过扩展配置、新增策略类或新增信号处理者来实现，而不是在原分支上继续分叉。
- 禁止“万能管理器”：不得出现 `Manager` 同时管战斗、UI、存档、音频。

### 8.7 禁止循环依赖

- 模块间依赖图必须是**有向无环图（DAG）**。
- `scripts/systems/combat/` 不得依赖 `scripts/systems/narrative/` 的具体实现，反之亦然；两者只能通过事件总线交互。
- Godot 中 `preload` 成环会导致加载失败或隐式耦合；需要互相引用时，改用信号、事件总线，或在运行时 `load` 并明确说明理由。

### 8.8 Agent 的改动纪律

- **禁止顺手重构**：修复 bug 或新增功能时，不得改动与本次任务无关的模块；确需跨模块改动，必须先列出受影响模块和依赖边，说明理由后再动手。
- **禁止“为了跑通”而加耦合**：不得为了快速让功能运行，新增跨层直接调用、全局变量或硬编码节点路径。跑通的代价不能是依赖图变脏。
- 新增系统间交互时，Agent 必须先说明“用信号还是事件总线、payload 是什么”，再写代码。
- 删除或改名公共方法/信号前，必须列出所有引用点并逐一处理，不得留下悬空引用。

### 8.9 验证要求（耦合维度）

每次涉及跨模块的改动，Agent 必须在回复中给出：
1. 本次新增/修改的依赖边（谁依赖谁、方向）；
2. 是否存在反向依赖或环（结论必须是“无”）；
3. 状态所有者是否发生变化（若变化，说明迁移方式）；
4. 实际运行验证结果（至少覆盖一条“改动点之外的相关流程”未被破坏）。

---

## 9. 回归纪律（2026-11-24 增补，硬性）

> 背景：2026-11-24 一天内用户报障 8 起，其中 **6 起由 Agent 自己的改动引入**，
> 且出现过"修完回归又引入新回归"（结束回合两次）。这一章是为了把这件事**结构性**地关掉，
> 不是提醒，是流程约束。

### 9.1 先红后绿（最高优先级）

- 任何 bug 修复：**先写一条会失败的断言**，跑一次确认它是红的，再改代码。
- 交付时必须能说出：**这条断言在旧代码上为什么是红的**。
- 无法写出断言时（纯视觉），必须给出**截图/diff 层面的证据链**，不能"我觉得好了"。

### 9.2 一个 commit 只改一个契约

- 禁止在同一个 commit 里既**加功能**又**改共享组件/共享语义**。
- 改共享组件（HUD / 技能栏 / 推进循环 / 事件总线）必须单独成 commit，并附带其**守卫断言**。
- 违反例：T-108 加绷带时顺手改了 `SkillBar.build()` 的清空语义 -> 悔棋按钮消失（A-42）。

### 9.3 容器归属：重建只删自己的子节点

- 任何"重建 / 清空 / 覆盖"操作，先问：**这个容器里还有谁的东西？**
- 只删自己创建、且类型明确的子节点；外部挂件保留并 `move_child(..., -1)` 放回末尾。
- 禁止对 `get_children()` 无差别清理（A-42）。

### 9.4 共享可变状态必须有唯一所有者；禁止裸 latch

- 表现层的流程状态（推进中 / 待处理意图 / 选中目标）必须有**唯一所有者**，其它人只读。
- 手写 latch（`busy` 这类布尔）必须满足其一：由唯一 driver 持有并保证配对；或带看门狗超时复位。
- 禁止"谁都能设、谁都能清"的标志（例：`_end_requested` 必须绑定到它属于哪个单位）。

### 9.5 时序必须可测

- 表现步骤**不看 `pacing_enabled`**（只有停留时长受影响），步骤名写进 `presentation_log`。
- 只有"tween / 计时器"可以关掉；**"做了没做"必须留下可断言的痕迹**。
- 涉及 await 交错的改动（推进、动画窗口里的输入），必须有一条 `pacing_enabled = true` 的测试。

### 9.6 用户报障的固定流程

1. **复现**：用探针/测试在真场景（不是脑补）里复现；
2. **入账**：写进 `doc/*/REGRESSIONS.md`（现象 / 根因 / 由哪个 commit 引入 / 守卫断言）；
3. **修**：先红后绿；
4. **自证**：给出断言输出（必要时真机截图）；
5. **复盘**：如果这次是我引入的，写明"我违反了 9.x 的哪一条"。

### 9.7 冻结期

- 进入"地基加固"阶段时，**禁止新功能**（含 UI 打磨、数值调整）。
- 加固的目标是"行为不变"：同一 seed、同一操作序列，**结果必须一致**（对拍断言）。

### 9.8 完成的定义（Definition of Done）

一个功能/修复只有同时满足以下五条才算完成：
1. 有**守卫断言**（换回旧代码会红）；
2. 全量套件绿 + 主场景 smoke 通过；
3. 文档计数/决策同步；
4. 给出**用户可执行的验收步骤**（点哪里、看到什么）；
5. **真实入口断言**：断言必须走过玩家真会走的那条路径（点/走/演出/读档/章节），不能只断言纯函数返回值或模型字段（§14.4）。

---

## 10. 命令与等待预算（2026-11-24 增补，硬性）

> 背景：Agent 曾用 120–240s 的 timeout 等一条实际只需 1.2s 的测试，
> 一次回答里 11 分钟是**无效等待**。这一章把钱（时间）花在明处。

### 10.1 实测基线（本机，Godot 4.7.2 headless）

| 命令 | 实测 | 建议 timeout |
|---|---|---|
| 单套件 `-s res://tests/x.gd`（纯逻辑，≤40 项） | **1.2s** | 30s |
| 单套件（实例化真场景，如 scene_flow / pacing） | 3–8s | 45s |
| 全量套件**串行**循环（50+ 套） | ~90s | 150s（后台） |
| 全量套件**并行**（`game/tools/run_all_tests.ps1`，默认按 CPU 自动（本机 24 路）+ 慢套件优先） | **~80s**（8 路 ~125s / 16 路 104s） | 180s |
| `--import` | **6.1s** | 60s |
| 冒烟 `--quit-after 60` | **0.8s** | 30s |
| 起游戏 + 截图（MCP） | 6–12s | 40s |
| 每章 digest 对拍（`game/tools/run_digest.ps1`，卷/关卡×seed 并行 24 进程） | **~130s**，临界路径 = `vol5/winter_palace_01` 单 seed **97s**（2791 步）；最轻分片 `vol5/vol5_open@0` 8.5s（**串行单卷 254s / 全卷串行 ~300s，禁用**） | 后台 + 60s 一窗轮询，**不许递增等待** |
| 每章卷指纹 `volume_fingerprint.gd` compare / save | **2s** | 30s |

### 10.2 规则

1. **先测后定**：新命令第一次跑之前，先用 `Measure-Command`（或小样本）量一次，再给 timeout。
2. **前台 timeout ≤ 实测 × 2**，且**绝对不超过 90s**；超过 90s 的任务必须 `run_in_background`。
3. **后台任务用轮询**：`job_output` 的 `wait` 超时 ≤ 实测 × 2（全量套件用 120s，禁止 240s+）。
4. **批前报预算、批后报实际**：回复里写「本批预计 90s，实际 78s」。
   全量回归**一律用并行脚本** `game/tools/run_all_tests.ps1`（默认按 CPU 自动，本机 24 路约 80s；8 路约 125s），不要再串行干等更久。
5. **禁止把"未知"当借口**：时长未知就先跑一个最小样本（1 套件 / 1 次 smoke）。
6. 失败排查同理：先用**单套件**复现（1–8s），不要一上来跑全量。
7. **长任务先拆并行，不是加等待**（2026-12-29 用户纠正）：某条门禁超过 90s 时，先量出**单分片**耗时（例：digest 全卷 300s = vol5 单卷 254s = 3 个 seed × 85s），把分片拆到进程级并行（`run_digest.ps1` 按 `卷@seed` 起 15 个进程 → ~110s），再给 timeout；**禁止**用「再等 300s / 再等 240s」把超时往上堆。分片要能单独验（`-Volumes vol5`），改哪卷验哪卷。

---

## 11. 严禁静默失败（2026-11-24 增补，硬性）

> 用户原话：「严禁任何静默失败。所有的失败或者拦下必须在 Godot 控制台里面报错。静默失败就是挖坑！」
> 背景：同一天里出现三次同类事故 —— 监视静默开火、结束回合被静默忽略、绷带点击被静默拦下，
> 共同特征都是**玩家与开发者都看不到任何信息**。

### 11.1 规则

1. **任何「拒绝 / 拦下 / 放弃」都必须留下证据**：
   - 必须 push_warning 或 push_error 到 **Godot 控制台**（写清：谁、想做什么、为什么被拒、关键状态）；
   - **面向玩家的入口**（点击 / 技能 / 结束回合 / 悔棋 / 治疗）还必须同时写 HUD 文案。
2. **禁止空守卫**：`if <条件>: return` 只要代表「玩家的意图被丢弃」，就必须先记录原因。
   真正的查询型早退（can_undo() 这类）不在此列。
3. **禁止只写控制台不写界面**（A-27 / A-45）：玩家看不到控制台。
4. **禁止用返回值静默表达失败**：返回 false / null / 空字符串的路径，调用方必须知道原因；
   需要原因时返回结构化结果，或在出口处记录。
5. **测试要能证明「没静默」**：任何新增的拒绝路径，必须有一条断言证明它留下了日志（Reject.recent()）或 HUD 文案。

### 11.2 统一出口

- 表现层拒绝统一走 Reject.warn(scope, reason, detail)（scripts/ui/battle/reject.gd）：
  它会 push_warning + print + 进环形缓冲，测试用 Reject.recent() 断言。
- 逻辑层（core/、systems/）不得依赖表现层，因此逻辑层用 push_error / push_warning 直接记录。

### 11.3 检查清单（每次改动自检）

- [ ] 我新增/修改的每个 return 分支：它代表失败吗？如果代表失败，有日志吗？
- [ ] 玩家点得到的地方：拒绝时有 HUD 文案吗？
- [ ] 测试里有一条断言能抓住「这个失败被静默吞掉」吗？

---

## 12. 内容工业化与单一战斗真相（最高规则）

> **本章与第 0 章同等最高优先级，优先于其它实现偏好。**
> 目标：新增地图、角色、敌人、NPC 时，默认只增加数据与资产；新增机制才增加公用模块。
> 任何违反本章的改动，都不得进入主干。

### 12.1 总原则：规则公用，内容私用

```text
规则 / 流程 / 协议 / 渲染运行时  → 公用模块
数值 / 布局 / 美术 / 台词 / 配置  → 私用内容
```

必须遵守：

1. **公用模块不依赖地图、角色、测试场景。**
2. **地图、角色、NPC、敌人不拥有自己的战斗代码。**
3. **场景是装配器，不是规则实现。**
4. **地图差异只能是数据差异；角色差异只能是数据/资产差异。**
5. **出现新机制时，新增公用模块并在内容里配置启用，不得在场景里写 if map_id / if unit_id。**

### 12.2 地图的分层与边界

一张地图由以下部分组成：

| 部分 | 公用运行时 | 地图私用内容 |
|---|---|---|
| 地图几何 | MapData / MapLoader / TileMapBoardBuilder / MapView | 地形、墙体、家具、门、调色板、装饰 |
| 导航与占用 | GridState / BattlePathfinder / LoS / 掩体 | 地图只提供格子类型与摆放数据 |
| 遭遇 | BattleScenario / WaveDirector / TargetState / BattleSession | 出生点、波次、敌人组合、靶子、目标点、胜负条件 |
| 剧本 | StoryRunner / StoryActionPort / StoryView / 动作注册表 | 本图对话、旁白、镜头、触发器、章节 |
| 演出 | CameraController / BattleHud / MapView | 背景、BGM、环境色、光照、边界、天气 |
| 元数据 | CampaignProgress / LevelSelect / BattleRequest | id、名称、章节、rank、解锁条件 |

**地图私用代码必须趋近于 0。** 新地图默认只写数据：

- 地图 JSON / 关卡 JSON；
- 遭遇配置；
- 剧本配置；
- 主题与资产引用；
- 校验器配置。

新地图不得新增：

- 第二个战斗 Scene；
- 第二个战斗入口；
- 地图专属命中/伤害/LoS 代码；
- 地图专属 HUD 或输入规则；
- 生产代码对测试场景的默认回退。

### 12.3 单位的分层与边界（角色 / NPC / 敌人）

角色、NPC、敌人使用同一套单位和战斗运行时，只是数据/策略不同。

| 部分 | 公用模块 | 单位私用内容 |
|---|---|---|
| 身份 | UnitDefinition / UnitState / 阵营注册 | 名字、头像、定位、阵营 |
| 属性 | AttributeSet / Hediff | HP / SHOOT / STRIKE / DEF / ARMOR / WILL / MOTIVE |
| 装备 | WeaponState / WeaponDefinition / EquipmentRegistry | 主副武器、护甲、小道具默认配置 |
| 技能 | CharacterSkill / SkillCatalog / Action 注册表 | 技能 ID、CD、AP、段数、参数、描述 |
| 被动 | PassiveSkills / Hediff / 触发器 | 拥有哪些被动 |
| AI/行为 | AiDriver / AiBrain / AiWeights / 行为策略 | AI profile、权重、波次行为 |
| 表现 | UnitView / PawnSprite / SkillEffectLayer | 小人、立绘、头像、动画、特效资源 |
| 叙事 | StoryRunner / 气泡 / 触发器 | 台词、语音、剧情绑定 |
| 状态 | UnitState（唯一所有者） | 当前 HP/AP/位置/Hediff |

**NPC 不是第二套系统。** NPC = 单位运行时 + turn_policy=scripted_idle + 交互/对话配置。

**敌人不是第二套系统。** 敌人 = 单位运行时 + AiProfile + 遭遇 spawn/wave 配置。

禁止：

- EnemyAttackAction / NpcCombatAction / BossDamageFormula；
- 在角色脚本里写伤害/命中；
- 每个角色一个战斗入口；
- 用地图脚本直接改单位私有字段。

### 12.4 战斗必须只有一个真相入口

所有战斗行为统一走：

```text
BattleAction（薄适配器）
    ↓
CombatFireService
    ↓
CombatTarget（UnitState / TargetState）
    ↓
AttackResolver（射程 / LoS / 探身 / 掩体 / 命中 / 闪避 / 伤害）
```

规则：

- 单位、靶子、可破坏物都经 CombatTarget；
- 靶子必中是 TargetProfile 的数据策略，不是另一条命中链；
- UI 不计算命中/闪避/伤害/LoS；
- UI 只发意图，调用动作层统一 validate/step；
- AI 预判和真实开火共用 AttackResolver；
- 地图只提供 GridState，不提供战斗规则。

任何新增开火入口、第二条命中链、UI 内战斗公式，都是 **P0 违例**。

### 12.5 工业化内容管线

新增内容的标准流程：

```text
内容数据（地图 / 遭遇 / 单位 / 技能 / AI / 剧本）
        ↓
Content Validator（Schema、ID、引用、资源）
        ↓
ContentRegistry / ScenarioBuilder
        ↓
BattleRuntime（战斗 / 回合 / 事件 / AI / 表现）
```

必须满足：

1. 数据有 schema/版本；
2. ID 全局稳定，引用可校验；
3. 地图只声明内容，不写规则；
4. 角色/敌人/NPC 只声明数据，不写战斗；
5. 新机制通过公用模块 + 注册表接入；
6. 所有内容有回退/拒绝路径，禁止静默失败；
7. 生产场景不默认测试资产；
8. 新增内容有对应测试：schema、装配、行为、UI（能点击就实际点击）、对拍。

### 12.6 新增内容检查清单

新增地图：

- [ ] 只新增地图/遭遇/剧本/主题数据，没有新增战斗代码；
- [ ] 没有 if map_id 分支；
- [ ] 生产场景不依赖测试场景；
- [ ] 地图通过 schema 校验；
- [ ] 战斗行为与公用核心对拍通过；
- [ ] 大地图/3v3 parity 通过。

新增角色：

- [ ] 只新增 UnitDefinition / 技能数据 / 资产；
- [ ] 没有角色专属战斗入口；
- [ ] 新技能机制注册为公用 Action/Formula；
- [ ] 角色技能 UI 实际点击通过；
- [ ] 战斗/AI/对拍通过。

新增敌人 / NPC：

- [ ] 复用 UnitState / UnitView / CombatTarget；
- [ ] 敌人只新增 AiProfile / 遭遇配置；
- [ ] NPC 只新增 turn_policy / 交互 / 对话配置；
- [ ] 没有敌人/NPC 专属伤害/命中代码；
- [ ] AI/交互/战斗回归通过。

### 12.7 违例处理

发现违例时：

1. 记录文件、行号、规则编号；
2. 判断 P0/P1/P2；
3. P0 必须在恢复功能开发前修复；
4. P0 必须有先红后绿的回归测试；
5. 修复后重跑全量、3v3 对拍、地图 parity；
6. 更新审计文档。

**P0 典型违例：**

- UI 里写命中/伤害/LoS；
- 生产场景默认测试场景；
- 新增第二个开火入口；
- 跳过战斗规则的动作；
- 规则上下文缺失时静默放行。

### 12.8 完成定义（内容维度）

一个内容功能完成，必须同时满足：

1. 规则在公用模块，内容只声明数据；
2. 没有新增第二真相入口；
3. 有 schema/装配测试；
4. 有真实入口测试（能点击则实际点击）；
5. 有回归/对拍；
6. 全量绿；
7. 文档、ID、资源引用同步。

> **一句话：地图是内容，角色是内容，NPC/敌人是内容；战斗是公用的。**

---

## 13. 基于管线的快速开发（地图 / 角色 / NPC / 敌人）

> 本章是第 12 章的操作手册。目标：新增内容时**先加数据，后跑校验**；
> 不允许从场景脚本开始写，也不允许为单个内容复制战斗逻辑。

### 13.1 固定流程

```text
1. 建内容文件（或从模板复制）
2. 填 schema_version / id / ai_profile
3. 登记到 data/content_manifest.json 对应分类
4. 运行 ContentValidator
5. 跑内容装配测试
6. 跑真实入口/点击测试
7. 跑全量 + 10 局对拍
```

任何一步失败，先修数据/引用；不要用代码分支绕过校验。

### 13.2 新增地图

文件：`data/maps/<id>.json`

最小契约：

- `schema_version`：当前地图版本（现有地图为 1 或 2）；
- `id`：与文件名一致；
- `grid_size` / `size`；
- `layers` / `props` / `palette`（按 MapData 当前 schema）；
- `spawns` / `units` / `targets`（遭遇内容）；
- `script`（本图剧本，可选）；
- 美术/主题只放资源引用，不写规则。

步骤：

1. 复制现有同类地图，改 id、尺寸、布局、出生点、波次；
2. 不新增 `scripts/ui/battle/` 或 `scripts/core/` 的地图专属代码；
3. 跑 `test_content_pipeline.gd`；
4. 用真实地图跑一次装配/parity；大地图必须跑 `test_bigmap_combat_parity.gd`；
5. 跑全量与 10 局对拍。

禁止：

- `if map_id == ...`；
- 地图专属命中/伤害/LoS/HUD；
- 生产场景默认测试场景；
- 地图 JSON 内嵌战斗公式。

### 13.3 新增角色

文件：

- `data/units/<id>.json`
- `data/skills/<skill_id>.json`（每个技能一个文件）
- 头像/小人/特效资源

单位必填：

- `schema_version`、`id`、`name`、`role`、`avatar`、`pawn`；
- `level1`（属性）；
- `equipment`（main/side/armor/gear）；
- `skills`：**技能 ID 字符串数组**；
- `ai_profile`：默认 `default`；特殊敌人另建 profile。

步骤：

1. 复制同定位单位模板；
2. 技能先查 `data/skills/` 是否已有；没有则新增技能文件；
3. 技能 ID 必须和文件名一致；
4. 跑 `test_content_pipeline.gd` 和 `test_character_skills.gd`；
5. 有 UI 技能就必须跑真实按钮/点击测试（`test_splitter_ui_click.gd` 这类）；
6. 跑全量 + 10 局对拍。

禁止：

- 在角色脚本里写伤害/命中/CD；
- 每个角色一个战斗入口；
- 技能数值写死在 Action 或 UI；
- 没有技能文件、只在单位 JSON 里内嵌新技能（兼容期除外）。

### 13.4 新增 NPC

NPC 复用单位运行时，不是第二套系统。

单位配置：

- 与角色相同的 `schema_version / id / name / pawn / avatar`；
- `npc` 或现有 idle/NPC 入口；
- 技能通常只放被动/交互，不放独立战斗入口；
- 由剧本/场景的 idle 列表或 NPC 入口引入。

步骤：

1. 复制 NPC/单位模板；
2. 填对话/交互/站位数据；
3. 确认它不占正常回合、不创建第二个战斗入口；
4. 跑剧情/NPC 相关测试；
5. 跑全量 + 10 局对拍。

禁止：

- `NpcCombatAction` / NPC 专属伤害公式；
- 在场景里直接改 NPC 私有字段；
- 把 NPC 写成第二套 UnitState。

### 13.5 新增敌人

敌人复用单位运行时 + AiProfile + 遭遇配置。

单位配置：

- `schema_version / id / name / level1 / equipment / skills`；
- `ai_profile`：默认或专用 profile；
- 可选 `rank / side_hint / weapon_hint`。

遭遇配置：

- 在 `data/maps/<id>.json` 的 `spawns / units / waves` 中引用单位配置；
- 不写敌人专属场景脚本。

步骤：

1. 复制同类型敌人模板；
2. 配属性/武器/技能/AI profile；
3. 在遭遇里配置 spawn/wave；
4. 跑 `test_content_pipeline.gd`；
5. 跑 AI/战斗/对拍；
6. 全量 + 10 局对拍。

禁止：

- `EnemyAttackAction` / BossDamageFormula；
- 每个敌人一套命中链；
- 在波次代码里写 `if enemy_id`。

### 13.6 新技能 / 新机制

数据只能表达已有机制。出现全新机制时：

1. 在 `scripts/systems/combat/` 或 `scripts/core/` 新增**公用** Action/Formula/策略；
2. 在技能 effect 注册表登记；
3. 技能 JSON 只放参数；
4. 加单元测试 + 真实入口测试；
5. 再在角色数据里启用。

禁止把新机制直接写进 `battle_intents.gd` 的 `if effect == ...` 分支里，除非该分支只是调用公用 Action。

### 13.7 验证门禁

每个新内容至少跑：

```text
game/tests/test_content_pipeline.gd
game/tests/test_character_skills.gd        # 新角色/技能
game/tests/test_ui_battle_scene_flow.gd    # 场景装配
tools/godot_tools/flow_snapshot.gd compare # 10 局对拍
tools/run_all_tests.ps1                    # 全量
```

验收标准：

- ContentValidator 0 错误；
- 全量 0 失败；
- 10 局对拍 61/61；
- 新地图跑大地图 parity；
- 新角色/技能有真实点击测试；
- 没有新增地图/角色私有战斗代码。

### 13.8 内容提交检查清单

- [ ] 只改数据/资产，或只新增公用机制；
- [ ] schema_version、id、manifest 已登记；
- [ ] 技能 ID 有独立文件；
- [ ] ai_profile 存在；
- [ ] ContentValidator 0 错误；
- [ ] 真实入口测试通过；
- [ ] 全量与 10 局对拍通过；
- [ ] 文档/资源路径同步。

### 13.9 失败处理

- 数据错误：修数据/引用，不写 `if` 兜底；
- 机制缺失：加公用模块，不加私有分支；
- 对拍失败：先定位最早的规则差异，禁止改 golden 掩盖；
- 无法验证：不得宣布完成，必须列出未验证项。

---

## 14. 状态所有权、影响面与修复纪律（2026-12-06 增补，硬性）

> **本章与 §0、§12 同级：违反则不得合入。**
> 背景：2026-12-06 一天 70 个提交、23 个 `fix`、18 条用户报障；其中 **16 条**发生在「别人刚改过的地方」
> 或「从来没人写过的地方」，而不是外部环境。完整复盘见 `doc/20261130_2251/POSTMORTEM.md`，
> 登记表见 `doc/20261130_2251/STATE_OWNERS.md`。

### 14.1 状态所有权登记表：改前先查，缺表先补

- 每份可变状态**只有一个所有者**；其它人只读（§8.3 的落地版）。
- 表在 `doc/20261130_2251/STATE_OWNERS.md`，每行必须写全：**所有者 / 写入入口 / 不变量 / 守卫套件**。
- 要新增或修改一份状态时：**先查表**；表里没有 → 先登记，再写代码。禁止「先改后补」。
- 已登记的核心状态（改到就要想到它们）：

| 状态 | 唯一所有者 | 一句话不变量 |
|---|---|---|
| 单位逻辑格 | GridState | 同格只能有一个占用；落格失败必须返回 false |
| 小人视觉位置 | BattleUnitViews | 静止时 position == 格心；**被抱者除外** |
| 被抱关系 | **UnitState**（`carrying_id` / `carried_by_id`），写入口 = `CarryAction` | 一人只抱一个；玩法模式下被抱者离开棋盘；释放必须立刻归位格心；视图出口只有 `BattleUnitViews.sync_carry` |
| 技能栏显示对象 | session.current_unit() | 永远显示当前单位，不接受陈旧 actor |
| 开火瞄准态（armed） | BattleTargetIntents | arm_fire / disarm（唯一入口，toggle）；armed 非空 ⇔ 绿框 + 绿三角同生同灭 |
| 当前音乐 | BgmPlayer | 换场景必须有人显式重置；同一首不重播 |
| 点击语义 | ClickRouter（纯函数） | 可达空格 = 移动（UNIT / ATTACK_TARGET 都算） |
| 演出落点 | CinematicRunner._target_cell_of | 落点必须**可达**；找不到要放宽而不是放弃 |
| 选择模式 | SelectionState | 一次只锁一个目标；清空只走场景的 _clear_selection |
| 暂停状态 | BattleSaveCoordinator | 任何跳场景前必须解除暂停 |
| 开火演出门禁 | BattleScene._fire_in_flight | 一次开火 = 一条弹道 + 一次提交；在提交点释放，窗口内输入一律拒绝并留痕 |
| 反应源登记 | BattleSession.register_reaction | 同一 (单位, 反应定义) 只有一个模块，重复开启 = 替换；一次触发 = 一次已提交的齐射 |

### 14.2 影响面必须写进提交（没有这段视为未完成）

改一个符号前，机械列出：**还有谁写它 / 谁读它 / 哪条用户路径经过它**。

```
影响面：
  写：battle_skill_caster(188)  battle_wave_presenter(80)  battle_scene(1261)
  读：SkillBar.refresh / 角色技能面板 / 顶部信息栏
  用户路径：技能结束回合 → 换人 → 底部技能栏
```

### 14.3 修复动作红旗清单：出现就必须先「合流」再改

| 红旗动作 | 为什么危险 | 应改为 |
|---|---|---|
| `continue` / `return` 跳过整段流程 | 把表现问题升级成语义错误（抱人「隔空吸人」就是这么来的） | 放宽 / 降级 / 明确失败 |
| `clear()` 清空状态 | 让「另一份真相」继续存在 | 找到唯一所有者 |
| `snap_to` / 直接落位 | 掩盖在飞补间与所有权冲突 | 停补间 + 归位 |
| 加 `if` 特判某单位 / 某地图 | 内容私用规则（§12） | 数据或公用模块 |
| `await` 之后用旧对象刷新 | 换人/换状态后覆盖新值（技能栏覆盖事故） | 重新取 `current_*` |

- 红旗出现时**先问「这两份判定能不能合成一份」**，不能回答就不许改。
- 红色动作本身不禁止，但必须在提交里写明「为什么不能用合流解决」。

### 14.4 真实入口断言（Definition of Done 第 5 条）

- 每条用户报障、每个用户能感知的改动，必须有一条**真实入口**断言：点一次真实坐标 / 跑一段真实演出 /
  读一次真实存档 / 走一次真实章节；并且**换回旧代码必须红**。
- **不接受**：只断言纯函数返回值、只断言模型字段（`hp` / `bool`）、只断言「没崩」。
- 反例：抱人「放下后不再是被抱状态」全绿，但没人断言「他站在哪个格」—— 于是飞到哪都能绿。
- 断言要回答「**玩家看到什么**」，不是「函数返回什么」。

### 14.5 共享状态 → 必跑套件矩阵

- 改到某份状态时，**先跑矩阵里那一组**（10 秒级预警），再跑全量并行（≈90s）。
- 矩阵在 `STATE_OWNERS.md` 结尾；全量（`run_all_tests.ps1`）仍是唯一门禁，矩阵只决定先跑谁。

### 14.6 改动前的 6 问（写进 commit 正文或回复）

1. 我改的这份状态，**所有者**是谁？登记表里有吗？
2. 还有**谁在写它**？（grep 所有写入点）
3. 谁在**读**它？（HUD / 演出 / 存档 / AI / 测试）
4. 我的修复动作里有没有**红旗**（skip / clear / snap / if / await 后旧对象）？
5. 我写的断言，**换回旧代码会红吗**？它覆盖的是**用户点得到的那条路径**吗？
6. 这次改动会让**哪条用户路径第一次被真实走到**？—— 那就是下一个 bug 的藏身处。

### 14.7 提交与节奏

- **一个提交一个契约**（§9.2）+ **不变量先行**：先写「必须永远成立」的断言，再改代码。
- 代码提交与文档提交**合并**：当天 20+ 个纯 `docs:` 提交把 `git log` 淹没了，回归线索反而难找。
- 大动作（拆模块 / 改共享组件）：**先跑全量 + golden 作基线**，改完逐模块跑对应套件；
  今天拆 8 个模块正是靠这个顺序才暴露了 3 个既有 bug（BgmPlayer 装配期 add_child、story_finished 空 session、rubber 套件卡死）。

### 14.8 违例处理

1. 改到未登记的状态 → 停止改动，先补 `STATE_OWNERS.md`。
2. 用了红旗动作又没合流 → 提交被拒，重做（先写不变量断言）。
3. 已经合入并造成报障 → 按 §9.6 入账 `REGRESSIONS.md`（现象 / 根因 / 引入 commit / 守卫），
   并写明「违反了 §14 的哪一条」。

---

## 15. 禁止平行系统：一个能力 = 一份数据面 + 一个触发者（2026-12-13 增补，硬性）

> **本章与 §0、§12、§14 同级：违反则不得合入。**
> 由来：第二关的 BGM 曾经有两条数据面 —— vol1 走**剧本 `bgm` 动作**，vol2 走**关卡 JSON 的 `bgm` 段**
> （进关卡 / `battle_start` / 换章节自动切）。两套各自看起来都对，凑在一起就出事：
> 用「跳过章节」直接进战后剧情时，关卡阶段切换那套不知道要不要切，fight 一直放到结局。
> 复盘见 `doc/20261130_2251/DECISIONS.md` 九十九 / 一〇〇。

### 15.1 判定：三问，任一为「是」就是平行系统

1. 同一个能力，有**第二份数据**能单独决定它的行为？（两个配置字段都能改出同一个效果）
2. 同一份状态，有**第二个触发者 / 写入者**？（两条路径都能改它，且互不知情）
3. 只改其中一边，行为就变了，而另一边**看起来仍然成立**？（两边都能跑通，所以谁错看不出来）

三问都答「否」才算干净。答「是」时**不许先写代码**，先按 15.2 决定走哪条路。

### 15.2 上位模型优先（superset rule）

新需求来了，先问一句：**现有模型能不能表达它（含跨章节、跨段、跳过章节、重试、读档这些边界）？**

- **能** → 复用现有模型，只加数据。例：vol2 的「剧情曲 / 战斗曲」用 vol1 的 `bgm` 动作完全能表达，
  所以迁过去、把新面删掉，而不是保留两套。
- **不能** → 在**现有模型上**加**一个**受控扩展点（改数据 schema + 文档 + 守卫），
  **禁止**因为「新需求形状不一样」就另起一套。
- 判定要写进提交正文：「我比较过 X 与 Y，选 X 因为它能表达 Y 的全部语义」或「X 表达不了 Z，所以在 X 上加了字段 W」。

### 15.3 迁移即退役（同一个提交里完成）

换了模型，必须在**同一个提交**里做完全部四件事，缺一不可：

1. 删旧数据（旧字段 / 旧配置段）；2. 删旧代码（旧分支 / 旧开关 / 死函数）；
3. 删旧测试，换成守新模型的断言；4. 更新文档与 `STATE_OWNERS.md` 的归属行。

**禁止**「两种写法都支持」的兼容分支留在主线。确需兼容期：必须写明移除条件与守卫，
并当场登记到 15.5 表（几号提交引入、什么时候删）。

### 15.4 新面必须自带机械守卫（否则不许合入）

每新增/修改一个**数据面**或**触发者**，必须在下面两个位置之一加一条**可判定**的规则：

- `game/tools/tests/test_architecture.mjs` 的 `BANNED_SURFACES`（ARCH_GUARD，跑全量时强制）；
- `VolumeAudit` 的 V 规则（内容归属 / 单一真相类检查）。

并且**先证明它会红**：造一条违规 → 跑出 FAIL → 删掉违规 → 跑出 PASS（先红后绿的守卫版本）。
只写文档不写守卫 = 这件事没做。

### 15.5 判例登记表（living list，改到相关代码前先看这张表）

| 能力 | 曾经的平行面（已退役） | 唯一模型 | 机械守卫 |
|---|---|---|---|
| 换 BGM | 关卡 JSON 顶层 `bgm` 段 + 场景阶段切换（`_play_level_bgm` / `_on_story_chapter`） | 剧本 `chapters[].steps` 里的 `{op:"bgm"}`（每章开头声明本章音乐） | ARCH_GUARD `BANNED_SURFACES` 第 1、2 条 |
| 章/关卡差异 | 共享代码里的 `if vol2 == ...` / 地图名判断 | 全部落数据（关卡 JSON / campaign.json） | ARCH_GUARD check 6（无章/关卡字面量） |
| 资产归属 | 几卷各自引用同一张图却不声明 | `data/content/asset_ownership.json`（shared / volumes）；T13 起：char_skill_assets/ 归 shared，vol3 声明 3 首 BGM ogg + settle_1/2.jpg；素材文件与导入 sidecar 必须同时存在 | VolumeAudit V10 + `test_vol3_assets` |
| 生存/结算条件 | 场景里另算一份胜负 | `MissionObjectives` + `BattleSession` | `test_battle_result` / `test_mission_objectives` |
| 通关落盘 | BattleScene 直接 `progress.mark_cleared`（跳过 data.progress 同步）+ SaveData 自带一份 `mark_cleared`；CampaignProgress 直接 `_store.save` + 自己的 slot；页面 `progress_override` 注入第二份进度 | **唯一入口 `Save.mark_cleared`**：CampaignProgress 纯内存值对象（无 store/slot/读写盘：`apply_cleared`/`load_from_dict`/`to_progress_dict`）→ `SaveService` 唯一读盘 boot / 唯一写盘 `save_now`（同步 `data.progress` 与 `service.slot/data.slot` 一致 → 回读盘验证，失败回滚内存）；重启 `boot(0)` 读活跃槽 `active_slot.txt`；页面/场景只读 `/root/Save.progress` | `test_save_progress_restart` / `test_vol2_clear_slots` / `test_campaign_progress` / `test_level_select_page` / `test_unlock_single_truth` / ARCH_GUARD 三条存档禁令（纯内存 / 仅 SaveService 可 new / 禁 progress_override） |
| 关卡结束条件 | 会话里写死「敌方全灭 = 胜利」（营救关被巡逻兵全灭误判） | **`LevelClearRule`（shared）+ 关卡 JSON 顶层 `clear` 段**：annihilation / rescue / defense / survival + `gate` 剧本闸门 | `test_level_clear_rule` / `test_battle_result` / ContentValidator |
| 救援计数 | `session.extracted_count`（事件累加、不进快照）vs `SurvivorTimer.rescued`（派生） | **`session.rescued_count()`** = `SurvivorTimer.rescued(units)`（随单位存档） | `test_survivor_timer` / `test_betegale_click` |
| 特训物件与操作白名单 | 关卡顶层一次性预置全部 14 假人/11 靶子；5 名我方全部可操作（特训期玩家能操作其他人/看到其他训练物件） | **按章数据 + `spawn_targets`/`spawn_unit`/`control_units`/`remove_*`**：关卡顶层只留 5 名我方与空 targets；训练章首生成自己的靶子/假人并设 `control_units=[被特训者]`，章末 `remove_targets`/`remove_unit(recycle=true)` 回收（含尸体/视图/棋盘，不留 >>）；开战前 `control_units=[1..5]`；`BattleSession.controlled_units` 由 `BattlePresenter` 自动跳过白名单外我方；`TargetState` 靶子贴图按章显隐 | `test_vol3_training_objects` / `test_vol3_script` / `test_vol3_map_level` / `test_vol3_training_persistence` / `test_vol3_training_mechanics` / `StoryActions` 注册表守卫 |
| 翔坠二段（起飞→落点选择） | `BattleSession` 在 NEED_TURN_START 自动压入 SlamStrikeAction（自动选最近 1 目标/无目标直接消耗二段） | **UnitState.delayed_strike + SelectionState.SKILL_LANDING**：技能只起飞并结束本回合；下个自己回合用绿色虚线标出 `SlamStrikeAction.landing_cells`（圆 2.65 内空格，排除占用/靶标/道具），点击后移动到落点并对相邻 8 格所有活跃单位（不分敌我）+靶标各一次必中 14 近战；无目标仍落地、不耗 AP 继续回合、不可取消；AI/自动跳过/快照恢复自动落点 | `test_anisya_skills` / `test_anisya_maxim_ui_click`（真实点击） / `test_vol3_training_objects` / `test_vol3_script` / `test_vol3_effects` |
| 失衡移动被动（阿廖莎地形战术后半段） | 地形战术每格伤害写死在 TerrainTacticAction 自己身上；Displacement 只移动不触发被动 | **`alyosha_terrain.damage_per_tile` → PassiveSkills → UnitState.imbalance_loss_per_tile；`Displacement.displace(..., field)` 强制调用 ImbalanceField**：阿廖莎在场时任何敌方单位失衡移动（地形/撬棍/盾击/未来位移，不分施放者阵营）按实际格数×2 直接损失生命（真实伤害绕盾/甲）；地形自身不再额外扣血（只算一次）；不叠加取最高 | `test_imbalance_aura` / `test_displacement` / `test_remaining_skills` / `test_terrain_direction_range` / `test_maxim_skills` / `test_t8_enemies` / `test_vol3_script` |
| 护盾削减反馈 | `SHOT_RESOLVED` 只带 hp_damage（盾伤=0 → 无文字/敌方兜底 MISS）；`SHIELD_BROKEN` 从未发出；Rocket 手写事件 | **`AttackResolver.ShotResult` 记录 shield_before/after/broken → `VolleyEvents.emit_shot` 统一逐发发 SHIELD_DAMAGED / SHIELD_BROKEN / SHOT_RESOLVED**；FloatTextComponents 新增银灰 `-X` 盾伤（SHIELD_DAMAGED），破盾保留“破盾”，溢出 HP 仍红色 `-X`；Attack/Overwatch/Opportunist/Rocket 共用 emit_shot | `test_shield_damage` / `test_float_text_layer` / `test_ui_battle_fx` / `test_interrupt_points` / `test_t8_enemies` |
| 血条护盾数字 | 头顶血条只显示白字 hp/max、HUD 双条只显示 hp/max；护盾只有白条没有数字 | **`hp_text_layout.gd`（HpTextLayout）唯一格式 + 居中排版**：HP 红、当前盾>0 追加银灰 `当前/上限`；UnitView / VitalsBars / BossHealthBars 共用；破盾后自动回正；死亡隐藏 | `test_ui_hp_bar`（43）/ `test_ui_shield_boss_bar`（22，真实场景）/ `test_ui_vitals_bars` / `test_ui_battle_bandage` / `test_ui_battle_hero_portrait` |
| 位阶血条（Inscribed/BOSS） | `HP_FRAME_TEXTURES` 误用 Inscribe/Boss 键（真实 Inscribed/BOSS 落到 Normal）；所有位阶同宽 44；BOSS 仍画在棋盘头顶 | **键=VALID_RANKS（Inscribed/BOSS）+ `UnitView.hp_bar_width()`（Inscribed=64 > Normal/Elite=44）+ `UnitView.uses_screen_boss_bar()` 隐藏棋盘条 + `BossHealthBars` 固定 BattleHUD CanvasLayer 屏幕上方**（anchor 0.5/0.5, top=0, width=520, 鼠标穿透；多条按 unit_id 向下；死亡整行移除）；比例与头顶共用 `UnitView.hp_bar_fractions` | `test_ui_hp_bar` / `test_ui_shield_boss_bar`（真实场景探针 Inscribed/BOSS）/ `test_enemy_intent_icon` |
| 开发者专属装备 | 所有武器/护具无差别进选人列表、PartyBuilder/BattleScenario 不校验 | **`dev_only` 数据字段 + DevMode.is_enabled() 唯一门禁**：选人页 `PartySelectWidgets` 关闭隐藏；`PartyBuilder.build_party(loadouts, allow_dev_only)` 拒绝并记 errors；`BattleScenario.apply_player_loadout/_make_weapon/_apply_equipment` 关闭记 errors 拒绝；`BattleScene._sanitize_dev_loadout` 对旧请求回退单位默认并 Reject+日志；`WeaponDefinition.guaranteed_hit`→AttackResolver 最终 shot_chance=1 | `test_dev_items` / `test_party_builder` / `test_party_select_page` / `test_vol3_map_level` / `test_content_pipeline` |
| 测试/正式存档隔离 | `OS.has_feature("headless")` 在 Godot 4.7 `--headless` 为 false（测试进程直接读写玩家真存档，全量门禁覆盖玩家进度） | **`SaveStore.is_headless_process()`（DisplayServer.get_name()=="headless" / feature / `-s` 或 `--headless`）→ `SaveStore.default_dir()`**：测试走 `user://saves_headless_<pid>`，正式游戏仍 `user://saves`；SaveService 与 BattleSaveCoordinator 统一调用 | `test_save_service`（3 条隔离断言）+ ARCH_GUARD 禁 `OS.has_feature("headless")`（仅 save_store.gd 可读 feature） |
| 解锁关系 / 后继节点 | 尾声剧本 `unlocks` + 存档 `unlocked` OR 战役图；campaign.json 手写 `next` 与 `requires` 两份图边会漂移（vol2 后续 0 个节点） | **`campaign.json` 的图，边唯一来源 = `requires`**；`CampaignGraph` 反向自动推导 `next` 并校验 requires 存在/不自引用（手写 next 字段直接拒绝）；`successors_of/successor_count` 供选关文案；`Save.mark_cleared` 按图推导；存档 unlocked 只作展示 | `test_unlock_single_truth` / `test_campaign_graph` / `test_level_select_page` |
| 暂停状态 | `BattleSaveCoordinator` + `BattleScene` 两处写 `SceneTree.paused` | **`BattleSaveCoordinator`**（`force_resume()` 是唯一入口） | `test_pause_menu_save` |
| 任务面板文案 | 剧本 `objective_set` 与进度条互写同一个 Label | **`StoryView`：主文案（剧本）+ 进度后缀（MissionObjectives）**互不覆盖 | `test_battle_result` |
| 水面格判定 | `MapView` 与 `WaterOverlay` 各写一遍 `ocean/water*` | **`MapData.is_water_tile()`** | `test_gold_water_overlay` |
| 剧本动作词表 | 校验器 / runner / 战斗分发 / 尾声分发 / 跳过策略 各抄一份 op 列表 | **`StoryActions`（ALL / SCENE_HANDLED / RUNNER_INTERNAL / EPILOGUE_*）** | `test_story_action_registry` |
| 小人身上的**一过性文字** | 三处各画各的：`BattleFx._spawn`+DamagePopup（飘字）/ `UnitView` 的 OVERWATCH 计时 / `RetreatMarker`（留痕，仍在原地） | **`FloatTextLayer`（层）+ `FloatTextComponents`（组件目录，11 个组件）**：唯一入口 on_event / on_miss / on_overwatch；常态文字仍归 `UnitView._draw` | `test_float_text_layer` + ARCH_GUARD 禁令表（handle_event/spawn_miss/DamagePopup、show_overwatch_callout/_callout_left） |
| 剧本 wait 触发词表 | 校验器与运行时各抄一份 wait 分支 | **`ScriptDefinition.TRIGGERS` + `StoryRunner._wait_satisfied` 分支**（单一词表） | ARCH_GUARD 检查 9（TRIGGERS ↔ 分支一致，先红后绿） |
| 被动反应（借机攻击） | 无 | **`InterruptContext.Point.MOVE_TILE_PRE` + `data/reactions/opportunist.json`（passive=true）+ `OpportunistModule`**；`BattleScenario.make_session` 按 passive 自动登记 | `test_maxim_skills` + ARCH_GUARD 检查 10（反应 module 有构造器、被动反应有单位声明，先红后绿） |
| 反应触发模式（受击反击） | 无（不新建第二个反击模块类） | **`CounterFireModule` 的 `params.trigger`（`action` 缺省 / `damaged` = 只认 `DAMAGE_DEALT` 且 subject=自己）+ `data/reactions/fatui_tenacious_winter.json`** | ARCH_GUARD 检查 10b（trigger 白名单 + `damaged` 必须声明 `DAMAGE_DEALT`，先红后绿）+ `test_vol5_tenacious_winter` |
| 初始 Hediff（军事演习等） | 无（原 Hediff 只能技能/装备临时挂） | **关卡/波次单位条目 `start_hediffs` → `BattleScenario._apply_start_hediffs_for`（make_session 初始 / spawn_unit 波次）**；被动 `effect:start_hediff`（幽灵）只读 `data/hediffs/<id>.json` | ARCH_GUARD 检查 11（start_hediffs / start_hediff 引用必须存在，先红后绿）+ `test_t8_enemies` |
| 训练假人 / 脚本待机单位（scripted_idle） | 无（原仅用于行动轴/巡逻） | **关卡 `script.idle_units` → `BattleScenario._apply_units` 标 `UnitState.set_scripted_idle(true)`**（按章 spawn 的训练假人也按 id 标）；`TurnManager` 与 `BattleSession.clear_context()`（enemies_alive）统一读该标记；敌情简报（T12）必须同源排除 | `test_vol3_map_level`（清场/行动轴，56 项）+ T12 简报守卫 |
| 开场红框/标题卡 | 无 | **剧本动作 `title_card` / `title_card_hide` → `BattleStoryHost` → `StoryView.show_title_card/hide_title_card`**（停留 5 秒由剧本 `wait time` 驱动，文本只来自剧本） | `test_story_action_registry` + `test_story_skip_planner` + `test_vol3_script` + `test_vol3_training_mechanics` |
| 训练假人脚本射击 / 目标 profile 覆盖 | 无（不另造命中链） | **剧本动作 `scripted_shot` → BattleStoryHost → StoryActionPort 信号 → BattleScene 用 `AttackAction`（0 AP）执行；`AttackAction/CombatFireService/AttackResolver/CombatTarget` 统一加可选 `target_profile_override`**（guaranteed_hit+damage+shots=1 走 AttackResolver 既有策略分支 + apply_damage 护盾优先） | `test_story_action_registry` + `test_story_skip_planner` + `test_vol3_training_mechanics`（统一开火链/反击/flag）+ `test_vol3_script` |
| 回合内反击入栈时机（以牙还牙） | 无 | **`BattleSession.advance()` 在 director 返回 WAITING_INPUT 时再调 `_queue_retaliations()`；有新入栈则继续跑完再停等输入**（攻击事件在被表现层 drain 前先触发反击） | `test_vol3_training_mechanics`（假人射击触发反击）+ `test_remaining_skills` |
| 近战开火靶标槽位 | 无（T6 只保留 TargetShotAction 槽位，UI plan 仍只有 bool secondary） | **`TargetShotIntent.weapon_of_slot` 唯一切槽 → `TargetShotIntent.plan(..., slot_override)` → `BattleTargetIntents.interact_target/try_target_shot` → `TargetShotAction.slot="melee"` → TARGET_DESTROYED.tag=melee** | `test_vol3_training_mechanics` + `test_target_shot_los` + `test_fire_entry_guard` |
| 技能特效数据/触发（T11） | 旧 `prasatige_retaliate` 是指向 Spine fly6 的未接线映射；施放前一次性播放写死在意图调用，多段/持续/连接类无模型 | **`data/skill_effects.json`**（唯一数据面：frames/image/spine38/loop_only/skip_cast/travel_loop/persistent_condition/projectile/link/`_event_rules`）→ **`SkillEffectLayer`** 通用原语（play/play_area/play_projectile/play_link/spawn_persistent）→ **`BattleFxDirector`**（sync_flying_effects / sync_status_effects / present_event / stop_travel_loop）← BattlePresenter 事件与 MOVED；旧 Spine 映射已退役为 `fs0004.png` 金血弹 projectile | `test_vol3_effects` + `test_flying_effects` + `test_spine_effects` + `test_ui_battle_scene_flow` |
| 飘字伤害收口（T11） | 旧规则：只有 SHOT_RESOLVED/HEDIFF_DAMAGE 出字，技能/近战/区域/反击的 DAMAGE_DEALT 不出字 | **`FloatTextComponents.for_event` 的 DAMAGE_DEALT 分支 + `DAMAGE_EVENT_DEDUP_TEXTS`（attack/rocket_burst/opportunist 已由逐发 SHOT_RESOLVED 出字，汇总不重复）**；BattlePresenter 仍只有一个飘字入口 | `test_float_text_layer` + `test_vol3_effects` |
| 高难度标记 / 敌情简报（T12） | 无（旧选人/选关无难度概念；敌情靠硬编码不可行） | **`LevelContract.difficulty`（关卡 JSON difficulty=hard，唯一判定；normal 缺省）** 驱动：LevelSelect 高难度行（深红序号/标题/高难度标记 + 危险几何按钮；面板为斜向平行四边形）、PartySelect 底部警告 + 右下方敌情简报按钮（仅高难度）；**`EnemyBriefing` 从关卡 units/waves 自动统计**（量词 1-2 极少/3-5 一些/6-8 一群/9-12 成建制/≥13 不计其数；Inscribed/BOSS 威胁行）；排除名单读 `script.idle_units`（与 BattleScenario scripted_idle 同一字段，假人同源排除）；BGM 区分由高难度关卡剧本 bgm 数据声明 | `test_vol3_difficulty_ui` + `test_level_select_page` + `test_level_select_diagonal_scroll` + `test_party_select_page` + `test_party_builder` |
| 悔棋逆转移动副作用 | 旧实现只恢复格子与 AP（`BattleUndoController.record` 仅存 unit_id/from/to/ap），移动触发的显形/伤害/弹药/反应消耗等全部残留（用户 2026-12-21 报障） | **BattleTransaction（core/battle_transaction.gd）**：移动前按各所有者入口捕获完整可变状态，悔棋时整体回滚；不维护触发源清单；表现层统一按回滚后状态刷新 | `test_combat_regressions_1221`（真实场景幽灵显形+任意副作用回滚）/ `test_ui_battle_undo` / ARCH_GUARD |
| 重要战斗事件控制台日志 | 无统一日志：只有 AttackAction verbose 开火日志，燃烧 Hediff/以牙还牙/区域轰炸/Rocket/盾伤等无控制台输出；HEDIFF_DAMAGE text 只写 `hediff` | **BattlePresenter._log_battle_event**（唯一输出点）消费事件队列，逐事件 `[战报]`；TurnStartAction 的 HEDIFF_DAMAGE text = 具体 Hediff id | `test_combat_regressions_1221`（burning 事件 id + 源码守卫）/ `test_vol3_effects` |
| 幽灵显形逃跑拉绳 | 无（旧 `TacticalAi._flee_decision` 只追最大最近距离，显形幽灵可跑到我方 11+ 格） | **AI profile `flee_leash_distance`（幽灵 6）** → `TacticalAi` 显形逃跑/走位统一套切比雪夫拉绳（距最近我方单位 ≤6；已在外只靠近）；隐藏状态不生效 | `test_followup_ghost_leash_block`（旧代码逃跑落点 11 格红灯）/ `test_t8_enemies` / `test_ai_style` |
| 护甲完全吸收 BLOCK | 无（旧命中 0 伤害没有任何飘字；容易看成 MISS/没打中） | **`CombatDamage.fully_absorbed_by_armor` + `BattleEvent.Kind.ARMOR_BLOCKED` + `FloatTextComponents.block`（银白色 BLOCK）**：命中且目标 ARMOR>0 且伤害≤护甲才出；MISS 仍只出 MISS；所有一过性飘字仍唯一走 `FloatTextLayer`/组件目录 | `test_followup_ghost_leash_block` / `test_float_text_layer` / `test_character_skills` / `test_shield_damage` |

新增条目时**必须**填四列；「守卫」一列写不出东西 = 不允许登记，也就等于不允许引入。

### 15.6 与其它章节的分工

| 章节 | 管什么 | 典型违反 |
|---|---|---|
| §12 内容工业化 | **规则**在公用模块，**内容**在数据 | 地图脚本里写伤害公式 |
| §14 状态所有权 | 每份**状态**一个所有者 | 两个脚本各自改 `hp` |
| **§15 本章** | 同一个能力的**数据面 / 触发者**唯一 | BGM 两套数据面、两套切换逻辑 |

三者**同时**成立才算合格：规则公用 ≠ 数据面唯一，状态唯一 ≠ 触发者唯一。

### 15.7 违反时的处理

1. 发现平行系统 → 先在 15.5 登记，再改；
2. 已经上线并造成报障 → 按 §9.6 入账 `REGRESSIONS.md`，写明是「谁的第二个面」；
3. 修复提交必须包含 15.3 的四件事 + 15.4 的守卫；
4. 如果这个面已经被别的卷/工具依赖，**先迁调用方再删**，不许留半截。

---

## 16. 本章（第二关 / 2026-12-13）的血泪教训：工程纪律就是生死线

> **本章与 §0、§12、§14、§15 同级。**
> 这一章开发时间不长，但**我自己造的工程事故密度极高**，其中 3 起险些把刚搭好的框架毁掉：
> 假绿门禁（跑测脚本把解析失败当通过）、平行系统（同一件事两份真相互相覆盖）、
> 修一处引入另一处（改判定把表现出口删掉了）。
> 用户原话：「工程纪律就是生死线！」——下面每一条都对应一次真实事故，不是告诫，是尸检。

### 16.1 事故清单（按严重度）

| # | 现象（用户看到什么） | 根因（我做了什么） | 现在的守卫 |
|---|---|---|---|
| A1 | 第二关通关记录**重启就消失** | 我加了**第二写入口**：`BattleScene` 直接 `progress.mark_cleared`，绕过 `Save.mark_cleared` 的「同步 data.progress + 落盘」 | `test_save_progress_restart`（写完**回读盘**）+ ARCH 禁令表 |
| A2 | 救满 9 人后**卡在「胜利」横幅**，剧情进不去 | 我把「什么时候结束」收进 `LevelClearRule`，却没给「结束表现」安排调用者：`BattlePresenter` 的 `BATTLE_OVER` 分支只弹横幅 | `test_level_clear_rule`（结算页 shown + 继续 flag）+ 接线守卫（先问 `_present_clear_result` 再弹横幅） |
| A3 | 尸体小人**整片消失**，只剩红叉 | 我把死亡单位从 `sync_gone()` 一并收掉，**没查**尸体形态是 `UnitView._draw` 的 `is_dead()` 分支画的 | 断言「已解决的幸存者**仍保留视图**、但不得有倒计时文本」 |
| A4 | 尸体头上**挂着倒计时数字** | `UnitView._process` 只在「有浮动图标且视野内」才重绘；死亡发生在回合交界，视图停在死前那一帧 | `_process` 每帧比较 `death_countdown_text()`，**一变就重绘** |
| A5 | 最后一章按 SKIP **不记通关**、退回战斗画面 | `level_clear` 只在 `StoryRunner._execute` 内部处理，规划器 `emit` 出去**没人接**（第一次改只把策略从 DROP 改 REPLAY，等于没改） | 真实入口断言：vol2 最后一章 `skip_chapter()` → `finished_once && level_cleared` |
| A6 | 全量「全绿」但**两个套件根本没跑** | `const DIR = "…%d" % OS.get_process_id()` → GDScript 解析失败 → 进程照常退出、打印「检查 0 项，失败 0 项」→ 跑测脚本把它当通过 | `run_all_tests.ps1` 要求**每套件断言数 > 0**，否则 `NO ASSERTIONS RAN` |
| A7 | 全量只跑了 **59/212** 个套件 | 我编辑 `run_all_tests.ps1` 时**抹掉了它的 UTF-8 BOM**，中文注释把引号解析搞崩（该文件自己写着这条红线） | 恢复 BOM；新增块**纯 ASCII**；`Parser::ParseFile` 复检 |
| A8 | 提交里混进了**用户自己的工作区改动**（删掉的 doc 图片等） | 我用了 `git add -A -- game doc AGENTS.md` | **只按白名单 add 文件**；用户脏工作区一律不碰 |
| A9 | 一局里「平行系统」三连：BGM、通关落盘、结束条件 / 计数 / 解锁 | 新需求形状不同就**另起一套**，两套都能跑通，直到某个边界把它们撞在一起 | §15 全章 + `BANNED_SURFACES` 三条禁令 |
| A10 | 等待从 15s 一路膨胀到 **300s** | 我自己把轮询预算一格格往上加（15→30→60→120→300） | §10.2：预算 = 实测 × 2，全量固定 **120s** |

### 16.2 三条血律（从 A1–A10 提炼）

**血律一：任何「状态」都只许有一个写入口，且写入口必须自带回读验证。**
A1/A9 是同一个病：内存里对了就以为成了，实际盘上被旧值覆盖。凡是「写盘 / 写档 / 改别人的状态」，
**写完必须从落盘处读回来验证**（`SaveService.mark_cleared` 的唯一回读验证），失败当场 `push_error` + `Reject`，不许静默。

**血律二：改「判定」必须同时改「表现出口」，并且断言玩家看到什么。**
A2/A3/A4/A5 全部是「判定改对了、屏幕还是死的」。§14.4 只说了断言要看表现层，这一章补上操作口径：
- 改结束/结算/章节这类**流程判定** → 必须找到「谁会把这个判定呈现出来」，给它补一条真实入口断言；
- 改**视图清理** → 必须先确认「这层皮是谁画的」（A3 就是没查）；
- 改**每帧渲染的触发条件** → 必须把「状态变化」也当成重绘触发（A4 就是靠碰巧刷新）。

**血律三：门禁必须先证明「它真的跑了」，再证明「它绿了」。**
A6/A7 是这类事故的顶点：**绿得漂亮，其实一条断言都没执行**。所以：
- 每个套件必须有 > 0 条断言（`run_all_tests.ps1` 已强制）；
- 编辑跑测脚本/CI 脚本后，必须跑一次 `Parser::ParseFile` 或最小样本，**确认套件总数没变少**；
- 套件数、断言数写进 §0.1，改动前后对比，**数字变了要能解释**。

### 16.3 这一章我具体违反过的条款（照单认账）

| 违反 | 事故 |
|---|---|
| §8.3 / §15.1 一个能力一个写入口 | A1（通关三写入口）、A9（BGM 两套数据面） |
| §14.4 真实入口断言 | A2（只断言了判定函数）、A5（只断言了规划器分类） |
| §0.2 第 5 条 表现层断言 | A3/A4（没有断言「尸体长什么样」） |
| §9.1 先红后绿 | A2/A3/A4/A5 都是**先改后想**，红的断言是用户截图给的 |
| §0.1 / §10.2 并行与等待预算 | A10 |
| §15.4 新面必须自带机械守卫 | A1 第一次修完没加禁令，靠我记 |
| §2 精神「不覆盖用户资产」 | A8 |

### 16.4 开工前必须自问的 5 句（本章专用，贴在脑门上）

1. 我加的这份数据/这个写入口，**是不是某件事的第二份真相**？（是 → 停手，先按 §15.2 选上位模型）
2. 我改的这个判定，**屏幕上是哪块在表现它**？改完谁会调它？
3. 我删的这块视图/这层皮，**原本是谁画的**？删了会不会只剩叉/只剩框？
4. 我说的「验证通过」，**断言的是玩家能看到的东西，还是只断言了函数返回 true**？
5. 这次「绿」，**是不是因为门禁根本没跑**？（套件数/断言数对不对得上？）

### 16.5 交付前最后一眼（本章新增，硬性）

- [ ] 全量数字与 §0.1 对得上（套件数 / 断言数 / 耗时）；
- [ ] 每条用户报障都有一个**对着现象写**的断言（不是对着函数写）；
- [ ] 提交只含我改的文件（`git status` 里用户的工作区改动原样保留）；
- [ ] 新增/改动的数据面、写入口、触发者，都在 §15.5 表里有一行 + 一条守卫；
- [ ] 文档（DECISIONS / REGRESSIONS / README）已同步，回滚点已打。

> **一句话：这一章教会我的不是「要小心」，而是「流程里必须有东西替小心兜底」。**
> 凡是靠我记得住的地方，都会在第三次修改时崩掉。