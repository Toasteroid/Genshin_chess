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
  "party": [{ "config": "alyosha", "main_weapon": "standard_rifle", "cell": [4,4], … }],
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
| 主页「继续游戏」 | 直接继续**最近一次**存档（`latest_slot()` 按 updated_at）；没有存档才进存档页 |
| 存档页（主页/ESC「读取存档」） | 列出真实槽位（关卡中文名 + 章节 + 时间），点一个继续 |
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
| `test_save_service.gd`（19） | 写档 / 自动存档 / 节流 / 重开读回 / 通关解锁 / 胜利清快照 / 坏档不崩 |
| `test_save_continue.gd`（4） | 快照 → BattleRequest → 新场景恢复血量/站位/章节 |
| `test_save_mid_battle.gd`（20） | ROUND 3 存档逐项对拍；**第二波在场**（16 单位/6 尸体）再对拍 |
| `test_save_edge_states.gd`（17） | 倒地倒计时 / 对话中 / 敌方回合 / 已 spawn 章节不翻倍 |
| `test_saves_page.gd`（11） | 存档页列出真实槽位、有快照去战场、无快照去选关 |
| `test_pause_menu_save.gd`（13） | ESC 开关菜单、菜单项、槽位保存、后续自动存档仍写同槽 |
| `test_home_continue.gd`（10） | 主页快捷继续最近存档、无档回落存档页 |

真机验证（两次独立进程）：ROUND 3 / 第二波 / 倒地 / 敌方回合 / 对话中存档 → 关游戏 → 继续 →
章节、回合、行动者、单位 HP·AP·站位、波次、尸体、倒地倒计时逐项一致。

## 7. 已知行为（取舍，不是 bug）

- **对话进行中存档**：读档后**从本章开头重播台词**（单位/回合状态精确还原）。要精确续到某一句，
  需要给 `StoryRunner` 加「跳过无副作用步骤」的能力。
- **倒地倒计时**：读档后继续按回合递减（不会重置），所以读档后游戏又跑了几秒时，剩余回合数会少于存档时。
