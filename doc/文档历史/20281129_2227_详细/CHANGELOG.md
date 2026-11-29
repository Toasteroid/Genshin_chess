# CHANGELOG — 当前阶段变更

> 旧快照的历史不再逐条保留；这里记录当前代码状态对应的关键变更。
> 规则/架构决策明细见 DECISIONS.md。

## 2026-11-29（通关进度 + 薇斯纳家的门坐标）

- 门坐标改为用户指定 **(91,31)**（右侧较大的蓝色房间的房门，door_doorsimple）；`cell_reached` 用 radius 1，站门口即可；
- 新增 `scripts/systems/save/campaign_progress.gd`（唯一进度写入口）：读 `SaveStore` 槽位的 `progress{cleared,unlocked}`，
  `mark_cleared(level_id, unlocks)` 落盘；尾声数据带 `level_id` / `unlocks`（数据驱动，场景不猜）；
- 尾声播完 → 记通关 + 解锁 `fairy_village_02` → 回选关；
- 选关页：已通关节点显示「已通关」徽标、按钮变「再次挑战」；未解锁节点按钮禁用并显示「未解锁」；
- 守卫：新增 `test_campaign_progress` 12 项（写/读回/选关徽标/尾声写进度）；全量 **102 套件 / 5,352 断言 / 0 失败 / 16.7s**。

## 2026-11-29（第三波演出 + 尾声场景）

- 新章节 `wave_3`：相机锁定三个精英（`camera.cells` 取包围盒中心）→ 演出台词（火焰/撤退/失去知觉/耳光）→
  `enemies_leave`（敌人**撤场**，不计击杀、不触发波次刷新链）→ 目标「到薇斯纳家」→ `cell_reached(53,43)` → `scene_change`；
- 新动作：`enemies_leave`（端口 `remove_enemies`，逐个 `remove_unit` 撤场）、`camera.cells`（多格取中心）；
- 新场景 `scenes/battle/house.tscn` + `scripts/ui/house_scene.gd`：`Fairy_Village_2` 背景 + StoryView + **纯对话世界**
  （`DialogueWorld`：只有对话忙闲，其它触发一律不成立），播完 `data/story/fairy_village_epilogue.json`（17 句尾声）后回选关；
- 测试钩子：`BattleScene.story_scene_change_enabled` / `last_story_scene_change`、`HouseScene.return_on_finish`；
- 守卫：新增 `test_story_ending` 12 项（数据顺序/相机锁定/敌人撤场/门口切场景/尾声播完）；全量 **101 套件 / 5,339 断言 / 0 失败 / 17.5s**。

## 2026-11-29（对话头像位置再校正：用户第二批截图口径）

- 头像框直径 = 对话框高 × 1.6；圆心 = 对话框左缘 + 18 + 半径、对话框顶下 0.09×高（与用户手绘圈对齐）；
- 文字左边距 = 头像直径 + 44（从头像右缘留出间距）；
- 截图更新 `doc/_story_ui.png`（1920×1080）；全量 **100 套件 / 5,326 断言**。

## 2026-11-29（对话 UI 按用户口径修正：头像框更大、嵌进对话框、删掉立绘）

- 用户口径：头像框要**更大**并镶嵌在对话框左侧；文字从头像右侧留间距开始；**不要**在对话里放右侧大立绘；
- `StoryView`：头像框直径 = 对话框高度 × 1.42，垂直居中、左缘压出对话框，圆形头像占 82%；
  文字左边距随头像尺寸动态计算（换分辨率不跑版）；
- 删除右侧立绘（节点 / 逻辑 / `scenario/` 烘培产物），`bake_story_art.py` 只保留圆形头像烘培；
- 真机截图更新 `doc/_story_ui.png`；全量 **100 套件 / 5,326 断言 / 0 失败**。

## 2026-11-29（第一波/第二波剧本章节 + 剧情立绘烘培 + 对话框 UI）

- **剧本章节**：新增 `wave_1`（第一波）/ `wave_2`（第二波）两章，台词逐句来自剧本：
  第一波 `spawn_unit` 维萨戈 → 掩体对话 → `kill_count(1)` 屠刀旁白 → `wave_cleared(1)` → 换弹要求 `reloaded`；
  第二波 `spawn_unit` 帕拉萨提 → 战术对话 → `wave_cleared(2)` → 火焰/撤退对话；
- **剧情立绘烘培**：新增 `tools/bake_story_art.py`——
  `full_pic_in_scenerio`（2048~7200px、白底/大留白）→ 边缘泛洪去白底 + 裁内容 + 缩到 ≤1400px → `assets/ui/avatar/scenario/`；
  `avatar_pic`（256）→ 抗锯齿圆形 alpha → `assets/ui/avatar/avatar_circle/`；
- **对话框 UI**：`chat_frame` 改 `NinePatchRect`（36px 角不拉伸）、头像框内显示圆形头像、右侧显示剧情立绘、
  `say` 支持 `portrait` 字段；说话人→立绘映射表（沃雅妮莎/薇斯纳，其余角色等美术）；
- **修掉一个布局事故**：`Control.set_anchors_preset(PRESET_FULL_RECT)` 会把 size 归零，对话框被挤成一条竖线；
  改用 `set_anchors_and_offsets_preset`（REGRESSIONS 已记）；
- 守卫：新增 `test_story_waves` 13 项（数据顺序/友军 spawn/kill_count+wave_cleared/换弹/第二波友军入场）；
  全量 **100 套件 / 5,326 断言 / 0 失败 / 17s**；真机截图 `doc/_story_ui.png`（九宫格对话 + 圆形头像 + 立绘）。

## 2026-11-29（号角衔接 + 维萨戈/帕拉萨提数据 + 引导 NPC 待机）

- **号角衔接**：新剧本动作 `battle_start`；剧本关开局用闸门挡住「进入战斗流程」，教学期间不刷怪；
  教学二结尾「号角」→ 放行 → 第一波入场；`battle_start` 幂等；剧本跑完把常规判胜交还会话；
- **友军数据**：新增 `data/units/visage.json`（HP6/SPEED6/SHOOT0.27/STRIKE0.88/WILL94/MOTIVE102/DEF4，单手剑 + 三个技能文本）
  与 `prasatige.json`（HP7/SPEED7/SHOOT0.24/STRIKE0.37/WILL69/MOTIVE92/DEF7，单手剑 + 三个技能文本），数值逐项对齐 md；
  名册同步；友军**不进波次数据**（按 DECISIONS：由剧本 spawn），波次守卫继续只统计敌人；
- **引导 NPC 待机**：`UnitState.set_scripted_idle` + `TurnManager` 不排待机单位；关卡 `script.idle_units: [2]`；
  教学中沃雅妮莎不再抢回合（删掉「右键结束她回合」的台词）；
- 守卫：新增 `test_story_horn` 9、`test_ally_units` 15；`test_story_tutorial_flow` 扩到 13（含待机断言）；
  波次类测试改为从关卡数据推导人数；全量 **99 套件 / 5,313 断言 / 0 失败 / 18.5s**。

## 2026-11-29（教学一/教学二剧本数据：靶场基础 + 行进间射击）

- 关卡新增 2 个章节：`tutorial_2`（教学一：靶场基础）、`tutorial_3`（教学二：行进间射击），
  按剧本原文逐句落数据（含开场、旁白、要求提示）；
- 新增剧本触发器：`moved`（本章内最近一次移动 AP ≤ max_ap）与 `reloaded`（本章内换过弹）；
  适配器记 `note_move` / `note_reload`，意图层通过 `on_moved` / `on_reloaded` 注入式上报；
- 新增 `R` 换弹入口（`ReloadAction`，1 AP、不结束回合），此前 ReloadAction 没有任何 UI 入口；
- 靶场：4 个纵列靶（42,80–42,83）+ 2 个村前练习靶（46,48 / 47,48）；练习靶给副武器教学，列靶给行进间射击；
- 守卫：`test_story_runner` 25（moved/reloaded 语义）、`test_script_data` 15（章节数 / targets_remaining 计数合法）、
  新增 `test_story_tutorial_flow` 11（真场景：主武器打靶 → 副武器打靶 → 1AP 移动 → 进入教学二）；
- 全量 **97 套件 / 5,287 断言 / 0 失败 / 17.3s**。

## 2026-11-29（副武器：standard_pistol，1 AP 不结束回合）

- 数据：`data/units/alyosha.json` 增加 `equipment.main/side`（sniper_01 / standard_pistol）；`standard_pistol.json` 补登记进 `data/weapons/_index.json`；
- 规则：副武器射击 = `ApEconomy.fixed_cost(1, false)`（1 AP、不结束回合）；主武器不变；
- 交互：Shift+点击敌人/靶子 = 副武器开火；选中带副武器的单位时 HUD 提示；无副武器 → Reject + HUD；
- `SelectionState.weapon_slot`（单一所有者）+ `TargetShotAction.slot`；开火槽位通过 `intents.on_shot_fired` 注入式回调报给剧本；
- 守卫：`test_secondary_weapon` 16 项（数据/1AP/不结束回合/主武器对照/Shift 真场景/剧本 weapon_fired）；
- 全量 **96 套件 / 5,270 断言 / 0 失败 / 16.8s**。

## 2026-11-29（清五条技术债：意图拆分 / 路由去特性化 / 动作表 / 靶子表现 / 剧本动作端口）

- `TargetShotIntent`：靶场射击的计划+执行+文案从 `battle_intents` 拆出（意图层只 dispatch）；
- `ClickRouter`：`Pick.TARGET_PROP` → 通用 `Pick.INTERACT` + 注入 `interactable_at` 查询，路由不再认识具体玩法；
- `BattleStoryHost`：动作分发从 match 改成 `op → 处理函数` 字典（加动作 = 加一行）；
- `TargetPresenter`：靶子被打掉的表现响应独立（场景只接线）；
- `StoryActionPort`：spawn_unit / move_unit / remove_unit / camera / scene_change 落地（`remove_unit` = 撤场，`UnitState.leave_battle/is_gone`，不计击杀）；bgm 显式不支持（Reject+HUD）；
- 守卫：新增 `test_story_actions` 20 项；全量 **95 套件 / 5,254 断言 / 0 失败 / 17.4s**。

## 2026-11-29（靶子：可破坏道具，端到端）

- `core/target_state.gd`：靶子的**唯一状态所有者**（按格 HP / 打掉信号 / remaining），纯数据；
- `core/target_shot_action.gd`：射击靶子 = 独立动作（不走 AttackAction 的 volley/闪避/掩体），只扣 AP + 调 TargetState；
- `scenario_reader.read_targets` + `BattleScenario.targets`：关卡 `targets` 数据归一化与装配（越界/重复/形状都有校验）；
- `ClickRouter.Pick.TARGET_PROP` → `BattleIntents.try_target_shot`：点靶子格 = 瞄靶心（AP 不足/没有靶子都走 Reject + HUD，不静默）；
- `GridState.clear_prop` + `MapView.erase_prop_at`：打掉后擦贴图、清家具标记（表现层只响应逻辑层信号）；
- 剧本 `targets_remaining` 接上真实计数；妖精村左下训练场放 4 个靶子（(42,80)–(42,83)），道具 + targets 双份数据有守卫；
- **修掉一个会毁掉教学的坑**：教学第一章没有敌人 → 一进战斗就判胜。现在 `script.victory = "script"` 才关常规判胜；
  同时修正「旧关卡（无 layers 的 skirmish_3v3 / bigmap_demo）被当成 0×0 地图」；
- 守卫：`test_target_state` 12、`test_target_shot` 14（含 ClickRouter 路由/拒因/事件流）、`test_script_data` 13（靶子道具一致性）；全量 **94 套件 / 5,229 断言**。

## 2026-11-29（剧本表现层 + 真实场景切片跑通）

- 新增 `ui/battle/story_world_adapter.gd`（ScriptWorld 的唯一实现）+ `ui/battle/story_view.gd`（剧情背景/对话框/说话人/头像框/要求提示/SKIP）；
- `BattleScene` 接线：关卡 `script` → Definition → Runner → View；对话期间吃掉棋盘输入；F 键转成「单位×目标」交互上报；
- 真实场景切片跑通：开场 3 句（带 Fairy_Village_1 背景）→ 切回地图 → 6 句进图对话 → 「走到沃雅妮莎身边」→ 走到 (50,45) → 「按 F：接过糖果」→ 按 F → 收尾 2 句 → 教学一结束；
- 守卫：`test_story_view`（17 项）、`test_story_scene`（11 项，真场景输入入口按 F）；全量 **92 套件 / 5,217 断言**。
- 尚未实现的剧本动作（spawn/move/remove/camera/scene_change/bgm/gate）会 push_warning + Reject + HUD，不静默。
- 修 `fix_hand_edits.mjs` 的挪椅子落点：必须**不是墙格 + 室内地板**（上一版只查家具占用，把 4 把椅子挪进了墙里、挪到室外）；
  从 HEAD 取回 2 把被误挪的 flagstone 餐椅；地图守卫新增「椅子不在墙格上」（`test_village_map` 41 项）。

## 2026-11-29（剧本运行时骨架：Definition / World / Runner）

- 新增 `scripts/systems/script/`：`ScriptDefinition`（校验）、`ScriptWorld`（只读世界接口）、`StoryRunner`（章节推进）；
- 分层：systems 只认接口，**不引用 ui / BattleSession**；表现与状态改动由场景接 `action_requested` 执行；
- `say` 靠 `world.dialogue_busy()` 等表现层，不 await UI；章节重试/跳过发 `chapter_restart` 供场景回滚；
- 关卡 `data/maps/fairy_village_01.json` 写入**教学一**剧本（19 步：开场 3 句 + 进图对话 + 走到沃雅妮莎 + 按 F 接糖果）；
- 新增守卫：`test_story_runner`（21 项，含 say 阻塞/触发/重试/SKIP）、`test_script_data`（10 项，数据引用与素材存在性）。

## 2026-11-29（单文件关卡：地图 = 关卡，data/battles 删除）

- **结构性合并**（用户裁决）：一份文件既是地图也是关卡 —— `data/maps/<id>.json` 同时带 layers/props 与 units/waves/script；
  `data/battles/` 删除，旧场景 `skirmish_3v3`、`skirmish_3v3_arena`、`bigmap_demo` 并入 `data/maps/`；
- `BattleScene`：`level_id` 直接解析 `data/maps/<id>.json`（`map_path` 默认等于它；旧 `map` 字段仍兼容）；
- 编辑器：删掉独立「关卡预置」下拉，载入地图预置即带单位/波次；导出保留 `rank` 与波次 `scripted` 演出标记；
  **波次单位不再写 `unit_id`**（模板由运行时分配，避免与初始单位撞 id）；
- 生成器改为只产草稿 `_fairy_village_draft.json`（编辑器预置跳过 `_` 开头），避免覆盖正式关卡；
- 妖精村关卡数据并入地图并补齐 `rank`（W1 全 Normal / W2 6N+1E / W3 3E）与 `scripted: vodyanitsa_finale`；
- 验证：Godot 88 套件 / 5,158 断言、DOM 185、编辑器核心 106、编辑器导出→Godot E2E PASS。

## 2026-11-29（剧本开工准备：素材入库 + 协议草案）

- 裁决入档：靶子可破坏道具 / 副武器 standard_pistol / 维萨戈第一波·帕拉萨提第二波上场 / 两波+第 3 波演出+回家对话才通关 / 点击推进不双语 / 立绘先占位 / 章节重试；
- 剧情背景入库：`Fairy_Village_1/2.png`、`Militia_brokein.png` 裁掉烤死黑边 → `game/assets/ui/story/`（原图仍在 `backgrounds/`）；
- 靶子 `target.png`：256×256 白底 → **32×32 透明底单格**；素材声明新增 `practice_target`（OPEN、1×1），不再按家具半掩体处理；
- 地图体检/纠正工具 `tools/mapgen/fix_hand_edits.mjs`：补地表缺格（74,25）、把「桌子在西边、永远背对」的 6 把餐椅挪正；
  `test_village_map` 从 2 红回到 **40/40 全绿**；
- 新增 `doc/关卡说明/妖精村/剧本协议.md`（草案 v0.1）：章节/触发/动作/边界/待确认。

## 2026-11-28（深夜 2：门朝向自检）

**门朝向（用户报「竖墙上有横门」）**
- 新增唯一规则 `tools/mapgen/door_orient.mjs`：沿墙段更长的那条轴决定横/竖（墙角不再误判），生成器/编辑器/Godot 守卫共用；
- **生成器**：门朝向改用共享规则，并在生成完跑一遍自检（报告「门朝向自检：纠正 N 扇」）；
- **编辑器**：`importMapJson` 现在会**恢复 `door_rotations`**（以前只 clear → 导入后竖门全变横门，再导出写回横门）；
  导入时 + 导出前都跑 `normalizeDoors()` 自检并把纠正数写进导入提示；`autoDoorRotation` 改用共享规则；
- **Godot 守卫**：`test_village_map` 增加「门朝向全部顺着墙」（反证：删掉一扇竖门的旋转 → 报 1 扇错）。

**修完第一层后发现第二层（用户二次报障）**：朝向表恢复了，但画布画的是 `hand.walls` 里那份**未旋转**的贴图，
所以看起来依旧是横门。现在 `hand.walls` 只存**原始素材**，朝向唯一来源是 `handDoorRotation`，
绘制 / 选中面板 / 导出都按它来；载入底图与导入文件时状态栏显示
`门朝向自检：竖门 8 / 共 28 扇（无需纠正）`（有问题时写「纠正 N 扇」）。

**验证**：Godot 88 套件 / 5,161 断言；DOM 181（+6 门朝向/自检可见/画布贴图）；mapgen 106（+4 门规则）；E2E PASS。

## 2026-11-28（深夜：编辑器分层复制 / T 镜像 / 新家具 target）

**编辑器**
- **Ctrl+C 修成「分层复制」**：以前永远复制地皮（选中面板默认第 1 行=地皮）；
  现在按当前工具图层取光标下的对象（家具/墙/树/碎石/草/污渍/地皮），
  「选中」工具取该格最上层（家具 > 墙 > 树 > 碎石 > 草 > 污渍 > 地皮）；
  用户明确点过面板行才复制该行；该层为空时明确提示，不再静默复制别的东西。
- **新增镜像 T（左右）/ Shift+T（上下）**：幽灵、正在搬的家具、「选中」面板里点中的家具都能镜像；
  工具栏加「⇋ 镜像」按钮；复制/粘贴带镜像；导出字段 `flip_x` / `flip_y`（仅 true 时写）。
- **新家具 target（256×256 整图，8×8 格）接入**：修 `furniture_catalog` 的整图覆盖判定与占格计算；
  `sync_furniture_catalog.mjs` 现在会合并 `new_furniture_catalog.json` 的 31 件整图家具（以前是手工合并，重跑就丢）。
- 素材 498 → 499（家具 77 → 78）。

**Godot**
- `MapView` 支持 `flip_x/flip_y`：贴图翻转 + 切片家具的分片位置一起翻（整图家具以 footprint 中心落位）；
- 守卫：`test_map_view`（30 项，含镜像分片位置）、`test_e2e_export`（24 项，编辑器导出的镜像家具进 GridState/MapView）。

**验证**：Godot 88 套件 / 5,160 断言；DOM 175；编辑器核心 106；家具目录 31；E2E PASS。

## 2026-11-28（夜：村庄生成器 / 编辑器波次 / P0-3 / 4:3）

**地图生成器**
- 新增 `game/tools/mapgen/village.mjs`：有机聚落（环道 + 放射道 + 短巷 + 沿弯道成簇），左 1/3 进攻区零结构；
- 中心改农场（作物贴图）+ 农场周边树加密；路旁装饰；村内花草为主；
- 房间＝最小生成单元：外框 + 门 + 室内地板 + 按用途家具；**7 类用途按比例分配**（民居/仓库/宿舍/厨房/食堂/娱乐厅/神殿 + 门房）；
- 家具精度：椅子只放桌子北/南/西且坐人方向对桌、仓库货堆按行列紧贴、床配床头柜 + 台面装饰、大房间加密度；
- 地面贴图改**块状值噪声**（修 45° 斜条纹 marsh/mossy）；村内 woodfloor 路面 / 村外 soil / 室内 tilestone 染色；
- 左上角预留敌军集结空地（清树）；
- 新增 `tools/godot_tools/render_village_preview.gd`（支持裁剪特写）与 `tests/test_village_map.gd`（39 项）。

**编辑器**
- 新增「波次与出生点」面板（`editor_src/app_waves.js`）：逐波人数/单位组成、点行切波 + 画布白环、只看当前波、
  清空/删除波次（序号前移）、一键载入 `data/battles/*.json` 出生点；
- `MapDoc.waveStats/clearWave/removeWave`；敌人允许同类多个，我方角色唯一；
- 核心 97 项 / DOM 167 项。

**战斗 / 波次**
- 真实 `BattleScene` 接上 `WaveDirector → WaveSpawner`（此前场景里从未创建，只在数据级测试装配过）；
- 新增触发 `flow_start`（进入战斗流程＝第一个我方回合）：`mark_flow_started()` / `notify_flow_started()`，
  预留信号 `BattleScene.battle_flow_started`；妖精村第 1 波改用它；
- `BattleSession.pending_spawns`：待刷波次 > 0 时不判胜（修「开局 0 敌人立刻 victory」）；
- 新增 `BattleWaveBar`（第 N/M 波 · 本波剩敌 · 全场剩敌）+ `BattleHud.set_wave_info`；
- 刷怪失败双通道：`WaveSpawner.on_failed` → `Reject` + HUD；
- 真场景验收：`test_battle_scene_model` 44 项（开局 2 人 → flow_start 后 8 人 → 6→7→3 → victory）。

**分辨率 / 背景**
- 分辨率档位补 4:3 与 5:4；`DisplaySettings` 失败不静默 + 超屏夹到可用区；
- 背景改**覆盖式铺满**（`cover = max(视口宽/图宽, 视口高/图高)`），并修 TextureRect `expand_mode` 夹尺寸的坑；
- 主菜单背景换用户新图：裁掉原图上下烤死的黑条 → `assets/ui/index_bg.png`（原图保留 `backgrounds/index.png`）；
- 新增 `tests/test_ui_aspect.gd`（61 项）。

**验证**：88 套件 / 5,188 断言；DOM 167；编辑器 E2E PASS。

## 2026-11-28

- 栅栏：11 组 4×4 → 176 个 32×32；显式方向表（E+S=mask6=r2c2）；同组统一裁切/去外轮廓；半身掩体、可通行；编辑器折叠。
- 家具：31 件新整图烘焙/四向变体；卡片预览按原图、透明背景；Godot 整图中心落位。
- 武器：11 把新武器 + 4 子弹烘焙 32×32；索引；reap/growth 基础结算。
- 修复门横/竖旋转与开门表现；门旋转随单文件导出。
- 编辑器栅栏/墙幽灵自动连接；多格家具/门/栅栏 UI 收口。

## 2026-11-27

- P0-1：单文件 schema_version=2、props 逻辑字段、导出校验。
- P0-2：家具 footprint / 门状态 / 开门技能 / 半掩体 4 邻 / 出生点拒绝。
- P0-3：WaveSpawner、start/wave_cleared/turn、真实妖精村三波。
- 四愚人众标准数据、fatui 武器、怪物技能数据/Hediff。

## 当前验证

```
Godot 88 套件 / 5,188 断言，失败 0（~19s）
编辑器：核心 97 / DOM 167 / 渲染 11 / E2E PASS
地图守卫 39；宽高比守卫 61
```
