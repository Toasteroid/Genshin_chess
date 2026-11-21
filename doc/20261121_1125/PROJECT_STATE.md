# PROJECT_STATE.md — 当前进度与下一步

> 快照时间：**2026-11-21**
> 工程根：`D:\Genshin_chess`
> Godot 版本：**4.7.2 stable mono**（`D:\Godot_v4.7.2-stable_mono_win64\...\Godot_v4.7.2-stable_mono_win64_console.exe`）

---

## 1. 项目一句话

**《The Silent Spring / 寂静的春天》** —— 2D 平面网格战棋，单机 PC。
视觉与交互参考 Rimworld 的棋盘信息呈现 + X-COM 的操作节奏；
叙事与战斗并重；自定义伤害/命中公式 + 简化 Hediff 系统。

---

## 2. 现在做到哪

### 2.1 已完成

| 模块 | 状态 | 说明 |
|---|---|---|
| 欢迎页 | ✅ | 24 秒滚动背景、四行开场白、雪花消散、黑边字幕、SKIP |
| 首页 | ✅ | 标题、6 个菜单项、雪花、冰晶质感的 SubBar |
| 存档页 / 设置页 | ✅ | 50 槽位、两档分辨率（2560×1440 / 1920×1080） |
| **战斗公式层** | ✅ | 命中 / 闪避 / 伤害 / 护盾 / 士气 / 碎甲，全部纯函数 + 配置驱动 |
| **棋盘与视线层** | ✅ | 格子类型、占用、Bresenham LoS、可选中性、掩体加成 |
| **属性与状态层** | ✅ | 三层属性 + 三种修饰聚合、单位状态、Hediff、可存档 RNG |
| **武器与开火结算** | ✅ | 武器定义/实例/注册表、一次开火的完整编排 |
| **行动栈与插入点** | ✅ | 回合外插入行动、反应模块化、嵌套保护 |
| **回合流转** | ✅ | 大回合 / 行动轴 / AP / 等待 / 倒地占位 / 胜负 |
| **战斗编排层** | ✅ | `BattleSession` 端到端跑通「两人互射 + 监视插队」 |
| 敌人 AI | ❌ | 未开始 |
| 战斗场景 / 棋盘可视化 | ❌ | 未开始（`scenes/` 下只有 UI 场景） |
| 叙事系统（台词气泡） | ❌ | 未开始（事件通道已就绪） |

### 2.2 硬指标

```
测试套件：11 个
断言总数：542 项，全部通过
主场景启动：--quit-after 60，exit=0，0 个脚本错误
测试代码量：2967 行
战斗脚本：37 个 / 约 3600 行（不含既有 UI 与 addons）
```

### 2.3 能做什么 / 不能做什么

**现在能**（headless，无画面）：
- 加载一场战斗（棋盘 + 若干部队 + 武器 + Hediff）
- 按 MOTIVE 排出行动轴，逐个单位行动
- 提交开火 → 走完整的命中/闪避/伤害/护甲/护盾链 → 产生事件
- 开启监视 → 敌人移动时**在敌方回合内**触发开火
- AP 经济、等待、放弃回合、自动结束回合
- 士气：受伤/倒地的目击广播、意志崩溃后的强制撤退
- 倒地无敌、倒地倒计时、撤离、胜负判定
- 全状态 JSON 往返（棋盘 / 单位 / RNG）

**现在不能**：
- 没有任何画面 —— 玩家看不到棋盘，也无法操作
- 敌人不会自己动（没有 AI，只能由测试逐动提交）
- 台词气泡无消费者
- 移动的**路径**要靠调用方算好（尚未接 `AStarGrid2D`）

---

## 3. 下一步（按顺序）

### 第 1 步：敌人 AI（简单规则版）

用户已确认「第一版 AI 可以简单一些」。目标：

- 候选行为：就近找掩体 / 优先打低血 / 最近射击 / 有 LoS 就开监视
- AI 只产出 `BattleAction` 交给 `BattleSession.submit()`，**不碰任何状态**
- `addons/ai_*`（十余个插件包）**暂不启用**

**验收方式**：headless 跑一场 3v3，双方都由 AI 驱动，输出战报（回合、行动、伤害、事件）。

### 第 2 步：战斗场景 + 棋盘可视化

- 棋盘绘制：格子、掩体、单位、倒地标记
- 交互：选中、移动范围高亮、目标选择、技能栏（含「结束回合 / 等待」）
- 表现层驱动循环：
  ```gdscript
  while session.advance() != BattleSession.State.BATTLE_OVER:
      for event in session.drain_events():
          await _play(event)
      等玩家输入 → session.submit(action)
  ```
- 可复用 `addons/grid_tactics_lite/` 的 A* 与高亮，但**棋盘状态事实来源必须是 `GridState`**

### 第 3 步：叙事系统

- 订阅 `BattleEvent.LINE_TRIGGER` 与 `UNIT_DOWNED` / `UNIT_DIED`
- 台词触发条件写在配置里（`AGENTS.md §4`）
- 气泡的停顿由表现层 `await`，**逻辑层不等**

### 第 4 步：接 `AStarGrid2D`

- 目前 `MoveAction` 的路径由调用方给，还没有寻路
- 需要：`GridState` → 同步到 `AStarGrid2D` 的 solid 格 → **改障碍后必须 `update()`**
- 必须验证：有障碍 / 无路径的场景

---

## 4. 已知约束（不要踩）

| 约束 | 出处 |
|---|---|
| 禁止在战斗流程里为某类反应写特例分支 | A-02 |
| 禁止按角色 ID 在代码里硬编码技能 | A-04 |
| 逻辑层禁止出现 `await` | A-05 |
| 公式只在 `systems/combat/`，编排在 `core/` | A-13 |
| 依赖方向只能是 `shared ← systems/* ← core` | A-12 |
| 每份可变状态只有一个所有者 | A-17 |
| 整次开火是一个原子步，多发之间不插队 | R-09 |
| AP 在**大回合**开始时刷新，不是每个单位回合 | R-29 |
| `on_overwatch` 不能在 `end_turn` 清除 | `turn_manager.gd` 注释 |
| RNG 的 seed/state 必须存字符串 | R-34 |

---

## 5. 运行与验证

```powershell
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj  = 'D:\Genshin_chess\game'

# 新增 class_name 或移动脚本后必须重建类缓存，否则会出现「Identifier not declared」
& $godot --headless --path $proj --import

# 跑单个测试
& $godot --headless --path $proj -s res://tests/test_battle_session.gd

# 跑全部 11 个
foreach ($t in @('test_combat_formulas','test_combat_rules','test_core_rules',
                 'test_grid_and_targeting','test_attributes_and_rng','test_hediff_and_unit',
                 'test_attack_resolver','test_battle_director','test_reaction_modules',
                 'test_turn_manager','test_battle_session')) {
    & $godot --headless --path $proj -s "res://tests/$t.gd" | Select-String '检查|FAIL'
}

# 验证主场景不被破坏（F5 等价）
& $godot --headless --path $proj --quit-after 60
```

> **主场景启动时会打印 `resources still in use: res://assets/audio/welcome.ogg` 与
> `ObjectDB instances leaked` 警告 —— 这是欢迎页背景音乐在 headless 下未干净释放的既有现象，
> 与战斗核心无关，不要当成回归。**
