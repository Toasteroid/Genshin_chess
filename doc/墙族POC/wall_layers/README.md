# 墙族几何分层母版（本地零 API POC）

> 目标：几何/alpha/面分层/边签名全部本地固定；材质只按 mask 换 `top` / `side`（第三材质）/ `outer`，`trim` 本地另绘。重置卡不动。

## 进度

| 组 | 墙型 | 几何 | 边签名 | 材质（占位） | 状态 |
|---|---|---|---|---|---|
| A | bricks / planks / smooth（3） | 三套 alpha 逐块 IoU=1.000；共用一套 | 实际邻接 2255 对 mismatch=0 | 只换 outer（brick/plank/smooth），共享 top/side/trim | 本地通过 |
| B | compactedmachinery / rock / rockflecked / rockflecked_m（4） | 共用 rock alpha（组内 0.9996–1.000） | 实际邻接 62 对 mismatch=0（横向 E/W 分量共识规范化） | 只换 outer（metal/rock/fleck/moss），共享 top/side/trim | 本地通过（地图仅使用前 2 型） |
| C | sandbags（1） | 独立 alpha | 实际邻接 51 对（全竖）mismatch=0（B 模板裁剪 + N/S 共识；**临时**） | outer=沙袋占位；top/side/trim 共享 | 本地 POC（面模板待人工审） |
| 门 | **只用 `door_doorsimple`**（97 次）；其他 5 门不再使用（用户 2027-01-01 确认） | 单张 overlay；无 autotile 边签名 | 无 | 分块 v1 + 占位已出 | 本地 POC；最终只做 doorsimple 材质 |
| 栅栏 | 11 种（8 套几何；地图实际只用 `Solidfence` 636、`Picket_Planks` 464、`Brickfence_short` 6） | 3 型独立 alpha；**自定分块 v1**（用户已同意） | 实际邻接 1000 对 mismatch=0 | 占位 outer/side/top/trim；接缝 0.05/0.14 | 本地 POC（占位已出，待看 A~D） |

## 目录约定

- `A/`、`B/`：`face_id/`（32/256 分面图，黑 void / 灰 top / 浅蓝 side / 橙 outer / 绿 trim）、`masks/{top,side,outer,trim,void}/`、`edge_signatures.json`、`blueprint.json`（B 有）、`placeholder/` 或 `tiles/` + `mat*`、`review_*.jpg`、`*metrics.json`、`README.md`。
- 分面语义：`top`=上表面；`side`=**第三材质**（外侧/内侧立面 + 上缘极细条）；`outer`=外表面（砖/板/岩/金属/苔）；`trim`=边线/描边（本地另绘，不是整圈边框）；`void`=透明。
- 材质生成：**尚未开始**；这里全部是程序化占位。任何正式材质必须经用户确认的管线/额度，并沿用本目录的 face-ID/边签名/trim 规则。

## 验证方法（本地）

- `edge_signatures.json`：每块 N/E/S/W 的 run-length 面签名；实际地图邻接对 mismatch 必须为 0（A 2255、B 62）。
- 材质接缝：同材质实际邻接的边界像素 MAD（A 4.67/14.23；B 0.18/0.34）；无旧 RGB 硬边带、无整圈边框覆盖。
- 实际地图 crop 对旧 32 目检；`*_metrics.json`。
- A 的 E/W 首段 side 1→2px 规范化；B 的横向 E/W 分量共识规范化——这些是**结构规范化**，写入 `face_id`，不依赖旧图颜色。


## 最终材质阶段

- 清单与预算见 [final_materials/README.md](final_materials/README.md)、[material_manifest.json](final_materials/material_manifest.json)。
- 现状（2027-01-01）：**已按“候选 1”生成 25 料**（25 次）+ `trim` 重生成 v2（+1）= **26 次调用**；总余量 118；masters/runtime256/2×2 预览已出，待用户审；**尚未映射最终 tiles/未接入**。


- 2027-01-01 续：最终材质已映射本地 `final_tiles/`，并出实际地图 crop 总览 `final_A-D_door_overview.jpg`；待用户看图决定重生成/换料；仍未接入。


- 2027-01-01 第一轮修正：A 的 void mask 反转 bug 已修 + A 重生成 5 张材质（总调用 31，余 113）；C 本地调土黄；门本地镜像；审核图 `final_materials/zoom/zoom_A_v2.jpg`、`zoom_C_ochre.jpg`、`zoom_door_mirror.jpg`。


- 2027-01-01 第二轮修正：D 重生成 5 张干净高调材质 + 中灰 frame（累计 36 调用，余 108）；门底深色带改浅门槛；A/C/B 未动；审核 `final_materials/zoom/zoom_D_v3_clean.jpg`、`zoom_door_v3.jpg`。


- 2027-01-01 第三轮修正：D 改为暖木材质（重生成 4 张，累计 40 调用，余 104）；Brickfence 用 A 米白砖；门 v3 浅门槛；A/C/B 未动；审核 `final_materials/zoom/zoom_D_v4_wood.jpg`、`D_v3_wood_materials.jpg`。


- 2027-01-01 第四轮：D 分块重建 v2（保留旧 alpha 整块木头，取消 top/side/trim 碎片；1000 对 alpha 边签名 0）；审核 `final_materials/zoom/zoom_D_v5_singlebody.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第五轮：D 抄旧 alpha 并填实 Picket 尖桩内部孔洞（12 块，4–10px@32）；黑方孔消失；alpha 边签名 1000 对仍 0；审核 `final_materials/zoom/zoom_D_v6_filled.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第六轮：D 完全抄旧 alpha（不填孔/不改孔，48 张 alpha 与旧图逐像素一致）；审核 `final_materials/zoom/zoom_D_v7_exactalpha.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第七轮：D 干净部件 v8（旧 alpha + 浅橡尖桩/中褐柱档/深褐细描边，去掉 top 2px 噪点）；根因=把形状当 alpha；审核 `final_materials/zoom/zoom_D_v8_parts.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第八轮：D 真正重画 v10（16 块/型，纯几何：等宽尖桩/横档/柱/压顶；旧图只读拓扑与边剖面；alpha 边 1000 对 0）；审核 `final_materials/zoom/zoom_D_v10_redraw.jpg`、`D_v10_redraw_sets.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第九轮：D v10 描边从 1px@32(8px@256) 改为 2px@256；尖顶朝上、倒三角消失；审核 `final_materials/zoom/zoom_D_v10_redraw.jpg`；零新增 API（累 40，余 104）。


- 2027-01-01 第十轮：D v10 通过；门重画 v2（对称双开/浅门槛/细描边）；ABCD+门地图预览 `final_materials/maps/map_overview_ABCD_door.jpg`；A/B/C 仍旧几何+材质，未高精度重画；零新增 API（累 40，余 104）。


- 2027-01-01 第十一轮：A/B/C 高精度重画 v3（16 块/型纯几何；alpha 边 2328 对 0）；写入 game 资产（墙 128 + 门 + 栅栏 48，256 HD；旧 32 备份 rollback）；声明 footprint single；asset_index 443；volume_fingerprints 重签；MapView 修 256 门 Sprite 缩放与共享 rotation bug；新增 `test_wall_hd` 25 项；实拍 `final_materials/screenshots/real_{A,B_rock,B_lake,C,D,D_picket,door}.png`；全量运行中。


- 2027-01-01 全量绿：362 套件 / 12,325 断言 / 0 失败 / WALL 171.2s；ARCH/FRESH/COMMIT PASS、SMOKE=0；修 editor_assets 256 墙/门占格与生成物重签；实拍 screenshots/real_*.png。


- 2027-01-01 第十二轮：修角部转弯回归（角块竖臂内侧翼在横臂顶面让位，top 补成 L；alpha 边签名不变）；实拍 `screenshots/real_A_corner.png`；指纹重签；全量运行中。


- 2027-01-01 第十三轮：角部倒角白条补齐（只清 y0+1..oy0-1，保留 y0 倒角行）；实拍 `screenshots/real_A_corner.png`；全量未重跑（等用户确认）。


- 2027-01-01 角部修正后全量：362 套件 / 12,325 断言 / 0 失败 / WALL 175.2s；ARCH/FRESH/COMMIT PASS、SMOKE=0；用户确认“已经没问题了”。
