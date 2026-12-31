# 门（6 张，本地零 API POC；占位）

- 地图实际只用 `door_doorsimple`（97 次）；其余 5 张（autodoor、sandbags、wallbricks、wallplanks、wallsmooth）当前未上场。
- 3 个几何组（alpha 分组）：`doors_wall` = wallbricks/planks/smooth（alpha 1.000）；`doors_simple` = autodoor/doorsimple（alpha 1.000）；`doors_sandbags` = sandbags（独立）。单张 32×32 overlay，无 autotile 邻接/边签名。
- 分块 v1（旧图仅参考）：`outer`=主面（门板/墙面材料）；`side`=门框 或 门洞/门板灰面；`top`=顶部 2px 压顶；`trim`=轮廓/边线；`void`=透明。
  - doorsimple/autodoor：outer=亮面板，side=框，top=顶缘，trim=描边；
  - wallbricks/wallsmooth/wallplanks：outer=砖/光面/木板墙面，side=灰色门洞/门板，top/trim 同上；
  - sandbags：outer=沙袋中亮部，side=暗部/框，top/trim 同上。
- 占位材质（程序化周期 256）：outer 按门（metal/brick/plank/smooth/sandbag）；side 深色框/门洞；top 浅压顶；trim 深线。`matDoor_*`、`tiles/`、`face_id/`、`masks/`、`review_doors.jpg`、`review_door_map_crop.jpg`、`door_metrics.json`。
- 地图 crop：`fairy_village_01` 48,41 起 12×8（doorsimple 4/96，稀疏）；占位门在相同位置；旧/占位对照。
- 说明：占位非最终手绘；door_wallbricks/planks/smooth/sandbags 未上场，分块较粗，仅作占位/参考；未接入；零 API；重置卡未动。
