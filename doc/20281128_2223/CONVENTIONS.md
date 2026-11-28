# CONVENTIONS.md — 命名、目录、代码风格与节点组织

> **当前快照：2026-11-28 22:23 · 本文档位于 `doc/20281128_2223/`**（历史快照目录已合并）
>
> 本文档是 `AGENTS.md` §5 / §6 / §8 在**战斗核心**上的具体化。
> 新代码若要长期维护，请先按这里的规则写，再谈实现。

---

## 1. 目录约定

```
Genshin_chess/
├── AGENTS.md                  ← 硬性规则（人写的，别改）
├── doc/                       ← 设计文档
│   ├── 战棋战斗机制.md         ← 原始设计（只读参考）
│   ├── 玩家操控UI.md           ← 战斗界面需求（第四轮上游）
│   ├── 战斗部分专题/           ← TASKS_BATTLE.md（战斗界面拆解）
│   ├── 20281128_2223/         ← 最新阶段快照（本文档所在目录）
│   ├── 关卡说明/ 大地图部分专题/ 系统骨架/ 战斗部分专题/ 人物技能/ 怪物技能/
├── backgrounds/ textures/     ← 外部资源源目录，Agent 不得写入
├── cosplay_appreal/           ← 外部美术皮肤，Agent 不得写入
├── fonts/ musics/
└── game/                      ← Godot 工程根（project.godot 在这里）
    ├── scripts/
    │   ├── shared/            ← 零依赖叶子（配置/枚举/纯数学）
    │   ├── systems/
    │   │   ├── combat/        ← 纯战斗公式 + 武器/Hediff 数据容器
    │   │   └── rng/           ← 可存档随机流
    │   ├── core/              ← 状态所有者 + 回合 + 行动栈 + 编排
    │   ├── ui/                ← 表现层（禁止被 core/systems 引用）
    │   └── (背包/词条/商店示例工程已移出 → 见仓库根 _vendor/inventory_pack/)
    ├── data/
    │   ├── combat/balance.json
    │   ├── hediffs/  weapons/  units/
    │   └── ui/
    ├── scenes/
    │   ├── ui/                ← 欢迎页 / 首页 / 存档页 / 设置页
    │   └── battle/            ← battle_3v3.tscn（战斗演示）/ tilemap_lab.tscn（手绘实验）
    └── tests/                 ← headless 断言套件（74 个套件 / 4,733 项断言）
```

### 放文件的判断顺序

1. 它**依赖别人吗**？完全不依赖 → `shared/`
2. 它是**公式或数据容器**吗？是 → `systems/combat/`
3. 它**持有可变状态**或**调别人**吗？是 → `core/`
4. 它**画东西**或**等玩家**吗？是 → `ui/` 或未来的 `scenes/battle/`

> 反例：`attack_resolver.gd` 看起来像 combat，但它需要 `UnitState`，所以放 `core/`。
> 判据是「依赖方向」，不是「名字像什么」。

---

## 2. 命名

### 2.1 文件

| 类别 | 规则 | 例 |
|---|---|---|
| 类 | `snake_case.gd`，与 `class_name` 的 snake 形式一致 | `class_name CombatLineOfSight` → `combat_line_of_sight.gd` |
| 测试 | `test_<主题>.gd` | `test_battle_session.gd` |
| 数据 | `snake_case.json` | `balance.json`、`bow_01.json` |
| 单位配置 | **一个角色一份** `data/units/<英文名>.json`；不要让多个单位共用同一份 config（否则改一个人会改到全队） | `layla.json`、`linnea.json` |
| 索引 | `_index.json` | `data/hediffs/_index.json` |

### 2.2 类名（`class_name`）

- **必须 PascalCase**，且**全局唯一**
- **加模块前缀以避免与 addons 冲突**：
  - `Combat*` — 战斗公式与子模块（`CombatEvasion` / `CombatShield` / `CombatLineOfSight` / `CombatTargeting`）
  - `Battle*` — 行动栈与编排（`BattleAction` / `BattleDirector` / `BattleSession` / `BattleEvent`）
  - 无前缀用于 core 的状态所有者（`GridState` / `UnitState` / `TurnManager`）

> **血泪教训**：`class_name LineOfSight` 与 `addons/ai_perception` 撞名，导致整个项目
> 解析失败。新增 `class_name` 前**必须先全项目搜一遍**：
> ```powershell
> Select-String -Path (Get-ChildItem -Recurse game -Filter *.gd) -Pattern 'class_name\s+YourName\s*$'
> ```

### 2.3 标识符

| 类别 | 规则 | 例 |
|---|---|---|
| 类 / 枚举类型 | PascalCase | `TurnManager`、`CellKind.Type` |
| 函数 / 变量 / 字段 | snake_case | `apply_damage`、`armor_snapshot` |
| 私有字段 | 前缀 `_` | `_order`、`_pending_wait` |
| 真常量（`const`） | SCREAMING_SNAKE | `DEFAULT_MAX_NESTING`、`FIELD_UNIT_ID` |
| 可配「常量」（会从 JSON 读） | 不用 const，用带默认值的字段 | `var full_ap: int = 2` |
| 枚举成员 | SCREAMING_SNAKE | `InterruptContext.Point.MOVE_TILE` |
| 信号 | snake_case 过去式 | `unit_moved` |
| 内部类 | PascalCase，放在使用它的文件里 | `OverwatchModule.OverwatchAttackAction` |

### 2.4 拒绝码（`rejected_reason`）

固定小写下划线字符串，作为机器可读的原因：

```
no_weapon / attacker_inactive / target_invalid / no_line_of_sight /
out_of_range / no_ammo / no_ap
```

---

## 3. 代码风格

### 3.1 类型标注尽量完整

```gdscript
# ✅
var hp: int = 100
func take_damage(amount: int) -> void:
var order: Array[int] = []

# ❌
var hp = 100
func take_damage(amount):
```

- **禁止 Godot 3 写法**：`export var` / `onready var`
- 用 `@export` / `@onready`（Godot 4）

### 3.2 纯函数优先

公式层一律 `static func`，只接受具名参数，返回结果，**不读文件、不持有状态**。

```gdscript
# ✅
static func total_evasion(defense: float, cover_bonus: float, defense_pen: float,
                         softness: float, ev_min: float, ev_max: float) -> float:
    ...

# ❌ 公式里偷偷读配置
static func total_evasion(defense: float) -> float:
    var cfg = ConfigLoader.read_json("...")   # 不要
```

### 3.3 不要用 `Dictionary` 在系统间传数据

`AGENTS.md §8.2` 的硬性要求。三种合法替代：

1. **具名参数**
2. **自定义类**（推荐：`AttackResolver.VolleyResult`、`UnitState.DamageOutcome`、`ApEconomy.Cost`）
3. **同模块内**、字段已在文档里列明的 `Dictionary`（如 `TurnOrder` 的条目）

### 3.4 用 `Callable` 注入查询，避免反向依赖

这是 `combat/` 能不依赖 `core/` 的关键手法：

```gdscript
# combat/targeting.gd —— 不认识 GridState
static func can_be_targeted(attacker_cell, target_cell,
                            cell_kind_of: Callable, target_is_exposed: bool) -> bool

# 调用方（core）
CombatTargeting.can_be_targeted(a, b, Callable(grid, "cell_kind_at"), false)
```

### 3.5 状态修改只走所有者

```gdscript
# ✅
unit.apply_damage(12.0)
grid.place_unit(id, cell)

# ❌ 直接改字段
unit._hp -= 12
```

### 3.6 先校验后扣减

```gdscript
# ✅
if not ApEconomy.can_purchase(unit.get_ap(), cost):
    _reject("no_ap")
    return
unit.spend_ap(cost)

# ❌
unit.set_ap(unit.get_ap() - 2)
if unit.get_ap() < 0: ...
```

### 3.7 「一份状态，一个真相」

布尔状态**优先由已有数据推导**，不另存一份：

```gdscript
# ✅ 蹲伏由 Hediff 存在性推导
func is_crouched() -> bool:
    for hediff in _hediffs:
        if hediff.definition.grants_crouch:
            return true
    return false

# ❌ 另存 _is_crouched，与 Hediff 可能不同步
```

### 3.8 数值保护

浮点比较用 ε；取整前先 snap：

```gdscript
const SNAP_STEP: float = 0.000001

func get_final_int(attr: String) -> int:
    return int(floor(snappedf(get_final(attr), SNAP_STEP)))
```

> `100 × 1.15` 在 IEEE754 下是 `114.99999999999999`，不 snap 会 floor 成 121 而不是 122。

### 3.9 序列化

- 键用 `snake_case`，与字段名一致
- `Vector2i` 拆成 `[x, y]`
- **64 位整数存字符串**（JSON 的 double 存不下 uint64）
- 载入时外部定义用 `Callable` 查找（`definition_lookup`），不把定义整份塞进存档

### 3.10 注释

- **代码标识符用英文，注释用中文**
- 注释写「**为什么**」，不写「是什么」。特别是**踩过的坑必须留注释**：

```gdscript
# 必须先开放插入点、再弹栈：否则「已完成行动 -> 插入新行动」会变成 1:1 替换，
# 嵌套深度永远不增长，深度上限形同虚设。
```

- 每个脚本顶部有一段 docstring，写明：作用 / 依据 / 不做什么

---

## 4. Godot 节点组织约定

> 战斗场景**已落地最小可用版**（`scenes/battle/battle_3v3.tscn`，AI 对 AI 自动演示），
> 玩家操作的 UI 在其上扩展，拆解见 [战斗部分专题/TASKS_BATTLE.md](../战斗部分专题/TASKS_BATTLE.md)。
> 以下是本阶段已确定、后续必须遵守的约定。

### 4.1 谁拥有状态

| 状态 | 所有者 | 是 Node 吗 |
|---|---|---|
| 棋盘格子与占用 | `GridState` | **否**（`RefCounted`） |
| 单位 HP/AP/WILL/Hediff | `UnitState` | **否**（`RefCounted`） |
| 回合与行动轴 | `TurnManager` | **否** |
| 行动栈 | `BattleDirector` | **否** |
| 战斗事件队列 | `BattleSession` | **否** |

**所有战斗状态都在 `RefCounted` 里，Node 只负责画面。**
`AGENTS.md §3.1`：不要把 Node 当数据容器。

### 4.2 未来的场景树形状（约定）

```
BattleScene (Node2D)
├── BoardView            # 画格子、掩体、高亮；只读 GridState
├── UnitViewLayer        # 每个单位一个 UnitView（Node2D），只读 UnitState
├── FxLayer              # 子弹、命中、死亡特效
├── BubbleLayer          # 台词气泡（叙事系统）
└── BattleHUD (CanvasLayer)
    ├── ActionPanel      # 技能栏（含「结束回合」「等待」）
    ├── UnitInfoPanel
    └── TurnOrderBar
```

规则：
1. **View 只读逻辑状态**，从不反向写
2. View 与逻辑之间只有两条通道：读状态、消费 `BattleEvent`
3. **禁止** `get_node("../../XXX")` 跨层寻址（`AGENTS.md §8.4`）——
   用 `@export` 显式指定，或通过 `BattleEvent` 通信
4. 表现层的驱动循环 `await` 动画，**逻辑层的 `advance()` 同步返回**

### 4.3 组名常量

若需要按组查找（尽量少用），组名必须集中定义为常量：

```gdscript
const GROUP_UNIT_VIEW: String = "unit_view"
```

---

## 5. 测试约定

### 5.1 结构

```gdscript
extends SceneTree

const Target = preload("res://scripts/.../xxx.gd")

var _checks: int = 0
var _failures: int = 0

func _initialize() -> void:
    print("=== 主题 ===")
    _test_xxx()
    print("检查 %d 项，失败 %d 项" % [_checks, _failures])
    quit(1 if _failures > 0 else 0)
```

### 5.2 断言辅助

```gdscript
func _expect(label: String, actual: float, expected: float) -> void   # 浮点，带 ε
func _check(label: String, condition: bool) -> void                   # 布尔
```

**标签用中文描述输入 → 期望输出**，例：`"DEF 40 - 20%穿透 -> 30%"`。

### 5.3 期望值从哪来

**优先用 `doc/战棋战斗机制.md` 的原文数字**，这样测试同时验证了「代码符合设计文档」：

```gdscript
# 文档原文：DEF 10/20/30/40 -> 20%/33%/43%/50%
_expect("DEF 40 -> 50%", Evasion.defense_evasion(40.0, 40.0), 0.50)
```

### 5.4 禁止「假通过」

写完断言要检查**断言真的能失败**。已经踩过的坑：
- 用越界坐标 `set_cell_kind((9,9))` 被拒绝，但断言仍然「通过」
- 直接把被测函数返回值传给 `_check`，忘了取反

> 规则：**每个「应当失败」的断言必须有对应的「应当成功」的对照断言**。

---

### 5.5 两种测试风格（按被测模块是否引用 Autoload 选择）

| 风格 | 适用 | 运行方式 |
|---|---|---|
| **脚本测试**（`extends SceneTree`） | 不引用 Autoload 标识符的模块（绝大多数战斗/公式测试） | `godot --headless --path game -s res://tests/test_x.gd` |
| **场景测试**（`extends Node` + 同名 `.tscn`） | **引用 Autoload 标识符**的模块 | `godot --headless --path game --quit-after 900 res://tests/x.tscn` |

> 目前项目**没有**场景测试（唯一一个随示例包移出了）。保留这条约定是为了下次遇到时不再踩坑。

> **必须记住的约束**：`-s` 脚本模式下 **Autoload 的全局标识符在解析期不可见**。
> 任何 `InventorySystem.xxx()` 这种代码，在 `-s` 测试里会直接
> `Compile Error: Identifier not found: InventorySystem`，连带把依赖它的被测脚本全部拖垮。
> 例：`tests/test_inventory_quantity_flow.gd` 必须是**场景测试**（配 `tests/inventory_quantity_flow.tscn`）。
> 场景测试脚本在 `_ready()` 末尾用 `get_tree().quit(1 if _failures > 0 else 0)` 收尾。

## 6. 数据文件约定

- JSON 顶层可以有 `_comment` 字段说明用途
- 单位配置**三层属性全部显式写出**，不依赖隐式默认值

```json
{
  "id": "layla",
  "level1": { "HP": 90, "SPEED": 5, "SHOOT": 0.95, "STRIKE": 0.55, "WILL": 40, "MOTIVE": 110 },
  "level2": { "DEF": 3, "SHOOT_DIM": 0.0, "STRIKE_DIM": 0.0, "ARMOR": 0,
              "SHIELD": 0, "DMGMUL": 0.0, "DMGPLUS": 0 },
  "level3": { "shield_skill_cap": 45 },
  "equipment": { "main": "bow_01", "side": null, "armor": "armor_light_01" }
}
```

- 增删定义时**同步更新 `_index.json`**
- 可调数值**只放 `balance.json`**，不要散落在别的 json

---

## 7. 提交前检查清单

- [ ] 新增 `class_name` 前全项目搜过重名
- [ ] **新增/替换素材后跑 `test_asset_declarations.gd`**：没过声明表的素材会让它红（覆盖率是按目录扫的）
- [ ] **改地图语义只改 `data/ui/asset_declarations.json`**，不要在 `TileMapBoardBuilder` 里加贴图名分支
- [ ] **旋转类断言必须钉住多个方向**：只测「朝右 = 0 度」等于没测 —— 素材的「前方」是朝上还是朝右，
      要实测（渲染一张多方向对比图），别按直觉写；
- [ ] **新素材接入 = 素材 + 兜底 + 底片**（A-34）：先在素材缺失时跑一遍，确认界面不空白、不报错；
      细字形图标必须垫暗底，否则压在浅色地形上会糊
- [ ] **战斗结束后必须醒目地显示结果并冻结输入**（A-33）：结果走常驻横幅，任何 `_set_hud` 之前先问一句
      「战斗结束了吗」—— 否则一次点击就把结果文案顶掉
- [ ] **搬移「收尾清理」这类代码时，整段一起搬**：TECH-01 漏搬了「清探身箭头」一行，实机表现就是「探身后箭头不消失」；
      断言也要覆盖「收尾之后状态干净」，不能只断言主要动作
- [ ] 加物件到地图放**物件层**（`PropsWall` / `PropsFurniture` / `PropsPlant`，地表层只放地基），并排在 `Terrain` 之后、单位层之前；**单格孤立掩体用 `r3c0.png`，`r0c3` 是十字路口连接件**
- [ ] 依赖方向仍满足 `shared ← systems/* ← core`（没有新的反向边）
- [ ] 新状态已经指定唯一所有者
- [ ] AP/资源扣除之前有 `can_*` 校验
- [ ] 新增模块配了 headless 测试，且**期望值有意义**
- [ ] 全部 **74** 个测试套件通过（4,733 项断言）
- [ ] 拒绝/失败提示必须**说明是哪一种原因**（不能把多种情况混成一句话），否则玩家与开发者都会被误导
- [ ] 测试里摆局面要落格时，用 `tests/support/grid_place.gd`（会同步寻路缓存），不要直接 `grid.place_unit`
- [ ] 改棋盘占用**只能**走 `MoveCommit`（落格 + `pathfinder.sync_cells`）；直接 `grid.place_unit/remove_unit` 会留下过期的寻路缓存
- [ ] 断言里**不要写死数据文件里的数值**（HP/攻击力等）：从 json 读再比对，否则用户调平衡就会假红
- [ ] **表现层的几何判断必须复用逻辑层的判定集合**（红段用 `cells_between`，不要自己拿矩形求交），否则会出现「逻辑通、画面红」这种互相矛盾的反馈
- [ ] 表现层驱动推进时，**动画必须先 await 播完再继续**（否则出现「结算先到、画面后到」的瞬移感）
- [ ] 不要假设「逻辑移动一定伴随事件」：`MoveAction` 不发 `MOVED`，只有 `AiDriver` 发；推进每步都要做一次可 await 的视图对齐
- [ ] 涉及「动画先后顺序」的改动，断言必须验证**顺序**（用步骤日志），不能只断言「某个元素出现过」
- [ ] **「能不能做」的门禁必须与「怎么结算」共用同一份判定（A-37）**：凡涉及视线/距离/探身的资格判断，
      一律调 `CombatPeek.resolve_positions()` + `CombatTargeting.can_be_targeted()`，不要各写一份更简单的
      （监视触发曾经只按真实格子判，于是「探身后才可见的格子」永远打不出去，用户实机报过）
- [ ] **治疗/救援这类「点谁治谁」的交互**：先进入专用选中模式（`HEAL_TARGET`），不要在技能点击时
      直接对默认目标结算 —— 否则「治疗队友」永远做不出来，且玩家不知道自己在治谁
- [ ] **预览与执行必须用同一份代价（A-49）**：连击/免费射击等特殊代价，预览、构造、扣费三处必须是同一个对象；
      不许让预览吃默认值（例如 `all_remaining()` 在 0 AP 时会判非法）
- [ ] **影响玩家决策的状态必须上信息面板（A-48）**：连击欠账这种「AP 耗尽却还没结束」的状态，
      必须在右侧面板写明值与来源，并在用掉/切人后消失
- [ ] **事件必须有人处理（A-47）**：新增 `BattleEvent.Kind` 时必须同时加 `play_events` 分支与**断言**
      （`BattleFx.handled_kinds` 可查）；没有处理者的事件 = 静默失败
- [ ] **调参器参数以游戏 JSON 为唯一真相**：改完 `data/units/*.json` 跑 `node game/tools/sync/sync_tuner_presets.mjs` 烘入，
      再跑 `node game/tools/tests/test_pawn_tuner.mjs`（24 项，含 12 项「调参器 == 游戏 JSON」漂移守卫）
- [ ] **改移动/寻路/推进这类全局机制后，必须跑 `godot --headless --path game -s res://tools/godot_tools/verify_10_games.gd`**
      （10 局真实动画对局，50 项断言；约 4 分钟）——headless 单测通过不等于玩家点得动
- [ ] **带几何交互的工具必须有自动化测试**：调参器改完跑 `node game/tools/tests/test_pawn_tuner.mjs`，
      守「手柄登记位置 == 屏幕上画出来的位置」（2026-11-24 手柄错位 449.87px 的教训）
- [ ] **小人的武器层只由 `WeaponDefinition.sprite` 决定**，锚定头部下巴、画在最上层、不参与 1.6 格缩放（A-52）
- [ ] **全量回归只用并行脚本**（`game/tools/run_all_tests.ps1`，8 路 ≈ 16s）；禁止串行 for-each 干等（AGENTS §0.1）
- [ ] **新增关卡只写数据**（`data/battles/<level>.json` + `scenes/maps/<map>.tscn`），不 fork 场景、不改公用代码（A-51 / TASKS T-201）
- [ ] **新增回合外技能只写 `data/interrupts/*.json`**；若要改代码，先改模板（T-211~T-215）
- [ ] **严禁静默失败（A-46 / AGENTS §11）**：拒绝/拦下必须走 `Reject.warn(...)`（控制台）+ HUD 文案；
      禁止空守卫 `if cond: return` 吞掉玩家意图；新增拒绝路径必须配一条「它留下了日志」的断言
- [ ] **「能不能用」只有一个判定者、且用实时状态（A-45）**：视图只负责发信号与置灰，
      判定统一在 `BattleIntents`（`availability_of` 现算）；拒绝必须写 HUD 文案，不能只 push_warning
- [ ] **开火表现只能走 `ShotPresentation`**（A-44）：推进层不得自己拼准星/瞄准线/子弹时序
- [ ] **推进只能经 `BattleDriver.kick()`（A-43）**：任何代码不得自己 `await` 推进；
      `advance_busy` 只读，测试模拟过渡用 `driver.force_busy_for_test()`
- [ ] **容器重建只删自己建的子节点（A-42）**：别人的挂件（悔棋按钮、外部徽标…）要保留，
      并 `move_child(..., -1)` 放回末尾；删别人的节点 = 用户看得见的功能消失
- [ ] **推进循环必须单飞（A-41）**：同一时刻只允许一个 `advance`；过渡期间的「结束回合」点击要忽略，
      结束回合必须丢弃已排队意图（否则会吃掉下一个回合 / 把这一发留给别的单位）
- [ ] **回合外行动的表现步骤不看 `pacing_enabled`**（只有时长看），否则 headless 测不到表现
      （A-40：监视的 7 步里有 5 步是表现，跳了就等于没做）
- [ ] **回合外/自动行为禁止静默生效（A-39）**：触发必须有可见表现 + 可断言事件 + 与普通行动同款日志；
      **结算被拒时不吃掉资源**（那会变成「圈没了却没开火」的黑箱）
- [ ] **AI 的行为阈值必须进 `data/ai/weights.json`**（例如治疗线 50%、救援半径 8 格），
      代码里不留魔法数字；改 AI 性格 = 改配置
- [ ] **场次限用的数值只有一个真相**：次数记在 `UnitState`，UI 的可用性每次**现读**，
      不要用建按钮时的快照（否则「用了一次」要等重建技能栏才变灰）
- [ ] **多发/多段的表现必须逐发**：逻辑层要按发事件（`SHOT_RESOLVED` 一发一条），表现层逐条播；
      整次开火的总伤害事件不要再画一遍（否则「三连发 + 一个 -10」），用户 2026-11-23 实机报过这个
- [ ] 逐发/逐条飘字的断言要看**这一批**（`popup_texts()`），不要只看 `last_popup_text()` —— 多发的最后一条未必代表整次开火
- [ ] 几何/绘制类改动：headless 无法截图时，用「同一套公式光栅化成 PNG」的方式肉眼验证，别只靠断言
- [ ] 单位「离场」（撤退/撤离）时，**棋盘登记 + 寻路缓存 + 视图节点 + 原地标记**四件事一起做，漏一件就会出现「看不见还能挡路」或「那条路算不通」
- [ ] `shapes/`、`tests/support/` 这类辅助文件也要进 git（否则别人 clone 后套件跑不起来）
- [ ] 表现层引入 `await`（如动画节奏）时，必须提供一个「时长为 0 即完全同步」的开关，否则场景级测试会变成时序竞态
- [ ] 写表现层前**先看一眼素材**（本次三种头像框形状完全不同，却按通用形状硬套，导致整块白板）
- [ ] 交付战斗/交互功能时，断言必须覆盖**玩家可见层**（血条文字、箭头、HUD 文案），不能只断言逻辑值
- [ ] 涉及场景接线的改动，跑过 `test_ui_battle_scene_flow.gd`（实例化真场景 + 调 `_on_click` + 断言状态与视图）
- [ ] `--quit-after 60` 启动无脚本错误
- [ ] 若移动/重命名了脚本，跑过 `--import` 重建类缓存
- [ ] 文件超过 300 行时考虑拆分（`AGENTS.md §8.6`）

---

## 7.5 交付纪律：能手动验收的改动，必须附「手动检测卡」

用户 2026-11-21 明确要求：**凡是交付了可手动点击 / 可肉眼观察的东西，
必须同时给出「怎么操作 → 预期看到什么」，并写进对应任务的文档。**

**检测卡的固定格式**（三列 + 三段）：

```
前置：打开哪个场景 / 按哪个键 / 需要什么状态
| # | 操作 | 预期结果 |
| 1 | 点一下 X | 应该看到 Y |
反例：至少一条「这样点应该没反应」，用来证明判定真的在工作
已知边界：这一步刻意没做的（避免你测了以为坏了）
```

**三条硬要求**：
1. **必须有一条「应该失败」的反例** —— 只写正例等于没测（对应 §5.4 禁止假通过）；
2. **必须写「已知边界」** —— 没接线的东西要明说「这一步不能做」，别让用户以为坏了；
3. 检测卡要落在 `TASKS_BATTLE.md` 对应任务下，**不只发在对话里**（对话会滚走）。

## 8. 编辑器 / 工具约定

- **禁止编辑 `.godot/` 目录**
- 新增或移动脚本后，headless 运行前必须先：
  ```powershell
  & $godot --headless --path game --import
  ```
  否则会出现 `Identifier "Xxx" not declared in the current scope`（全局类缓存过期）
- **不要用 PowerShell 的 `Get-Content -Raw | Set-Content` 处理含中文的文件** ——
  会把中文写成乱码、把换行吞掉。改文件请用编辑工具。
- `addons/` 下的第三方插件**不要改**；需要改行为时在自己的脚本里包一层

---

## 8.5 小人素材与小人的约定（2026-11-23）

### 8.5.1 素材烘焙口径

| 素材来源 | 口径 | 为什么 |
|---|---|---|
| 官方素材（`ALL_CHARACTERS/`，512 画布） | **整张画布等比缩到 256，位置不动** | 512 与 256 是**同一美术空间**（同一比例尺）；逐层归一化会破坏角色自身比例 |
| AI 素材（Vodyanitsa） | 去白底 → 去水印 → **逐层归一化**到 Layla 的每层内容高 | AI 图各层是分开生成的，比例本来就不一致 |
| 头冠 | 装进 **135×110** 框等比缩放，底边 167 | Layla 头冠就是这个尺寸；按高度烘会把 Nicole 的宽檐帽撑爆 |

**衣物只能用 `<名字>_Female_{south,east,north}.png`**，不要用 `<名字>.png` —— 后者是「整身预览图」（含头与头发）。

### 8.5.2 单位 `pawn` 配置

```json
"pawn": {
  "body":   "res://assets/ui/pawns/preset/bodies/naked_female",
  "head":   "res://assets/ui/pawns/preset/heads/female/female_average_normal",
  "apparel": "res://assets/ui/pawns/game_char_body/<角色>_Female",
  "hair":   "res://assets/ui/pawns/game_char_hair/<角色>",
  "headgear": "res://assets/ui/pawns/game_char_headgear/<角色>headgear"
}
```

| 可选键 | 含义 |
|---|---|
| `show_body` | `false` = 不画通用裸体（角色衣物自带四肢时用） |
| `head_scale` | 只缩通用头部（默认 1.0） |
| `layer_order` | 覆盖层序（有的角色头发要压在衣物外） |
| `layer_fit` | `{ south: {层: {dx,dy,sx,sy}}, east: {...}, north: {...} }`；**有则完全覆盖**该层默认几何；也兼容扁平写法（三向通用） |

路径一律写「不带方向后缀」的基础路径，方向后缀由 `PawnSprite.layer_path()` 统一决定
（通用层 `_front/_side/_back`，角色层 `_south/_east/_north`，西向复用东向 + 水平翻转）。

### 8.5.3 调参页 `tools/pawn_tuner.html`

- 单文件、零依赖、`file://` 直接打开，**不进游戏包**；
- 选角色 → 选方向 → 点右侧列表选层 → 拖框平移 / 拖框外 8 个把手拉伸；
- 几何与游戏**同源**（同一锚点、同一画布口径），导出的 `layer_fit` 可 1:1 贴进单位配置；
- 包围盒表 `tools/layer_bbox.json` **内联**在页面里（`file://` 下 `fetch` 本地 JSON 会被拦）；
  新增/替换素材后要重新生成并贴回页面。

---

## 9. 本轮新增约定（2026-11-21 14:52 快照）

### 9.1 表现层目录 `scripts/ui/battle/`（TECH-01 之后：场景 = facade + 地图级通用组件）

| 文件 | 只做一件事 |
|---|---|
| `tilemap_board_builder.gd` | TileMapLayer → GridState（一次性读取） |
| `unit_view.gd` | 画一个单位（只读 `UnitState`） |
| `battle_flow.gd` | 表现层推进循环（**唯一允许 await 的层**） |
| `battle_3v3_scene.gd` | 场景装配 + 事件播放 |
| `battle_hud.gd` | HUD 建与刷新（三栏 / 行动轴 / 横幅 / 技能栏 / 悔棋按钮） |
| `battle_unit_views.gd` | 单位视图 + 位置同步 + 离场与 `>>` 标记 |
| `battle_board_presenter.gd` | 选中 / 范围 / 瞄准线 / 探身箭头 |
| `battle_presenter.gd` | 推进循环 + 事件播放 + 开火时间轴（await 集中点） |
| `battle_intents.gd` | 玩家意图 → `BattleAction`（含输入路由、技能分发、协助撤退） |
| `battle_undo_controller.gd` | 悔棋 |

**组件协作约定（TECH-01 定下）**：
1. 组件之间**不互相引用类型**（避免解析环）；需要别的组件的复合动作时，调**宿主的同名 facade**
   （`host._clear_selection()` / `host._advance_until_player_turn()` / `host.move_range`）。
2. 组件按 `setup(...)` 注入**逻辑对象**（`BattleSession` / `GridState` / `BattleScenario` …），
   而**表现层可变参数**（`pacing_enabled` / `*_seconds` / `presentation_log` / `advance_busy` / `_pending_enemy_*`）
   **留在宿主上、每次现读现写** —— 于是测试中途改这些参数立刻生效，不需要重挂组件。
3. 场景**保留同名 facade**（`_on_click` / `can_undo` / `presentation_log` …）给场景级测试用；
   改 facade 的签名等于改测试契约 —— 先改测试，再改 facade。

规则：
- 这些脚本**可以**依赖 `core/` / `systems/`；反过来绝对不行（§8.1）。
- 视图脚本**只读**逻辑状态，改状态一律调所有者方法。
- 场景里**不写死节点路径字符串**：用 `@export var xxx_path: NodePath` + `_ready` 里 `get_node_or_null`。

### 9.2 地形与贴图的像素约定

| 项 | 值 |
|---|---|
| 棋盘格 | **32×32 像素** |
| 地表材质图片 | **32×32 像素**（压到与格子同尺寸，1:1 无缩放） |
| 多格障碍 | 处理后尺寸必须是 **32 的整数倍**，且**占格数要显式声明**（32×64=1×2、**32×96=1×3**、96×32=3×1、64×64=2×2）；声明只放在数据表里，见 **A-31** / TASKS_BATTLE §3.4 |
| 切块命名 | 多格素材切成单格：`<原名>_r{行}c{列}.png`（行列从 0 起、行优先），与 wall 切图的 `r{r}c{c}` 同一口径 |
| 大 region 的 tile | **Godot 默认把比格大的图「居中」画在格上**；`texture_origin` 的生效方式是 **draw = base − origin**（想上移就写正数）。树的 `(0,16)` 就是这么量出来的 |
| TileSet `tile_size` | 32×32 |
| AtlasSource `texture_region_size` | 与**你要的那一格**在图上的尺寸一致 |
| TileMapLayer `Texture Filter` | 需求锐利时设 **Nearest** |

> **贴图自带重复图案时**（一张图里排着多块砖）：`region` 要填**单块砖的尺寸**；
> 填整张图等于把几十块砖压进一格 —— 用户看到的就是「反复循环的图案」。

### 9.3 认地形/物件靠「声明表」，不靠 source 名字 / id 序号

`TileSet` 在 4.7 里没有 `get_source_name()`；同时 `TileMapBoardBuilder` **不允许**按贴图名写死分支
（AGENTS §8.6）。唯一真相是 `data/ui/asset_declarations.json`（A-31 落地）：

```
assets/ui/tiles/*.png                → ground                 / OPEN              1×1
assets/ui/furniture/*.png            → half_cover             / PASSABLE_COVER    按图尺寸（1×1 … 3×1）
assets/ui/wall/{machinery,rock,…}/*  → full_cover             / IMPASSABLE_COVER  1×1
assets/ui/wall/rockflecked_atlas_m/* → lava_wall              / BLOCKER           1×1
assets/ui/wall/sandbags_atlas/*      → half_cover             / PASSABLE_COVER    1×1
assets/ui/plant/*.png（32×32）        → decor                  / OPEN              1×1
assets/ui/plant/*.png（64×64 树）     → full_cover             / IMPASSABLE_COVER  1×1 + 向上溢出 1 格
```

改地图语义**只改这张表**；`shared/asset_declarations.gd` 只吃 Dictionary/String（零出边）。
认不出时按 id 序号（0..3）兜底，重排 source 顺序也不会错。

### 9.4 Godot 4.7 的 API 坑（写代码前先看这里）

| 坑 | 正确做法 |
|---|---|
| `TileSet.get_source_id_list()` 不存在 | `get_source_count()` + `get_source_id(i)` |
| `TileSet.get_source_name()` 不存在 | 走**声明表**（贴图路径 → 类型/占格，见 9.3） |
| `@export var x: Node 类型` 不自动解析 NodePath | 改成 `NodePath` 导出 + `get_node_or_null` |
| typed `Array` 参数不能默认 `null` | 用 `= []` 并在函数内处理空数组 |
| 手写 `.tres` 写死 `uid://` | **只写路径**：`[ext_resource type="Texture2D" path="res://..."]` |
| `ext_resource` 写了 uid 但 uid 缓存失配 | **整个 `.tres` 解析失败**，而且 `-s` 脚本里 `load()` **只返回 null、不打印原因** → 必须看 `--import` 的输出才有真相（报错形如 `Can't load cached ext-resource id: uid://...`）。今天为这个排查了三轮，结论就是「生成 .tres 只写路径」 |

### 9.5 生成 / 修改资源文件的纪律

- 手工写 `.tres` 时**不要**写 `sources/N/name`（4.7 无此属性）。
- 编辑器打开着某个资源时，**别在磁盘上改同一个文件**：编辑器会用内存副本覆盖（本轮踩过两次）。
  正确顺序：关掉该标签 → 改磁盘 → 重载项目。
- **改 `.tres` 要「通过编辑器写」**：用 `filesystem_manage(op="write_text")` 而不是直接写磁盘。
  2026-11-22 实测：直接重写 `battle_tileset.tres` 后，编辑器随后用内存副本把它**盖回 4 个源**，
  而 headless 测试读磁盘所以照样通过 —— 症状是「测试绿、编辑器里没有」这种最难查的错。
- 编辑器保存场景时会给引用的资源补 uid：**场景里出现 `uid://` 就必须让磁盘上的 `.tres` 头部也有同一个 uid**，
  否则 `test_resource_refs` 会判「uid 与磁盘真相不一致」。
- 每批改动**验证通过才提交**；生成 `.tres` 一律路径引用，避免 UID 失配（一次就报了 156 个错）。

### 9.6 表现层也要有 headless 测试

适配器（如 `TileMapBoardBuilder`）可以在测试里**用代码构造 `TileMapLayer`**：
```gdscript
var layer := TileMapLayer.new()
layer.tile_set = load("res://assets/tiles/battle_tileset.tres")
layer.set_cell(Vector2i(0, 0), 0, Vector2i(0, 0))
var grid := TileMapBoardBuilder.build(layer)
```
覆盖：尺寸、四种地形映射、负坐标平移、未画格子、空图。

---

## 2026-11-25 新增约定

1. **编辑器类工具必须有真浏览器测试**：`tools/test_map_editor_dom.mjs` 用 Edge headless + CDP 驱动真实点击/拖拽，
   断言文档模型与导出结果；只测纯逻辑（`editor_core`）不够。
2. **生成物不手改**：`tools/map_editor.html`、`data/mapgen/asset_index.json`、`furniture_catalog.json`、`editor_assets.json`
   都是生成物；改模板/核心后必须重新 `node build_map_editor.mjs` / `node sync_*.mjs`。
3. **跨语言夹具**：编辑器导出的地图 JSON 落到 `game/tests/fixtures/editor_map.json`，由 Godot `test_map_import` 直接载入断言，
   保证两边格式不漂移。
4. **单格 vs 多格**：树逻辑 1 格（视觉 2×2）；家具按行列还原；门统一 32×32；草/碎石成簇 3~7 格。
5. **文档只增不删**：删除任何 `doc/` 下的文件都必须由用户明确要求、单独提交、提交信息写明原因；
   平时用 `node game/tools/tests/test_doc_integrity.mjs` 检查（关键文档 + README 引用 + 阶段快照完整性）。

---

## 2026-11-26 新增约定

1. 编辑器数据全部来自文件：单位 = data/units/*.json、底图 = data/maps/*.json、名册 = data/mapgen/unit_roster.json；改完跑 watch_map_editor.mjs 或 sync+build。
2. 导入地图后必须断言「地形非空」——resetPainting 会清 generated，贴图异步加载需要 onload 重绘。
3. 玩家可点的控件必须有真实命中层（透明 Button 覆盖），测试不能只调内部方法；真机鼠标验证记录 hovered 节点路径。
4. 立绘覆盖层右边界固定贴侧栏，收起时宽度低于 2px 直接隐藏，避免 1px 边框闪成竖线。
5. 数字同步口径：套件/断言、工具测试、代码行数（全行，含空行）、资产数、场景数、JSON 数。

---

## 2026-11-26 深夜补充（core 精简与守卫）

1. **行数口径**：一律按 LF 全行（含空行）统计；2026-11-26 之前的 Get-Content 统计偏小，旧数字只作历史，现状以 README/本快照为准。
2. **移动带 class_name 的脚本**：先 `git mv` + 同步 `.gd.uid`，更新所有 preload 路径，然后让编辑器文件系统重新扫描，再跑 headless 测试；否则全局类缓存指向旧路径，会出现成片假红。
3. **行为等价验证**：重构前后各跑 `tools/flow_snapshot.gd`（10 局 3v3，固定 seed 序列），compare 必须 61 项全绿；基线文件 `tests/fixtures/battle_flow_10.json` 随代码提交。
4. **新增逻辑文件必须有测试**：架构守卫以 `architecture_baseline.txt` 为界检查 tests/*.gd 引用；没有测试就先补测试再提交。
5. **守卫是告警不是借口**：core 粒度超限会 WARN，允许暂时存在，但必须在下一次触碰该模块时优先拆分；不允许新增 >400 行的 core 文件。