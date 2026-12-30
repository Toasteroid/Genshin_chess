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
| `CodexCatalog` / `CodexStage` / `CodexDossier` / `CodexSkillRow` / `CodexRoster` / `CodexPage` | systems/campaign + ui | 图鉴数据装配（单位 JSON 的 `codex` 块）与三页签只读档案页 |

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

### 4.2 反应（回合外行动）的唯一触发契约（2026-12-07）

```text
技能栏「监视」→ OverwatchAction（付清 AP + 置 on_overwatch + register_reaction）
                       ↓
        BattleSession.register_reaction（**反应源的唯一所有者**）
          key = u<unit_id>|<reaction definition id>；同键 = 替换（旧模块从 director 注销）
                       ↓
        敌人移动 → MoveAction 每格开放 MOVE_TILE 插入点
                       ↓
        BattleDirector._open_insertion_point：poll 所有来源 → 一起压栈
                       ↓
        OverwatchAttackAction.step：先 resolve，**成功后才广播 OVERWATCH_TRIGGERED**
                       ↓
        表现层：准星 → 瞄准线 → 子弹 → 逐发 SHOT_RESOLVED 飘字
```

- **一个单位一条反应源**：同一 (单位, 反应定义) 只能有一个模块；重复开启 = 替换。
  只 append 的登记表会让同一个能力在同一个插入点被执行 N 次（双倍伤害 + 多条弹道）。
- **触发事件只描述已提交的行动**：结算被拒（`target_invalid` 等）时只留 `push_warning` +
  `ACTION_PERFORMED(rejected:…)`，监视保留、**零弹道**；表现层不做兜底演出。
- 新反应 = 新 `ReactionModule` 子类 + 在 `ReactionRegistry` 登记构造器；**不得**改
  `BattleDirector` / `BattleSession` 的调度流程，也不得为某个反应写特例（AGENTS §12.3）。
- 守卫：`test_overwatch_single_trigger`（26 项）、`test_overwatch_scene`、`test_reaction_modules`。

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
  数据在带 `codex` 块的单位 JSON（扫描 `data/units`），技能用 `ContentRegistry.expand_skills()` 展开；
  旧 `data/codex/codex.json` / `npc_docs.json` 与 `codex` 内容族已退役。
- 开幕：`project.godot` boot splash（Godot 官方默认启动图原图，keep 适配窗口，最短 1500ms）→
  `scenes/ui/studio_splash.tscn`（Lunar-Flare Studios U64/U65，2.6s，可跳过）→
  `scenes/ui/opening_poem.tscn`（HF-Poet + 霞鹜文楷，黑底白字十四行诗，42s，可跳过）→
  `scenes/ui/home.tscn`；全程无 BGM。旧 `welcome.tscn` / `welcome.json` / `welcome.ogg` / `welcome_bg.jpg` 退役；
  首屏/第二张/诗篇不创建也不请求 `BgmPlayer`，主页/关卡 BGM 既有逻辑不变。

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
  更新；~TURN_END~（或死亡/**离场**：撤退 / 被撤走 / 强制溃退）清空 —— 离场只删视图是不够的，
  必须同时把 `EnemyIntentPresenter.icons` 里那一项清掉，否则 `ensure_missing()`（只补缺的）
  会让这份陈旧图标永远留着。
- **不在本大回合行动轴上的敌人**（波次刚刷出来、排到下一轮）按「下一轮首次行动」预判：
  临时按满 AP 算一次再还原（不改持久状态）；**不画成「待机」骗人**。
- **画在哪**：~UnitView~ 的 HP 条外侧左端（边长 = 条高 × 1.2，按贴图原比例缩放，暗底提对比），
  与右侧护甲徽章对称。
- 实现：`EnemyIntentPresenter.refresh_all / update / clear / ensure_missing / tick`；
  守卫 `test_enemy_intent_icon`（48 项，含离场清空）。
- 旧的蓝/黄/红意图线、剪断、逐格对账、0.5s **全量重算**、~IntentOverlay~ / ~IntentStyle~ 已按用户口径整体删除。
  保留的 0.5s `tick()` 只跑 `ensure_missing()`（**只补缺的**，绝不改已有图标），与「玩家回合内不变」不冲突。

## 7.3 开火演出门禁（2026-12-07，用户报「先后两枚子弹」）

- **一份状态**：`BattleScene._fire_in_flight`（唯一写入点 `begin_fire_presentation` / `end_fire_presentation`）。
- **窗口**：从 `try_attack` / `try_target_shot` 开始，到行动**提交**（`battle_presenter._advance_impl` 里
  `submit_next()` 之后）为止 —— **不等敌方回合结束**，否则敌方回合里玩家连点单位查看都会被当成
  「上一枪还在演出中」。这段里 `on_input` / `on_click` / `on_skill_pressed` 一律**拒绝并留痕**
  （`Reject` scope「开火演出」+ HUD），因为第二次点击会再走一遍 `try_attack`：
  多飞一条弹道，而第二次行动已经是过期意图（伤害不变）。
- **兜底**：`try_attack` / `try_target_shot` 在 `_advance_until_player_turn()` 返回后也调一次 `end`
  （幂等），覆盖「战斗结束 / 提交被丢弃」这类提前返回。
- **为什么不复用 `input_locked`**：那是剧本演出的锁，所有者是 `StoryActionPort`；共用会出现两份解锁真相。
- **看门狗**：`FIRE_PRESENTATION_TIMEOUT_MS = 8000`，只在**推进循环已停下**时判泄漏并强制复位（AGENTS §9.4）。
- 守卫：`test_fire_presentation_gate`（12 项，真实鼠标事件 + 真实场景；含「敌方回合推进中点单位不被拦」）。

## 7.4 章节隔离（volume）—— 四道防线与覆盖边界

规则细节在 [`../DEVELOPMENT.md`](../DEVELOPMENT.md)；这里只记代码落点与边界。

| 防线 | 代码/数据 | 一句话 |
|---|---|---|
| 静态 | `systems/assembly/volume_audit.gd`（V2/V3/V4/V5/V6/V8/**V9**/**V10 资产归属**）、`content_validator.gd`（每文件必须 `volume`）、`tools/tests/test_architecture.mjs`（依赖方向 + 共享层禁章字面量） | 跨章引用、shared 依赖私有、未登记内容族、跨卷资产引用、共享层写死章名 → 全红 |
| 数据 | `systems/assembly/volume_fingerprint.gd`、`systems/script/story_digest.gd`、`tools/godot_tools/volume_digest.gd`、`tests/fixtures/volume_fingerprints.json`、`volume_digest.json` | 每章指纹（内容 + **引用资产字节** + **全局共享数据** + 内容族索引）与每章 digest（真实地图 3 局自动对局 **+ 剧本控制流**：章节/动作/等待/SKIP 补跑） |
| 运行时 | `systems/assembly/volume_scope.gd` + `BattleScene._check_volume_scope` | 两层：关卡直接引用的 unit/weapon + **引用链**（单位→技能/主副武器/护甲·小道具/反应/AI profile→Hediff）；越界**拒绝开战**（HUD + `Reject` + 控制台），绝不跳过单位 |
| 流程 | `tools/check_volumes.ps1`（content/all/shared 三档）+ `data/dev/layer_matrix.json` | L0 只改本章内容 / L1 shared 内容 / L2 共享逻辑 / L3 公式，各自必跑的门禁 |

- **内容族只登记一次**：`systems/assembly/content_families.gd`。审计快照表 / 指纹 `CONTENT_KINDS` /
  校验器 `VOLUME_CONTENT_DIRS` / 运行时 `VOLUME_DIRS` / V9 目录白名单 / 全局数据排除清单**全部由它派生**，
  一致性有守卫（`test_volume_audit`）。新增一族 = 改这一张表。
- **内容族清单（10 + 全局）**：units、skills、weapons、hediffs、ai、target_profiles、equipments、reactions、maps、story
  （每文件必须显式 `volume: volN|shared`）；全局共享族 ui / fx / campaign，改动会进**每一卷**指纹；
  `data/{weapons,hediffs,equipments,reactions}/_index.json` 是加载驱动，只进 `shared` 指纹。
- **资产归属**：`data/content/asset_ownership.json`（目录前缀/通配符 → `shared` 或 `volN`）。
  一卷的自有内容只能引用「本卷 or shared」；同一资产被 ≥2 卷引用必须声明 shared（V10）。
- **覆盖边界（写清，不假装）**：画面/观感（镜头/立绘/CG/音效）仍由每章手测清单兜底；资产归属是「声明 + 使用」两级
  （未声明允许单卷使用，第二卷引用时要求声明）；真实第二关（Betegale）尚未走通全程，落地时按 DEVELOPMENT §5 八步执行。

## 8. 验证命令

~~~
cd game; powershell -NoProfile -File tools\run_all_tests.ps1   # 全量并行（214 套件/8600 断言/~100s；含 ARCH_GUARD / COMMIT_GUARD）
powershell -NoProfile -File tools\check_volumes.ps1 -Scope all  # 章节隔离门禁（审计 + 指纹 + digest）
node game/tools/tests/test_architecture.mjs                    # 架构守卫（已并入全量，单独跑用这条）
node game/tools/tests/test_map_editor_dom.mjs                  # 编辑器 DOM 185 项
node game/tools/tests/test_editor_godot_e2e.mjs                # 编辑器导出 → Godot 24 项
node game/tools/tests/test_doc_integrity.mjs                   # 文档完整性
~~~

`run_all_tests.ps1` 的正常输出形如：`ARCH_GUARD=PASS` / `COMMIT_GUARD=PASS` / `SUITES=198 TOTAL=6913 FAILSUITES=0 WALL=86s` / `SMOKE_EXIT=0`。

新增依赖必须在提交说明里写方向；反向边一律回退。


## 9. 多格单位 / 多格 BOSS / 特殊部位 BOSS —— 接口契约（2026-12-29 用户指令，**预留、尚未实现**）

> 用户已定的未来开发方向：**多格我方单位、多格敌方单位、多格 BOSS、具有特殊部位的 BOSS**（多格 BOSS 的部分格子是特殊部位，瞄准并伤害这些格子会触发 BOSS 的效果）。
> 本章只写**接口契约**（数据面 / 各所有者 / 调用口 / 不变量），不写实现。实现时按 §15.2 superset 规则落在现有模型上，**不许另起平行系统**。
> 当前代码是「1 单位 = 1 格」（`GridState.get_cell_of(unit_id) -> Vector2i`、`get_occupant(cell) -> int`），下面每条都是它到多格的**唯一扩展点**。

### 9.1 术语与不变量

- **footprint（占格集合）**：单位占据的 `Array[Vector2i]`；1×1 单位 = `[get_cell_of(id)]`（现有语义的退化情形）。
- **anchor（锚点）**：footprint 里的一格，**保持 `GridState.get_cell_of(unit_id)` 的返回值语义 = 锚点**（所有「单位站哪儿」的老调用点先继续可用）。
- **part（部位）**：BOSS 专属，`{id, cells（相对锚点的偏移数组）, hp, hp_max, effects}`；**parts 的 cells ∪ 本体格 = footprint，且互不重叠**。
- 不变量：① 同格只能有一个占用（§14 登记行继续成立：多格也要保证 footprint 之间不重叠）；② footprint 任何一格 `get_occupant(cell)` 都返回该 unit_id；③ 锚点必须在 footprint 内；④ 部位伤害只经 `UnitState` 写入口。

### 9.2 数据面（unit JSON，新增、缺省即 1×1）

```json
"footprint": {"cells": [[0,0],[1,0],[0,1],[1,1]]},          // 相对锚点；缺省 [[0,0]]
"parts": [{"id": "core", "cells": [[1,1]], "hp": 40, "hp_max": 40,
           "on_damaged": [{"effect": "…", "params": {…}}]}]
```

- 属于 §12.3「单位私用内容」：**只声明数据**，效果走公用效果表（与 `skill_effects` / `reactions` 同思路，别在 BOSS 脚本里写公式）。
- **ARCH_GUARD 11f 已落（第 21 轮）**：`footprint.cells` 必须含锚点 `[0,0]`；`parts[].cells` 不许占锚点、不许越出 footprint；`id` 唯一非空；`0 < hp <= hp_max`（先红后绿：探针坏 3 项 → 删探针后 19 项 0 失败）。

### 9.3 各所有者的接口（全部是**现有类上的新增方法**，不新建类）

| 所有者 | 现在（1×1） | 新增接口（多格） | 不变量 / 备注 |
|---|---|---|---|
| `GridState` | `get_cell_of(id)->Vector2i`、`get_occupant(cell)->int`、`place_unit(id, cell)`、`remove_unit(id)`、`is_walkable_for(cell, mover, cb)` | `get_cells_of(id) -> Array[Vector2i]`（1×1 返回 `[get_cell_of(id)]`）、`set_footprint(id, cells)`、`place_unit(id, cell, cells = []) -> bool`（落位失败返回 false，§14） | `get_cell_of` 仍是**锚点**；`get_occupant` 对 footprint 任意格都返回 unit_id；`is_walkable_for` 用「mover 若多格」的占用口径（先按 mover 当前 footprint 平移判定） |
| `UnitState` | `_hp / _shield / apply_damage(amount)`、`to_dict/load_from_dict` | **已落（第 24 轮）**：`_setup_parts(config)` 读 `parts[]`、**`part_at_offset(offset: Vector2i) -> Dictionary`**（口径 = 命中格 − 锚点；无部位 {}）、`parts_state() -> Array`（真实快照）。**待做**：`part_hp(part_id)`、`apply_part_damage(part_id, amount) -> DamageOutcome`、`footprint_cells()`、部位 hp 进 `UnitSerializer` | **唯一写入口**：部位伤害 → 部位 hp（`UnitState` 里存，随 `to_dict` 存档 → **序列化字段加进 `UnitSerializer`**）；部位 hp 归零的效果走 9.4；本体 HP 扣到 0 的既有规则不变 |
| `CombatTarget` | 目标 = 单位（整只） | **已落（第 19/24 轮）**：`hit_cell` / `part_id` 只读字段；`for_unit(p_unit, p_override, p_hit_cell, p_anchor_cell)` 给 anchor + hit_cell 时用 `part_at_offset(hit_cell − anchor)` 解析 part_id；老签名（<=2 个可选参）保持可用 | 一个目标 = (单位, 命中格)；**不是第二套开火链**：仍进 `AttackResolver` |
| `AttackResolver` | 吃 `defender_cell = get_cell_of(defender)` 算 LoS/掩体/命中 | **已落**：aim_cell / ShotResult.part_id（第 22 轮）、aim_cell 作为 LoS/掩体/距离的防守方格（第 23 轮，x<0 仍用 defender_cell）；**待做**：伤害转 `apply_part_damage`（部位 hp 归集） | 掩体等规则不改（格子口径已支持任意格）；`preview_volley` 同签名扩展，UI 只读 |
| `AreaStrikeCastAction / AreaStrikeAction / AreaStrikeFormula` | 以「中心格」的 3×3 / 5×5 去角 | **已天然多格**：`cells_for` 已按格工作；**已落（第 20 轮）**：`AreaStrikeAction` 命中判定 = `area ∩ get_cells_of(unit_id) ≠ ∅` | 一次落弹对同一单位只结算一次（按单位循环结算，多格不重复扣血）；守卫 `test_area_strike_footprint` |
| `EnemyIntentPresenter` / `TacticalPosition` / `ai_skill_picker` | 距离 = 锚点到锚点 | 距离改为「footprint 间最小格距」；`_pick_area_centers` 的覆盖计数用 footprint∩area | 只读；不改 AI 决策形状 |
| `UnitView` / `BattleUnitViews` | 视图 = 单格位置 | 视图按 footprint 画（`pawn_layers` 逐格或整体），部位高亮 = 逐格叠加层；`FloatTextLayer` 飘字锚点可给到 **格** 而不是单位 | 表现层只读 `footprint_cells()/parts_state()`，不写状态 |
| `BattleTransaction`（悔棋） | 按所有者入口捕获 | **已落（第 27 轮）**：`grid.duplicate_state()` 带 `footprints`（非 1×1 才写）、`unit.to_dict()` 带 `parts`（有部位才写）→ 快照/回滚自动覆盖 footprint + 部位 hp | 拆分后仍走所有者入口 |

### 9.4 部位受损触发的 BOSS 效果

- 数据在 `parts[].on_damaged`（与 `data/skill_effects.json` 的 `_event_rules` 同构：`event → effect + params`）；触发点**唯一** = `UnitState.apply_part_damage`（部位 HP 变化处），走 `BattleEvent` 广播（`PART_DAMAGED` / `PART_DESTROYED` 两个新 kind），表现层只读事件。
- 不新增 `BossDamageFormula`；部位伤害仍是 `AttackResolver` 的伤害链结果。

### 9.5 与 `unit_state.gd` 拆分（A1）的关系

- 拆 `unit_state.gd` 时，**优先、且只优先**按本章需要把 "占地/命中格/部位" 相关的字段与函数成组抽出（候选 facet：`UnitFootprintState`（footprint + parts hp）、`UnitControlState`、`UnitDownedState`），每个 facet 由 `UnitState` 持有、保留同名委托；**与本章无关的小函数不再为凑行数而搬**（§8.6 的目的是职责，不是数字）。
- 拆完的验收不变：定向套件 → 全量（295 套件）→ digest 全卷对拍 PASS。


### 9.6 落地状态（截至 2026-12-29 第 28 轮；接口已留好，**按用户指令到此停手**）

落在这几条里的「接口」都是**1×1 退化 + 命中链唯一**的形态，不含多格玩法实现（多格行走、AI、表现逐格绘制、on_damaged 触发见「未落」）：

| 已落 | 位置 | 守卫 |
|---|---|---|
| `get_cells_of / set_footprint / place_unit_cells / remove_unit(清整组)` + `_footprints` | GridState | test_unit_footprint_interface 40 项 |
| `footprints` 进 to_dict / load_from_dict / duplicate_state（非 1×1 才写 → 存档形状不变） | GridState | 同上 |
| `hit_cell / part_id` 只读字段；`for_unit(…, p_hit_cell, p_anchor_cell)` | CombatTarget | test_unit_footprint_interface |
| `parts[]` 读入（相对锚点偏移）、`part_at_offset`、`parts_state`、`apply_part_damage`、部位 hp 进 to_dict（有部位才写 `parts`） | UnitState | 同上 |
| `aim_cell`（x>=0 时当防守方格算 LoS/掩体/距离）+ `ShotResult.part_id` | AttackResolver | 既有 297 套件 |
| 区域轰炸命中 = `area ∩ get_cells_of(unit_id) ≠ ∅`（同一单位每区只结算一次） | AreaStrikeAction | test_area_strike_footprint 3 项 |
| `PART_DAMAGED / PART_DESTROYED` 两个 BattleEvent.Kind（追加在末尾，老枚举值不变） | BattleEvent | test_unit_footprint_interface |
| `footprint / parts` 数据面机械守卫 | ARCH_GUARD 11f（19 项） | 先红后绿 |

**未落（留给实现阶段，不是接口缺口）**：
1. 多格行走与占用的玩法规则（穿过 footprint、相对位移、门/掩体按 footprint 算）；
2. `UnitView` / `BattleUnitViews` / `FloatTextLayer` 逐格绘制与格子锚点（只读接口已备：`get_cells_of` / `parts_state`）；
3. `parts[].on_damaged` 效果触发与 `PART_DAMAGED / PART_DESTROYED` 的发射点（词表已在；事件由持有事件队列的动作层发，UnitState 不持队列）；
4. AI 距离/覆盖的 footprint 口径（`TacticalPosition` / `ai_skill_picker` 仍按锚点）。
