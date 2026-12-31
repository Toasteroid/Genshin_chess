# 栅栏（地图已上场 3 型）本地零 API POC

- 范围：`Solidfence`（636 格）、`Picket_Planks`（464 格）、`Brickfence_short`（6 格）；三者共 **1000 对**实际邻接（同型；Solid h279/v254、Picket h257/v206、Brick v4）。其余 8 型未上场，未做/不在重置额度关键路径。
- face-ID：`outer`=主面（旧图亮部 >195：板/尖桩/砖）；`side`=柱/横档/亮边（155–195）；`top` **留空**（栅栏无顶面）；`trim`=暗线+面边界；`void`=透明。旧图亮度分层。
- 边签名：实际邻接 1000 对，原始 N/S/E/W 有 1px 差；按各型横/竖分量共识规范化后 **mismatch=0**。
- 占位换材质：`Solidfence` / `Picket_Planks` / `Brickfence_short` 各自 outer；共享 side/trim；程序化周期占位。
- 材质接缝：同型实际邻接 990 对，MAD mean **22.53** / max **89.91**（0–255）——**偏高**：`Picket_Planks` 的尖桩/缝隙与旧图在边界处材质带不一致，占位的 outer 图案不能代表最终材质；边签名/形状已对齐，但最终材质前需重做 boundary 材质或更细的面分层（例如尖桩逐个的 outer/side）。
- 地图 crop：`review_fence_map_crop.jpg`（`fairy_village_trainground` 6,53 起 14×10，fence 35/140；旧 32 / 占位）；`Solidfence/Picket_Planks/Brickfence_short_face_blueprint.png`；`layers/{type}/face_id`、`masks`、`edge_signatures.json`、`tiles/`、`matF_*`、`fence_metrics.json`。
- 说明：占位非最终美术；未接入；零 API；重置卡未动。下一步：门（地图实际只用 `door_doorsimple` 97 次）+ 栅栏材质接缝细化。


## 2027-01-01 后续：自定分块 v1 已获同意 + 占位

- 用户同意自定分块 v1；占位材质见 `design/`；实际邻接 990 对接缝 mean 0.05/max 0.14；旧 luma 版（tiles/）仅留对比，不再作为主线。
