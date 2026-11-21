# 教程：手把手做一张测试用瓦片地图（Godot 4.7）

> 目标读者：**第一次接触 Godot**。
> 这次要你亲手做的东西，会成为后面正式战斗场景画棋盘的基础设施。
> 预计耗时：20~40 分钟（含摸索编辑器的时间）。
>
> 你要做出的三个东西：
> 1. `game/assets/tiles/` 下 4 张地形纹理（从 `textures/` 复制进来）
> 2. `game/assets/tiles/battle_tileset.tres`（TileSet 资源：告诉 Godot「这些图怎么切成地块」）
> 3. `game/scenes/battle/tilemap_lab.tscn`（一个 16×10 的测试地图，四种地形各就位）

---

## 0. 先打开工程

用 Godot 4.7.2 打开 `D:\Genshin_chess\game\project.godot`（**不是** `D:\Genshin_chess\`）。

界面上你会用到四块区域：

| 区域 | 位置 | 用途 |
|---|---|---|
| 场景（Scene） | 左上 | 节点树：谁是谁的父子 |
| 文件系统（FileSystem） | 左下 | 工程内的文件，根就是 `res://` = `game/` |
| 检查器（Inspector） | 右侧 | 选中节点/资源后改属性 |
| 底部面板 | 下方 | 切换「TileSet」「TileMap」「输出」等面板 |

常用快捷键：`Ctrl+S` 保存场景 · `F6` 运行当前场景 · `F5` 运行整个项目 ·
鼠标中键拖动 / 滚轮缩放 2D 视口。

---

## 1. 三个必须分清的概念（新手最容易混）

   一张 PNG 图片
      │  在 TileSet 里登记成「图集来源 Atlas Source」（决定怎么切）
      ▼
   一个个「瓦片 Tile」（比如 1 号图切出来的第 0 行第 0 列那块）
      │  画到
      ▼
   TileMapLayer 上的格子（第 7 列第 3 行放哪块瓦片）

两个尺寸别搞混：

| 属性 | 在哪 | 含义 | 这次设成 |
|---|---|---|---|
| `tile_size` | TileSet 资源本身 | **一个格子画多大**（世界坐标） | **32 × 32** |
| `texture_region_size` | 每个 Atlas Source | **这张图怎么切成瓦片** | **1024 × 1024**（整张图 = 1 块瓦片） |

> 我们用的地形图都是 1024×1024 的**无缝平铺材质**，所以「整张图当 1 块瓦片」最简单：
> 画到棋盘上时会被缩到 32×32。想更清晰可以把 `tile_size` 改成 64（棋盘逻辑不受影响）。

⚠️ **别用 `TileMap` 节点**：Godot 4.3 起它已被 `TileMapLayer` 取代，本项目统一用 **`TileMapLayer`**。
网上 2023 年以前的教程大多还是 `TileMap`，按那个做会踩坑。

---

## 1.5 四个面板各管什么（**改错地方就会看到「只读」**）

这是最容易卡住新手的地方。先记住这张表：

| 你想改的东西 | 去哪个面板 / 在哪 | 具体例子 |
|---|---|---|
| 一张 PNG **怎么变成引擎里的资源**（压缩、mipmap、尺寸上限、修透明边） | **Import 面板**（文件系统里**单击**选中该 PNG 后出现） | 把 `Size Limit` 调小省显存 |
| **资源对象自己的属性** | **Inspector**（右侧） | TileSet 的 `Tile Size`、AtlasSource 的 `Texture Region Size` |
| **资源怎么被切成瓦片**（挂哪张图、切多大、有哪些瓦片） | **TileSet 面板**（底部；打开 `.tres` 后出现） | 添加 Atlas Source、点格子建瓦片 |
| **场景里哪一格放哪块瓦片** | **TileMap 面板**（底部；选中 `TileMapLayer` 节点后出现） | 画 16×10 的地图 |

### 为什么 PNG 在 Inspector 里总是「只读」

因为对你来说 PNG 只是**源文件**，引擎真正加载的是**导入产物**：

    pavedtile.png                            ← 源文件（1024×1024，你复制进工程的）
         │  按 Import 面板里的参数处理（参数记在 pavedtile.png.import）
         ▼
    .godot/imported/pavedtile.png-xxx.ctex   ← 导入产物（本机实测 557 KB，引擎实际用的东西）

`.ctex` 是「生成物」，所以它的属性不允许直接改 —— 要改的是**生成规则**（Import 面板），
改完点面板底部的 **Reimport**，`.ctex` 会重新生成。

> 这也解释了你为什么找不到 `Texture Region Size` 或看到只读：
> **那个属性不在 PNG 上**，而是在 TileSet 内部的 **AtlasSource** 上；PNG 只是被 AtlasSource 引用的贴图。

### 判断「我是不是改错地方了」的三个信号

| 你看到的 | 说明 | 该怎么走 |
|---|---|---|
| 右侧显示 `CompressedTexture2D` 且属性灰掉/只读 | 你在看**导入资源**（PNG 本体） | 改切块规则 → 去 TileSet 面板选 source；改压缩 → 去 Import 面板 |
| 底部没有 **TileSet** 标签 | 你没有打开任何 TileSet 资源 | 双击 `battle_tileset.tres`；或选中 `Ground` 改用 TileMap 面板 |
| 有 TileSet 面板但找不到 `Texture Region Size` | 你选中的是 TileSet **根**，不是某个 source | 在面板**左侧**点选一个 source |

### 什么时候才真的需要 Import 面板

做关卡地图时**基本不需要**。只有这几种情况会进去：

- 图片太大想省显存 → `Size Limit`
- 贴图边缘有黑/白边 → `Fix Alpha Border`
- 缩小后想更清晰 → 开 `Mipmaps`（并配合节点上的 `Texture Filter = Linear Mipmap`）
- 想换压缩模式 → `Compress Mode`

⚠️ 打开 Import 面板改完参数，**必须点面板底部的 `Reimport` 才生效**，不点等于没改。

> 顺带纠正一个常见误解：**Godot 4 的「纹理过滤（Filter）」不在 Import 面板里**。
> 它属于**节点**（`Sprite2D` / `TileMapLayer` 等 CanvasItem 的 `Texture Filter` 属性），
> 或者项目设置里的全局默认值。

---

## 2. 把地形纹理复制进工程（约 2 分钟）

**为什么必须复制？** Godot 的 `res://` 根目录是 `game/`；
而 `textures/` 在 `D:\Genshin_chess\` 下（`game/` 的外面），编辑器根本看不到，也无法导入。
所以要用哪些图，先把它们**复制进 `game/assets/`**。

（另外 `textures/` 是外部资源源目录，按 AGENTS.md §2 我和你都不要改动它 —— 复制出去用正好。）

### 2.1 建目录
1. Godot 左下「文件系统」里找到 `game/assets`。
2. 右键 `assets` → **新建文件夹（New Folder）** → 输入 `tiles`。

### 2.2 复制文件
用 Windows 资源管理器打开 `D:\Genshin_chess\textures\terrain\surfaces\`，
把下面 4 个文件复制到 `D:\Genshin_chess\game\assets\tiles\`：

| 用途 | 文件名 | 尺寸 |
|---|---|---|
| 空地（OPEN） | `pavedtile.png` | 1024×1024 |
| 可通过掩体（PASSABLE_COVER） | `gravel.png` | 1024×1024 |
| 不可通过掩体（IMPASSABLE_COVER） | `roughhewnrock.png` | 1024×1024 |
| 纯障碍（BLOCKER） | `roughstone.png` | 1024×1024 |

> 想更贴合「雪国」主题可以换：`ice.png`（更蓝）、`smoothstone.png`。
> 只要保证 4 张图**尺寸一致**（都是 1024×1024 或都是 512×512），第 4 步的数值填一致即可。

**不要重命名成中文**，保持英文小写 —— 后面脚本要按名字取。

### 2.3 让 Godot 看见它们
回到 Godot 编辑器，一般会自动出现这 4 个文件（每个旁边多一个 `.import` 侧车文件）。
如果没出现：文件系统面板右上角点 **Rescan Filesystem**（或重启编辑器）。

✅ **本步自检**：`game/assets/tiles/` 下能看到 4 个 PNG。

---

## 3. 建 TileSet 资源文件

1. 文件系统里右键 `game/assets/tiles` → **新建（New）** → **资源（Resource…）**。
2. 搜索框输入 `TileSet` → 选中 **TileSet** → 创建。
3. 保存为 `res://assets/tiles/battle_tileset.tres`。
4. **双击**这个 `.tres` 打开它 —— 右侧 Inspector 是它的属性。

在 Inspector 里设置：

| 属性 | 值 | 说明 |
|---|---|---|
| `Tile Size` | `32, 32` | 一个格子 32 像素 |
| `Tile Shape` | 保持 `Square` | 我们是正交方格 |

> 先建独立 `.tres`、而不是让它内嵌进场景，是为了：① 以后多个战斗场景共用；
> ② 我能用脚本读回来校验。

---

## 4. 添加 4 个「图集来源」（Atlas Source）

双击打开 `battle_tileset.tres` 后，**底部**会出现 **TileSet** 面板：
左侧是「来源（Sources）」列表，中间是图片，右侧是选中来源的属性。

对 **每张图** 重复以下 4 步（共 4 次）：

1. Sources 列表上方点 **「+」**（或 Add Source 下拉）→ 选 **Atlas**（单张图集）。
2. 文件对话框里选 `game/assets/tiles/pavedtile.png` → 打开。
3. 右侧 Inspector 把 `Texture Region Size` 设成 **1024, 1024**。
   中间图片的网格应变成 **1×1** 的一个大格。
4. 点一下那个格子 → 瓦片列表里出现一块**瓦片**（被创建的格子会有高亮边框）。

4 张图分别对应：

| 图片 | 建议给 source 改的名字 |
|---|---|
| `pavedtile.png` | `open` |
| `gravel.png` | `passable` |
| `roughhewnrock.png` | `impassable` |
| `roughstone.png` | `blocker` |

**改名字**：Sources 列表里选中该 source，按 `F2`（或双击名字）改成上表的名字。
改名不是必须的，但**强烈建议**：后面我会按这些名字把 source 映射到 `CellKind.Type`。

### 常见问题
- **网格切不出来**：`Texture Region Size` 必须能整除图片尺寸（1024/1024=1 ✓）。
  如果图是 512×512，就填 512。
- **点了格子但瓦片列表还是空的**：点面板里的
  **Create Tiles in Non-Transparent Texture Regions**（在非透明区域自动建瓦片）。
- **图片发虚**：1024 缩到 32 会轻微模糊（引擎默认用线性过滤 Linear）。想锐利些：
  1. 选中 `Ground`（TileMapLayer 节点）→ Inspector → **`Texture Filter`** 改成 **`Nearest`**（最直接）；
  2. 或把 `tile_size` 改成 64（格子里容纳更多像素）；
  3. 想全局生效：`项目 → 项目设置` 搜 `texture_filter`，把默认画布纹理过滤改成 Nearest。
  ⚠️ 注意：**Godot 4 的「纹理过滤」不在 Import 面板里**（Import 管的是压缩、mipmap、尺寸上限这些）。

✅ **本步自检**：TileSet 面板左侧有 4 个 source，每个都含 1 块瓦片。

### 4.1 贴图本身带重复图案时（**这条最容易踩**）

有些「地表贴图」不是一张纯材质，而是**一张图里整齐排着一堆地块**。本项目的
`pavedtile.png` 就是这样：1024×1024 里排着 **16×16 = 256 块 64×64 的石砖**。

如果这时把 `Texture Region Size` 填成整张图（1024），结果就是：
**256 块石砖被整体缩进一个 32×32 的格子里** → 画面上「一格里面塞了几十格」，
看起来像画笔一次填了几十格，其实是贴图自带的图案。

**判断方法**：把 PNG 拖进看图软件看一遍；或看「基础图块」预览里是否出现细密网格。

**两种正确做法（择一）**：

| 做法 | 操作 | 效果 |
|---|---|---|
| **A. 换用纯材质贴图** | 地面改用 `gravel.png` / `smoothstone.png` / `soil.png` 这类**没有自带网格**的图，region 保持 1024 | 一格 = 一片材质，干净（推荐做地板） |
| **B. 按「单块砖」切** | region 改成 **单块砖的尺寸**（本例 64×64）→ 图集网格变 16×16 = 256 块，**只挑其中一块**（如 (0,0)）当这一格用 | 一格 = 一块石砖，砖缝正好形成地砖接缝 |

> 这就是「精灵图集（spritesheet）」的情形：`region` 填的是**你要的那一格在图上有多大**，
> 不是「图有多大」。

---

## 5. 新建测试场景

1. 文件系统里右键 `game/scenes` → **新建文件夹** → `battle`。
2. 菜单 **场景（Scene）→ 新建场景（New Scene）**。
3. 根节点类型选 **Node2D**。
4. 选中根节点，在 Inspector 顶部把名字改成 `TilemapLab`。
5. `Ctrl+S` 保存为 `res://scenes/battle/tilemap_lab.tscn`。

### 5.1 加 TileMapLayer
1. 场景面板里**选中 `TilemapLab`** → 点面板上方的 **「+」**（添加子节点）→ 搜 `TileMapLayer` → 创建。
2. 把子节点改名为 `Ground`。

### 5.2 让它用我们的 TileSet
选中 `Ground` → 右侧 Inspector → 找到 `Tile Set` 属性 → 点空槽（`<empty>`）→
**加载（Load）** → 选 `res://assets/tiles/battle_tileset.tres`。

> 也可以直接把 `battle_tileset.tres` 从文件系统拖到 Inspector 的 `Tile Set` 槽上。

### 5.3 加个相机（方便看）
1. `TilemapLab` 下再加一个 `Camera2D`。
2. Inspector 里设 `Position` = `256, 160`，`Zoom` = `2, 2`。
   （16×10 格 × 32 像素 = 512×320，相机放在正中央）
3. 确认 `Enabled` 是勾上的。

✅ **本步自检**：场景树是 `TilemapLab (Node2D) → Ground (TileMapLayer)`，外挂一个 `Camera2D`。

---

## 6. 刷地图（16 列 × 10 行）

1. 选中 `Ground` → **底部会出现 TileMap 面板**（没有的话：底部标签栏里找 `TileMap`）。
2. 确认当前是 **Paint（画笔）** 模式。
3. 右侧调色板（Tiles）里选中 **open（pavedtile）** 那块瓦片。
4. 在中间 2D 视口里从左上角开始**按住左键拖拽**，铺满 **16 列 × 10 行**的矩形。

> 视口里每个小方格就是 32×32 的格子，左上角是 `(0,0)`。
> 鼠标悬停时状态栏会显示当前格子坐标，用它对齐。

5. 然后分别选另外三种瓦片，按下表**逐格单击**（单击一次一块；按住拖拽是连续涂）：

| 瓦片 | 坐标 (列x, 行y) | 对应逻辑含义 |
|---|---|---|
| `impassable`（roughhewnrock） | (7,0) (7,1) (7,8) (7,9) | 不可通过掩体：挡路 + 挡视线 |
| `passable`（gravel） | (4,2) (5,5) (10,4) (12,6) | 可通过掩体：能走 + 给 20% 闪避 |
| `blocker`（roughstone） | (11,7) | 纯障碍：挡路 + 挡视线，无掩体加成 |

> 这张表和 `game/data/battles/skirmish_3v3.json` 里那份 3v3 场景**完全一致** ——
> 也就是说，这份地图将来可以直接当作那场战斗的棋盘外观。

6. `Ctrl+S` 保存场景。

### 6.1 看一眼成果
按 **F6**（运行当前场景）。应看到一块 512×320 的地图，四种材质分明。
按 `F8` 或关闭窗口结束运行。

---

## 7. 完成前的自检清单

- [ ] `game/assets/tiles/` 下有 4 个 PNG（以及自动生成的 `.import`）
- [ ] `game/assets/tiles/battle_tileset.tres` 存在，且 `Tile Size = 32,32`
- [ ] TileSet 里有 **4 个 Atlas Source**，名字是 `open / passable / impassable / blocker`
- [ ] `game/scenes/battle/tilemap_lab.tscn` 存在，树是 `TilemapLab(Node2D) → Ground(TileMapLayer)` + `Camera2D`
- [ ] `Ground` 的 `Tile Set` 指向上面那个 `.tres`
- [ ] 地图是 16×10，四种瓦片都用到，位置与 §6 的表一致
- [ ] `F6` 能看到地图，`Ctrl+S` 保存后底部「输出」面板没有红色报错
- [ ] 整个过程中**没有**新建过老的 `TileMap` 节点

---

## 8. 做完告诉我，我接着做什么

你完成后我会用 MCP 直接读回你的场景与 TileSet，然后：

1. **校验**：核对 TileSet 有 4 个 source、名字对不对、地图上每个格子的 source 与坐标
   是否与 `skirmish_3v3.json` 的 `cells` 一致（不一致我会列出来，不擅自改你的美术成果）。
2. **建立映射**：把「source 名字 → `CellKind.Type`」写成数据配置（不写死在脚本里）。
3. **正式 BattleScene**：
   - `BoardView` 只读 `GridState`，按映射把每个格子画成对应瓦片（**瓦片层只是投影，不是状态**）；
   - `UnitViewLayer` 画单位；`BattleHUD` 放技能栏（结束回合 / 等待 / 换弹）；
   - 表现层驱动循环 `while session.advance() != BATTLE_OVER`，`await` 只在表现层。

---

## 9. 万一卡住了

| 现象 | 可能原因 | 处理 |
|---|---|---|
| 文件系统里看不到 `game/assets/tiles` | 编辑器没刷新 | Rescan Filesystem；确认复制到 `game\assets\tiles\`，不是根目录 |
| New Resource 里搜不到 TileSet | 关键词不对 | 试小写 `tileset`；或先选中 `assets/tiles` 目录再新建 |
| TileSet 面板切不出网格 | `Texture Region Size` 与图片尺寸不整除 | 用文件属性确认 PNG 尺寸后照填 |
| 涂不上去（点格子没反应） | 没选中瓦片 / 没选中 `Ground` | 先在右侧调色板点一块瓦片，再确认场景面板选中 `Ground` |
| F6 一片漆黑 | 没有 Camera2D，或相机 `Enabled` 没勾 | 加相机，Position (256,160)、Zoom (2,2) |
| 底部出现黄色警告提到 TileMap | 用了老节点 | 删掉，改用 `TileMapLayer` |
| 右侧属性全是灰的、写着只读 | 你在看 **PNG 导入资源**，不是 TileSet 的 source | 见 §1.5：改切块要去 TileSet 面板选 source；改压缩去 Import 面板 |

> 如果你看到的菜单措辞与我写的不完全一致（Godot 小版本会改文案），按**语义**找同类项即可。
> 实在找不到就告诉我你在哪一步、看到什么，我换一种等价做法带你走。
