# TASKS.md — 当前任务看板

> 更新时间：2026-11-28。只保留仍然有效的任务；旧快照里的 UI-01~UI-24、导出契约、家具/门等任务已完成，不再重复列。
> 状态：DONE / DOING / TODO / BLOCKED。

## DONE

| 任务 | 结果 |
|---|---|
| P0-1 单文件导出契约/校验 | schema_version=2；props w/h/rotated/kind；未登记素材导出失败 |
| P0-2 家具 footprint / 门 / 半掩体 | GridState 唯一持有门；开门技能；半掩体只认 4 邻；出生点占用报错 |
| 家具/门/墙语义校验 | MapLoader 逐 palette/家具 kind；缺声明拒绝加载 |
| P0-3 波次核心 | WaveDirector → WaveSpawner → BattleScenario；start/cleared/turn；8 邻找格；真实 115×90 三波 6→7→3 |
| 新家具 | 31 件整图烘焙、四向变体、多格占格、可染色标记；Godot 整图中心落位 |
| 新武器/子弹 | 11 武器 + 4 子弹 32×32；索引；reap/growth 基础结算 |
| 栅栏 | 11 组 × 16 变体；半身掩体；自动/幽灵连接；系列折叠；方向表显式查表 |
| 编辑器体验 | 多格家具卡片预览、透明背景、门旋转、墙/栅栏幽灵连接 |

## DOING

| 任务 | 剩余 |
|---|---|
| P0-3 波次收口 | 波次 HUD、胜负条件、真实 BattleScene 三波交互验收 |

## TODO

| 优先级 | 任务 | 验收 |
|---|---|---|
| P0-4a | 时间轴/脚本数据协议 | dialogue/retreat/suicide/spawn/wait/camera 字段稳定 |
| P0-4b | 脚本运行时 | 触发 → 动作；失败 push_error + HUD；不阻塞战斗 |
| P0-4c | WAVE3 剧本 | 用户提供人话剧本；缺失字段先确认；对话/镜头/后撤/3 自杀 |
| P0-4d | 编辑器时间轴 | 至少表单编辑 trigger/speaker/text/target；可导出 |
| P0-4e | 怪物主动技能 | 精确瞄准/纵火狂/防御强化：AP/CD/目标/ Hediff/AI |
| P0-5 | 最终 115×90 E2E | 最终单文件全链路、计数对拍、性能、截图、游戏入口 |
| P1 | 最终地图确认 | 用户编辑器导出最终单文件；旧文件不作为最终版 |

## BLOCKED

| 任务 | 卡点 |
|---|---|
| WAVE3 完整演出 | 等用户提供人话剧本；speaker/文本/镜头/后撤格/自杀顺序/结束条件未齐 |
| 怪物技能执行器 | 需确认“正前方 3 格”、AP1/2 选择、CD 时点、AI 优先级 |
