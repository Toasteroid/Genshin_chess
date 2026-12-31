# C 组墙 sandbags（本地零 API POC，临时面模板）

- 墙型：`sandbags_atlas`（16 块，独立 alpha；地图使用 65 格，集中在 `winter_palace_01`）。
- 旧沙袋图整片米黄/深褐（亮度几乎全 <115；115–155 只有细线），**无法用亮度分 top/side/outer**；本版采用**结构模板**：把 B 组 rock 的 face-ID 裁剪到 C 的 alpha，再做实际邻接的竖向 N/S 边共识规范化。
- 实际地图 C 组邻接 **51 对，全是竖向**；原始 14 对差 1px；N/S 分量共识后 **mismatch=0**；材质接缝 mean/max **0.1/0.1**。
- 产物：`face_id/`（32/256；灰 top / 浅蓝 side / 橙 outer / 绿 trim / 黑 void）、`masks/{top,side,outer,trim,void}`、`edge_signatures.json`、`tiles/`（占位 4 材质：顶面沙、side 浅沙、outer 沙袋、trim 深）、`matC_*`、`review_C_sets.jpg`、`review_C_map_crop.jpg`（winter_palace_01 55,27 起 12×8，sandbags 14/96）、`C_metrics.json`。
- **临时性说明**：C 的面模板来自 B，不是从沙袋自身结构推导；边缘/接缝指标通过，但地图 crop 的占位材质与旧沙袋包裹形状并不完全对应，需要人工审；正式使用前应改为沙袋自身结构面标签（人工/3D）。
- 未接入游戏；零 API；重置卡未动。
