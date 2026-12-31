# 墙/栅栏/门 最终材质清单 v1（PLAN ONLY；未调用 API；重置卡未动）

> 日期：2027-01-01
> 前提：A/B/C/D/门 的几何、分块、边签名、占位均已本地通过；只生成**无形状材质片**，几何/对接/alpha/trim 全部本地固定。
> 依据：用户“门只用 door_simple，其他不会用；材质图可以多要一些；各种材质都可以搞，不会浪费”。

## 1. 范围（只算地图实际用到）

| 类别 | 已上场 | 资产格数 |
|---|---|---:|
| 墙 A 组 | bricks 1230、planks 967、smooth 87 | 3 型 ×16 |
| 墙 B 组 | compactedmachinery 60、rock 27（rockflecked/_m 未上场） | 2 型 ×16 |
| 墙 C 组 | sandbags 65 | 1 型 ×16 |
| 栅栏 D 组 | Solidfence 636、Picket_Planks 464、Brickfence_short 6 | 3 型 ×16 |
| 门 | **只用 door_doorsimple** 97；其余 5 门不再使用 | 1 |

- **重置卡口径（墙+栅栏 16 块/型）**：6×16 + 3×16 = **144 张**；门 1 张不在该口径内（另算）。
- 备选料（未上场 B 的 fleck/moss、替换/混搭变体）单列为 optional；不占用必需项。

## 2. 材质清单（16 必需 + 9 可选）

| # | 材质 id | 层 | 用于 | 候选 | 优先级 |
|---|---|---|---|---|---:|
| 1 | `top_stone` | top | A+B 顶面（共享） | 3 | P0 |
| 2 | `side_stone` | side | A+B 第三材质（外侧/内侧立面+上缘；共享） | 3 | P0 |
| 3 | `outer_brick` | outer | A bricks | 3 | P0 |
| 4 | `outer_plank` | outer | A planks | 3 | P0 |
| 5 | `outer_smooth` | outer | A smooth | 2 | P1 |
| 6 | `outer_rock` | outer | B rock | 3 | P0 |
| 7 | `outer_metal` | outer | B compactedmachinery | 3 | P0 |
| 8 | `sandbag` | outer/top/side | C sandbags（三层共用，单面近似） | 3 | P0 |
| 9 | `fence_solid` | outer | D Solidfence | 2 | P1 |
| 10 | `fence_picket` | outer | D Picket_Planks | 3 | P0 |
| 11 | `fence_brick` | outer | D Brickfence_short | 2 | P1 |
| 12 | `fence_frame` | side | D 柱+横档（共享） | 2 | P0 |
| 13 | `fence_cap` | top | D 压顶 + 门压顶（共享） | 2 | P0 |
| 14 | `door_panel` | outer | door_doorsimple 门板 | 3 | P0 |
| 15 | `door_frame` | side | door_doorsimple 门框 | 2 | P1 |
| 16 | `trim` | trim | 全部组的边线/缝线（共享） | 2 | P0 |
| 17 | `outer_fleck` | outer | B rockflecked（未上场，备选） | 2 | P2 |
| 18 | `outer_moss` | outer | B rockflecked_m（未上场，备选） | 2 | P2 |
| 19 | `outer_brick_cold` | outer | 冷蓝灰砖变体 | 2 | P2 |
| 20 | `outer_plank_dark` | outer | 深色木板变体 | 2 | P2 |
| 21 | `outer_rock_dark` | outer | 深色岩面变体 | 2 | P2 |
| 22 | `sandbag_light` | outer/top/side | 浅色沙袋变体 | 2 | P2 |
| 23 | `door_panel_iron` | outer | 铁质门板变体 | 2 | P2 |
| 24 | `fence_picket_dark` | outer | 深色尖桩变体 | 2 | P2 |
| 25 | `fence_solid_wood` | outer | 木纹实心板变体 | 2 | P2 |

完整 prompt 摘要/映射/预算：`material_manifest.json`。

## 3. 映射（每个 geometry 组只换材质，不改形状）

| 组 | top | side | outer | trim |
|---|---|---|---|---|
| A bricks/planks/smooth | top_stone | side_stone | outer_brick / outer_plank / outer_smooth | trim |
| B compactedmachinery/rock | top_stone | side_stone | outer_metal / outer_rock（+optional fleck/moss） | trim |
| C sandbags | sandbag | sandbag | sandbag | trim |
| D fences | fence_cap | fence_frame | fence_solid / fence_picket / fence_brick | trim |
| door_doorsimple | fence_cap | door_frame | door_panel | trim |

## 4. API 预算（重置卡 144 张口径）

| 项 | 候选/调用 | 说明 |
|---|---:|---|
| 必需 16 料 | **41** | 9 个 P0 各 3 候选 + 6 个 P1/P0 各 2 + trim 2 |
| 可选 9 料 | 18 | 未上场 B 2 + 变体 7，各 2 |
| 备用重试 | 8 | 仅当候选不达标/接口失败时用 |
| **合计上限** | **67** | 占 144 的 **46.5%**；剩余 **77 张** |
| 若跳过全部可选 | 49 | 占 144 的 34%；剩余 95 |

- 每张 1024×1024 master → 本地缩 256 runtime；**候选多出**是选择空间，不是浪费：材质不带形状，分组/墙型调整只需重映射；未选候选保留备用。
- 每张必须过：四方连续（wrap 边差 ≤4/255，可本地轻修）、无墙/门/场景/边框/文字/大面积方向阴影、风格/低饱和/晨雪冷调、2×2 平铺目检；再进 material seam/地图 crop 验证。
- 生成方式：MiniMax-H3-Image edits，带 **1–2 张已验收风格参考**（如 B5 家具/ P2 植被或 v3 砖墙 raw；只取画风/笔触/配色，不取内容）+ 材质 prompt。**整图材质片**，不是手拼；本地只做裁切/平铺/映射（用户已确认的“几何母版+换材质”路线）。
- 零容错关系：几何/对接/alpha/边签名已固定，材质不会导致“拼不上”；候选未选/换料不会破坏墙形；预算余量 77 张。

## 5. 建议执行顺序（需用户批准后才会调用 API）

1. **Pilot（6 张）**：`top_stone`、`outer_brick`、`outer_plank`、`outer_rock`、`sandbag`、`door_panel` 各 1 候选 → 本地 wrap/配色/2×2 平铺 + 用户看风格；
2. 通过后：P0 补齐候选（27 张内已含 pilot）→ P1（其余必需料）→ 可选备选；
3. 每料选定 1 张 → 填 256 映射 → 跑 A/B/C/D/门最终 tiles + 实际地图 crop + 边签名/材质接缝；
4. 全部本地验收后再谈接入与重置卡收尾。

## 6. 待确认

- [ ] 清单范围：必需 16 + 可选 9 是否都做？还是先只做必需 16（41 张）？
- [ ] 候选数：P0 3 / P1 2 / 可选 2 是否合适？
- [ ] 是否先跑 6 张 pilot 审风格，再继续剩余？


## 7. 生成结果（2027-01-01，候选 1 模式）

- 用户指示：**候选 1 就行，发现不对的再重新生成**。25 料各生成 1 张，全部 attempt 1 = **25 次调用**；`trim` v1 生成成白底放射羽毛（不对），重生成 v2（深蓝灰墨线/水彩墨晕）成功 = **+1 次**；**共 26 次调用**；按 144 口径余 **118 张**。
- 产物：`candidates/{id}_v1.png`（trim 用 `trim_v2.png`）、`masters/{id}.png`（1024 无缝修正后）、`runtime256/{id}.png`（256）、`raw/`、`gen_log.json`、`materials_contact_sheet_v1.jpg`、`materials_tiled_2x2_v2.jpg`、`materials_metrics_v1/v2.json`。
- 风格：25 料均为水彩+细线、低饱和晨雪冷调；具体：top_stone 冷灰石、side_stone 浅石砖、outer_brick 米白砖、outer_plank 木板、outer_smooth 灰泥、outer_rock 雪岩、outer_metal 古铜铁板、sandbag 麻布沙袋、fence_solid 实心板、fence_picket 尖桩木板、fence_brick 砖、fence_frame 木/铁梁、fence_cap 浅石/雪、door_panel 米白门板（带板框）、door_frame 深铁框、trim 深蓝灰墨、可选 9 料均生成。
- 本地无缝：AI 原始 4 边并不严格无缝；统一做 offset+crossfade 160px 无缝修正；`materials_tiled_2x2_v2.jpg` 为 2×2 平铺预览（未见明显接缝/镜像感）；`runtime256` 用于最终映射。
- 观察：`door_panel` 生成为带框的门板格（更适合作为门板材质，不是整扇门）；`trim` v2 已改为深墨；其余待用户审。
- **尚未做的**：把最终材质映射到 A/B/C/D/门 masks、生成最终 256 tiles、实际地图 crop。等用户审完材质（指出要重生成哪张）后再做本地映射；不耗 API。


## 8. 最终材质本地映射结果（2027-01-01，零额外 API）

- 用 25 料 runtime256 按 manifest 映射到 A/B/C/D/门 masks，生成 `final_tiles/{A,B,C,D,door}` 共 16×6 墙 + 16×3 栅栏 + 1 门 = 97 张 256 最终 tiles（A 3 型、B 4 型、C 1 型、D 3 型、门 doorsimple）。
- 材质接缝（实际邻接，0–255）：A mean 3.59 / max 3.72（2215 对）；B 6.80 / 12.95（62）；C 7.94 / 7.94（51）；D 11.17 / 31.33（990）。A 最稳；D 偏大（fence 图案边界），B/C 中等。
- 实际地图 crop：`final_crop_A.jpg`（fairy_village_01 97,40）、`final_crop_B.jpg`（betegale_lake_01 3,30）、`final_crop_C.jpg`（winter_palace_01 55,27）、`final_crop_D.jpg`（fairy_village_trainground 6,53）、`final_crop_door.jpg`（fairy_village_01 48,41）；总览 `final_A-D_door_overview.jpg`。
- 初看：A 顶面石纹偏花/棋盘感；B 与旧棕褐 compactedmachinery 色调差异大（rock 偏雪白）；C 整体偏白、沙袋色不如旧图暖；D 栅栏偏亮、接缝最大 31；门偏灰。均为**第一版材质直接映射**，需用户审后决定重生成哪张/是否调映射（如调 top 材质、换 outer_metal/rock 色调、C 换 sandbag_light、D 换 fence 系列、门换 door_panel 变体）。
- 未接入游戏；未跑游戏测试；重置卡未再动（累计 26 次调用）。


## 9. 第一轮修正（2027-01-01，用户反馈）

- 用户反馈：A 不合格（颜色/立体感/砖木质感）、B 通过、C 不像沙袋要土黄、D 通过、门似乎不对称；并选择：A 重生成材质并调尺度（外表面接近旧图：细白砖/细板、低对比）、门本地强制镜像、C 本地调土黄。
- **A 的硬 bug**：`A/masks/void` 之前存成了 opaque（反的），导致 A 最终 alpha/映射错误；已修正为透明并重建 A final tiles。另重生成 5 张 A 材质（+5 次调用）：`top_stone` 中深灰低对比石、`side_stone` 中灰、`outer_brick` 细密米白砖、`outer_plank` 细密浅木板、`outer_smooth` 米白灰泥；`trim` 保留。候选 `*_v2_A.png`；母版 `masters/A_v2/`；运行时 `runtime256/A_v2/`；A 最终重建；审核图 `zoom/zoom_A_v2.jpg`、`A_v2_materials.jpg`。
- **C**：本地把 `sandbag` 调成土黄（`materials_derived/sandbag_ochre_master/256.png`；v3 更沉、低饱和；C 三层共用）；审核图 `zoom/zoom_C_ochre.jpg`。
- **门**：本地以左半为基准强制左右镜像（`final_tiles/door/door_doorsimple.png`）；审核图 `zoom/zoom_door_mirror.jpg`。
- 调用：A v2 5 张（全部 attempt 1）；累计 **31 次**（26+5），按 144 口径余 **113**；B/D 未动。
- 待用户再审 A v2 / C v3 / 门镜像；通过后再更新总览/最终验证；仍未接入。


## 10. 黑色虚线归因与修复（2027-01-01）

- 用户问“为什么会有黑色虚线？”——来源是 **trim 描边层**，不是材质图案/接缝：
  - A 旧实现把每个面边界的**两侧**都标成 trim（约 2px@32），C/D 还把旧图 dark-outline 区域并入 trim；`trim` 材质是深色墨线（trim_v2），于是映射后出现粗黑带/短虚线。
  - 已修：trim 掩码改为 **1px 单侧面边界**（并去掉 C/D 旧 dark-outline 并入）；A 的 trim 改用 `side_stone` 同色、C 改用土黄 `sandbag` 同色，因此 A/C 黑线消失；B/D 同步为 1px（D 的 trim 基本为空）。
  - 重建 A/B/C/D final tiles；审核图：`zoom/zoom_A_v4_notrim.jpg`、`zoom/zoom_C_v5_notrim.jpg`、`zoom/zoom_D_v2_trimfix.jpg`；C 土黄 v3、门镜像仍在。
- 未新增 API；累计仍 31 次（余 113）。A v2 材质/B 不变；D 仅 trim 变细，若你觉得 D 少了描边可只对 D 恢复 trim 1px 深色或改柔和色。


## 11. 第二轮修正（2027-01-01，D 脏色与门深色带）

- 用户反馈：A、C 通过；D 颜色太脏，有大量意义不明的黑点/噪点；门下方有一条意义不明的深色带；并提醒“拼颜色之前先考虑哪些颜色能拼在一起，不要盲目拼”。
- **D 原因**：旧 D 材质含高频深色细节（铁艺铆钉/网格、深色木槽、晶洞蓝纹、深色砖缝）；映射到 32px 的细柱/压顶/尖桩后变成黑点/噪点；且整体明度对不上旧图的高调白栅栏。
- **D 修复**：重生成 5 张高调干净材质（+5 调用，全部 attempt 1）：`fence_solid`/`fence_picket`/`fence_brick`/`fence_frame`/`fence_cap`；浅色、低对比、无黑点/铆钉/深色花纹；本地把 `fence_frame` 压到中灰（×0.72）做价值分层。候选 `*_v2_D.png`；母版 `masters/D_v2/`、`runtime256/D_v2/`；审核 `zoom/zoom_D_v3_clean.jpg`、`D_v2_materials.jpg`。
- **门原因**：门底部 side mask（底部 4px@32）之前填深色 `door_frame` → 深色带；旧门底是浅灰门槛。**修复**：side 改用 `fence_cap` 浅色门槛，保留左右镜像；审核 `zoom/zoom_door_v3.jpg`。
- **配色原则（后续）**：每组先定价值层次与色相，再拼材质——A：中深灰顶 / 中灰侧 / 浅米白砖板；B：中灰顶 / 浅灰侧 / 浅岩或暗金属；C：土黄沙袋；D：象牙白外表面 + 中灰框 + 浅色压顶；门：象牙门板 + 浅门槛 + 深色细线。**小面积部位禁止用高对比/深色高频纹理**（会变黑点）。
- 调用：D v2 +5（累计 36，余 108）；A/C/B 未动；未接入。


## 12. 第三轮修正（2027-01-01，D 改木栅栏）

- 用户质问：为什么非要和白色过不去？栅栏不应该是木头材质纹理吗？——我此前把“干净浅色”误做成高调白色（沿用旧白栅栏），方向错了；栅栏应为木料。
- 重新生成 4 张木头材质（+4 调用，全部 attempt 1）：`fence_solid` 浅橡木（暖蜜木色）、`fence_picket` 暖蜂蜜木竖纹、`fence_frame` 深胡桃木、`fence_cap` 暖蜜木压顶+薄雪；候选 `*_v3_wood.png`；母版 `masters/D_v3/`；运行时 `runtime256/D_v3/`。
- D 映射：Solidfence→fence_solid；Picket_Planks→fence_picket；Brickfence_short→A 的 `outer_brick`（米白砖，不是白漆）；side→fence_frame；top→fence_cap；trim 1px（D trim 基本为空）。重建 48 张 D final tiles。
- 审核图：`zoom/zoom_D_v4_wood.jpg`（地图 crop）、`D_v3_wood_materials.jpg`（木料）、`D_v4_sets.jpg`（3 型 4×4）；A/C/B/门未动；累计调用 40（余 104）；未接入。
- 配色原则更新：D 走**暖木色体系**（浅橡/蜂蜜/胡桃，木色饱和 0.22–0.38、明度分层），不再用白色；Brickfence 保留米白砖（名称/旧图是砖），若你要也改木色可以再说。


## 13. 第四轮：D 分块重建 v2（承认材质救不了形状）

- 用户：还是脏；不是更改材质能救回来的；从形状构建上整个错了；对比左侧栅栏的形状/噪点/分区。
- **根因**：D 分块 v1 的 `top`（每段不透明顶部 2px）+ `side`（155–195 亮部）+ `trim` 把旧栅栏切成细碎面；映射到 32px 后变成锯齿、短线和噪点。材质只能遮，不能修。
- **v2 重建**：保留旧 alpha（与旧图轮廓逐像素一致、干净）；所有不透明 = 一整块 `outer`（木头/砖）；`top/side/trim` 全空；不再用亮度分块；D 实际邻接 1000 对 alpha 边签名 mismatch=0。
- 最终 D：Solidfence=浅橡木、Picket_Planks=蜂蜜木、Brickfence_short=A 米白砖（整块）；48 张重建；审核 `zoom/zoom_D_v5_singlebody.jpg`、`D_v5_singlebody_sets.jpg`、`fences/design_v2/`。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。


## 14. 第五轮：D 的黑色方孔（Picket 尖桩孔）

- 用户：中间空出来的地方一堆小黑点；直接抄左侧蒙版。
- **根因**：旧 `Picket_Planks` alpha 在尖桩中间自带小透明孔（12 块，4–10px@32）；单块 alpha 映射到木色后成了明显黑方孔；左侧旧图同样有孔，只是白色小孔不显眼。
- **修复**：直接抄旧 alpha（轮廓一致）；把**内部透明孔洞**（不连通外部）填实；Solidfence/Brickfence 无孔；D 1000 对 alpha 边签名仍 mismatch=0；重建 48 张 D final tiles；审核 `zoom/zoom_D_v6_filled.jpg`。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。


## 15. 第六轮：D 完全抄旧 alpha（不再填孔）

- 用户：旧孔洞规则、可预测；我的孔洞像狗啃、一大一小、不规则。
- **根因**：上一轮“填内部孔洞”只填了部分孔（不连通外部的），剩下的缺口/孔大小不一 → 不规则。旧 alpha 的孔/缺口是规则重复的，不该改动。
- **修复**：不做任何填孔/改孔；D 48 张 alpha 直接逐像素使用旧 alpha（重复 8× 后与旧图完全一致，mismatch=0）；D 1000 对 alpha 边签名仍 0；重建 final；审核 `zoom/zoom_D_v7_exactalpha.jpg`。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。


## 16. 第七轮：D 干净部件 v8（根因：把形状当 alpha）

- 用户连问 7 版为何不像左侧、肥大丑陋；根因：**旧栅栏的“细/干净”不是 alpha，而是内部件（亮尖桩/浅灰柱档/深描边）的清晰分区与明暗**。我先是 luma + top 2px + 深色脏材质 → 碎噪点；后改成“一整块木头” → 尖桩+横档黏成肥块；两次都错在把形状等同于 alpha。
- v8：不填孔、不改 alpha、不重画轮廓；干净部件：`outer`=旧亮部（尖桩/板/砖：浅橡或 A 米白砖）；`side`=155–195（柱/横档：中褐木）；`trim`=暗线+边界（深褐细描边）；`top` 留空（去掉 top 2px 噪点源）；`alpha`=旧 alpha（孔洞同旧）。
- 审核：`zoom/zoom_D_v8_parts.jpg`；材质：`D_v3/fence_solid`（浅橡）+ 本地派生 `materials_derived/fence_midbrown_256.png`（中褐）+ `D_v3/fence_frame`（深褐描边）+ A `outer_brick`（砖栅栏）。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。若这版仍不像，下一步再按用户同意的“重画 16 块新轮廓”做（不再用旧 alpha）。


## 17. 第八轮：D 真正重画（v10，不再用旧 alpha）

- 用户：之前一直说重画、一直用旧图凑合？立刻重画，保证全等！
- 承认：是。v8 仍是旧 alpha + 旧明暗；之前没有真正重画。
- **v10**：D 每型新增 16 块，**纯几何构建**：
  - Picket：3 根等宽尖桩（同一模板、同一宽度、同一间距）+ 两条横档（y=12–16/19–23）+ 柱（6px）+ 两端柱（8px）+ 压顶（浅木）+ 细描边；
  - Solid：整块面板（y=7–26）+ 同样柱/端柱/压顶/描边；
  - Brick：砖面（y=8–24，用 A 米白砖）+ 同样柱/端柱/压顶/描边；
  - 旧图只用于读 16 块连接拓扑与边剖面（保证插槽对接），不取任何像素形状/明暗。
- 验证：alpha 边 1000 对 mismatch=0；尖桩/板/柱按同一模板重复，无“左/右半明暗”，不再歪；审核 `zoom/zoom_D_v10_redraw.jpg`、`D_v10_redraw_sets.jpg`；分块 `fences/design_v3_redraw/`。
- 材质：浅橡（外表面）、本地中褐（柱/横档）、浅木压顶、深褐描边、A 米白砖（Brickfence）。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。


## 18. 第九轮：倒三角是粗描边，不是尖桩画反

- 用户指出：尖桩顶部的倒三角明显画反了。
- **原因**：`trim` 描边原为 1px@32 = **8px@256** 的粗环；它包住尖顶，深色在尖顶形成朝下的倒三角（视觉上像尖桩尖反了）；尖桩几何本身是 y=5 宽 2 → y=6 宽 4 → y=7 宽 6 的朝上三角。
- **修复**：trim 改为 **256 空间 2px 内环**（约 0.25px@32 的细线）；重建 D v10 final；尖顶为朝上的浅橡木尖 + 细深褐线；审核 `zoom/zoom_D_v10_redraw.jpg`。
- 零新增 API（累计 40，余 104）；A/C/B/门未动。


## 19. 第十轮：D v10 通过；门重画 v2；ABCD+门 地图预览

- 用户：D v10 很好；要看真正接入地图的 ABCD 和门；门也需要这样重画；只有高精度重画才能保证美术质量。
- **门重画 v2**（本地几何，非旧 alpha）：30×21 对称双开门；`side`=中褐框/中缝/柱，`outer`=浅橡双门板，`top`=浅木门楣+门槛，`trim`=2px@256 细环 + 深褐把手；严格左右镜像（mirror diff=0）；数据 `doors/redraw_v2/`；最终 `final_tiles/door/door_doorsimple.png`；审核 `maps/map_door.jpg`、`maps/map_A_door.jpg`。
- **地图预览**（按地图真实格位替换最终 tiles，等价接入后画面；尚未写入 game 资产）：
  - `maps/map_A_door.jpg` A 墙（A v2）+ 门新；`maps/map_B.jpg` B rock；`maps/map_B_lake.jpg` B compactedmachinery；`maps/map_C.jpg` C 沙袋；`maps/map_D.jpg` D 栅栏 v10；`maps/map_door.jpg` 门；总览 `maps/map_overview_ABCD_door.jpg`。
- **注意**：A/B/C 仍是“旧几何 + 最终材质”，没有像 D/门那样高精度重画；B 预览里 rock 偏暗蓝、compacted 偏白，与旧图明度/质感有差距；是否把 A/B/C 也按 D/门方式重画，待用户定。
- 零新增 API（累计 40，余 104）。


## 20. 第十一轮：A/B/C 高精度重画 + 写入资产/导入/验证/实拍（2027-01-01）

- 用户目标：A/B/C 全部按高精度方式重画；然后写入资产、导入、验证、截图审核。
- **A/B/C 重画 v3**（纯几何，旧图只读 16 块连接拓扑与边剖面）：
  - 墙带：A 22px（y5–26/x5–26）、B 24px（y4–27/x4–27）、C 20px（y6–25/x6–25）；16 块连接 bitmask 与旧拓扑一致；
  - 分层：`top`=顶面（A/B 灰石；C 沙袋）、`side`=侧棱/柱边（浅灰石）、`outer`=横向臂正面（A 砖/板/灰泥；B 金属/岩/斑岩/苔；C 沙袋）、`trim`=仅非连接边 2px@256 细描边；C 另加 10px 袋格缝；连接边不描边（避免连续墙拼砖网格）；
  - 实际邻接 alpha 边 2328 对 mismatch=0（A 2215 / B 62 / C 51）；数据 `walls/design_v3_redraw/`；预览 `maps/_redraw_map_A/B/C.jpg`、`zoom/_redraw_wall_sets.jpg`。
- **写入资产（256 HD）**：A 3+B 4+C 1 共 8 型 ×16=128 张墙 → `game/assets/ui/wall/<type>/r*.png`；门 1 张；3 型已上场栅栏 ×16=48 张；旧 32 备份 `game/assets_map_rollback/wall|fence/`；未上场 8 栅栏与其他 5 门保持旧 32。
- **声明/索引**：8 条 `wall_*` 规则 `footprint: single`（256 仍 1×1、兼容 32）；`asset_index` 重生成 443 条；`volume_fingerprints` 重签（6 卷）。
- **运行时修复**：`MapView._door_sprite_scale`（256 门开合/纵向 Sprite 缩 0.125）；`_setup_door_visuals` 每格 duplicate def（修复共享 rotation 旧 bug：一扇纵向门会让同贴图门全变纵向）。
- **D v10 微调**：去掉无柱横档上的多余压顶（实拍发现 T 帽）；重建/重导入/重拍。
- **验证**：新增 `test_wall_hd.gd` 25 项；目标套件全绿（见 manifest）；全量运行中。
- **实拍**：`screenshots/real_A.png`（A+门）、`real_B_rock.png`、`real_B_lake.png`、`real_C.png`、`real_D.png`/`real_D_picket.png`、`real_door.png`；真实 battle.tscn 1920×1080 真窗口，隐藏 HUD/剧情/小人，Canvas 定点+缩放；脚本 `tools/showcase/wall_hd_shot.gd`。
- 零新增 API（累计 40，余 104）。


### 20.1 全量验证结果与生成物修复（2027-01-01）

- 第 1 次全量：`test_volume_fingerprints` 4 失败（D 栅栏去掉无柱压顶后资产字节变了未重签）+ `test_generated_data_fresh` 1 失败（`editor_assets.json` 未重生成）→ 重跑 `sync_editor_assets`、重签 6 卷指纹。
- 第 2 次全量：`test_asset_index_fresh` 2 失败（编辑器「墙」页签 0 / 「门」页签 5）→ 根因：`sync_editor_assets.mjs` 用 `size/32` 算占格，256 HD 墙/门被算成 8×8 而排除；改用索引里的 `cells_w/cells_h`（1×1）→ 墙 128 / 门 6 恢复；重建 `map_editor.html`；重签指纹。
- 第 3 次全量：**SUITES=362 / TOTAL=12325 / FAILSUITES=0 / WALL=171.2s**；ARCH_GUARD=PASS / FRESH_GUARD=PASS / COMMIT_GUARD=PASS / SMOKE_EXIT=0。
- 生成物守卫：`test_asset_index_fresh` 8/0、`test_generated_data_fresh` 3/0、`test_volume_fingerprints` 25/0。
- 实拍（`screenshots/`）：`real_A.png`（A+门）、`real_B_rock.png`（B rock + A 墙混合区）、`real_B_lake.png`（B compacted）、`real_C.png`（C 沙袋）、`real_D.png`（D Solidfence）、`real_D_picket.png`、`real_door.png`（门）。真实 `battle.tscn` 真窗口 1920×1080；隐藏 HUD/剧情/小人/棋盘叠加；`tools/showcase/wall_hd_shot.gd` 定点+缩放（Camera2D zoom 直设，控制器已停）。
- 说明：A/B/C 为高精度重画；D/door 为此前通过的重画（D 去掉了无柱横档多余压顶）；旧 32 资产在 `assets_map_rollback/`；`check_volumes.ps1` 未单独跑（全量已含指纹/资产索引/生成物守卫）。


## 21. 第十二轮：角部转弯连通修复（2027-01-01）

- 用户反馈：观感没问题了，但回归——**角部转弯的地方连不上了**。
- **根因**：角部块（1 个横向连接 + 1 个竖向连接：`r2c2/r0c0/r3c3/r1c1` 等）的竖臂**内侧翼**在横臂顶面范围 `y0..oy0` 内仍画 `side`，把横臂顶面切断；新图的顶面在角部变成「横条 + 竖条」不连续，看起来转不过去。旧图角部顶面是连续 L。
- **修复**：仅对这类角部块，在横臂顶面行 `y0..oy0` 内清掉竖臂内侧翼（横向 E → 清东侧 x21..26；W → 清西侧 x5..10），`top` 自动补成 L；外侧翼与砖正面不变；alpha 与边签名不变（2328 对 mismatch=0）。
- **验证**：旧备份 vs 修复 `maps/_corner_A_fixed.png`；四角块 `zoom/_corner_tiles_fixed.png`；实拍 `screenshots/real_A_corner.png`（fairy_village_01 79.5,14.5 zoom 6.5，角部顶面 L 连续）；`real_A.png`/`real_door.png` 重拍；`test_wall_hd` 25/0、`test_volume_fingerprints` 25/0、`test_asset_index_fresh` 8/0；全量运行中。


## 22. 第十三轮：角部顶部倒角白条补齐（2027-01-01）

- 用户：新的小问题——**边缘白条不完整**。
- **根因**：上一轮把横臂顶面内部行 `y0..oy0` 中竖臂内侧翼清掉时，把 **y0 顶部倒角行**也清了；角块顶部外缘的细白边（side 顶部倒角）在角部缺一段。
- **修复**：内侧翼只清 `y0+1..oy0-1`，保留 `y0` 顶部倒角行；白边横贯角部，顶面 L 连续不变。校验：r2c2/r0c0 y5 整条；r3c3/r1c1 y5 横臂+外翼（与旧图一致）。
- 证据：`maps/_corner_A_fixed3.png`、`screenshots/real_A_corner.png`（fairy_village_01 79.5,14.5 zoom 6.5）。
- 快速检查：`test_wall_hd` 25/0、`test_volume_fingerprints` 25/0（指纹已重签）；**全量按用户要求暂不重跑**，等确认后再跑。


### 22.1 角部修正后全量（2027-01-01，用户确认观感通过）

- `run_all_tests.ps1 -Concurrency 8`：**SUITES=362 / TOTAL=12325 / FAILSUITES=0 / WALL=175.2s**；ARCH_GUARD=PASS / FRESH_GUARD=PASS / COMMIT_GUARD=PASS / SMOKE_EXIT=0。
- 角部回归与倒角白条均修复并写回资产/import/指纹重签；用户确认“已经没问题了”。
- 仍未单独跑：`check_volumes.ps1`、`volume_digest`、`battle_flow_10`；真实完整流程手测未做。
