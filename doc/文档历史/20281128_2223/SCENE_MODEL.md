# SCENE_MODEL.md — 战斗场景与关卡数据的边界

> 更新时间：2026-11-29。**单文件关卡**：一份文件既是地图也是关卡。

## 1. 模型

```
data/maps/<id>.json              单文件关卡 = 地图层 + 关卡数据
  ├── size / palette / layers   地形 / 草 / 树 / 碎石 / 墙（含门）
  ├── props / tints / door_rotations
  ├── grid_size / units         初始单位（unit_id 唯一）
  ├── waves                     敌人波次（第 1 波 flow_start；后续 wave_cleared）
  └── script                    剧本（章节 / 触发 / 动作；字段见 剧本协议.md）
scenes/battle/battle.tscn        唯一战斗场景；level_id = 地图文件基名
scripts/ui/battle/               公用表现层（HUD/波次条/技能栏/推进/剧本运行时）
scripts/core/ systems/           公用规则/数据
```

## 2. 公用 / 私有

| 内容 | 归属 |
|---|---|
| 命中/伤害/AP/回合/掩体/Hediff/胜负判定 | 公用 core/systems |
| 战斗推进、表现时序、HUD/技能栏/悔棋/波次条 | 公用 ui |
| 地图、家具/门/栅栏摆放、地形 | 关卡文件的 map 层 |
| 初始单位、波次、剧本、队伍要求（required/auto） | 关卡文件的 level 字段 |
| 平衡数值与 AI 权重 | 公用 data/combat、data/ai |

## 3. 新关卡正确做法

1. 生成器出**草稿**（`tools/mapgen/make_fairy_village.mjs`，默认写 `_fairy_village_draft.json`）；
2. 编辑器微调（地形/家具/门/出生点/波次），**导出单文件**；
3. 把导出的文件放进 `data/maps/<id>.json`；
4. 选关/战斗用 `level_id = <id>`；
5. 新代码只在 `scripts/` 内，不把地图规则写进 `core/systems`。

## 4. 当前例外 / 已知边界

- 剧本运行时尚未实现（P0-4）；`script` 字段目前只是数据；
- 编辑器导出不做剧本编辑（剧本先手写进 JSON，后续加时间轴编辑器）；
- 相机为朴素跟随（无演出镜头系统，P0-4 补）；
- `LevelContract` 仍是"读文件做校验"的契约层，不持有运行状态。
