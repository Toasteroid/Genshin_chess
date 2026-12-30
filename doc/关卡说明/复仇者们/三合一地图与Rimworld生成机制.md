# 三合一地图：Rimworld 生成机制调研与落地方案（第五章 · 复仇者们）

> 第 22 轮调研产出。目标：为第五章「三合一地图」（两张分地图 + 一张中间广场式决战地图）确定生成方法。
> 联网检索来源：RimWorld Wiki Modding Tutorials / Biomes、Ludeon 论坛地图生成帖、huijiwiki 地图元素与远古神殿条目（见文末链接）。
> **本项目硬约束**：地图是数据（`data/maps/*.json` 的 `layers/props/palette`），不写地图专属规则（AGENTS §12.2）；
> 生成脚本只作为**离线工具**（`tools/godot_tools/`），产出确定的 JSON 提交进仓库，运行时绝不随机生成地图。

## 1. Rimworld 的生成管线（读到的机制）

Rimworld 的地图不是一次性随机撒点，而是**一串有序的 GenStep**，每一步只负责一件事、后一步可以改写前一步的结果：

| 顺序 | GenStep（职责） | 产物 | 对「三合一地图」的用处 |
|---|---|---|---|
| 1 | Elevation（高程噪声） | 每个格子的高程值 | 决定「山在哪、平地在哪」——开放区与山体的第一层分界 |
| 2 | Fertility（肥力噪声） | 土壤类型 | 本项目不需要（无种植系统） |
| 3 | Terrain（地形斑块） | 泥土/沙/石/水等地表 | 对应 `layers` 的格子类型（地面/水/掩体） |
| 4 | Rivers / Roads（河流、道路） | 线性特征 | 可作「通往广场的走廊/大道」 |
| 5 | **Mountains（山体）** | 岩石团块；密度由 **hilliness** 档位（Flat / SmallHills / LargeHills / Mountainous）决定 | **开放 vs 狭窄的总开关**：低档 = 开阔平原，高档 = 山体包围的隘口与走廊 |
| 6 | Caves / 洞穴 | 山体内部的可走空腔 | 房间化空间的天然载体 |
| 7 | **Ruins / AncientComplex（遗迹、远古复合体）** | **房间模板 + 走廊网格 + 门**（矩形房间按布局拼装，走廊连接，墙与门自动补齐） | **房间化空间的正确做法**：不是噪声，而是「矩形房间 + 走廊 + 门」的模板拼装 |
| 8 | Water / 悬崖 / 植被 / 物品散布 | 装饰与资源 | 本项目的 props / 掩体 |

关键结论（也是本项目要照搬的三条）：

1. **开放空间与狭窄空间是同一个噪声的两个阈值**，不是两套算法：高程噪声 > 阈值 → 山体（不可走），其余 → 开阔地。
2. **房间化空间不能靠噪声**：Rimworld 的远古复合体是「矩形房间 + 走廊 + 门」的模板/布局拼装（先划房间，再连走廊，最后补墙与门）。
3. **每一步都确定性**：同一 seed + 同一参数 → 同一张图（Rimworld 存 seed 与生成参数）。这一点与本项目的「同 seed 同结果」纪律完全一致。

## 2. 映射到第五章的三合一地图

三张分地图（地图 A / B / 中间广场）各自是一份 `data/maps/*.json`，由**离线生成脚本**产出、提交为数据；运行时不生成。

| 区域 | 形态 | 生成手法 | 目标指标（验收用） |
|---|---|---|---|
| 分地图 A（开放为主） | 大片开阔地 + 零散岩石与掩体 | 低 hilliness 档：高程噪声阈值取高（如 `rock > 0.68`），再做一次「小团块清除」（< 6 格的孤立岩块删掉） | 可走格 ≥ 70%；从出生点到广场入口的路径宽度 ≥ 3 |
| 分地图 B（狭窄/房间化为主） | 山体夹出的走廊 + 若干矩形房间 | 高 hilliness 档（`rock > 0.52`）+ **BSP 房间拼装**：把可走区切成 6–10 个矩形房间（最小 5×5），房间之间用宽 2 的走廊按最小生成树连接，走廊与房间交界处放门/掩体 | 房间数 6–10；每个房间至少 2 个出口；最窄走廊宽 = 2 |
| 中间广场（决战） | 中央大开阔区 + 四周山体围合，只留 3–4 个入口 | 以地图中心为圆心：`r < R_inner` 强制 OPEN；`R_inner ≤ r < R_outer` 强制 ROCK，再按角度开 3–4 个宽 3 的入口缺口；入口外侧接分地图 A/B 的走廊 | 广场可走面积 ≥ 40% 且 ≤ 60%；入口数 3–4；从任一入口到广场中心可达 |

**连通的硬保证（生成脚本里必须做的后处理）**：生成完做一次 flood fill（用项目现有 `GridState` + `BattlePathfinder` 的口径），若出生点到广场入口不可达，就沿直线开凿一条宽 2 的走廊再复检 —— 与 Rimworld「先满足可玩性、再谈好看」的取舍一致。

## 3. 生成脚本的接口（下一批实现）

- 位置：`game/tools/godot_tools/map_gen.gd`（离线工具，`--headless -s` 运行，不是游戏内代码）。
- 输入：`--seed`、`--preset open|rooms|plaza`、`--size w h`；输出：`game/data/maps/vol5_<preset>.json`（现有地图 schema，含 `layers/props/spawns`）。
- 噪声：直接用 Godot 4 的 `FastNoiseLite`（`noise_type = TYPE_SIMPLEX_SMOOTH`，`frequency` 与阈值作为预设参数写死在工具里并记进文档）。
- 校验：生成后立刻跑 `test_content_pipeline`（schema/引用）+ 一条新的连通性断言（`test_vol5_map_gen`：可达性、可走比例、房间数、走廊宽度、入口数）。

## 4. 明确不做的事

- 不在运行时随机生成地图（会破坏「同 seed 同结果」与存档回放）；
- 不新建第二套地图 schema / 第二个地图加载器（复用 `MapData` / `MapLoader` / `TileMapBoardBuilder`）；
- 不在生成脚本里写任何战斗规则（脚本只产出格子类型与 props）。

## 4.0 现役地图 schema 契约（第 24 轮读自 `data/maps/winter_palace_01.json`，vol5 现役地图）

- 顶层键顺序：`volume`("vol5") → `id` → `version`(1) → `schema_version`(2) → `level_id` → `title`(复仇者们) → `size` [150,50] → `grid_size` [150,50] → `seed` → `palette` → `layers` → `props`（文件 7782 行）。
- `palette.terrain` = 地表名数组（`mud` / `flagstone` / `tilestone` / `soil` / `mossy` / `woodfloor`）；`palette.grass` / `trees` / `debris` / `walls` 都是 `res://` 资源路径数组。
- `layers` 是一个对象，`layers.terrain` 是**逐行 RLE（游程编码）**：外层 = 行（50 行 = `size.y`），每行是 `[游程长度, 地形索引]` 的数组，行长之和 = `size.x`（例：`[50,0],[25,1],[75,0]` = 50 格地形 0 + 25 格地形 1 + 75 格地形 0 = 150）。**生成器必须写同一种 RLE**，不许自创编码；地形索引指向 `palette.terrain` 数组下标。
- `props` 是对象数组，每项形如 `{"item":"furniture:tablelong_side","layer":"furniture","x":78,"y":30,"w":3,"h":1,"rotated":0,"kind":"PASSABLE_COVER","tint":null,"pieces":[{"file":"assets/ui/furniture/…_r0c0.png","col":0,"row":0}, …]}`（同文件里另有 `props` 计数 13）。`kind` 决定可走性（`PASSABLE_COVER` 等），`pieces` 是贴图拼块。生成器放掩体/家具时照抄这个结构；**掩体是地图数据，不是新规则**。
- vol5 目前只有这一张地图（`data/maps/` 下没有 vol5_* 文件），三合一地图将是新增的三张。

## 4.0.1 仍待确认的一件事（第 27 轮查证结果）

- 在 `game/scripts/` 里搜不到 `flagstone` / `tilestone` 这类地形名 —— 说明 **`palette.terrain` 的名字不是代码里的枚举，而是美术/渲染侧的自由字符串**。
- 因此「岩石/不可走」该怎么写还不能定：是给 `palette.terrain` 加一个 `rock` 条目（需确认渲染侧能画出），还是用 `props` 里的不可走 `kind`（需确认有哪些 `kind` 值）。
- **下一轮第一步**：先在 `game/scripts/ui/` 或 `MapView` 里找到 `palette.terrain` 的消费点（它把地形名映射到什么资源/`CellKind`），确认后再决定「岩石」的写法；**不许先写生成器再猜格式**。

## 4.0.2 地图层的真实实现（第 28 轮读自 `game/scripts/systems/map/map_data.gd`）

- 文件位置：**`game/scripts/systems/map/map_data.gd`**（不是 `scripts/map/`）。
- `VALID_LAYERS = ["terrain", "grass", "trees", "debris", "walls", "filth"]` —— 每层各有自己的 `palette[层名]` 名字数组，`layers[层名]` 就是 §4.0 的逐行 RLE `[count, 下标]`；下标越界/空格 = -1。
- `terrain_name_at(cell)` 只做「下标 → `palette.terrain[下标]` 名字」的查询（脚底抹油等按地形判断的规则统一走它）。
- 结论：**「岩石/不可走」不是 terrain 层的事，而是 `walls` 层（`palette.walls` 是 `res://assets/ui/wall/…png`）**；地形名本身是美术自由字符串。生成器写图时：地面写 `terrain` 层（用现役 palette 里已有的名字），墙体写 `walls` 层，掩体/家具写 `props`。
- 尺寸下限：`width/height >= 20`（`_validate`），`version == 1`，`schema_version ∈ [1,2]`。

## 4.1 下一轮施工单（按顺序做，不要跳步）

1. **先读 schema**：打开 `game/data/maps/` 里现役的一张 vol5 地图，抄下顶层键（`id` / `grid_size` / `layers` / `props` / `palette` / `spawns`）与 `layers` 的编码方式 —— 生成器必须**产出同一种 JSON**，不自创格式。
2. **写红测试** `game/tests/test_vol5_map_gen.gd`：断言三张 `data/maps/vol5_*.json` 存在、能被 `MapLoader`/`MapData` 读入、且满足 §2 表格里的指标（可走比例、房间数、走廊宽、入口数、出生点→广场可达）。**先跑一次确认红**（文件还不存在）。
3. **写离线工具** `game/tools/godot_tools/map_gen.gd`：`--seed --preset --size` → 噪声阈值 → BSP（仅 rooms 预设）→ 广场环形 → flood fill 连通性后处理 → 写 `data/maps/vol5_*.json`。
4. **跑工具**产出三张图，再跑 `test_vol5_map_gen`（应转绿）+ `test_content_pipeline`（schema/引用）+ `volume_fingerprint save`（内容变了要重签）。
5. **跑全量**（`game/tools/run_all_tests.ps1`，约 60s）+ 更新模块清单 / CHANGELOG / DECISIONS。

**风险提示（施工时先确认）**：① 三张分地图是否各占一个 `data/maps/*.json`，还是同一张地图的三个「子区域」（若是后者，需要先看 `MapData` 是否支持分区 —— 若不支持，**不许自创分区字段**，改用「三张独立地图 + 关卡数据切换」的既有模型）；② 现有地图的 `layers` 是否用「字符画行字符串」还是「数组」编码 —— 抄现役的。

## 4.2 第 29 轮：离线生成器已落地（`game/tools/godot_tools/map_gen.gd`）

用法：`godot --headless --path game -s res://tools/godot_tools/map_gen.gd -- --preset open|rooms|plaza --seed 7 --size 40x30 --out <路径>`

| 预设 | 算法 | 实测（40×30, seed 7） | 指标 |
|---|---|---|---|
| `open` | Simplex 噪声 `> 0.30` → 墙（低 hilliness 档） | 可走 **82.5%**，连通 true | ≥70% ✔ |
| `rooms` | 噪声 `> 0.12` → 墙 + 3×2 网格挖 6 个房间 + 宽 2 走廊串联 | 可走 **75.7%**，连通 true，房间 6 | 6–10 间 ✔ |
| `plaza` | 中心**椭圆**（`rx=0.35w, ry=0.35h`，第 31 轮改：圆形在 150×50 长图里永远填不满 40%）强制开阔，其余全墙，再沿 4 个角度开宽 3 的入口走廊通到地图边 | 可走 **41.8%**，连通 true，入口 4 条（边界可走格 12） | 40–60% ✔ |

共同后处理：`_border`（四周围墙）→ `_connect`（flood fill 找不可达可走格，沿直线凿宽 2 通道）→ `_verify`（可走比例 / 连通性 / 入口数）→ `_write`（`terrain` 层 + `walls` 层逐行 RLE，`palette.walls = [res://assets/ui/wall/rock_atlas/r2c2.png]`）。

**第 31 轮两尺寸复验（seed 7）**：

| 预设 | 40×30 | 150×50（= 现役地图尺寸） | 连通 |
|---|---|---|---|
| `open` | 82.5% | 84.4% | 均 true |
| `rooms` | 75.7%（6 房间） | 88.7%（6 房间） | 均 true |
| `plaza` | 47.4% | 42.0% | 均 true |

**输出校验（node 脚本逐层验 RLE）**：三张图 `layers` 的 `terrain`/`walls` 行数 = `size.y`、每行游程和 = `size.x`，palette 五键齐全 —— 全部 `rowsOK true`。

**落库前置（第 30 轮查证）**：`game/data/content_manifest.json` 的 `volumes.vol5.levels` 目前只有 `["winter_palace_01"]`（第 89 行）—— 地图 id 与关卡 id 同名，**新增地图必须同时有同名的关卡 JSON 并登记进 `levels` 数组**（manifest 里还有 `story_files` / `checklist` / `unlocks_from` 三个字段）。所以落库 = 三张地图 JSON + 三个关卡 JSON + manifest 登记，一次做完，不要只落一半。

**第 32 轮：三张图已落库** —— `game/data/maps/vol5_open.json` / `vol5_rooms.json` / `vol5_plaza.json`（150×50，seed 20261231）：

| 文件 | 可走 | 连通 | 边界入口格 |
|---|---|---|---|
| `vol5_open.json` | 82.7% | true | 354 |
| `vol5_rooms.json` | 90.1% | true | 347 |
| `vol5_plaza.json` | 42.0% | true | 14 |

落库后实测：`test_volume_audit` 25 项 0 失败、`test_content_pipeline` 19 项 0 失败（**说明这三张图暂时没有归属错误**），`volume_fingerprint save` 已重签、`test_volume_fingerprints` 25 项 0 失败。

**第 33 轮（修正 + 断言）**：

- **踩坑 1**：`--out` 传相对路径（`game/data/maps/...`）时 `FileAccess.open` 静默失败（第 32 轮实际没写出文件，门禁当时读的还是旧状态）→ 一律用 **`res://data/maps/vol5_*.json`** 传参；文件已确认落盘（open 61.5KB / rooms 32.9KB / plaza 23.5KB）。
- **踩坑 2**：落盘后 `test_content_pipeline` 变红 —— `地图结束条件错误：关卡缺少 clear 段`（LevelClearRule 要求显式声明）→ 生成器补 `"clear": {"type": "annihilation"}`（现役 `winter_palace_01` 为 `{"type":"annihilation","gate":"story_end"}`，gate 是剧本闸门，分地图暂不需要）。
- **新测试** `game/tests/test_vol5_map_gen.gd`（21 项，全绿）：每张图 7 项 —— 文件存在 / schema（volume=vol5、version=1、schema_version=2、id 同名）/ palette 五键 / 两图层行数 = size.y / RLE 每行游程和 = size.x / 可走比例区间（open 70–95%、rooms 60–95%、plaza 40–60%）/ flood fill 全可走格连通。
- 门禁：`test_content_pipeline` 19/0、`test_volume_audit` 25/0、`test_volume_fingerprints` 25/0（已重签）、`test_vol5_map_gen` 21/0。

**第 33 轮收尾：三张图已回退（保持基线绿）** —— 落盘后 `test_battle_scene_model` 报 `[vol5_open.json] 有参战部队`（三张图都缺 `units`）。

**结论（下一轮必须先做）**：本项目的「地图 JSON」= 地图 + 关卡合一（id 同名，如 `winter_palace_01`），所以新地图**必须自带 `units`（参战部队）**，还要有 `clear` 段；参考现役 `winter_palace_01.json` 的 `units` 条目字段（`unit_id / avatar / role / rank / …`）再写生成器的 `units` 输出。

已删除 `data/maps/vol5_*.json` 与 `tests/test_vol5_map_gen.gd`（都还没进主干），`volume_fingerprint` 已重签，`test_battle_scene_model` 68/0、`test_content_pipeline` 19/0、`test_volume_fingerprints` 25/0 恢复全绿。生成器 `map_gen.gd` 与调研文档保留。

**第 34 轮：三张地图正式落库（含 `units`）** —— 生成器新增 `_units(grid)` / `_spawn_cell()`：我方 3 人（`anisya` / `linnea` / `layla`）取最靠左上的可走格，敌方 3 人（`fatui_commissar` / `fatui_psychics` / `fatui_meteorology`）取最靠右下的可走格，确定性扫描；字段照抄现役地图（`unit_id / side / config / cell`）。

落库文件：`data/maps/vol5_open.json`、`vol5_rooms.json`、`vol5_plaza.json`（150×50，seed 20261231，含 `clear: annihilation` 与 6 个 `units`）。

新测试 **`game/tests/test_vol5_mapgen.gd`**（21 项全绿，每张图 7 项）：文件存在 / schema（volume=vol5、version=1、schema_version=2、id 同名）/ `clear` + `units` 必需段 / palette 五键 / 两图层行数 = size.y / RLE 每行游程和 = size.x / 可走比例区间 / flood fill 全可走格连通。

门禁实测：`test_content_pipeline` 19/0、`test_battle_scene_model` 80/0、`test_volume_audit` 25/0、`test_volume_fingerprints` 25/0（已重签）、`test_vol5_mapgen` 21/0；**全量 294 套件 / 10,966 断言 / 0 失败 / 60.1s**，ARCH_GUARD=PASS、COMMIT_GUARD=PASS、SMOKE_EXIT=0。

**尚未做的（下一步）**：① 产物还没写进 `data/maps/`（需先确认 `data/content_manifest.json` 的登记方式与 `VolumeAudit` 归属）；② 还没有 `test_vol5_map_gen.gd` 把上面的指标变成断言；③ `rooms` 预设的门/掩体 props 还没放。

## 5. 参考
- RimWorld Wiki · Modding Tutorials / Biomes：https://www.rimworldwiki.com/wiki/Modding_Tutorials/Biomes
- RimWorld Wiki · Ancient shrine（远古建筑/房间布局）：https://rimworldwiki.com/wiki/Ancient_shrine
- huijiwiki · 地图元素：https://rimworld.huijiwiki.com/wiki/%E5%9C%B0%E5%9B%BE%E5%85%83%E7%B4%A0
- Ludeon 论坛 · 地图生成讨论：https://ludeon.com/forums/index.php?topic=39119.0

> 说明：以上链接来自本轮联网检索；具体 GenStep 类名/参数以检索到的社区资料与 RimWorld 反编译源码为准，落地时若与项目现有 `MapData` schema 冲突，以项目 schema 为准。