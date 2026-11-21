# CONVENTIONS.md — 命名、目录、代码风格与节点组织

> 本文档是 `AGENTS.md` §5 / §6 / §8 在**战斗核心**上的具体化。
> 新代码若要长期维护，请先按这里的规则写，再谈实现。

---

## 1. 目录约定

```
Genshin_chess/
├── AGENTS.md                  ← 硬性规则（人写的，别改）
├── doc/                       ← 设计文档
│   ├── 战棋战斗机制.md         ← 原始设计（只读参考）
│   ├── 欢迎页与首页.md
│   └── 20261121_1125/         ← 本阶段总结（本目录）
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
    │   └── (其他：inventory / itemization / tooltip / equipment / vendor)
    ├── data/
    │   ├── combat/balance.json
    │   ├── hediffs/  weapons/  units/
    │   └── ui/
    ├── scenes/
    │   └── ui/                ← 目前只有 UI 场景，尚无战斗场景
    └── tests/                 ← headless 断言套件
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

> **战斗场景尚未实现**，以下是本轮已确定、后续必须遵守的约定。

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
- [ ] 依赖方向仍满足 `shared ← systems/* ← core`（没有新的反向边）
- [ ] 新状态已经指定唯一所有者
- [ ] AP/资源扣除之前有 `can_*` 校验
- [ ] 新增模块配了 headless 测试，且**期望值有意义**
- [ ] 全部 11 个测试套件通过
- [ ] `--quit-after 60` 启动无脚本错误
- [ ] 若移动/重命名了脚本，跑过 `--import` 重建类缓存
- [ ] 文件超过 300 行时考虑拆分（`AGENTS.md §8.6`）

---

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
