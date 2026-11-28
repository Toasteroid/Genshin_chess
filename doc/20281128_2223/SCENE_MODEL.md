# SCENE_MODEL.md — 战斗场景与关卡数据的边界

> 更新时间：2026-11-28 22:23。大地图时代仍适用：**一份战斗场景 + 一份关卡数据**，不按关卡 fork 场景。

## 1. 模型

```
data/battles/<level>.json        关卡数据（地图引用、单位、波次、脚本；单文件时地图内嵌）
data/maps/<map>.json             地图数据（地形/墙/家具/染色/门旋转）
scenes/battle/battle.tscn        唯一战斗场景；level_id 选关
scripts/ui/battle/               公用表现层（HUD/波次条/技能栏/推进）
scripts/core/ systems/           公用规则/数据
```

## 2. 公用 / 私有

| 内容 | 归属 |
|---|---|
| 命中/伤害/AP/回合/掩体/Hediff/胜负判定 | 公用 core/systems |
| 战斗推进、表现时序、HUD/技能栏/悔棋/波次条 | 公用 ui |
| 地图、家具/门/栅栏摆放、地形 | 关卡数据 / 单文件地图 |
| 初始单位、波次（含触发类型）、脚本、出生格 | 关卡数据 |
| 平衡数值与 AI 权重 | 公用 data/combat、data/ai |

## 3. 新关卡正确做法

1. 用生成器/编辑器导出单文件地图（或关卡）；
2. `battle.tscn` 通过 `level_id` 加载（会自动解析关卡里的 `map` 字段）；
3. 初始单位、波次（trigger）都由关卡文件供给；
4. 关卡特有机制用数据/脚本 action，不复制场景；
5. 新代码只在 `scripts/` 内，不把地图规则写进 `core/systems`。

## 4. 当前例外 / 已知边界

- `LevelContract` 不是战斗入口：BattleScene 仍直接读 `scenario_path` 的 units/waves（契约层只做校验与关卡目录）；
- 波次 HUD 的数据由场景从 `WaveDirector/WaveSpawner` 推入（HUD 不持有状态）；
- 脚本/WAVE3 运行时未实现（P0-4）；
- 相机为朴素跟随（无演出镜头系统）。
