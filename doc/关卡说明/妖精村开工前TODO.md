# 妖精村开工前 TODO（当前版）

> 更新时间：2026-11-28。
> 本文只写“现在真实还差什么”；旧的 P0-1/P0-2 已通过，不再重复施工步骤。
> 目标：最终 115×90 单文件在 Godot 里能完整进入、三波刷怪、WAVE3 演出、胜负/存档闭环。

## 0. 当前结论

### 已完成

- [x] 编辑器单文件导出：地图字段 + grid_size + units + waves + props + tints + door_rotations；
- [x] 未登记素材导出失败；Godot 加载前逐 palette/家具 kind 校验；
- [x] 家具 footprint/kind 进 GridState；出生点被家具占用拒绝；
- [x] 门状态由 GridState 唯一持有；0 AP 开关；横/纵旋转；开门半透明；
- [x] 半掩体只认 4 邻；
- [x] WaveDirector → WaveSpawner → BattleScenario；start/wave_cleared/turn；8 邻找格；真实三波 6→7→3；
- [x] 31 件新家具、11 把新武器/4 子弹、11 组栅栏；
- [x] 当前验证：Godot 87 套件 / 5,071 断言；DOM 144；E2E PASS。
- [x] **村庄结构生成器**（2026-11-28）：左 1/3 进攻区零结构、右 2/3 村庄 = **有机石板路网（环道+放射道+短巷）** + 沿弯道成簇的房间 + **中心农场（周边树更密）** + 围栏/池塘；**房间按 7 类用途与比例配家具**（民居31%/仓库17%/宿舍10%/厨房10%/食堂10%/娱乐厅10%/神殿7%+门房）；27 栋 / 29 间、149 件家具、墙体与路面染色、结构错误 0；
- [x] 出生点随新地图改写：玩家 (48,45)(51,45)（西门内侧木板路）；三波敌人锚点全部在**地图左上角**集结空地（x 3..20 / y 3..14，生成器会清掉这块的树）；
- [x] **第 1 波触发改为 `flow_start`**（进入战斗流程才刷，不是开局刷）：`WaveDirector.mark_flow_started()` + `WaveSpawner.notify_flow_started()`，
      由 `BattlePresenter.begin_player_turn` 在第一个我方回合调 `BattleScene._notify_flow_started()`；同时预留信号 `battle_flow_started` 给后续剧本挂；
- [x] **真实 BattleScene 接上波次系统**（此前只在数据级测试里装配过，场景里根本没创建 `WaveSpawner`）：关卡 `waves` → `WaveDirector` → `WaveSpawner`；
- [x] **胜负判定不能被"场上暂时没敌人"骗掉**：`BattleSession.pending_spawns`（待刷波次）>0 时不判胜 —— 否则开局 0 敌人立刻 victory；
- [x] 真实场景验收（`test_battle_scene_model` 30 项）：`level_id=fairy_village_01` 装配 115×90 大地图 → 开局 2 人且**第 1 波未刷** → 推进到第一个我方回合后 **8 人 / 场上敌人 6 个、都在左上角**；
- [x] 地图守卫 `tests/test_village_map.gd`（22 项，含 MapView 真渲染 + 进攻区零结构；已做红证）。
- [x] **编辑器出生点/敌人波次**（2026-11-28）：
  - 右侧「波次与出生点」面板：逐波显示我方/敌方人数 + 单位组成（线列军×3 …）、触发方式（开局 / 开场 / W1 清空后）；
  - 点行切波（面板高亮 + 出生格白环 + 下拉框同步）；「只看当前波」把其他波淡出；
  - 「清空该波」「删除该波」（删除后波次序号前移，第 0 波不可删）；
  - 「载入关卡出生点/波次」一键从 `data/battles/*.json` 载入（妖精村 = 18 个出生点 / 3 波）；
  - 敌人允许同类多个（3 个线列军），我方角色仍唯一；
  - 验证：编辑器核心 97 项 / 真浏览器 DOM 167 项 / 编辑器→Godot E2E 22 项（含 waves 读到 LevelContract）。

### 仍未完成（按优先级）

- [ ] **P0-3 尾巴**：波次 HUD、胜负条件、真实 BattleScene 三波交互验收、运行时新增单位表现；
- [ ] **P0-4a 脚本/时间轴协议**：trigger + timeline + action 数据字段；
- [ ] **P0-4b 脚本运行时**：dialogue/retreat/suicide/spawn/wait/camera；失败 push_error + HUD；
- [ ] **P0-4c WAVE3 剧本**：用户提供人话剧本；缺失字段先确认，不猜；
- [ ] **P0-4d 怪物主动技能执行器**：精确瞄准/纵火狂/防御强化；AP/CD/目标/ Hediff/AI；
- [ ] **P0-4e 编辑器时间轴**：至少表单编辑 trigger/speaker/text/target；
- [ ] **P0-5 最终 E2E**：最终 115×90 单文件全链路、计数对拍、性能、截图、游戏入口；
- [ ] **地图微调 → 最终单文件**：现已有生成底图（`data/maps/fairy_village.json`，编辑器可导入），等你摆家具/装饰后在编辑器导出最终单文件；
- [ ] 选人/编队/存档/叙事消费接入（关卡外流程）。

## 1. P0-3 尾巴（✅ 2026-11-28 收口，保留验收口径）

> 已交付：波次 HUD（右上「第 N / M 波 · 本波 X 人 · 全场 Y 人」）、三波自动衔接、全清判胜（待刷波次不为 0 不判胜）、
> 胜利横幅可见、刷怪失败「Reject 控制台 + HUD」双通道。
> 验收：`tests/test_battle_scene_model.gd`（44 项，真场景跑完 6→7→3→胜利）、`test_wave_spawner.gd`（15 项）。

### 原始验收口径（保留）

验收：

1. 真实 `BattleScene` 进入妖精村，WAVE1 刷出 6；
2. WAVE1 全灭后 WAVE2 刷出 7；
3. WAVE2 全灭后 WAVE3 刷出 3；
4. HUD 显示当前波次/剩余敌人；
5. 最后一波清空 → 胜利；玩家全灭 → 失败；
6. 刷怪失败：控制台 + HUD 双通道，不静默、不推进波次。

## 2. P0-4 脚本/时间轴

### 2.1 数据协议

单文件顶层增加：

```json
{
  "scripts": [
    {
      "id": "vodyanitsa_finale",
      "trigger": { "type": "wave_cleared", "wave": 2 },
      "timeline": [
        { "t": 0.0, "action": "camera", "target": "unit:vodyanitsa" },
        { "t": 0.5, "action": "dialogue", "speaker": "vodyanitsa", "text": "……" },
        { "t": 2.0, "action": "retreat", "unit": "alyosha" },
        { "t": 4.0, "action": "suicide", "targets": ["wave3:0", "wave3:1", "wave3:2"] }
      ]
    }
  ]
}
```

### 2.2 需要用户确认的字段

- trigger 时点：WAVE2 清空还是 WAVE3 刷出后；
- 每句 speaker、文本、头像、停留/点击；
- 镜头目标/缩放；
- 阿廖莎后撤目标格/直接离场；
- 3 名精英死亡顺序/间隔/表现；
- 输入锁与结束条件；
- `suicide` 是否绕过伤害/护盾；`retreat` 是否直接移出棋盘；
- 目标不存在/已死：跳过、报错中止、继续；
- 对话期间是否暂停回合/AI。

### 2.3 技能运行时

已有数据但未执行：

- 精确瞄准：+20% 命中 2 回合，CD5，0 AP；
- 纵火狂：正前方 3 格、不分敌我、燃烧 2 真伤/回合、CD4、AP1/2 结束回合；
- 防御强化：自身+最近 1 名单位 DEF+2 3 回合、CD5、AP1/2 结束回合。

需要确认：正前方定义、AP1/2 选择、CD 时点、AI 优先级、目标选择。

## 3. P0-5 最终闸门

必须用**最终单文件**：

1. MapData 解析尺寸/层/props/tints/door_rotations；
2. MapLoader 逐格 CellKind 与编辑器预期一致；
3. MapView 层/家具/门/栅栏/染色；
4. BattleScenario 初始单位数量/位置/阵营；
5. 三波 + WAVE3 脚本；
6. 性能 <3s；截图；
7. 从游戏关卡入口实际进入；
8. 全量 Godot + DOM + E2E 绿。

**P0-5 通过前，不把妖精村标成“可玩”。**

## 4. 资产现状（避免重复处理）

- 编辑器 498 件：地面35 / 植被41 / 树14 / 碎石3 / 墙128 / 门6 / 栅栏176 / 污渍18 / 家具77；
- 栅栏 11 组 4×4；方向表 E+S=mask6=r2c2；半身掩体/可通行；
- 家具 31 件整图，四向变体、可染色标记；
- 武器 11 把 + 4 子弹，32×32；reap/growth 基础结算已接；
- 源图保留；烘焙图在 `assets/*/baked`、`assets/misc_baked`。

## 4.5 地图生成（2026-11-28 起）

生成：`node game/tools/mapgen/make_fairy_village.mjs`（55ms，seed 默认 20261128）
预览：`godot --headless --path game -s res://tools/godot_tools/render_village_preview.gd -- res://data/maps/fairy_village.json 10 doc/妖精村预览.png`
守卫：`godot --headless --path game -s res://tests/test_village_map.gd`（22 项）
口径与调参见 `doc/大地图部分专题/妖精村地图生成方案.md`。

## 5. 不要做的事

- 不要用旧 128KB 地图当最终手绘版；它不含手绘墙/家具/出生点；
- 不要在缺 speaker/时间/动作语义时猜剧本；
- 不要让未声明素材静默 OPEN；
- 不要把整张关卡的脚本写死在 BattleScene。
