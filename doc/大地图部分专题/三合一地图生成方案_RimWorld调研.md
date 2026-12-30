# 三合一地图生成方案 · RimWorld 地图生成机制调研

> 用途：第五章《复仇者们》三合一地图（西 A2 预备队 50×25 / 中 广场 25×50 / 东 A5 特勤队 75×25）的前期调研与生成口径。
> 状态：调研稿（本轮只调研与固化，不改代码、不生成地图）。
> 结论先行：**不新增第二套地图格式**；沿用单文件地图 JSON（size + palette + layers + props + units/waves/script），
> 由新的 vol5 生成器（mapgen 家族新成员）按「有序 genStep + 显式 seed」产出；非战场区域用不可通行格子填充，不改引擎。

## 1. RimWorld 的地图生成是什么样（事实层）

### 1.1 一条有序的 genStep 流水线

RimWorld 的地图不是「一次性画出来」的，而是按 `MapGeneratorDef.genSteps` 的顺序，逐个 `GenStep` 调 `Generate(map, parms)`：

- 每个 genStep 只做一件事（抬高地形 / 铺地形 / 挖洞 / 铺路 / 撒遗迹 / 撒矿脉 / 撒植被 / 撒石块 / 组件 / 容器……）；
- **顺序即规则**：后执行的层可以覆盖先前的层（例如河流会冲刷地形，遗迹会压平地面）；
- 生成器是**参数化**的：同一套 genStep 配不同的 `MapGeneratorDef`（玩家开局图 / 派系基地 / 事件图）与 biome 参数，长出不同风格的地图；
- **显式 seed**：同一 seed + 同一参数 → 同一张图（可复现、可回归、可 diff）。

Core 的玩家地图（`Base_Player`）按 XML 名依次大致是：
`ElevationFertility → Terrain → Pollution → Rivers → Caves → Roads → AncientRuins → Gravel → Ruins → Grass → Checkers → Scatter → MapComponents → Containers`。
（名字与顺序以当前版本 `Data/Core/Defs/MapGeneratorDefs.xml` 为准；这里只取「分层 + 有序 + 可参数化」这一条方法论。）

### 1.2 开放空间是怎么长出来的

| 机制 | 作用 | 我们照搬什么 |
|---|---|---|
| **Elevation / Fertility 噪声**（`GenStep_ElevationFertility`） | 两张低频噪声：高程决定山/丘/平地，肥沃度决定土壤与植被 | 用二维值噪声做「地形块」，**不要**用 `i % n` 这类线性下标（会变斜条纹，妖精村 §1.9 已踩过） |
| **Hilliness（丘陵度）** | 生物群系的 `Flat / SmallHills / LargeHills / Mountainous / Impassable` 决定岩石与山的占比：丘陵度越高，可通行开放地越少 | 开放区 = 低丘陵度 + 低结构密度；「窄」是丘陵度与结构密度的函数，不是另一套系统 |
| **Terrain 层**（`GenStep_Terrain`） | 由高程 + 肥沃度 + biome 推出每格地形（土/石/沙/水/山岩） | 一张 `terrain` 层 RLE，palette 命名沿用现有（`MapData` 只认名字） |
| **Gravel / Scatter / Plants** | 地表散落：碎石、矿脉（`ScatterLumpsMineable`）、植被（`GenStep_Plants`） | 散点层：只放在「已确定可行走」的格子上，且与结构保持间距 |
| **Rivers / Roads** | 线状要素：河道、道路（会改地形） | 对应「主通道 / 走廊 / 进攻路线」：先定线，再沿线路摆房 |
| **RockChunks / 散石** | 给开阔地提供**可破坏的掩体**（不挡路但提供掩护） | 广场的柱列/花坛/废墟块：做掩体不做死墙 |

**一句话**：开放空间 = 低丘陵度地形 + 稀疏散点 + 少量线状要素；它的「开阔」来自噪声阈值，不是靠手工留白。

### 1.3 狭窄 / 房间化空间是怎么长出来的

| 机制 | 出处 | 要点 |
|---|---|---|
| **Room（房间）** | [RimWorld Wiki: Rooms](https://rimworldwiki.com/wiki/Rooms) | 房间 = 被不可通行物（墙/门/岩石/通风口…）**完全围合**的空间；**转角不必补齐**；最大 36 个 map region（约 5184 格，72×72；空房间 50×50 是实践上限） |
| **Room role（房间用途）** | 同上 | 房间用途由房内建筑评分决定（卧室/餐厅/工坊/仓库/牢房/神殿…） |
| **Ruins（遗迹）** | [RimWorld Wiki: Ruins](https://rimworldwiki.com/wiki/Ruins) | 残墙、柱子、石碑、瓮、石棺、石地板；可与山体/洞穴混在一起；`GenStep_ScatterRuinsSimple` 按 `RuinDef` 撒 |
| **Ancient shrine（古神殿）** | [RimWorld Wiki: Ancient shrine](https://rimworldwiki.com/wiki/Ancient_shrine) | 大型**完整封闭房间**：石/钢墙完好，常部分或全部埋在天然岩层里；开局图 100% 生成（小图可能失败） |
| **Caves（洞穴）** | `GenStep_Caves` / 洞穴工具 | 在岩层里挖出**窄通道**：天然形成「走廊 + 小室」，不是矩形房间 |
| **走廊式基地** | Colony Building Guide 口径 | 房间沿走廊成排、门开向走廊；主通道要宽（人流）；扩建靠「先划大间再拆墙」 |

**一句话**：房间化空间 = 先有「围合物」（墙/岩）再有「口」（门/缺口），最后按用途摆家具；
窄不窄取决于**围合密度 + 走廊宽度**，而不是另写一套「窄地图」规则。

### 1.4 一个被我们误读过的点

RimWorld 的「房间」不是贴图概念，是**拓扑概念**（被围合 → 一个 Room）。所以我们的地图里
「房间」= 外框墙 + 门 + 室内地板 + 家具（妖精村方案 §1 已经这么落地），
而不是「一块房间贴图」。第五章 A5 区的「小房间 + 门 + 栅栏 + 桌子半身掩体」应继续用这套粒度。

## 2. 本项目的现状（不要重复造）

| 已有 | 位置 | 说明 |
|---|---|---|
| 地图数据格式（单文件地图 = 关卡） | `game/data/maps/*.json` / `scripts/systems/map/map_data.gd` | `size / palette / layers(RLE) / props / tints / door_rotations / grid_size / units / waves / targets / script / clear` |
| 生成器家族 | `game/tools/mapgen/`（`village.mjs` / `lake_betegale.mjs` / `make_fairy_trainground.mjs` / `vol4_trainground.mjs` / `mapgen.mjs` 公共库） | 纯函数 + 显式 seed；Godot 侧只导入与校验 |
| 妖精村（RimWorld 口径迁移的样板） | `doc/大地图部分专题/妖精村地图生成方案.md` | 房间 = 外框 + 门 + 地板 + 家具；有机路网；用途按比例分配；四邻变体 |
| 格子类型 | `scripts/shared/cell_kind.gd` | OPEN / PASSABLE_COVER / IMPASSABLE_COVER / BLOCKER / DEEP_WATER；**BLOCKER 挡路挡视线不给掩体** |
| 地图校验 | `test_content_pipeline.gd` / `VolumeAudit` / `MapData.validate` | 内容归属、引用、尺寸、层覆盖 |
| 波次 | `scripts/systems/campaign/wave_director.gd` | 触发类型：`flow_start / start / wave_cleared / turn` |
| 剧本触发器 | `scripts/systems/script/script_definition.gd` `TRIGGERS` | 含 `region_entered(cells, units)` 与 `cell_reached` |

**结论**：三合一地图不需要新地图格式、不需要新格子类型、不需要新战斗场景。
只需要：**一个新生成器（vol5）+ 一份 vol5 数据 + 新单位/技能/武器数据**。

## 3. 三合一地图的几何与数据契约

### 3.1 几何（用户口径）

```
                 x: 0                50        75                    150
                 +-------------------+---------+---------------------+
y=0              |   非战场（不可通行）   |         |   非战场（不可通行）   |
                 |   （填充 BLOCKER）   |  广场    |   （填充 BLOCKER）   |
y=25             +-------------------+  25×50  +---------------------+
y=25..50         |  A2 预备队 50×25   |  决战区  |  A5 特勤队 75×25      |
                 |  （西 → 东推进）     |         |  （东 → 西推进）       |
y=50             +-------------------+---------+---------------------+
```

- 包围盒 **150×50**（三块底边对齐）；西区 50×25、东区 75×25 各占下方 25 行，中间 25×50 贯穿全高；
- 上方两块 50×25 与 75×25 是「非战场」：用 `BLOCKER` 格（或专用的 `void` 调色板名映射到 BLOCKER）填满，
  保证 **不可进入 / 不挡视线之外无副作用**（BLOCKER 挡视线，不会出现「隔墙对射」）；
- **不新增第二套地图格式**：仍是 `size:[150,50]` 的普通单文件地图。非战场格只是数据。
  （若未来 `MapData` 要支持「区域外」，那是另一件事；本轮不做。）

### 3.2 三块区域的生成规则（按 RimWorld 口径映射）

| 区 | 定位 | 开放度 | 生成规则 |
|---|---|---|---|
| **西 A2 预备队（50×25）** | 小型侧门，守卫薄弱 | 开放为主 | 低结构密度（目标 15~25% 格子被墙/掩体占）；一条自西向东的主动线；少量工事 + 不可通行掩体；出生点贴西边缘；两波刷怪区在动线中段/末段 |
| **东 A5 特勤队（75×25）** | 冬宫正门 → 箱庭 | 房间化为主 | 先铺走廊骨架（主走廊 ≥2 格宽，保证 2AP 移动线可过），再沿走廊摆房间外框（1 格厚墙 + 门 + 室内地板）；房间尺寸带随机；**只有半身掩体**（桌子类 `PASSABLE_COVER`），无全身掩体；门/栅栏多；三波刷怪区按推进顺序布在东→西 |
| **中 广场（25×50）** | 决战广场 | 开阔 + 少量掩体 | 南北纵深 50 格；柱列/花坛/台阶/废墟块做掩体（`PASSABLE_COVER` / 少量 `IMPASSABLE_COVER`）；中心留出 ≥15×15 的空场（灵能法阵/传送落点）；南侧为阿廖莎入场点（剧本 `spawn_unit` 从下方跑入） |

### 3.3 生成器伪 genStep 顺序（vol5 生成器）

```
1. 建 150×50 底图（全 BLOCKER 虚空）
2. 挖出三块区域（西 50×25 / 中 25×50 / 东 75×25），底边对齐
3. 三区地形底噪（低频值噪声，成块，禁止线性下标）
4. 西区：动线 + 稀疏工事 + 掩体散点
5. 东区：走廊骨架 → 房间外框（墙 + 门 + 地板）→ 室内家具（桌子=半身掩体）→ 栅栏
6. 中区：广场铺地 + 柱列/花坛/台阶 + 中心空场
7. 三区连接口（西↔中、东↔中）：门洞/缺口，保证连通
8. 出生点与刷怪区（数据写进 map 的 units / waves / script，不写进生成器规则）
9. 四邻变体 + 染色
10. 自检：连通性 / 出生点可站 / 非战场零可通行 / 房间有门 / 走廊 ≥2 格
```

### 3.4 守卫建议（下一轮落地时写，本轮不写）

- 非战场区（上方两块）**零可通行格**；
- 三块区域**全连通**（A* 从西区出生点可达东区出生点与广场中心）；
- 每个房间**有门**（或明确的缺口），门格在 `GridState` 里可开；
- 主走廊**最小宽度 ≥2 格**；
- 出生点全部可站人（无单位/无 props/非 BLOCKER）；
- 数据侧：`volume: "vol5"`、`content_manifest.json` 登记、`campaign.json` 节点、指纹与 digest 基线只动 vol5。

## 4. 与章节隔离 / 门禁的关系

- 三合一地图 = **vol5 私有内容**：`volume: "vol5"`，只影响 vol5 的指纹与 digest；
- 生成器放 `game/tools/mapgen/`（与 village/lake 同级），不写进 `scripts/`；
- 不新增 `if level_id ==` / `if volume ==`（ARCH_GUARD 会红）；
- 地图 JSON 只写数据，不写规则；遭遇/剧本写进 map 的 `units / waves / script`。

## 4.5 落地状态（2026-12-29，第一批）

用户已确认：**接受 150×50 单文件地图 + 非战场区填不可通行格**（不新增地图格式）。

- 生成器：`game/tools/mapgen/winter_palace.mjs`（Node 纯函数 + 显式 seed 20261231），产出 `game/data/maps/winter_palace_01.json`；
- 关卡：`winter_palace_01`（`volume: "vol5"`），已在 `content_manifest.json` 登记 vol5、`campaign.json` 加入节点（requires = vol4 关卡）；
- 地图实测：150×50，墙 3613 格（含非战场岩体），门 13，房间 13，桌子家具 13，可达格 3831；
- 自检（生成器内）：三区连通 / 6 个我方出生点 + 全部刷怪点可达 / 非战场区零可通行格；
- 门禁：ContentValidator 0 错、`VolumeAudit` 0 违规、`test_volume_audit`/`test_volume_fingerprints`/`test_volume_scope`/`test_volume_baselines` 全绿、指纹与 digest 基线已重签（含 vol5）；
- 当前为**占位遭遇**（用已有 shared 敌人单位顶位，剧本只有开场 + 5 波清场 + 结局），新单位/新技能/新机制与真正的五段剧本在后续批次替换。

## 5. 未验证 / 待确认

- RimWorld 的 genStep 具体顺序与名字以当前版本 XML 为准（本文按 1.5 口径整理，仅取方法论）；
- 150×50 的包围盒是否影响现有相机/视野/小地图/存档（需在落地前跑一次真实地图装配与 parity）；
- 三块区域分处两端时的**玩家操作与回合顺序**（两支队同时在场）是否已有支撑（见《第五章模块清单与复用边界》§4.6）。
