# SAVE_SYSTEM — 存档系统设计

> 目标：玩家可以「随时停、随时续」，且续回来**就是那一手**——不是回到关卡开头。

## 1. 组件与所有权

| 组件 | 职责 | 文件 |
|---|---|---|
| `SaveData` | 一份存档里有什么 + 校验（版本/字段） | `scripts/systems/save/save_data.gd` |
| `SaveStore` | 槽位读写（原子写、坏档跳过、列表） | `scripts/systems/save/save_store.gd` |
| `CampaignProgress` | 通关/解锁（唯一写入入口） | `scripts/systems/save/campaign_progress.gd` |
| `SaveService`（Autoload `Save`） | **存档状态唯一持有者**：启动读档、把 UI 与战斗串起来 | `scripts/systems/save/save_service.gd` |
| `BattleSnapshot` | 战斗局面抓取/回填 | `scripts/core/battle_snapshot.gd` |
| `TurnManager` / `BattleSession` | 回合态快照（大回合/行动轴） | `scripts/core/turn_manager.gd`、`battle_session.gd` |

页面**不再各自 new store**（否则会出现「A 页面写好了、B 页面还拿着旧数据」）；所有入口只跟 `Save` 打交道。

## 2. 磁盘布局

```text
user://saves/slot_1.json … slot_10.json     玩家存档
user://saves_headless/slot_*.json           headless（测试进程）专用，绝不覆盖玩家档
```

- 写入流程：先写 `slot_N.tmp` → 删旧档 → 改名（避免半截文件）；
- 坏档：`load_slot` 返回 null + `push_error`，`list_slots` 跳过并 `push_warning`，不会让游戏起不来。

## 3. 存档内容（schema v1）

```jsonc
{
  "version": 1,
  "slot": 3,
  "level_id": "fairy_village_01",
  "map_path": "res://data/maps/fairy_village_01.json",
  "seed": 7,
  "party": [{ "config": "alyosha", "main_weapon": "sniper_01", "cell": [4,4], … }],
  "progress": { "cleared": ["fairy_village_01"], "unlocked": ["fairy_village_02"] },
  "battle": { /* 见下，空对象 = 不在战斗中 */ },
  "updated_at": "2026-12-06T00:40:11"
}
```

战斗快照 `battle`：

| 段 | 内容 |
|---|---|
| `chapter` | 剧本章节 id（读档后从这里重播） |
| `units[]` | 每个单位：`unit_id` / `config` / `side` / `cell` / `state`（`UnitState.to_dict()`：HP、AP、WILL、护盾、Hediff、倒地及**倒地倒计时**、监视、CD、装备…） |
| `targets` | 可破坏靶子的状态 |
| `waves.director` | 已刷/已清波次、是否已启动 |
| `waves.spawner` | 每波登记的单位 id（回填时把 JSON 的字符串键转回 int） |
| `turn` | `round` / `order`（行动轴）/ `pending_wait` / `recent_units` |

## 4. 什么时候存、什么时候读

**自动存档**（战斗中）
- `BattleScene._process` 每 **180 帧**抓一次快照交给 `Save.autosave_battle()`；
- `SaveService` 内部再节流 **6 秒**；显式保存（`force=true`）不受节流限制；
- 只在「真的在打」（session 就绪、未分胜负）时存；
- **胜利**：`Save.clear_battle()` 清掉快照（再进来是打完的关卡，不是回到一半）。

**手动存档**（关卡内）
- `ESC` → 暂停菜单（等同主页菜单 + 保存/读取存档）→「保存」→ 10 个槽位面板 → 选槽位落盘；
- 保存后当前槽位切到该槽，之后自动存档写回同一槽位。

**读档**
| 入口 | 行为 |
|---|---|
| 主页「继续游戏」 | **打开存档页**（`saves.tscn`），由玩家自己挑档。2026-12-06 已撤销「直接读最近一档」的越权行为（DECISIONS 七十五）：`latest_slot()` / `resume_latest()` 已删除 |
| 存档页（主页/ESC「读取存档」） | 继续游戏页 50 个真实槽位按 5×10 全量列出（槽号、关卡/存档名、章节、时间）；另有检索、排序、行内改名、删除。点已用槽继续 |
| 关卡内「重试本章」 | 用当前章节快照从本章开头重来（与存档系统共用同一套回填） |

读档时 `SaveService.boot(slot)` 会把当前槽位切到那一格，避免「从 3 号档继续却覆盖 1 号档」。

## 5. 回填顺序（关键）

```text
BattleScene._ready
 ① 装配 scenario + grid
 ② BattleSnapshot.apply()          回填单位 / 站位 / 靶子 / 波次登记
 ③ session = scenario.make_session()   ← 这里会 begin_round：重刷 AP、重建行动轴
 ④ BattleSnapshot.restore_turn_state()  再回填 AP + 大回合数 + 行动轴
 ⑤ 有 wave 快照时**不调用** wave_spawner.start()（否则第一波会被重新刷一遍）
```

顺序错了会出三个典型的 bug（都曾经真实出现过）：
- ④ 漏了 → 读档后所有人 AP 满格，玩家能白赚一次行动；
- ⑤ 漏了 → 死掉的敌人复活 + 多出一批新敌人；
- ② 里把没落位的单位（cell = -1,-1）也写进快照 → 读档报「站位非法」并卡在报错断点。

## 6. 验证

| 套件 | 覆盖 |
|---|---|
| `test_save_service.gd`（22） | 写档 / 自动存档 / 节流 / 重开读回 / 通关解锁 / 胜利清快照 / 坏档不崩 |
| `test_save_continue.gd`（4） | 快照 → BattleRequest → 新场景恢复血量/站位/章节 |
| `test_save_mid_battle.gd`（20） | ROUND 3 存档逐项对拍；**第二波在场**（16 单位/6 尸体）再对拍 |
| `test_save_edge_states.gd`（17） | 倒地倒计时 / 对话中 / 敌方回合 / 已 spawn 章节不翻倍 |
| `test_saves_page.gd`（22） | 50 槽 5×10、页面结构/文案/素材接线、有快照去战场、无快照去选关 |
| `test_pause_menu_save.gd`（17） | ESC 开关菜单、菜单项、槽位保存、后续自动存档仍写同槽 |
| `test_home_continue.gd`（8） | 「继续游戏」→ 存档页（不再直接读最近一档）；无档也进存档页 |

真机验证（两次独立进程）：ROUND 3 / 第二波 / 倒地 / 敌方回合 / 对话中存档 → 关游戏 → 继续 →
章节、回合、行动者、单位 HP·AP·站位、波次、尸体、倒地倒计时逐项一致。

## 7. 已知行为（取舍，不是 bug）

- **对话进行中存档**：读档后**从本章开头重播台词**（单位/回合状态精确还原）。要精确续到某一句，
  需要给 `StoryRunner` 加「跳过无副作用步骤」的能力。
- **倒地倒计时**：读档后继续按回合递减（不会重置），所以读档后游戏又跑了几秒时，剩余回合数会少于存档时。


## 8. 存档管理：搜索 / 改名 / 删除（2026-12-06 新增；2026-12-25 UI 改版）

主页「继续游戏」就是存档页（`scenes/ui/saves.tscn`），页面只读 `/root/Save` 的 store / service，自带管理能力：

| 能力 | 入口（页面方法） | 实现 |
|---|---|---|
| 搜索 | `search_rows(query, sort_by)` / 搜索框 | **唯一口径** `SaveSearch.apply(rows, query, sort_by)` |
| 排序 | 两枚「按保存时间 / 按存档名」按钮（旧 `%SortOption` 下拉已退役） | `time` = 新→旧；`name` = A→Z（空名回落关卡 id）；选中态用 `geo.button.primary` |
| 改名 | 结果行「改名」→ 行内输入 + 确定/取消；`rename_slot(slot, name)` | `SaveStore.rename_slot()`（只改 name，**不动 updated_at**）；确认后才落盘 |
| 删除 | 每行「删除」按钮 `delete_slot(slot)` | `SaveStore.delete_slot()`；删到当前槽位时内存按空档重置；没有二次确认弹层 |

- 搜索命中字段：自定义存档名 / 保存时间（如 `2026-12-05`）/ 关卡 id / 章节，不区分大小写、包含匹配。
- 版面：左书脊（继续游戏 + 已使用存档 03 / 50）+ 中间 50 槽 5×10 全量可见 + 右侧检索 ledger；四边结霜复用 `ScreenFrostFrame`。
- 结果行默认显示 名字、章节与时间、继续/改名/删除；改名中切换为输入框 + 确定/取消。状态栏 `status_text()` 给出成功与失败文案。
- 失败**双通道**（AGENTS §11）：返回值 + 状态栏 + `push_warning`；空名字、不存在的槽位、坏档都走这条路。槽位读档失败也补写状态栏。
- 页面注入 `store`（测试）时直接用 `SaveSearch`，不依赖 `/root/Save`，与真实链路同一套口径。
- 口径：**继续游戏页 50 槽**；战斗内保存选择器 `SaveSlotPicker` 仍为 10 槽（未在本次改版范围内）。
- 2026-12-25 改版的实装预览见 `doc/继续游戏UI改造_实装预览.png`，尺寸/交互/素材 job 与验证记录见 `doc/继续游戏UI改造_功能拆解与素材清单.md`。

## 9. 20 局随机进度对拍实验（2026-12-06 用户验收项）

`tests/test_save_random_parity.gd`：20 局，固定种子可复现。

```
进妖精村 -> 真实推进链随机打 0`3 手 -> 0`12 个随机操作
（扣血 / 花 AP / 走位 / 击杀 / 倒地 / 清波次刷下一波 / 结束回合 / 推进若干步）
-> 抓「全套关卡状态」-> 写盘 -> 新 SaveService 实例读回（等价于关掉游戏）-> 逐项对拍
```

对拍字段：章节 / 大回合 / 当前行动者 / 行动轴（剩余）/ 等待标记 / 每个单位 `to_dict()`
（HP·AP·WILL·护盾·Hediff·倒地倒计时·监视·技能 CD·装备·被动…）+ 站位 / 尸体数 / 波次（已刷 + 登记）/ 靶子。

比较用规范化 JSON（键排序 + StringName 归一 + Vector 归数组）：存档走一遍 JSON，对象**不保留键序**，
直接 `str(dict)` 会把「键序不同」误报成状态不一致。

- 结果：**20/20 完全一致**（ROUND 1`3、尸体 0`2、倒地 0`3 都出现过）。
- 例外（用户批准）：对话中途存档允许回退到本章开头；本实验只在不处于对话的稳定状态存档，
  因此每次都必须完全一致；对话中的边界另由 `test_save_edge_states` 覆盖。

### 9.1 实验抓到的两个真 bug（已修）

1. **每次读档敌人技能 CD 白减 1 轮**：`TurnManager.begin_round()` 会 `tick_skill_cds()` 一次，
   而读档链 `BattleSnapshot.apply -> make_session -> restore_turn_state` 只补了 AP / 回合 / 行动轴。
   修法：`restore_turn_state` 在 begin_round 之后按快照 `unit.restore_skill_cds()`。
2. **计数器类型漂移**：`skill_cd` / `skill_uses` 过一遍 JSON 变成 float（5 -> 5.0）。
   修法：回填时把计数类字段压回 int（`UnitState._restore_int_fields` / `restore_skill_cds`）。

## 10. 验证（更新）

| 套件 | 覆盖 |
|---|---|
| `test_save_random_parity.gd` | **20 局随机进度存档/读档逐项对拍（20/20 一致）** |
| `test_saves_manage.gd` | 搜索（名字/时间/章节）、两种排序、改名落盘且不改保存时间、删除、失败文案 |
| `test_save_service.gd`（22） | 写档 / 自动存档 / 节流 / 重开读回 / 通关解锁 / 胜利清快照 / 坏档不崩 |
| `test_save_continue.gd`（4） | 快照 → BattleRequest → 新场景恢复血量/站位/章节 |
| `test_save_mid_battle.gd`（20） | ROUND 3 存档逐项对拍；第二波在场（16 单位/6 尸体）再对拍 |
| `test_save_edge_states.gd`（17） | 倒地倒计时 / 对话中 / 敌方回合 / 已 spawn 章节不翻倍 |
| `test_saves_page.gd`（22） | 继续游戏页 50 槽 5×10、结构/文案/素材接线、有快照去战场、无快照去选关 |
| `test_pause_menu_save.gd`（17） | ESC 开关菜单、菜单项、槽位保存、后续自动存档仍写同槽 |
| `test_home_continue.gd`（8） | 「继续游戏」→ 存档页（不再直接读最近一档）；无档也进存档页 |
| `test_save_ui_restore.gd`（24） | 读档后头像/行动轴/技能栏/信息栏立即补齐、解除遗留暂停 |
