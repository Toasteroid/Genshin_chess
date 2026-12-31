# 栅栏自定分块 v1 + 占位材质（用户已同意分块；材质为占位）

- 用户口径：栅栏可自由发挥，旧图仅参考；分块 v1 已审核“没看出来有什么问题，同意”；先生成临时占位材质看 A~D 效果。
- 分块：`outer`=主面（板/尖桩/砖）；`side`=柱+横档；`top`=压顶（每段不透明顶部 2px@32）；`trim`=轮廓/面边界；`void`=透明；实际邻接 1000 对边签名 mismatch=0。
- 占位材质：`outer` 按型（Solidfence=素面、Picket_Planks=木尖桩、Brickfence_short=砖）；`side`=柱/框；`top`=压顶浅石/雪；`trim`=深线；周期 256 世界坐标采样；`matD_*_256.png`、`tiles/{type}__{tile}.png`。
- 占位实际邻接接缝（990 对）：MAD mean **0.05** / max **0.14**（0–255）；相对旧 luma 版的 22.5 大幅下降，形状/边签名已对齐。
- 审核图：`review_fence_blocks.jpg`（分块）、`review_D_sets.jpg`（3 型 4×4 占位）、`review_D_map_crop.jpg`（fairy_village_trainground 6,53 起 14×10，fence 35/140）；A~D 总览 `../../A-D_placeholder_overview.jpg`。
- 未接入游戏；零 API；重置卡未动；占位非最终手绘。
