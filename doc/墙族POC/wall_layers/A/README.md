# A 组墙几何分层（已保存）

- 墙型：`wall_atlas_bricks` / `wall_atlas_planks` / `wall_atlas_smooth`（16 块/套；alpha 逐块 IoU=1.000；**同一套几何**）。
- `face_id/{tile}_face32.png`：32×32 四类结构层（黑=void、灰=top 顶面、浅蓝=side 第三材质、橙=outer 外表面）+ 绿=trim 边线（本地另绘）。
- `masks/{top,side,outer,trim,void}/{tile}.png`：分别的 32px 二值 mask，供材质填充/后续生成使用。
- `edge_signatures.json`：每块 N/E/S/W 的 run-length 边签名。
- 规则：top=旧图亮度<115；side=115–195（外侧/内侧立面 + 上缘细条，第三材质）；outer=>195（砖/板面）；trim=面边界另绘 1px@32；void=透明。E/W 边首段 side 1→2px 做结构规范化（修旧图 1px 手绘差）。
- 验证（`face4b_metrics.json`）：实际地图 A 组邻接 2255 对边签名 mismatch=0；材质接缝同材质 2215 对 mean 4.67/max 14.23；alpha 三套一致。
- `placeholder/`：本地程序化**占位材质**（非最终手绘）；`tiles4b/{wall_type}__{tile}.png`；仅换 outer，共享 top/side/trim。
- 未接入游戏；生成/素材管线仍待用户确认后用重置卡。
