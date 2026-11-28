# BIGMAP_REPORT.md — 大地图/村庄链路与实测口径

> 更新时间：2026-11-28 22:23。旧 150×250 性能报告仍作为历史；当前实际关卡是 **115×90 妖精村**。
> 本文不放截图，截图由用户按需生成；村庄预览在 `doc/妖精村预览.png`。

## 1. 当前链路

```
village.mjs（生成器）
  → data/maps/fairy_village.json（单文件：地形 + walls + props + tints + door_rotations）
map_editor.html（单文件编辑器）
  → 载入底图 → 放出生点/波次 → buildExportBundle / 单文件 JSON
      map 字段 + grid_size + units + waves + props + tints + door_rotations
  → Godot MapData.from_json
  → MapLoader.load_grid（语义校验 + 家具/门进 GridState）
  → MapView.build（地形/草/树/碎石/墙/家具/污渍/染色/门）
  → BattleScenario.from_json + adopt_grid
  → WaveDirector / WaveSpawner（flow_start / start / wave_cleared / turn）
  → BattleSession（pending_spawns > 0 不判胜）
  → BattleHud（波次条 + 胜负横幅）
```

## 2. 村庄生成器（2026-11-28 新增）

- 入口：`node game/tools/mapgen/make_fairy_village.mjs`（55~65ms，seed 默认 20261128，可 `--seed/--out`）；
- 结构：**有机路网**（环道 r≈16 / 放射道 / 外圈短巷）+ 沿弯道成簇的房子 + 中心农场 + 有机村界围栏；
- 房间：外框 + 门 + 室内地板 + 按用途家具；7 类用途按比例（民居 32 / 仓库 18 / 宿舍 11 / 厨房 11 / 食堂 7 / 娱乐厅 11 / 神殿 7 + 门房）；
- 家具精度：椅子只在桌子北/南/西且坐人方向对桌、仓库货堆按行列紧贴、床配床头柜 + 台面装饰、大房间加密度；
- 地面：值噪声成块（marsh/mossy/soil 斑块）；村内 woodfloor 路面、村外 soil、室内 tilestone+暖色染；
- 左上角清出敌军集结空地（关卡的 16 个敌人锚点都落在其中，且有可达性守卫）。

当前产出（seed 20261128）：

| 项 | 值 |
|---|---:|
| 尺寸 | 115×90 |
| 房屋 / 房间 | 26 栋 / 28 间（含补空院房 10） |
| 墙 / 门 / 栅栏 | 541 / 28 / 260 |
| 道路 / 室内地板 | 1122 / 518 |
| 家具 | 242 |
| 水 / 农田 | 177 / 169 |
| 花草 / 树 / 碎石 | 2720 / 343 / 43 |
| 结构错误 | 0 |
| 文件 | ~132KB（RLE + 染色表） |

## 3. 已实测

- 115×90：MapData 干净、MapLoader 出 GridState、MapView 渲染一致（墙层格数与数据一致）；
- 妖精村守卫 39 项：进攻区零结构、出生点可站人、**敌人锚点全部可达玩家出生点**、地面贴图成块（孤立率 ≤25%）、门与 GridState 一致；
- 真实三波：WAVE1 6 → WAVE2 7 → WAVE3 3，全部来自真实关卡 JSON；真 BattleScene 跑通到 victory；
- 编辑器 60×40 真实点击导出 → Godot 全链路 E2E PASS（含 waves→LevelContract 22 项）；
- 编辑器 DOM 167 项（含波次面板与一键载入出生点）；
- 当前全量：**88 套件 / 5,188 断言**，失败 0。

## 4. 性能口径

旧 150×250 实测：建盘 3.08ms、AStar 初始化 35.1ms、单次寻路 0.049ms、BFS 范围 1.36ms（逐格 A* 977ms 已由 BFS 替代）。
当前 115×90 未重新做完整 profiler；P0-5 时必须补：

- 最终单文件全链路加载 < 3s；
- 500 件家具下 load_grid 实测；
- 3 波运行时帧时间。

## 5. 当前限制

- 最终手绘妖精村内容以用户编辑器导出为准（生成器版本是可玩底稿，不是最终美术版）；
- 关卡脚本/WAVE3 演出、怪物主动技能执行器未实现；
- 波次演出与镜头仍是朴素实现（相机只跟随我方第一个可操作单位）。

生成机制细节见 `doc/大地图部分专题/地图非建筑部分生成机制.md`；
村庄生成方案见 `doc/大地图部分专题/妖精村地图生成方案.md`。
