# ARCHITECTURE — 模块边界与依赖方向（精简版）

> 更新时间：2026-11-30。当前快照目录 `doc/20261130_2251/`；详细历史见 `doc/文档历史/20281129_2227_详细/`。

## 1. 分层

~~~
表现层  ui/（hud、story_view、board_view、house_scene…）
   ↓ 只读状态 + 发意图
逻辑层  core/（GridState、UnitState、BattleSession、TurnManager、Action…）
        systems/（combat 公式、assembly 装配、campaign、script 运行时、save）
   ↓
数据层  data/（maps、units、weapons、hediffs、campaign、story、ui）
~~~

**硬规则**：`scripts/core/`、`scripts/systems/` **禁止**出现对 `scripts/ui/` 的任何引用
（类型标注 / preload / get_node 都算）。`shared/` 是数据层叶子，零依赖。

## 2. 单文件关卡（地图 = 关卡）

`data/maps/<id>.json` 同时是地图与关卡：

~~~
size / palette / layers / props / tints / door_rotations   地图
grid_size / units / waves / script / targets               关卡
~~~

- `level_id` = 地图文件基名，`BattleScene` 直接解析 `res://data/maps/<id>.json`；
- 只有文件真的带 `layers`/`size` 才当单文件地图（旧 `skirmish_3v3` 等继续走内置 TileMapLayer）；
- 编辑器导入/导出同一格式；导出保留 `rank` 与波次 `scripted`，波次单位不写 `unit_id`。

## 3. 剧本运行时

~~~
level.script ─► ScriptDefinition（校验章节/触发/动作白名单）
                 │
                 ▼
           StoryRunner（推进章节、等触发、发 action_requested）
                 │ 只认接口
                 ▼
           ScriptWorld（只读接口：位置/存活/波次/击杀/靶子/标记/对话忙闲/moved/reloaded）
                 ▲
                 │ 唯一实现
 StoryWorldAdapter（ui/battle）──► BattleSession / GridState / WaveDirector（只读）
~~~

动作执行链：`BattleStoryHost`（op→处理函数表）→ `StoryActionPort`（调 core/systems 公开 API）→ 表现（`StoryView`）。
`say` 靠 `world.dialogue_busy()` 阻塞，不 await UI。

- **已实现动作**：say / narrate / objective_set / objective_clear / set_background / camera(cells) /
  spawn_unit / move_unit / remove_unit(撤场) / enemies_leave / battle_start / scene_change / chapter_done / chapter_restart。
  未注册动作 → `push_error + Reject + HUD`，不静默。
- **已实现触发**：chapter_start / time / cell_reached / interact / press_key / wave_cleared / kill_count /
  targets_remaining / flag / weapon_fired / ap_spent_at_least / moved / reloaded / level_start。
- `weapon_fired`/`moved`/`reloaded` 是「本章内」记录，`chapter_started` 清空；`moved` 用**移动代价**上报
  （AP 差值会被回合刷新算成 0）；弹夹已满时换弹也算换过（避免教学卡死）。
- 胜负：`script.victory == "script"` 才关常规「全灭即胜」；剧本跑完交还常规判定。

## 4. 战斗关键组件

| 组件 | 位置 | 职责 |
|---|---|---|
| `BattleSession` | core | 回合/行动/事件队列/胜负唯一所有者；`advance/submit/drain_events` |
| `BattleSnapshot` | core | 失败重试的章节快照：单位/站位/靶子/波次；`capture/apply` |
| `DefenseBuffAction` / `IgniteAction` | core | 敌方防御强化 / 纵火狂动作；AI 决策在 `AiBrain` |
| `TurnManager` | core | 行动轴排序、AP 刷新、跳过 `scripted_idle` 引导 NPC |
| `TargetState` | core | 靶子（可破坏道具）唯一状态所有者：`cell→HP`、`destroyed(cell)` |
| `CombatTarget` | core | 目标适配器：UnitState / TargetState 都转成同一种目标，进入 AttackResolver |
| `CombatFireService` | core | **唯一开火入口**：单位与靶子都进同一套 AttackResolver；靶子用 guaranteed_hit profile |
| `TargetShotAction` | core | 靶子动作的薄适配器：只发行动栈事件，规则全部转调 CombatFireService |
| `AttackAction/AttackCommit` | core | 单位间 volley（命中/闪避/掩体/护盾）；公式由 AttackResolver 持有 |
| `ApEconomy` | core | AP 代价纯函数：主武器=全 AP+结束回合；副武器/换弹=1AP 不结束 |
| `CharacterSkill` | systems/skills | 从单位 JSON 读技能定义（effect 为空=未实现）；纯数据 |
| `SplitterFormula` / `SplitterAction` | systems/combat + core | 维萨戈【分裂人】两段伤害公式与动作 |
| `HediffSelfAction` | core | 给自己挂 Hediff 的通用动作（阿廖莎【精确瞄准】等） |
| `CorpseField` | core | 尸体唯一所有者：死亡原地留尸、撤场不留；`CorpseView` 只读画红叉 |
| `ControlFormula` / `ControlAction` | systems/combat + core | 沃雅妮莎心控（成功率/位阶门槛/补满/加冕） |
| `SeaSuicideAction` | core | 与海为敌：被控敌人自杀（留尸不计击杀）、刷 CD、清易伤 |
| `HeadhuntAction` / `FlailAction` | core | 维萨戈【枭首】/【颅具链枷】（尸体→头颅→段数伤害） |
| `SkillEffectLayer` | ui/battle | 技能特效播放层（帧序列 / Spine38；数据在 `data/skill_effects.json`） |
| `PassiveSkills` | systems/combat | 入场被动（双翼/起飞/免疫/以牙还牙/血脉/冬之凯风标记） |
| `TerrainTacticAction` / `HighGroundAction` / `RetaliateAction` | core | 阿廖莎地形/飞行、帕拉萨提反击 |
| `BattleHud/BattleIntents/ClickRouter` | ui/battle | HUD、意图翻译、点击路由（`Pick.INTERACT` + 注入查询） |
| `BattleStoryHost/StoryView/StoryActionPort` | ui/battle | 剧本宿主 / 表现 / 动作端口 |
| `CodexCatalog` / `CodexPage` | systems/campaign + ui | 图鉴数据装配（单位 JSON / NPC 文档）与三页签页面 |

### 4.1 单一开火入口与场景边界

```text
正式地图（data/maps/*.json）
        ↓ 只提交目标/请求
CombatFireService（core，唯一开火入口）
        ↓
CombatTarget 适配器（UnitState / TargetState）
        ↓
AttackResolver（射程/LoS/探身/掩体/命中/闪避/伤害）
   └─ 训练靶 profile: guaranteed_hit，仍共享射程/LoS/弹药
        ↓
BattleAction（事件/行动栈）
```

- 地图、场景、UI **不得**自己判断射程/LoS/命中/闪避；`TargetShotIntent` 只做 UI 预检并调用动作层 `validate()`。
- 训练靶是 `PropTarget` 的策略，不是第二套开火逻辑；必中不等于无视线。
- `scenes/battle/battle.tscn` 不默认任何测试关卡；测试必须使用 `scenes/tests/battle_3v3.tscn` 显式提供 3v3 配置。
- 禁止 `scripts/core`、`scripts/systems`、正式 UI 反向依赖 `tests/` 或测试场景。

## 5. 状态所有权（§8.3）

| 状态 | 所有者 | 修改入口 |
|---|---|---|
| 格子/单位占位/门 | `GridState` | `place_unit / clear_prop / set_door_open…` |
| 单位 HP/AP/属性/Hediff | `UnitState` | `apply_damage / spend_ap / add_hediff…` |
| 回合/阶段/胜负 | `BattleSession+TurnManager` | `advance / submit / set_victory_enabled` |
| 靶子 HP | `TargetState` | `damage(cell, n)` |
| 摄像机 | `BattleCameraController` | `focus_on / zoom_by` |
| 剧本推进 | `StoryRunner` | `start / tick / retry_chapter / skip_chapter` |
| 通关进度 | `CampaignProgress` | `mark_cleared(level_id, unlocks)` |

## 6. 场景/界面

- `scenes/battle/battle.tscn`：唯一战斗场景，入口 `level_id`；
- `scenes/battle/house.tscn` + `house_scene.gd`：尾声（背景 + StoryView + `DialogueWorld`），播完写进度回选关；
- 选关 `level_select_page.gd`：读 `CampaignProgress`，已通关徽标 / 未解锁禁用；
- 对话 UI：`chat_frame` 九宫格（角 36）、头像框直径 = 对话框高×1.6 嵌在左侧、圆形头像 `avatar_circle/`；
  **不放右侧立绘**；说话人→头像映射在 `StoryView.SPEAKER_ART`，`say.portrait` 可覆盖。
- 图鉴：`scenes/ui/codex.tscn` + `codex_page.gd`；角色 / NPC / 敌人三页签；
  数据在 `data/codex/codex.json`，文档 NPC 在 `data/codex/npc_docs.json`。

## 7. 存档与暂停菜单（2026-12）

- **存档**：`scripts/systems/save/` —— `SaveData`（内容/校验）、`SaveStore`（槽位原子写）、
  `CampaignProgress`（通关/解锁）、`SaveService`（Autoload `Save`，唯一持有者，懒启动）。
  细节见 [SAVE_SYSTEM.md](SAVE_SYSTEM.md)。
- **战斗快照**：`BattleSnapshot`（units/targets/waves/turn）+ `TurnManager.to_snapshot/restore_snapshot`；
  回填顺序：`apply`（装配后）→ `make_session` → `restore_turn_state`（AP/回合）。
- **暂停菜单**：`BattleScene` 的 `PauseLayer`（CanvasLayer 60）承载 `PauseMenu` 与 `SaveSlotPicker`；
  打开时 `get_tree().paused = true`，两者 `process_mode = ALWAYS`；ESC 在唯一输入路由最前面处理。

## 6.7 战斗表现层模块地图（2026-12-06 拆分后）

`scenes/battle/battle.tscn` 的根脚本 `battle_scene.gd` 现在是**装配器 + 转发壳**（≈900 行），
职责都搬进了 `scripts/ui/battle/` 下的协作类；公开名字保持不变，测试与 Presenter 无需感知。

| 模块 | 职责 |
|---|---|
| `battle_scene.gd` | 装配（8 个阶段）、输入路由、视图/HUD 转发壳 |
| `battle_intents.gd` | 玩家意图翻译（点击/技能/结束回合/悔棋），技能 effect 走注册表 |
| `battle_presenter.gd` / `battle_flow.gd` / `battle_driver.gd` | 表现推进链 |
| `battle_board_presenter.gd` | 棋盘反馈（范围/瞄准/悬停） |
| `battle_unit_views.gd` | 单位视图层（小人/血条/走位补间） |
| `battle_hud.gd` | HUD 装配与刷新 |
| `enemy_intent_presenter.gd` | 敌人意图图标（四个图标的唯一所有者） |
| `battle_fx_director.gd` | 持续型特效（飞行/起飞）与技能特效 |
| `battle_camera_director.gd` | 镜头调度（回合延迟/对焦/开场取景） |
| `battle_wave_presenter.gd` | 波次 HUD 与刷波刷新 |
| `battle_retry_flow.gd` | 失败重试与章节快照 |
| `battle_save_coordinator.gd` | 自动存档 / ESC 菜单 / 存档槽 |
| `battle_cinematic_controller.gd` | 演出施法、演出运行/中止、撤退区域、跳波 |
| `battle_story_wiring.gd` | 剧本端口装配与回调 |
| `../audio/bgm_player.gd` | BGM 唯一播放器（root 常驻、跨场景续播） |

单个模块都 < 300 行；红线仍是 800 行（AGENTS §8.6），后续新增能力请按这张表找归属。

## 6.8 依赖与通信口径（2026-12-06 审计）

- 依赖方向：表现 → 逻辑 → 数据；`core/` 与 `systems/` 不许出现对 `ui/` 的任何引用（审计实测 0 处）。
- 通信分两类，别混为一谈：**服务 API 调用**（表现→服务的方法调用，允许且必须单向）与
  **状态通知**（系统之间「发生了什么」只走信号/事件总线）。细则见 `CONVENTIONS.md`
  「跨系统通信的两种合法形态」。
- 事件的 payload 用具名参数或 Resource；Dictionary 只允许在字段写进文档时使用。
- 审计结果与整改清单见 `DECISIONS.md` 第六十三条。

## 6.9 音频 / BGM（2026-12-06）

- **表现层唯一所有者（全局只有一个）**：`scripts/ui/audio/bgm_player.gd`（`BgmPlayer`），
  实例挂在 `SceneTree.root` 下（分组 `bgm_player`），用 `BgmPlayer.acquire(tree)` 取用 ——
  **任何场景都不许自己 new 播放器**。换场景时同一首接着播（`already_playing` 不碰播放头）。
  `play(path)` / `play_spec({path|random})` / `stop()` / `current_path()` / `history()`；
  ogg 自动循环、0.5s 淡入、同一首与同一张随机清单都不重播、失败走 `Reject.warn` + HUD。
- **唯一入口**：剧本动作 `bgm` → `StoryActionPort.bgm_requested(spec)` → `BattleScene._on_story_bgm`。
  场景之外的代码不许直接 new `AudioStreamPlayer` 当 BGM。
- **内容**：曲目路径/随机清单写在关卡 JSON 的 `script` 里；资产放 `game/assets/audio/`
  （外部 `musics/` 只作为源目录，复制进项目再导入）。
- 首页/主页面也走同一个播放器（曲目仍来自 `data/ui/*.json` 的 `music` 字段），页面上不再有本地播放器。
- 尾声场景（`house.tscn`）同样是使用者：`bgm` 动作写在 `data/story/fairy_village_epilogue.json` 里。
- `get_playback_position()` 暴露为 `playback_seconds()`（跨场景续播的守卫/诊断用）。

## 7.0 HUD 面板不得偷走棋盘点击（2026-12-06）

- 右侧 INFO（`BattleHUD/InfoPanel`）与左下技能面板是**浮层**：透明宿主一律 `MOUSE_FILTER_IGNORE`，
  只有「实际画出来的内容」接输入。
- `BattleInfoPanel` 的滚动区按内容高度贴顶（`_fit_scroll_to_content`），
  `content_global_rect()` 是滚轮/命中判定的**唯一**矩形口径；不要再用宿主 Panel 的整条竖带。
- 守卫：`test_ui_panel_click_through`（卡片上挡、卡片下不挡）与 `test_ui_scroll_guard`。

## 7.1 存档管理（2026-12-06）

- **搜索/排序口径唯一**：`systems/save/save_search.gd`（纯函数，吃 `SaveStore.list_slots()` 的摘要数组）；
  页面注入 store 时与 `SaveService.search_slots()` 走同一个类，不会出现「页面搜到的和服务搜到的不是同一批」。
- **改名/删除**只在 `SaveStore`（磁盘唯一改口）与 `SaveService`（内存槽位唯一持有者）里；
  页面 `saves_page.gd` 只负责点按与文案，行 UI 由 `ui/saves_result_row.gd` 建（页面保持 ~300 行以内）。
- 改名不动 `updated_at`；删掉当前槽位时服务按空档重置内存数据。

## 7.2 敌人意图图标（2026-12-06 简化版）

- **只有四个图标**（~assets/ui/button/enemy_intent/~）：~move~ 移动、~shoot~ 开火（主/副/近战）、
  ~wait~ 待机、~other~ 其它一切（监视/技能/换弹/治疗/开门）。
- **只显示「下一手」**：~EnemyIntent.of_unit()~ 用 ~AiDriver.preview_inputs()~ 的同一批输入调一次
  ~AiBrain.decide()~（不提交、不改状态），所以图标 == 它真要做的那一手。
- **生命周期**：~ROUND_START~ 给所有敌人算一次；玩家回合内不变；~TURN_START~ / 每做完一手按「下一手」
  更新；~TURN_END~（或死亡/离场）清空；本大回合不在行动轴上的敌人不画（不谎报「待机」）。
- **画在哪**：~UnitView~ 的 HP 条外侧左端（边长 = 条高 × 1.2，按贴图原比例缩放，暗底提对比），
  与右侧护甲徽章对称。
- 旧的蓝/黄/红意图线、剪断、逐格对账、0.5s 自愈、~IntentOverlay~ / ~IntentStyle~ 已按用户口径整体删除。

## 8. 验证命令

~~~
cd game; powershell -NoProfile -File tools\run_all_tests.ps1   # 全量并行（189 套件/6631 断言/~93s）
node game/tools/tests/test_map_editor_dom.mjs                  # 编辑器 DOM 185 项
node game/tools/tests/test_editor_godot_e2e.mjs                # 编辑器导出 → Godot 24 项
node game/tools/tests/test_doc_integrity.mjs                   # 文档完整性
~~~

新增依赖必须在提交说明里写方向；反向边一律回退。
