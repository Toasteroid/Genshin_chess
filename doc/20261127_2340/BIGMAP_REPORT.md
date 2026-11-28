# BIGMAP_REPORT.md — 大地图链路与实测口径

> 更新时间：2026-11-28。旧 150×250 性能报告仍作为历史；当前实际关卡是 **115×90 妖精村**。
> 本文不放截图，截图由用户按需生成。

## 1. 当前链路

```
map_editor.html（单文件编辑器）
  → buildExportBundle / 单文件 JSON
      map 字段 + grid_size + units + waves + props + tints + door_rotations
  → Godot MapData.from_json
  → MapLoader.load_grid（语义校验 + 家具/门进 GridState）
  → MapView.build（地形/草/树/碎石/墙/家具/污渍/染色/门）
  → BattleScenario.from_json + adopt_grid
  → WaveDirector / WaveSpawner
  → BattleSession
```

## 2. 已实测

- 115×90 基础地图：MapData 干净、MapLoader 出 GridState、MapView 可渲染；
- 真实三波：WAVE1 6、WAVE2 7、WAVE3 3，全部由真实关卡 JSON 生成；
- 60×40 编辑器真实点击导出 → Godot 全链路 E2E PASS；
- 家具 77 件（46 旧切块 + 31 整图）加载/渲染；
- 栅栏 176 格、11 系列；
- 当前全量：86 套件 / 5,049 断言；DOM 144；E2E PASS。

## 3. 性能口径

旧 150×250 实测：建盘 3.08ms、AStar 初始化 35.1ms、单次寻路 0.049ms、BFS 范围 1.36ms；
旧的逐格 A* 范围 977ms 已由 BFS 替代。
当前 115×90 未重新做完整 profiler；P0-5 时必须补：
- 最终单文件全链路加载 < 3s；
- 500 件家具下 load_grid 实测；
- 3 波运行时帧时间。

## 4. 当前限制

- 最终手绘妖精村内容以用户编辑器导出为准；旧 128KB 地图没有手绘墙/家具/出生点；
- 波次 HUD/胜负、脚本/WAVE3 尚未完成；
- 怪物主动技能没有通用执行器。

生成机制细节仍见 `doc/大地图部分专题/地图非建筑部分生成机制.md`。
