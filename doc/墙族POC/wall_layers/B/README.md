# B 组墙几何分层（本地零 API POC）

- 墙型：`compactedmachinery_atlas` / `rock_atlas` / `rockflecked_atlas` / `rockflecked_atlas_m`（16 块/套）；alpha 取自 `rock_atlas`（B 组内 0.9996–1.000，统一为一套几何）。
- **地图实际使用**：`compactedmachinery_atlas`（60 格）、`rock_atlas`（27 格）；`rockflecked_atlas` / `rockflecked_atlas_m` 当前地图未使用（仍做同几何母版）。
- `face_id/{tile}_face32.png` / `_face256.png`：黑=void、灰=top 顶面、浅蓝=side 第三材质（外侧/内侧立面 + 上缘细条）、橙=outer 外表面、绿=trim 边线（本地另绘）。
- `masks/{top,side,outer,trim,void}/{tile}.png`：32px 二值 mask。
- 分面来源（旧 `rock_atlas` 亮度）：top=115–155；side=155–195；outer=>195；trim=暗线<115 + 面边界；void=alpha 0。`compactedmachinery` 全暗、`rockflecked_m` 彩色，不能用亮度直接分面，故 B 组共用 rock 的结构母版。
- 边签名：实际地图 B 组邻接只有 **62 对（全为同型：compactedmachinery×41、rock×21，横/竖）**；原始 E/W 有 1px 宽度差；对横向 E/W 边做**分量共识规范化**（实际邻接连成的分量：`r3c2 E / r1c2 W / r1c2 E / r1c0 W`；取分量内多数边型，统一写入）后 **mismatch = 0**；竖边原本 0。
- 换材质（占位，非最终）：top/side/trim 共享；outer 分别 `metal`（compactedmachinery）/`rock`/`fleck`（rockflecked）/`moss`（rockflecked_m）；本地程序化周期材质，世界坐标采样。
  - 实际邻接材质接缝（62 对）：MAD mean **0.18** / max **0.34**（0–255）。
- 实际地图 crop：`review_B_map_crop.jpg`（`betegale_lake_01` 3,30 起 12×8，B 组仅 10/96，较稀疏；旧 32 / 占位）；4 套对照：`review_B_sets.jpg`；face-ID：`B_face_blueprint.png`。
- 限制/待办：B 组几何/接缝仅用实际地图 62 对验证；rockflecked/_m 未上场，未做地图验证；材质为占位；未接入游戏；重置卡未动。
