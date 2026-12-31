# 栅栏自定分块设计 v1（待用户审核，未生成材质）

- 用户口径：栅栏可以自由发挥；旧图只作参考；自己设计分块与外形；**分块后先审核**，不直接生成成品。
- 范围：地图已上场 3 型 `Solidfence`、`Picket_Planks`、`Brickfence_short`；16 块/型。
- 分块定义（每块 32×32）：
  - `outer`：主面——板面 / 尖桩 / 砖面（旧图亮部参考）；
  - `side`：柱 + 横档 / 框架（旧图亮灰参考）；
  - `top`：**压顶/顶面**——每段不透明形状的顶部 2px@32（自定，旧图无此独立层）；
  - `trim`：轮廓、暗线、面边界（1px@32，本地绘制）；
  - `void`：透明。
- 与之前 luma 版差异：`top` 压顶是新增的独立材质层；`trim` 作为结构边线统一；不要求与旧图明暗一一对应；后续可继续改分块/外形。
- 边签名：对实际邻接 1000 对（Solid h279/v254、Picket h257/v206、Brick v4）做横/竖分量共识后 **mismatch=0**；`blocking_metrics.json`。
- 审核图：`review_fence_blocks.jpg`（每种：左旧图 4×4 / 右新分块 4×4；橙=outer、浅蓝=side、米白=top、绿=trim、黑=void）。
- 产物：`layers/{type}/face_id/*_face32.png`、`masks/{top,side,outer,trim,void}/`、`edge_signatures.json`。
- **未生成任何材质**；未接入游戏；零 API；重置卡未动。审核通过后才做占位/最终材质与门。
