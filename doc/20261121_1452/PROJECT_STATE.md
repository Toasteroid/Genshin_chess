# PROJECT_STATE.md — 当前进度与下一步

> 快照时间：**2026-11-21 14:52（第三轮）** · 上一轮快照：`doc/20261121_1125`（第二轮）
> 工程根：`D:\Genshin_chess`
> Godot 版本：**4.7.2 stable mono**（`D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`）
> 版本管理：**Gitee 私有仓库** `toasteroid/Genshin_Chess`；基线标签 `v0.1.0-combat-core`（542 断言状态），最新提交 `98699b7`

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
| 战斗公式层 | ✅ | 命中 / 闪避 / 伤害 / 护盾 / 士气 / 碎甲，全部纯函数 + 配置驱动 |
| 棋盘与视线层 | ✅ | 格子类型、占用、Bresenham LoS、可选中性、掩体加成 |
| 属性与状态层 | ✅ | 三层属性 + 三种修饰聚合、单位状态、Hediff、可存档 RNG |
| 武器与开火结算 | ✅ | 武器定义/实例/注册表、一次开火的完整编排 |
| 行动栈与插入点 | ✅ | 回合外插入行动、反应模块化、嵌套保护 |
| 回合流转 | ✅ | 大回合 / 行动轴 / AP / 等待 / 倒地占位 / 胜负 |
| 战斗编排层 | ✅ | `BattleSession` 端到端跑通「两人互射 + 监视插队」 |
| **寻路（AStarGrid2D）** | ✅ **第二轮** | `BattlePathfinder`：读 `GridState`、改障碍必 `update()`、倒地者不阻挡（R-16） |
| **战斗装配（配置 → 会话）** | ✅ **第二轮** | `BattleScenario` + `data/battles/skirmish_3v3.json`（3 对 3） |
| **行动经济补全** | ✅ **第二轮** | 移动 AP 三档计价真正接线（R-27）、新增通用技能 `ReloadAction` |
| **倒地倒计时** | ✅ **第二轮** | `DownedTimer`：随机 4~8 回合后死亡，边界值来自 `balance.json` |
| **敌人 AI（v1）** | ✅ **第二轮** | 能打就打 → 空弹匣换弹 → 移动到更好落点 → 开监视；只产出 `BattleAction` |
| **手绘 TileMap 地形** | ✅ **第三轮** | 用户亲手画的 16×10 地图（160 格：空地 112 / 可通过掩体 28 / 不可通过掩体 16 / 纯障碍 4）；材质压到 32×32 实现无缝 |
| **手绘地图 → 逻辑棋盘** | ✅ **第三轮** | `TileMapBoardBuilder`：TileMapLayer 一次性读成 `GridState`（按贴图文件名映射地形） |
| **战斗场景可视化（自动演示）** | ✅ **第三轮** | `scenes/battle/battle_3v3.tscn`：单位/血条/倒地/阵亡/HUD；AI 对 AI 实测 6 回合打完 |
| 玩家操作（选中/移动范围/技能栏） | ❌ | **T-002 剩余部分**，下一步就做这个 |
| 叙事系统（台词气泡） | ❌ | 未开始（事件通道已就绪） |
| 叙事系统（台词气泡） | ❌ | 未开始（事件通道已就绪） |

### 2.2 硬指标

```
测试套件：36 个（全部为 -s 脚本套件）
断言总数：1370 项，全部通过
主场景启动：--quit-after 60，exit=0，0 个脚本错误
战斗相关脚本：54 个（shared 3 / systems/combat 14 / systems/rng 1 / core 25 / core/ai 6 / ui/battle 5）
测试脚本：19 个
数据文件：14 个（combat 1 / ai 1 / battles 2 / weapons 5 / hediffs 4 / units 1）
```

> **第四轮增量（2026-11-21，战斗界面专题开工）**：
> 套件 18 → **19**（新增 `test_resource_refs` **171** 项，UI-00 资源引用守护），
> 断言 781 → **952**；新增 `scenes/battle/battle_scene_innertest.tscn`（A-28）+ `ui/battle/battle_scene_innertest.gd`；
> 素材第一批「直接放缩」产出 189 个 png 到 `game/assets/scaled/`（原图未动）。

### 2.3 能做什么 / 不能做什么

**现在能**（有画面）：
- 打开 `scenes/battle/battle_3v3.tscn` 按 F6，就能在**用户手绘的地图**上看一场 3v3（AI 对 AI）打完
- 单位以圆点+血条呈现，倒地灰化、阵亡叉号、监视环、左上 HUD 显示回合与当前单位

**现在能**（headless）：
- 从一份 JSON 场景配置装配出一场战斗（棋盘 + 双方部队 + 武器实例 + 确定性随机流）
- **双方全由 AI 驱动，自动打完一场 3v3** 并产出战报（攻击 / 移动 / 换弹 / 监视 / 伤害 / 阵亡）
- 按 MOTIVE 排出行动轴，提交开火 / 移动 / 换弹 / 监视 / 等待 / 结束回合
- 移动按 SPEED 分档扣 AP；监视在敌方回合内插队开火；士气广播；倒地随机 4~8 回合后死亡
- 寻路（AStarGrid2D）+ 无路径判定 + 倒地者不阻挡
- 全状态 JSON 往返（棋盘 / 单位 / RNG）

**现在不能**：
- 没有任何战斗画面 —— 玩家看不到棋盘，也无法操作
- 台词气泡无消费者（`LINE_TRIGGER` 事件没人听）
- 连击的「选目标再压一次」挂起流程未做（T-106）
- 治疗 / 护具加成 / 战斗中存档文件组装都还没接（T-105/T-108/T-109）

---

## 3. 下一步（按顺序）

### 第 1 步：T-002 收尾 —— 玩家操作（**下一步**）

已完成：手绘地图、地图→棋盘、3v3 自动演示（AI vs AI）。
剩下来要做的：
- 点击选中单位 → 显示移动范围（`BattlePathfinder` 已能给出可达格）→ 点击落点移动（AP 校验）
- 点击敌人 → 命中率/伤害预判（复用 `AttackResolver.preview_volley()`）→ 提交开火
- 技能栏：结束回合 / 等待 / 换弹（`ReloadAction` 已就绪）
- 表现反馈：伤害飘字、行动轴/回合条

### 第 1 步（已完成部分）：T-002 战斗场景 + 棋盘可视化

拆成两个小步：

1. **用户手动做的 TileMap 教学场景**（第一次接触 Godot，需要亲手走一遍）
   - 教程：[doc/教程_TileMap入门.md](教程_TileMap入门.md)
   - 产物：`game/assets/tiles/battle_tileset.tres` + `game/scenes/battle/tilemap_lab.tscn`
   - 目的：把 `textures/terrain/surfaces/*.png` 变成 Godot 认识的地块，供后续棋盘渲染复用
2. **正式 BattleScene**（Agent 实现）
   - 场景树（CONVENTIONS §4.2 约定）：`BoardView` / `UnitViewLayer` / `FxLayer` / `BubbleLayer` / `BattleHUD`
   - 表现层驱动循环（逻辑层不含 await）：
     ```gdscript
     while session.advance() != BattleSession.State.BATTLE_OVER:
         for event in session.drain_events():
             await _play(event)          # ← await 只在表现层
         等玩家/AI 输入 → session.submit(action)
     ```
   - 交互：选中、移动范围高亮、目标选择、技能栏（含「结束回合 / 等待 / 换弹」）
   - **棋盘状态事实来源必须是 `GridState`**，TileMapLayer 只是它的投影

### 第 2 步：T-003 叙事系统

- 订阅 `BattleEvent.LINE_TRIGGER` / `UNIT_DOWNED` / `UNIT_DIED`
- 台词触发条件写在配置里（AGENTS §4）
- 气泡停顿由表现层 `await`，逻辑层不等
- 届时需要决定：订阅 `BattleEvent` 队列，还是新增 `EventBus` Autoload（须在 ARCHITECTURE §7 登记）

### 第 3 步：AI v2（在 v1 跑通的基础上递进）

- 找掩体的偏好权重、换弹时机（还有子弹时该不该换）
- 连击（T-106）、副武器、`HEDIFF_TICK`/`DAMAGE_DEALT` 插入点
- 反应模块改为「角色配置 JSON + 武器装备」决定（A-04，T-103）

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
| 移动 AP 必须走 `ApEconomy.move_cost()` + 状态所有者的 `spend_ap()`（先验后扣） | R-27 / §3.4 |
| 倒地倒计时只能经 `DownedTimer` roll（不要在别处写 `4~8`） | R-15 |
| 棋盘寻路必须用 `AStarGrid2D`，改障碍后必须 `update()` | AGENTS §3.3 |
| `textures/`、`cosplay_appreal/` 是外部资源源目录，Agent 不得写入 | AGENTS §2 |

---

## 5. 运行与验证

```powershell
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj  = 'D:\Genshin_chess\game'

# 新增 class_name 或移动脚本后必须重建类缓存，否则会出现「Identifier not declared」
& $godot --headless --path $proj --import

# 跑全部 19 个套件（952 项断言）
foreach ($t in @('test_combat_formulas','test_combat_rules','test_core_rules',
                 'test_grid_and_targeting','test_attributes_and_rng','test_hediff_and_unit',
                 'test_attack_resolver','test_battle_director','test_reaction_modules',
                 'test_turn_manager','test_battle_session','test_battle_pathfinder',
                 'test_battle_scenario','test_action_costs','test_ai_brain',
                 'test_battle_ai_3v3','test_downed_timer','test_battle_board_builder',
                 'test_resource_refs')) {
    & $godot --headless --path $proj -s "res://tests/$t.gd" | Select-String '检查|FAIL'
}

# 看一场双方全 AI 的 3v3 战报
& $godot --headless --path $proj -s res://tests/test_battle_ai_3v3.gd

# 验证主场景不被破坏（F5 等价）
& $godot --headless --path $proj --quit-after 60
```

> **主场景启动时会打印 `2 resources still in use` 的警告 —— 这是欢迎页背景音乐在 headless 下
> 未干净释放的既有现象，与战斗核心无关，不要当成回归。**
>
> 项目自身**没有任何 Autoload**（示例背包包已整体移出 `game/`，ARCHITECTURE §7.2）。
