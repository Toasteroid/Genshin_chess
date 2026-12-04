# CONVENTIONS — 编码/测试/文档约定（精简版）

> 详细版（目录逐条、命名表、历史案例）见 `doc/文档历史/20281129_2227_详细/CONVENTIONS.md`。

## 1. 放文件

| 内容 | 位置 |
|---|---|
| 棋盘/回合/单位状态/战斗动作 | `scripts/core/` |
| 战斗公式（命中/伤害/闪避/Hediff/护盾） | `scripts/systems/combat/` |
| 装配（JSON → 对象） | `scripts/systems/assembly/` |
| 剧本数据/运行时 | `scripts/systems/script/`（纯逻辑，不引用 ui） |
| 存档/进度 | `scripts/systems/save/` |
| HUD/对话/点击/输入/场景 | `scripts/ui/`（`ui/battle/` 为战斗表现） |
| 纯数据 | `data/`（JSON） |

判断顺序：能放数据就不写代码；能放 `systems/` 就不放 `ui/`；能纯函数就不持有状态。

- **点击/输入只能读事件坐标**：禁止用 `get_global_mouse_position()` 判定点击；
  必须用 `InputEventMouseButton.position/global_position` 并交给 BattleScene/BattleIntents。
  这是真实像素点击驱动与玩家点击同源的硬约束。

## 2. 编码

- 类型标注尽量完整（`var hp: int` / `func f(a: int) -> void`）；禁止 Godot 3 写法（`export var`/`onready`）。
- 一个脚本一个职责；>300 行或同时管“数据+逻辑+表现”必须拆；禁止在旧函数里加 `if 特殊情况` 打补丁。
- 跨系统通信：信号或事件；系统内部才直接调用。禁止 `await` 另一系统的 UI 动画来推进逻辑。
- 状态所有权唯一：任何可变状态只有一个所有者，其它只读；所有者提供修改入口。
- 禁止脆弱寻址：不写 `get_node("../../UI/...")`；依赖通过 export/构造参数/事件注入。
- `core/`、`systems/` 禁止出现 `scripts/ui` 的任何引用（类型标注/preload/get_node）。
- GDScript 注意：`class_name` 新脚本要 `--import` 刷新缓存；静态函数里别用自身 `class_name`；
  typed 对象上不存在的成员只报 warning、运行才炸——写前先 grep 声明。

## 3. 测试（硬性）

1. **先红后绿**：写失败断言 → 跑红 → 改代码 → 交付说明“旧代码为什么红”。
2. 一个 commit 一个契约：加功能不混改共享组件；改 HUD/推进/事件必须单独提交 + 守卫。
3. 禁止静默失败：拒绝必须控制台 + HUD 双通道，测试可断言（`Reject.recent()`）。
4. 表现层断言：玩家能感知的效果断言视图/HUD，不只断言模型值。
5. 容器归属：重建只删自己创建的子节点，外部挂件 `move_child(..., -1)`。
6. 时序可测：表现步骤留 `presentation_log`；await 交错的改动要有 `pacing_enabled=true` 的测试。
7. 场景改动后先跑单套件（1–8s），再跑全量并行。

## 4. 命令与预算

| 命令 | 实测 | timeout |
|---|---|---|
| 单套件 `-s res://tests/x.gd` | 1.2s | 30s |
| 真场景套件 | 3–8s | 45s |
| 全量并行 `tools/run_all_tests.ps1` | ~30.4s（148 套件 / 5,931 断言） | 40s |
| `--import` | 6s | 60s |

- 前台 timeout ≤ 实测×2 且 ≤90s；后台用轮询（wait ≤ 实测×2）。
- wall 异常变长先查进程泄漏；**只查不杀**——禁止 `Stop-Process` 用户正在用的 Godot 编辑器，
  测试只启动独立的 headless 进程。
- 排查顺序：单套件 → 相关套件 → 全量；**禁止**串行循环跑全量。

## 5. 文档

- 当前阶段快照 = `doc/<YYYYMMDD_HHMM>/`（6 份：README/ARCHITECTURE/DECISIONS/CONVENTIONS/CHANGELOG/REGRESSIONS）。
- 当前快照：`doc/20261130_2251/`；详细历史进 `doc/文档历史/`（含 `20281129_2227_详细/`）。
- 关卡/剧本/人物/大地图专题保留在 `doc/关卡说明/`、`doc/人物技能/`、`doc/大地图部分专题/`。
- 改动行为必须同步：CHANGELOG（做了什么）+ DECISIONS（为什么）+ REGRESSIONS（坑）。

## 6. Git

- 一个 commit 一个契约；迁移类提交（重命名/删目录）要求行为零变化。
- 提交信息：`type(scope): 中文标题` + 正文（改了什么/为什么/守卫/验证数字）。
- 不提交：`.godot/`、临时截图/日志、`_fence_canvas.png`、`game/tools/tests/_editor_*.png`。
