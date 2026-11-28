# SCENE_MODEL.md — 战斗场景与关卡数据的边界

> 更新时间：2026-11-28。大地图时代仍适用：**一份战斗场景 + 一份关卡数据**，不按关卡 fork 场景。

## 1. 模型

```
data/battles/<level>.json        关卡数据（地图/单位/波次/脚本；单文件时地图字段内嵌）
scenes/battle/battle.tscn        唯一战斗场景；level_id 选关
scenes/maps/<map>.tscn           大地图可选的外部地图资源（旧路径）
scripts/ui/battle/               公用表现层
scripts/core/ systems/           公用规则/数据
```

## 2. 公用 / 私有

| 内容 | 归属 |
|---|---|
| 命中/伤害/AP/回合/掩体/Hediff/胜负 | 公用 core/systems |
| 战斗推进、表现时序、HUD/技能栏/悔棋 | 公用 ui |
| 地图、家具/门/栅栏摆放 | 关卡数据/单文件地图 |
| 初始单位、波次、脚本、出生格 | 关卡数据 |
| 平衡数值与 AI 权重 | 公用 data/combat、data/ai |

## 3. 新关卡正确做法

1. 用编辑器导出单文件地图/关卡；
2. `battle.tscn` 通过 `level_id`/路径加载；
3. 初始单位和波次都由关卡文件供给；
4. 关卡特有机制用数据/脚本 action，不复制场景；
5. 新代码只在 `scripts/` 内，不把地图规则写进 `core/systems`。

## 4. 当前例外

- `LevelContract` 尚未完全成为战斗入口；BattleScene 仍直接读 `scenario_path` 的 units/waves；
- 脚本/WAVE3 运行时未实现。
