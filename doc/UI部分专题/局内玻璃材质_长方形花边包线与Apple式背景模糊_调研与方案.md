# 局内战斗部件「长方形花边包线 + Apple 式凸起模糊」调研、内区判定与落地方案

> 日期：2026-12-27 ｜ 状态：调研 + 算法/着色器原型验证 + **首批试点已选定（技能条 A + 任务面板 A）并接入页面**；其余局内部件待逐批迁移。
> 范围：只改局内战斗 UI 的表现层（背景素材与背景绘制模块）；不改战斗逻辑、布局规则（除用户已确认的“任务面板固定高度”）、输入、状态所有权与存档。

## 0. 一句话结论

- **您的思路可行**：把「半透明/凸起模糊改造」抽成独立模块，以后新局内部件照常走 `game_material` 生成，再套模块即可。
- 我第一版尝试（给现有不透明白底纹理运行时降 alpha + 染色）已被您否定并**整体回退**，补丁留档在 `_vendor/wip_glass_tint_approach/`；主工作树未接入。
- 新方案按您澄清的规格：**底框仍是长方形（沿袭组件现有长宽），外面缠绕一圈纤细不规则的冰藤/花边并点缀少量冰晶；素材内部 100% 透明**。运行时在「长方形内框扣除缠绕到框内的花边/冰晶」区域做 **真背景模糊 + SDF 驱动的凸起折射/内沿高光**，花边/冰晶始终清晰盖在最上层。
- 「花边不规则如何判断哪些像素在包线内」已解决并在**真实生成候选**上验证：**alpha 二值化 + 从画面四周反向泛洪 + 3×3 膨胀补断点 + 中心连通域**，输出覆盖率与有符号距离场（SDF）；工具 `game/tools/ui_glass_mask.py`（含 8 项离线自测）。

## 1. 需求澄清（这次先用提问工具确认了意图）

### 1.1 我先前理解错在哪

- 我把「花边不规则」理解成了**整块面板轮廓是不规则的闭合曲线**，于是去研究“任意不规则闭合轮廓的内区判定”。
- 您的实际意图：**长方形框架不变**（沿袭现有 UI 组件长宽），只在长方形外沿**额外搭建一圈缠绕花边 + 少量冰晶装饰**，制造纤细不规则的美感；**内部全透明**。
- 根因：没有先用提问工具问「不规则指的是底框形状还是边框装饰」。已按您要求，在动手前用 `ask_user_question` 确认了以下选择。

### 1.2 提问工具确认的结果

| 问题 | 您的选择 |
|---|---|
| 新包线素材形态 | **按组件固定尺寸整图**：每个组件/每档宽高比单独生成一张（不做九宫格） |
| 玻璃填充区域 | **长方形内侧矩形，扣除缠绕到框内的花边/冰晶像素**（装饰永远清晰在玻璃之上） |
| 首批试点 | **技能条底板 + 任务面板**（生成 2 个候选，附候选图，通过后才接入页面；旧素材先备份不删） |
| 技能条 20.7:1 极长画幅怎么落地 | **4:1 大画布（2048×512）画“细长条 + 上下全透明留白”，导出时裁透明边再缩放到 1904×92** |
| 任务面板动态高度（72–140px） | **只生成一张最大高度（252×140）整图，运行时把面板高度固定/限制在最大高度** |
| 候选选定（第二轮提问） | 技能条底板 **A**（job `imy4ic5xw458d50` #0）、任务面板 **A**（job `imy4icbl5197786` #1）；已导出、生成遮罩并接入页面 |

## 2. 核心问题：花边包线内区如何判定

### 2.1 资料里的成熟做法

- **反向泛洪（reverse flood fill）**：先二值化边框像素；从画面四边/四角的背景像素出发，在“非边框”像素里连通扩散；能到达画面边缘的是外部，剩下的非边框像素就是被边框围住的内部。手绘/生成花边常有 1–2px 细小断点，做法是对边框先做 1 次 3×3 膨胀（补缝）再泛洪，避免内部漏填或外部灌入。参考：[Volcengine：基于 Unity Texture2D 的自由形状裁剪工具——如何识别填充手绘轮廓内部区域](https://www.volcengine.com/article/5085699)。文章也解释了为什么「逐列奇偶扫描线」在粗线、局部重叠、细小断点时会判错。
- **连通域等价实现**：OpenCV 的 `connectedComponents` / `floodFill`（含 `FLOODFILL_MASK_ONLY`）可做同样的事；本项目离线工具用 SciPy 的 4 邻域 `label` 做反向泛洪的向量化等价实现。参考：[OpenCV Imgproc 文档](https://docs.opencv.org/4.x/d7/d1b/group__imgproc__misc.html)。
- **有符号距离场（SDF）**：把轮廓栅格化成覆盖率后，用精确欧氏距离变换得到 SDF（内正外负或相反），shader 采样 SDF 即可对**任意凹/不规则轮廓**做统一处理：等值线裁剪、梯度当法线做透镜折射、内沿高光、色散、缝线渐隐。参考开源实现：[react-native-liquid-glassmorphism / GlassSdf.kt](https://github.com/himanshu-lal4/react-native-liquid-glassmorphism/blob/f8746a0820fdb1b0874b79f33b382727af1a26f9/android/src/main/java/com/liquidglassmorphism/GlassSdf.kt)（其注释详细说明了 SDF 编码、梯度驱动 lensing/rim/dispersion 与任意凹轮廓的处理）。

### 2.2 本项目解法（规格层 + 算法层）

**规格层**：底框是长方形。玻璃主区域 = 长方形内侧矩形；缠绕进内侧的花边/冰晶（alpha>阈值）按装饰像素扣除；框内被花边围出的其他透明小连通块（如封闭叶片空隙）也算玻璃区。

**算法层**（`game/tools/ui_glass_mask.py`，无需手量内框矩形）：

1. 读入 RGBA，alpha 阈值默认 `16/255` 得 `barrier`（包线/冰晶/缠绕装饰；抗锯齿细边不会被当透明）；分析时自动在四周加 **1px 虚拟透明外圈**，因此导出裁到 bbox 后包线可以贴画布边缘，外部泛洪仍能绕行（输出裁回原尺寸）。
2. 对 `barrier` 做 3×3 膨胀（最多 `close_max=3` 轮），每轮从画布四边在非包线像素里做 4 邻域连通域标记；**能连到边缘 = 外部，其余非包线像素 = 内部**。
3. 只保留**包含画面中心的内部连通域**为主内部（排除散落在外的封闭小孔/杂点）；`silhouette = 主内部 ∪ 补全后的包线`。
4. 检查：中心必须被围住（否则逐轮加大膨胀；到上限仍不闭合 → 报错退出，不静默）；主内部面积过小 → 报错；旧不透明素材（内部被填实）→ 内部面积≈0 报错/告警；包线贴边 → 报错。
5. 对 `silhouette` 做欧氏距离变换得 SDF（内部正、外部负，像素单位），编码输出 `*_glassmask.png`（RGB）：
   - **R** = 轮廓覆盖率（1=玻璃应填充区域，含包线下方；0=外部）；
   - **G** = SDF 编码：`value = 0.5 + 0.5 * clamp(sdf / sdf_range, -1, 1)`，shader 解码 `sdf = (G*2-1)*sdf_range`；
   - **B** = 断点补全（膨胀带）像素标记，供审计/调试。
6. 输出 meta JSON：源/遮罩 SHA256、尺寸、阈值、膨胀轮数、补全像素数、内部/轮廓面积、不透明占比、SDF 范围、警告等。

**为什么这套也能准确处理“长方形框 + 缠绕花边”**：花边与长方框共同组成像素级屏障；反向泛洪得到的内区自动贴合“缠绕进框内的花边/冰晶”的不规则内沿，既不用人工填矩形内框坐标，也不会把花边像素算进模糊区。若某处花边有 1–2px 生成缝隙，膨胀补全后仍得到闭合轮廓并在 meta 里告警轮数；缝隙过大则显式失败（要求重生成或人工修图，不允许静默糊过去）。

### 2.3 已做的验证

- **离线自测 `game/tools/ui_glass_mask_selftest.py`（8 项，全部通过）**：像素级闭合矩形细框 `rounds=0` 且内部/外部/SDF 符号正确；像素级有微缝的扇贝细环 `rounds<=3` 可围住；1.6px 断口自动补全后围住；12px 宽断口在 `close_max=0` 时**显式失败**；旧实心不透明底板内部透明面积=0；**包线贴画布边缘**在 1px 虚拟外圈下仍能正确围住中心。
- **真实生成候选上的验证**（4 张候选均已跑通，`rounds=0`、中心 alpha=0）：

| 候选 | 尺寸 | 透明 bbox | bbox 宽高比 | 内部像素 / 轮廓像素 | 说明 |
|---|---|---|---|---|---|
| 技能条 A（job `imy4ic5xw458d50` #0） | 2048×512 | 1731×124 | 13.96:1 | 124947 / 163065 | 更细长、卷须克制；适配 1904×92 需纵向压到 ~74% 或重生成 |
| 技能条 B（job `imy4ic5xw458d50` #1） | 2048×512 | 1803×301 | 5.99:1 | 400787 / 463758 | 枝条更丰、更高；适配 20.7:1 需更强纵向压缩，不推荐直接使用 |
| 任务面板 A（job `imy4icbl5197786` #1） | 1024×1024 | 843×409 | 2.06:1 | 271050 / 312586 | 四角冰晶/卷须较明显，适配 252×140 比例接近 |
| 任务面板 B（job `imy4icbl5197786` #0） | 1024×1024 | 843×378 | 2.23:1 | 已跑通（见候选图） | 边框更细、上下边冰晶少、左右更密 |

- 算法可视化：`doc/局内玻璃材质_调研/原型_花边包线与内区判定.png`（合成 768×384 花边；蓝=内部，白线=SDF 等距线，红=膨胀补全带；仅算法演示用合成图案，不是生产素材）。

## 3. “Apple 式凸起模糊”是什么，以及 Godot 怎么实现

### 3.1 资料要点

- **Apple HIG · Materials（Liquid Glass）**：Liquid Glass 是浮在内容层之上的**功能层材料**（控件/导航），不要用在内容层；要**克制使用**（“Use Liquid Glass effects sparingly”）。分 `regular` 与 `clear` 两种变体：`regular` 会**模糊并调整背景亮度**来保证文字可读（多数系统控件使用）；`clear` 高度通透，用于视觉丰富的媒体背景，若背景偏亮建议加 **35% 不透明度的压暗层**。外观会随系统设置（降低透明度/增强对比度）变化。参考：[Apple HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)。
  - 对局内 UI 的启示：战斗 HUD 上的文字/数值属于**重要功能元素**，宜用 `regular` 思路（真背景模糊 + 亮度适配 + 保证深色字可读），而不是把玻璃做成完全透明导致字看不清；同时别在所有面板上滥用强镜片效果。
- **Apple WWDC25 · Meet Liquid Glass**：Liquid Glass 的核心视觉定义是 **Lensing（透镜效应）**——材料会**实时弯折、塑形、汇聚背景光**，让控件既轻透又能与背景分离；出现/消失也通过调节光的弯折来过渡。参考：[WWDC25 Session 219](https://developer.apple.com/videos/play/wwdc2025/219/)。
  - 对实现的启示：不只是“降低 alpha + 模糊”，而是**边缘附近的折射位移（镜片/凸起感）+ 内沿高光**；这正好可由 SDF 梯度驱动，且天然适配任意不规则花边内沿。
- **CSS `backdrop-filter`（web.dev）**：对元素**背后的内容**应用 blur/brightness/saturate 等滤镜；元素本身必须半透明/透明才看得到效果；文章提醒 backdrop-filter 可能影响性能，发布前要测，必要时提供静态回退图。参考：[web.dev: Create OS-style backgrounds with backdrop-filter](https://web.dev/articles/backdrop-filter)。
- **Godot 屏幕读取**：2D 中读屏要用 `BackBufferCopy` 把屏幕复制到 back buffer，再用 `hint_screen_texture` / `SCREEN_TEXTURE` 采样；文档说明复制时会为 mipmap 做高效可分离高斯模糊（GLES2 除外）；使用屏幕纹理的材质被视为透明，不会出现在其它屏幕纹理材质里。参考：[Godot: Screen-reading shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)、[BackBufferCopy](https://docs.godotengine.org/en/stable/classes/class_backbuffercopy.html)。
- **SDF 玻璃开源实现**（同上 GlassSdf.kt）：任意凹轮廓 → 栅格化覆盖率 → 精确欧氏距离变换 → 8 位平方律 SDF 纹理 → shader 采样 SDF 距离与梯度，驱动 lensing/rim/dispersion/缝线渐隐。

### 3.2 原型验证（已跑通，不代表最终品质）

- 用合成 768×384 花边 + `ui_glass_mask.py` 遮罩，在 Godot 4.7.2 / 1920×1080 写了临时原型：`BackBufferCopy(COPY_MODE_VIEWPORT)` → 玻璃面板 `ColorRect + ShaderMaterial`：
  - 13-tap 高斯模糊采样 `hint_screen_texture` 的背景（真实模糊，不是降 alpha）；
  - 采样 mask 的 G 通道解 SDF，中心差分求梯度 → 内沿折射位移（凸起镜片感）+ 轻微 RGB 色散；
  - SDF 等值线内沿 + 左上光方向做镜面高光；玻璃叠色与提亮；花边纹理 alpha 合成在最上层；
  - 文字/图标画在面板之上，不受材质影响。
- 关键坑：**canvas_item shader 没有 `SCREEN_PIXEL_SIZE` 内建量**（会编译报错 Unknown identifier），用 uniform 传入 1/视口尺寸；`BackBufferCopy` 必须排在玻璃面板之前绘制；玻璃材质自身不会再被其它屏幕纹理材质读到（Godot 文档说明），所以多个玻璃面板不要依赖互相模糊。
- 原型截图：`doc/局内玻璃材质_调研/原型_SDF凸起模糊与背景折射.png`（面板内可见被模糊的棋盘/单位，花边保持锐利，文字可读；合成测试花边，不是最终素材）。
- 当前原型只为证明管线可行：模糊半径、折射强度、高光、玻璃基色（可读性底）与色散都需在真实候选素材上细调；默认先按 `regular` 思路保留少量雾面/提亮，保证深色字可读。

### 3.3 模块设计（回应您“抽成独立模块”的建议）

**可行，而且推荐；已按此实现**。模块 `game/scripts/ui/battle/battle_glass.gd`（表现层，预载式纯工具脚本）+ `game/shaders/battle_glass.gdshader` 只做三件事：

1. **`attach(owner, border_tex, mask_tex, kind="hud"/"card", overrides={})`**：接收花边整图 + `*_glassmask.png` + 参数；
2. 在 owner 的绘制顺序里、其自身背景之下自动插入 **`BackBufferCopy`（读屏快照）→ `ColorRect` 玻璃背景子节点**（`show_behind_parent=true`、不拦鼠标）；Panel 仍用原 StyleBoxTexture 画花边（内部透明）盖在玻璃上，文字/图标/按钮/血条仍在最上层且不受材质影响；自绘组件可传 `border_overlay=1.0` 让 shader 自己叠加花边；
3. 缺 shader/mask 时 `push_error` 返回 `null`（不静默、不留半截节点；调用方保留原花边底板并 push_warning）。

新增/改造一个局内部件的固定流程：

```text
1) game_material 按组件固定尺寸生成「长方形框 + 缠绕花边 + 少量冰晶，内部透明」整图（2 候选）
2) 用户验收候选 → 旧素材复制进 _rollback/battle_ui_before_liquid_glass_<日期>/（不删）
3) 导出：python game/tools/ui_glass_export.py <candidate.png> --size <WxH> --out-border <final.png> --out-mask ... --out-meta ...（内部完成裁透明边 + 预乘 Alpha Lanczos 缩放 + 遮罩生成；技能条 1904×92、任务面板 252×140）
4) 遮罩/meta 存 game/data/ui/glass_masks/（不放进 assets/ui，避免与美术目录的“全部 PNG 必须登记目录”守卫冲突）
5) 登记 ui_asset_catalog：新资源/新 key、job id、候选 index、source/final SHA、遮罩 SHA、processing
6) 组件仅改背景：BattleGlass.apply(background, border_tex, mask_tex, params)（或自绘组件挂背景子节点）
7) 测试：ui_glass_mask_selftest + 资产目录/遮罩校验 + 四档宽高比实拍 + 既有 UI 回归
```

- 依赖方向：`scripts/ui/battle/*` → `BattleGlass`（UI 模块）→ 素材/遮罩；**逻辑层零引用**；无新增 Autoload、无状态所有权变化、无信号/事件变化。
- 这套模块也兼容以后新生成的花边素材（内部透明即可，矩形/切角/圆角都能用同一套泛洪+SDF）。
- 性能注意：全屏 `BackBufferCopy` + 每像素多 tap 采样有成本；需在 4 档宽高比 + 高刷/低配下实测帧率与 GPU；若某类面板过重，可降 tap 数或改用 BackBufferCopy mipmap 近似模糊；玻璃面板尽量不重叠，避免多层全屏采样。

## 4. 首批候选（技能条底板 + 任务面板；已选定 A + A）

- 旧素材已备份（只复制、未删除/未替换）：`_rollback/battle_ui_before_liquid_glass_2026-12-27/`（`hud_skill_strip.png`、`story_objective_panel.png` + `backup.json` 记录 sha256）。
- 生成参数：`doubao-seedream-5-5-261028`、`watermark=false`、`keying.enabled=false`（Seedream 5.5 原生 Alpha PNG）、每任务 2 候选；`sizeMode=custom`：技能条 `2048x512`（4:1 大画布 + 上下透明留白），任务面板 `1024x1024`。
- 提示词全文见本文附录；四个候选文件：`doc/局内玻璃材质_调研/候选_技能条_A.png`、`doc/局内玻璃材质_调研/候选_技能条_B.png`、`doc/局内玻璃材质_调研/候选_任务面板_A.png`、`doc/局内玻璃材质_调研/候选_任务面板_B.png`。
- **选定结果**：技能条 **A**（crop `[159,193,1890,317]` → 1904×92，遮罩内部 100972 px / 轮廓 133909 px，rounds=0）；任务面板 **A**（crop `[89,310,932,719]` → 252×140，遮罩内部 27410 px / 轮廓 32529 px，rounds=0）。B 候选保留在任务产物与审阅图中未使用。
- 审阅图：
  - 原始候选对比：`doc/局内玻璃材质_调研/候选_对比审阅.png`
  - 适配目标尺寸后的样子（技能条 1904×92 等比展示；任务面板 252×140 放大 2×）：`doc/局内玻璃材质_调研/候选_目标尺寸适配预览.png`
### 4.1 候选文件 SHA256

| 文件 | 字节 | SHA256 |
|---|---|---|
| `doc/局内玻璃材质_调研/候选_技能条_A.png` | 214419 | `5b7cd9fac5b3c2192240f173d502b4be3831507fa380d7e4cbdeb935b1a3eec8` |
| `doc/局内玻璃材质_调研/候选_技能条_B.png` | 335528 | `33873d630d009f924656e4738b388c66d3dfcad6185b6b9259d3b16575e3f834` |
| `doc/局内玻璃材质_调研/候选_任务面板_A.png` | 362472 | `1fd4870340ccf56bc17a9932f6d7dfcba52527e63a64084ae4c9921355afef4f` |
| `doc/局内玻璃材质_调研/候选_任务面板_B.png` | 435143 | `aa44d589c12a96bea78a0c873df9637bebcbb44461ccfcf879946d780c2829cd` |

- 适配提示：
  - 技能条：A 的 bbox 宽高比 13.96:1，比 B（5.99:1）更接近目标 20.7:1；A 直接压到 1904×92 仍是纵向压缩（约 74%），B 压缩更明显。若追求零压缩，需要按 A 的风格再生成更极端的 20:1 构图（可另开 1 次试生成）。
  - 任务面板：A、B 均接近 252×140（1.8:1）；A 四角冰晶与卷须更丰富，B 顶/底边更素、左右更密；按您喜好选择。
  - 两者内部均已验证全透明（中心 alpha=0）且遮罩工具 `rounds=0` 一次通过（无需补断点）。

## 5. 旧素材与后续迁移

- 试点旧素材已入备用筐（`_rollback/battle_ui_before_liquid_glass_2026-12-27/`，`hud_skill_strip.png`、`story_objective_panel.png` + `backup.json`）；新素材已覆盖为文件 `game/assets/ui/button/hud_skill_strip.png`（1904×92）与 `story_objective_panel.png`（252×140），遮罩/meta 在 `game/data/ui/glass_masks/`；catalog 已登记新 provenance（job/候选 index/crop/final_size/source & final sha256/previous_sha256/mask path/sha/meta，selection=user_final_acceptance，refs=[]）。
- **已接入**：`BattleHud` 技能条与 `StoryView` 任务面板背景调用 `BattleGlassClass.attach(...)`；任务面板高度固定 140；`test_objective_prompt` 改为验证固定 140（不再是长文本增高）。
- 其他局内白底组件（生命/意志底板、波次条、回合横幅、角色技能面板、INFO 卡片、各类局内按钮等）等后续按同一管线逐批迁移；**未通过的旧素材一律先备份保留，不删除**。
- 超宽 2560 宽时技能条暂由 9-slice 中段拉伸（1904→2544 约 1.34×）；若要严格“每档宽高比单独整图”，后续可再生成一张 2560 宽专用技能条整图。
- 性能/多面板重叠：当前每个玻璃面板各带一个全屏 `BackBufferCopy` + 13-tap 模糊；试点仅两处；全量迁移前需实测帧率/GPU 并评估单 CanvasLayer 合并 BCB 或 mipmap 近似模糊。

## 6. 参考链接

- [Volcengine：如何识别填充手绘轮廓内部区域](https://www.volcengine.com/article/5085699)
- [OpenCV Imgproc（floodFill / connectedComponents）](https://docs.opencv.org/4.x/d7/d1b/group__imgproc__misc.html)
- [react-native-liquid-glassmorphism · GlassSdf.kt（任意轮廓 SDF 玻璃）](https://github.com/himanshu-lal4/react-native-liquid-glassmorphism/blob/f8746a0820fdb1b0874b79f33b382727af1a26f9/android/src/main/java/com/liquidglassmorphism/GlassSdf.kt)
- [Apple HIG · Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Apple WWDC25 · Meet Liquid Glass（Session 219）](https://developer.apple.com/videos/play/wwdc2025/219/)
- [web.dev · Create OS-style backgrounds with backdrop-filter](https://web.dev/articles/backdrop-filter)
- [Godot · Screen-reading shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)
- [Godot · BackBufferCopy](https://docs.godotengine.org/en/stable/classes/class_backbuffercopy.html)

## 附录 A：技能条候选提示词（job `imy4ic5xw458d50`）

```text
一张二维日系游戏 UI 的“细长矩形花边包线”素材，画布 2048×512，纯透明背景（PNG 原生透明）。
画面中只有一条水平居中的极细长矩形框架，宽度约占画面 94%（约 1920px），高度仅约占画面 18%（约 92px），宽高比约 20:1；上下各留约 40% 高度的完全透明空白，除这条细长框架外，画布其余区域必须 100% 透明。
框架本身是规整的横长矩形（四角很小圆角），内部 100% 全透明——不画任何底板、不画玻璃、不画磨砂、不画白色填充、不画渐变、不画投影/底影、不画文字、不画图标、不画按钮、不画水印。
在矩形框架外沿缠绕一圈纤细、自然、不规则但连续闭合的冰藤花边：像霜藤/细银线藤蔓沿着矩形四边轻轻缠绕，偶尔伸出细小卷须、细叶、小雪花与碎冰片；缠绕的粗细、间距与卷曲方向略不均匀，但整体仍清晰保持横向长方形轮廓，不要变成圆形、椭圆或大波浪形。
花边非常纤细：线条宽度约 2–4px（以画布 512 高为基准），视觉上轻盈通透；只点缀少量（约 4–8 颗）小冰晶/六角雪花/碎冰，集中分布在四角与左右两端，不要铺满、不要画大块冰晶；中段上下边以细藤细线为主，避免粗重花纹。
颜色：冰白到极浅霜蓝、月白细线，局部极淡半透明，边缘有很细的冷白高光；整体干净清透、唯美空灵、留白多。风格：2D 日系视觉小说/Galgame UI 素材，清透水彩与细线平涂。
禁止：3D 渲染、写实冰晶、水晶折面与折射、厚倒角、粗重边框、实心白底、大面积冰霜填满内部、金属质感、厚重阴影、任何文字/字母/数字/图标/Logo/水印。
```

## 附录 B：任务面板候选提示词（job `imy4icbl5197786`）

```text
一张二维日系游戏 UI 的“横向长方形花边包线”素材，画布 1024×1024，纯透明背景（PNG 原生透明）。
画面中只有一个水平居中的横向长方形框架，宽度约占画布 80%（约 820px），高度约占画布 43%（约 444px），宽高比约 1.8:1；四周留完全透明空白，除这个长方形花边框外，画布其余区域必须 100% 透明。
框架本身是规整的横向长方形（四角很小圆角），内部 100% 全透明——不画任何底板、不画玻璃、不画磨砂、不画白色填充、不画渐变、不画投影/底影、不画文字、不画图标、不画按钮、不画水印。
在矩形框架外沿缠绕一圈纤细、自然、不规则但连续闭合的冰藤花边：像霜藤/细银线藤蔓沿着矩形四边轻轻缠绕，偶尔伸出细小卷须、细叶、小雪花与碎冰片；缠绕的粗细、间距与卷曲方向略不均匀，但整体仍清晰保持横向长方形轮廓，不要变成圆形或椭圆。
四角与左右短边可稍密一些：点缀少量（约 6–10 颗）小冰晶/六角雪花/碎冰，集中四角与两端；长边中段保持纤细克制，避免粗重花纹与大面积冰晶。
花边非常纤细：线条宽度约 2–3px（按最终 252×140 显示尺寸的粗细感），视觉上轻盈通透；颜色冰白到极浅霜蓝、月白细线，局部极淡半透明，边缘有很细的冷白高光；整体干净清透、唯美空灵、留白多。风格：2D 日系视觉小说/Galgame UI 素材，清透水彩与细线平涂。
禁止：3D 渲染、写实冰晶、水晶折面与折射、厚倒角、粗重边框、实心白底、大面积冰霜填满内部、金属质感、厚重阴影、任何文字/字母/数字/图标/Logo/水印。
```

## 附录 C：原型存档

- 第一版“降 alpha + 染色”方案（已回退，未接入）：`_vendor/wip_glass_tint_approach/`。
- 第二版 SDF 凸起模糊原型（合成花边测试，临时脚本与 shader）：`_vendor/glass_v2_proto/`（仅用于验证，非生产路径）。
- 生产候选的遮罩/meta/预览在临时目录；候选选定并导出最终素材后，遮罩与 meta 随素材一起入库并登记到 catalog。

## 7. 实装记录（2026-12-27，试点：技能条 + 任务面板，候选 A + A）

**新文件/改动**

- `game/shaders/battle_glass.gdshader`：生产版玻璃背景 shader（真实 13-tap 屏幕模糊 + SDF 梯度折射/色散 + 内沿高光 + 可选 border_overlay）。
- `game/scripts/ui/battle/battle_glass.gd`：`BattleGlass` 模块（`attach` 自动插入 BackBufferCopy + 玻璃背景；`border_overlay=0` 给 Panel+StyleBox 花边；`border_overlay=1` 给自绘组件；缺资源 push_error 返回 null）。
- `game/assets/ui/button/hud_skill_strip.png`（1904×92）、`story_objective_panel.png`（252×140）：由选定候选 A 裁透明边 + 预乘 Alpha Lanczos 缩放；旧素材在 `_rollback/battle_ui_before_liquid_glass_2026-12-27/`。
- `game/data/ui/glass_masks/hud_skill_strip_glassmask.png` + `button.hud_skill_strip.json`、`story_objective_panel_glassmask.png` + `panel.story_objective.json`：遮罩 R=覆盖率 / G=SDF / B=补全带 + meta（rounds=0、repaired=0、center_inside=true、无警告）。
- `game/tools/ui_glass_export.py`：候选 → 裁 bbox → 预乘缩放 → 遮罩/meta（一条命令完成）；`ui_glass_mask.py` 增加 1px 虚拟外圈（导出裁到 bbox 后贴边仍可泛洪）。
- `game/scripts/ui/battle/battle_style.gd`：新增 `hud_skill_strip_glass_textures()` / `story_objective_panel_glass_textures()`（原样式函数/金标不改，作为花边 StyleBox 与兜底）。
- `game/scripts/ui/battle/battle_hud.gd`：技能条 `SkillStripBackground` 保留原花边 StyleBox + 挂玻璃层；`story_view.gd`：任务面板保留原花边 StyleBox + 挂玻璃层，`OBJECTIVE_HEIGHT=140`，`_layout_objective` 固定高度（不再按文字行数增长）。
- `game/data/ui/ui_asset_catalog.json`：两条目更新 provenance（selection=user_final_acceptance、job/候选 index、crop/final_size、source/final/mask sha256、previous_sha256、refs=[]、nine_slice=null）；清单仍 134 key / 164 文件。
- `game/tests/test_battle_glass.gd`（12 项）：资产/遮罩/meta/SDF 符号、模块参数覆盖、真实 3v3 场景的 BackBufferCopy+玻璃材质、任务面板固定高度 140、文字/按钮子控件无材质；`test_ui_asset_catalog` 37→38 项（新方案 provenance + 遮罩）；`test_objective_prompt` 11 项（高度固定 140）。
- `game/tools/showcase/battle_glass_shot.gd`：真实 vol3 特训第 2 章实拍脚本（自动推进对话到技能条/任务面板同时可见）。

**实拍**

- `doc/局内玻璃材质_调研/实装_特训_技能条与任务面板_1920x1080.png`：底部技能条（花边框 + 模糊背景玻璃、图标居中）与右上任务面板（花边框 + 模糊背景、深蓝字可读，高 140）。
- `doc/局内玻璃材质_调研/实装_3v3_技能条_1920x1080.png`：3v3 暗背景下的技能条。
- `doc/局内玻璃材质_调研/实装_特训_超宽2560x1080.png`：超宽下技能条中段 9-slice 拉伸检查。

**验证**

- 相关套件：`test_battle_glass` 12、`test_ui_asset_catalog` 38、`test_objective_prompt` 11、`test_story_view` 23、`test_ui_hud_layout` 26、`test_ui_aspect` 104、`test_battle_ui_decoupling` 135、`test_ui_battle_scene_flow` 117 全部通过。
- 全量门禁：**251 套件 / 10,054 断言 / 0 失败 / WALL 51.8s**；`check_volumes -Scope shared` PASS；重签 `volume_fingerprints.json`。
- 未验证/待办：4 档宽高比仅用 `test_ui_aspect` 与超宽实拍检查（未逐档截全图给用户）；帧率/GPU 性能未测；其余局内部件未迁移；超宽技能条暂用中段拉伸；长文本任务目标在固定 140 下的极端换行/溢出风险未专项测试。

## 8. 硬规则：花边素材四周留空 + 内容不压边（2026-12-27 用户指正，必须固化）

**事故**：技能条/任务面板导出时直接裁到 alpha bbox，花边贴到素材画布边缘；组件布局又把图标/文字排到贴边，导致花边被切、文字压在花边上。用户指正：`花边素材必须四周留空`，这是特别容易重复犯的错误。

**硬规则（所有花边包线素材，生成/导出/接入/验收都必须满足）**：

1. **素材画布四周必须留透明边**：任何花边素材最终 PNG 的最外 1px 四边 alpha 必须≈0（不得有花边/冰晶像素接触画布边缘）；导出时不再裁到 alpha bbox 直接贴边，而是把裁出的花边**内缩放进目标画布**（四周留透明 padding）。
2. **默认留边量**：短边 ≥ 8px（1920 设计基准；当前试点 1024×120、252×140 统一用 8px）；大尺寸素材按比例可加大；`ui_glass_export.py` 的 `--padding` 默认必须非 0，禁止产出贴边素材。
3. **内容安全区**：文字、数字、图标、按钮必须位于“花边内沿再内缩 ≥ 10px”的安全区内，不得压边框；组件宽高必须为内容留出足够上下/左右内边距（技能条：加高并让图标上下留白；任务面板：文字四周留白；“完成”按钮不贴边框）。
4. **不拉伸异形件**：有固定花边/冰晶装饰的组件按固定尺寸整图使用，不横向/纵向硬拉伸（见 §9 起的固定技能条改造）；如需适配长宽，重新按目标宽高生成候选。
5. **机械守卫**：`test_battle_glass.gd` 断言最终素材最外 1px alpha≈0；`ui_glass_export.py` / `ui_glass_mask.py` 对贴边素材给出显式告警/拒绝；后续每次花边素材入库与实拍都按此复核。

## 9. 深色系花边配色调研与候选（2026-12-27 用户追加要求）

**用户要求**：尝试另一种风格的花边素材——长方形框 + 纤细缠绕花边 + 少量冰晶不变，**颜色改为深色/渐变深色系**；先查项目文档、再联网调研（结合剧本主题），最后用提问工具让用户选择；旧浅色（晨雪玻璃）方案及既有素材保存不动。

### 9.1 文档依据（剧本主题与既有色板）

- **故事/世界观**（`game/data/campaign/campaign.json`、`doc/UI部分专题/欢迎页与首页.md`、`README.md`）：标题《寂静的春天 / The Silent Spring》；至冬雪原与边陲；**亥珀玻瑞亚「黄金城」**覆灭；妖精村（黄金造物）；**贝特佳勒湖**（金血/仇恨螺旋/射向冬宫的子弹）；**第一次妖精联军军事演习**；开场诗致“宁死不屈的至冬人”。三条角色线：沃雅妮莎（蓝 `#4aa8ff`）、薇斯纳（绿 `#6fe0b0`）、奥黛塔（紫 `#c78bff`）。
- **既有色板**（`doc/UI_Galgame风格基准与苍星冰花设计规范.md` §4.3/§4.4）：夜渊 `#07182B`、深霜 `#12314D`、苍青 `#7FD4FF`、星白 `#F4FBFF`、月银 `#C7D8E8`、苍紫 `#BAC9FF`、霜薄荷 `#C8F2EF`、微金 `#F4E5B1`；并已有「**月夜玻璃（A 深色）**」定义：底 `#0C243C` 约 70% → `#07182B` 约 55%，星白/月银细边 + 苍青柔光，字用星白。§6 当时选定只做 B 晨雪玻璃（浅色），本次属于按用户新要求重启的**深色方向探索**。
- **战斗内 UI 规范**（`doc/战斗内UI视觉规范_晨雪玻璃_横平竖直.md` v1.0 冻结）：现行为晨雪浅玻璃 + 深蓝墨字 `#102B45`；深红只作危险/高难度语义；微金面积 ≤5%。若本次深色方案通过，需要同步修订该规范的文字/图标 token 与视觉金标（不能只换底不换字）。

### 9.2 联网调研要点（深色 UI 如何减少「明度不和谐」）

- **Apple HIG · Dark Mode**：深色界面用「base（更暗、后退）」与「elevated（更亮、前进）」两级表面建立层次；明确提醒深色背景下深色文字会失去对比（开启 Increase Contrast / Reduce Transparency 时尤甚），必须保证两种外观下都清晰可读。参考：[Apple HIG Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)。
- **游戏 UI 配色综述**：强游戏调色板通常是「深色底（近黑海军蓝/炭灰/深紫，而非纯黑 `#000000`）+ 1–2 个亮点色 + 中性浅色文字 + 单一信号色」；建议 **60-30-10**（60% 深底 / 30% 辅助色 / 10% 亮点），全都在发光等于没有重点。参考：[Color Palette for Gaming](https://www.colorpalette.shop/blog/color-palette-for-gaming)。
- **深色系明度规律**：画布明度约 6–12%，表面比画布亮一档，正文 ≥90% 明度，强调色抬到 55–70% 明度；深色里要保留色相（午夜蓝/炭灰/李紫），否则会变成死灰。参考：[Nodlume · Dark color palettes](https://nodlume.dev/palettes/dark)、[Colorus · 暗焰鎏金（午夜蓝+鎏金+暗红示例）](https://colorus.space/theme/yanjin.html)。
- **为什么深色能减轻不和谐**：当前战斗地图偏暖棕（lum≈0.31–0.33、hue≈27°），晨雪白玻璃 lum≈0.9，明度差约 0.6 且冷暖相反，所以像“贴上去的狗皮膏药”。深色花边/深色玻璃把框架明度压到 ~0.05–0.12（**只比地图暗，不与地图争亮**），同时把亮度让给文字/图标/冰晶高光，视觉上更“沉”、更贴合冬夜/黄金城/军演基调。参考上一轮 `UI色块过渡与场景融合_行业调研与解决方案.md` 的实测明度数据。
- **结论**：深色方案避免纯黑；用近黑带色相的底 + 低饱和金属/月银花边 + 少量冰晶/点睛；**文字必须改浅色**（星白/暖白）并保留模糊+压暗，对比度目标正文 ≥ 4.5:1（下方候选均 ≥ 12:1）。

### 9.3 深色系候选（5 套；色板示意图本地留档 `_vendor/glass_evidence/dark_palette_options.png`）

| 代号 | 名称 / 主题 | 底渐变（上→下） | 花边主 / 暗线 / 高光 | 点睛 & 冰晶 | 正文 / 次文 | 正文对比（底上 / 底下） | 评价与风险 |
|---|---|---|---|---|---|---|---|
| **A** | **夜渊霜蓝 Moonlit Frost**（至冬雪夜 / 寂静的春天 / 苍星冰花） | `#12314D` → `#07182B` | `#B9D3E8` / `#43647F` / `#F4FBFF` | `#7FD4FF` / `#C8F2EF` | `#F4FBFF` / `#C7D8E8` | **12.8 / 17.1** | 最贴合既有设计规范 §4.3/§4.4 与至冬冷夜基调；冷银花边与暖棕地图形成清晰分离；**推荐** |
| **B** | **玄铁冷银 Gunmetal Silver**（第一次军事演习 / 妖精联军） | `#222B34` → `#12161B` | `#B8C7D4` / `#5B6B78` / `#F2F7FB` | `#8FB3CC` / `#C7D8E8` | `#F2F7FB` / `#B8C7D4` | **13.3 / 16.8** | 低饱和中性深灰，最百搭、最不容易与任何地图/语义色撞色；偏“军演铁血”；若想少一点蓝，首选它 |
| **C** | **玄夜鎏金 Obsidian Gold**（黄金城亥珀玻瑞亚 / 金血 / 冬宫王庭） | `#241E17` → `#14110E` | `#C9A45C` / `#6B5230` / `#F4E5B1` | `#E0B05A` / `#FFF3D8` | `#FFF3D8` / `#E5D2AE` | **15.0 / 17.1** | 暖黑+古铜金，呼应黄金城/金血/冬宫与深古铜金说话人；暖金需控制与金色数字/危险红语义的区分，建议金面积克制 |
| **D** | **暮紫星夜 Dusk Violet**（奥黛塔线 / 星轨） | `#251C3C` → `#14101F` | `#B8A8E0` / `#5E4E8A` / `#EFE9FF` | `#C78BFF` / `#BAC9FF` | `#F3EFFF` / `#D2C8F0` | **14.2 / 16.6** | 偏角色/路线主题；适合作为奥黛塔线专属变体，不建议做全局 HUD 主色 |
| **E** | **暗林苔绿 Deep Pine**（妖精村 / 薇斯纳线） | `#1B3026` → `#0E1B16` | `#A9C9B4` / `#4F6F5B` / `#E6F4EA` | `#6FE0B0` / `#C8F2EF` | `#EAF5EE` / `#BFD8C8` | **12.6 / 15.8** | 偏地点/路线主题；适合妖精村/薇斯纳线专属变体，不建议做全局 HUD 主色 |

> 渐变方向：所有候选均建议**左上/上方略亮、右下/下方更深**（延续现有光源方向），花边线条高光在左上、暗部在右下；冰晶用高光色 + 极少量点睛色，面积 ≤10%；微金仅保留在个别星芯（面积 ≤5%）。

### 9.4 建议与配套决策

- **首选 A 夜渊霜蓝**：与 `UI_Galgame风格基准与苍星冰花设计规范.md` §4.3 调色板、§4.4 月夜玻璃、至冬雪夜/苍星主题完全同源；**次选 B 玄铁冷银**（最中性百搭、军演感）；**C 玄夜鎏金**主题故事最浓（黄金城/金血/冬宫），但金色与现有金色数字/危险红需要额外控制；D/E 仅建议作为角色线/地点变体。
- **深色化的范围（需要用户一起选）**：
  - **方案 1（推荐）全面深色协调**：深色渐变花边 + 深色 tint 玻璃内部 + 正文/数字/图标改星白/月银（必要时加极淡深蓝描边/压暗）；同时修订战斗 UI 规范的文字 token 与视觉金标；深色与暖棕/冷色地图都不争亮，最接近“Apple 深色玻璃”观感。
  - **方案 2 只深花边、内部保持晨雪浅玻璃 + 深蓝墨字**：改动最小、文字对比沿用现状；但深花边 + 亮白内芯仍是明暗混搭，可能仍未解决您说的“明度不和谐”。
  - **方案 3 按章节/角色线换色**：vol1 暗林苔绿 / vol2 玄夜鎏金 / vol3 夜渊霜蓝（或按角色线蓝/绿/紫）；主题感最强，但需要按每章换素材与遮罩，工作量/维护成本最高。
- **同时将落实的上一轮布局修正**（与深色新素材一起做）：技能条改为固定宽度不拉伸（装下当前图标 + 约 5 个额外技能图标宽度，左右留白；高度加宽、图标上下留空）；悔棋按钮宽高与其它技能按钮一致（50×50）；「掩体边界」移到右下角独立放置；任务面板文字四周留安全区不压花边；导出素材一律四周透明留边 ≥8px（见 §8）。

### 9.5 参考链接（深色配色）

- [Apple HIG · Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- [Color Palette for Gaming: 6 Palettes for Websites, Streams, and Game UI](https://www.colorpalette.shop/blog/color-palette-for-gaming)
- [Nodlume · Dark color palettes](https://nodlume.dev/palettes/dark)
- [Colorus · 暗焰鎏金](https://colorus.space/theme/yanjin.html)
- [Material Design · Dark theme](https://m2.material.io/design/color/dark-theme.html)

### 9.6 用户选择（2026-12-27，`ask_user_question` 自定义答复）

- **按角色线换色，三套深色方案**：
  - **沃雅妮莎线 → A 夜渊霜蓝 Moonlit Frost**（`#12314D → #07182B`；花边 `#B9D3E8` / `#43647F` / 高光 `#F4FBFF`；点睛 `#7FD4FF`；冰晶 `#C8F2EF`）——当前已有关卡（妖精村、贝特佳勒湖、第一次军事演习）均属 `vodyanitsa` 线，因此它是现行实测主色。
  - **薇斯纳线 → E 暗林苔绿 Deep Pine**（`#1B3026 → #0E1B16`；花边 `#A9C9B4` / `#4F6F5B` / 高光 `#E6F4EA`；点睛 `#6FE0B0`；冰晶 `#C8F2EF`）。
  - **奥黛塔线 → D 暮紫星轨 Dusk Violet**（用户命名“暮紫星轨”；`#251C3C → #14101F`；花边 `#B8A8E0` / `#5E4E8A` / 高光 `#EFE9FF`；点睛 `#C78BFF`；冰晶 `#BAC9FF`）。
  - C 玄夜鎏金本次未选，保留为备用候选（金色与金色数字/危险红语义冲突风险，后续若要“黄金城/冬宫”专属变体可再启用）。
- **深色化范围 → 全面深色协调**：深色渐变花边 + 深色 tint 玻璃内部 + 正文/数字/图标改星白/月银（并加极淡深蓝描边/压暗保证可读）；后续接入时需同步修订 `战斗内UI视觉规范` 的文字/图标 token 与视觉金标。
- **按线切换方案（下一批实现）**：`BattleStyle` 增加 line → palette 表（`vodyanitsa` / `vesna` / `odette`，未知/测试场景回落 `vodyanitsa`）；战斗场景按当前关卡在 `campaign.json` 的节点 `line` 选择该线素材/遮罩组；台词/图鉴等局外页面暂不动（仍晨雪浅玻璃），只切局内玻璃件。现有三关都是 `vodyanitsa`，所以暗色上线后默认即夜渊霜蓝；薇斯纳/奥黛塔线在关卡数据出现后自动切到各自套图。
- **待落实的布局修正与目标尺寸（与深色素材一起做，见 §8）**：
  - 技能条：固定宽度**不拉伸**。当前技能栏 11 槽 + 悔棋（改 50×50 同规格）= 12 件 × 50 + 11×6 = **666px**；按“多容纳约 5 个其他技能图标宽度”预留 5×56=280px → 内容容量约 **946px**；取固定画布 **1024×120**（四周透明留边 8px，花边框 1008×104；内容区居中、左右约 39px 余量；高度 120 让 50px 图标上下各留 35px，不压花边）。
  - 任务面板：画布仍 **252×140**，四周透明留边 8px（花边框 236×124）；文字安全区内缩至花边内沿再 ≥10px（`OBJECTIVE_PAD_X` 等 token 待改），“完成”按钮不贴边。
  - 悔棋按钮：`BattleUndoButton.SIZE = 50`（与 SkillSlot 的 50×50 一致，不再 36×36）。
  - 掩体边界按钮：移出技能条，固定在屏幕**右下角**（独立锚点，不随技能条居中宽度变化）。
  - 所有新素材导出必须执行 §8：`ui_glass_export.py` 增加默认 `--padding 8`，把裁出的花边放进目标画布内缩位置；`test_battle_glass` 断言最外 1px alpha≈0。

### 9.7 深色候选生成与用户选择（2026-12-27，三条线各 2 候选）

- **生成**：`game_material`（`doubao-seedream-5-5-261028`、`watermark=false`、`keying.enabled=false`、每 job count=2、无 refs）：
  - 技能条候选：`2048×512`（4:1 大画布，细长条 + 上下透明留白；目标画布固定 1024×160、内缩 8px 后花边框 1008×144），job：沃雅妮莎 `imy4jekrac03458`、薇斯纳 `imy4jekrn820f6f`、奥黛塔 `imy4jekrv9df7fd`。
  - 任务面板候选：`1024×1024`（目标画布 252×140、内缩 8px 后花边框 236×124），job：沃雅妮莎 `imy4jekrh3a43a3`、薇斯纳 `imy4jekrr16df12`、奥黛塔 `imy4jekrz3df9c7`。
- **检查**：12 张候选内部中心 alpha=0、均不触画布边缘；`ui_glass_mask.py` 全部 `rounds=0 / repaired=0` 一次闭合；候选原图与对比 sheet 本地留档 `_vendor/glass_evidence/dark_candidates/` 与 `dark_candidates_{vodyanitsa,vesna,odette}.png`（未入库、未导出、未接入）。
- **用户选择（`ask_user_question`）**：
  - 沃雅妮莎线（夜渊霜蓝）：**技能条 A + 任务面板 A**；
  - 薇斯纳线（暗林苔绿）：**技能条 B + 任务面板 B**；
  - 奥黛塔线（暮紫星轨）：**技能条 A + 任务面板 B**。
- **尺寸修正说明**：原 §9.6 目标暂写 1024×120；实际候选裁边宽高比约 6.6–8.0:1，为遵守 §8「不拉伸异形件」并同时满足用户「高度加宽、图标上下留空」，固定技能条画布调整为 **1024×160**（8px 透明留边 → 花边框 1008×144；50px 图标行上下各留 55px）。已用提问工具向用户确认 1024×160（截至提交时 120s 超时未答，暂按推荐的 **1024×160** 执行；若用户要更矮/更宽会再调整）。
- **后续落实记录**：下列接入项已在 §10 完成（沃雅妮莎线已接入；另两线素材/映射已储备）；原始计划保留如下：`ui_glass_export.py` 增加 `--padding 8` 并导出 6 张深色素材（目标路径按角色线 key）；`ui_glass_mask.py` 加贴边告警；`BattleStyle` 增加 line→palette 表 + 深色文字/按钮/槽位 token + 按关卡的 `campaign.json` 节点 `line` 选图；技能条固定 1024×160 不拉伸（`battle.tscn` SkillBar 宿主高度 164/168）、`BattleUndoButton.SIZE=50`、掩体边界移右下角；任务面板 252×140 内缩 8px + 文字安全区；更新 catalog/金标/测试/实拍与全量门禁。

## 10. 深色玻璃接入记录（2026-12-27：沃雅妮莎线已接入；薇斯纳/奥黛塔线储备）

**范围**：用户指示先接入沃雅妮莎线（夜渊霜蓝）的深色技能条 + 任务面板；薇斯纳线（暗林苔绿）与奥黛塔线（暮紫星轨）素材**单独存储、文档登记、映射就绪**，以后做到对应线关卡时可直接接上。其他局内部件以后迁移时，也要同步做另两条线的素材。

### 10.1 素材导出与存放

| 角色线 | 组件 | 候选 | 最终素材（工程路径） | 画布 / 花边框 / 留边 | 遮罩 + meta | catalog key |
|---|---|---|---|---|---|---|
| 沃雅妮莎（现行） | 技能条 | job `imy4jekrac03458` #0（A） | `game/assets/ui/button/hud_skill_strip.png` | 1024×160 / 1008×144 / 8px | `data/ui/glass_masks/hud_skill_strip_glassmask.png` + `button.hud_skill_strip.json` | `button.hud_skill_strip` |
| 沃雅妮莎（现行） | 任务面板 | job `imy4jekrh3a43a3` #0（A） | `game/assets/ui/button/story_objective_panel.png` | 252×140 / 236×124 / 8px | `data/ui/glass_masks/story_objective_panel_glassmask.png` + `panel.story_objective.json` | `panel.story_objective` |
| 薇斯纳（储备） | 技能条 | job `imy4jekrn820f6f` #1（B） | `game/assets/ui/button/lines/vesna/hud_skill_strip.png` | 1024×160 / 1008×144 / 8px | `data/ui/glass_masks/lines/vesna/hud_skill_strip_glassmask.png` + `button.hud_skill_strip.vesna.json` | `button.hud_skill_strip.vesna` |
| 薇斯纳（储备） | 任务面板 | job `imy4jekrr16df12` #1（B） | `game/assets/ui/button/lines/vesna/story_objective_panel.png` | 252×140 / 236×124 / 8px | `data/ui/glass_masks/lines/vesna/story_objective_panel_glassmask.png` + `panel.story_objective.vesna.json` | `panel.story_objective.vesna` |
| 奥黛塔（储备） | 技能条 | job `imy4jekrv9df7fd` #0（A） | `game/assets/ui/button/lines/odette/hud_skill_strip.png` | 1024×160 / 1008×144 / 8px | `data/ui/glass_masks/lines/odette/hud_skill_strip_glassmask.png` + `button.hud_skill_strip.odette.json` | `button.hud_skill_strip.odette` |
| 奥黛塔（储备） | 任务面板 | job `imy4jekrz3df9c7` #1（B） | `game/assets/ui/button/lines/odette/story_objective_panel.png` | 252×140 / 236×124 / 8px | `data/ui/glass_masks/lines/odette/story_objective_panel_glassmask.png` + `panel.story_objective.odette.json` | `panel.story_objective.odette` |

- 导出工具：`ui_glass_export.py --padding 8`（默认 8，禁止 0；裁 alpha bbox 后预乘 Alpha Lanczos 缩放到内框并放进目标画布，自动断言最外 1px 四边全透明）；`ui_glass_mask.py` 新增 `touches_canvas_edge` 告警字段（违反 §8 时写入 meta/警告）。6 张素材全部 `rounds=0 / repaired=0 / touches_canvas_edge=false / warnings=[]`、中心 alpha=0。
- 旧浅色试点素材备份：`_rollback/battle_ui_before_dark_glass_2026-12-27/`（含旧 `hud_skill_strip.png` 1904×92、`story_objective_panel.png` 252×140、旧遮罩/meta 与 `backup.json`；更早晨雪白底在 `_rollback/battle_ui_before_liquid_glass_2026-12-27/`）。
- catalog：默认两 key 更新为沃雅妮莎深色 provenance（`previous_sha256` 指向浅色试点；job/候选/crop/padding/inner/final_size/source+final+mask sha/refs=[]/selection=user_final_acceptance）；新增 4 个储备线 key（`reserved_for_line=true`、line 字段）；清单 **134→138 key / 164→168 文件**。

### 10.2 代码改动（只表现层；逻辑层零改动）

- `battle_style.gd`：新增 `GLASS_LINE_ASSETS`（三线 key/遮罩/label）与 `GLASS_PALETTES`（三线深色 token：text/text_secondary/accent/tint/tint_strength/glass_floor/dimming/slot/btn 色）；`glass_line()/set_glass_line()`、`*_key_for_line() / *_mask_path()`、`glass_overrides(kind)`、`glass_text_color()`；`hud_skill_strip_style()` / `story_objective_panel_style()` / `glass_textures()` 按当前线取图（默认 `vodyanitsa`，未知/测试回落默认）；`hud_skill_strip_style` 边距改 0（固定整图）；`apply_story_objective_label/button`、`apply_hud_slot_button` 改用当前线深色 token；新增 `fit_story_objective_label()` 在固定 140 + 安全区内按可用高度自动收缩正文（18→11px，避免长文本压花边/按钮）。
- `battle_scene.gd`：`_ready` 顶部按 `campaign.json` 节点 `line` 调用 `BattleStyleClass.set_glass_line(_glass_line_for_level(level_id))`；当前三关均为 `vodyanitsa` → 夜渊霜蓝；以后加入 `vesna/odette` 节点自动切到储备素材。
- `battle_hud.gd`：技能条底板改为固定 **1024×160**（锚点 0.5/1.0，offset ±512 / -164..-4，不随分辨率拉伸）；玻璃层传 `glass_overrides("hud")`；技能图标行固定在安全区 **946×50**（offset ±473 / -109..-59，居中；当前 11 槽+悔棋 50×50=666px，预留约 5 个额外技能位）；掩体边界按钮移出技能条、锚定屏幕右下角（右/下边距 16px，156×36）；`battle.tscn` SkillBar 宿主高度 124→164。
- `story_view.gd`：任务面板保持 252×140 固定高度；文字/完成按钮内缩到花边内沿安全区（`OBJECTIVE_PAD_X=32`、`OBJECTIVE_PAD_TOP=28`、按钮 26 高 / 下边距 34 / 右边距 32、宽 68；无按钮时文字底边距 34；`fit_story_objective_label` 自动收缩）；玻璃层传 `glass_overrides("card")`；完成按钮/文字深色 token。
- `undo_button.gd`：`SIZE` 36→**50**（与 SkillSlot 50×50 一致）；样式继续走 `apply_hud_slot_button`（现为深色切角槽）。
- 其他未迁移件（生命/意志底板、波次条、回合横幅、角色技能面板、INFO 卡片、SKIP/INFO/技能/掩体/完成等按钮仍为旧浅色样式；掩体按钮已移右下角但样式未深色化）继续留待后续批次；后续每件迁移时同步准备三线素材（用户要求）。

### 10.3 守卫/实拍/门禁

- `test_battle_glass.gd` 12→**16 项**：三线整图/遮罩尺寸、最外 1px alpha=0、meta（rounds/repaired/touches/padding/SDF/interior）、按线 key 映射与配色表、深色材质参数、真实场景技能条固定 1024×160 + 图标行 946×50 + 玻璃层 + BackBufferCopy、悔棋 50×50 深色槽、掩体右下角且不与技能条相交、任务面板固定 140 + 星白文字安全区 + 深色完成按钮。
- `test_ui_asset_catalog` 38→**39 项**：清单 138 key/168 文件；默认两 key 深色 provenance + 8px 留边；4 个储备线 key 路径/尺寸/遮罩/留边/provenance/`reserved_for_line`。
- 同步更新：`battle_ui_skin_golden.json`（skill_strip 边距 0、objective 文字星白、objective_button 深色三态、chamfer.slot 深色三态）；`test_hud_layout`（技能条固定 1024×160 无九宫格边距）；`test_ui_battle_undo`（50×50）；`test_ui_asset_catalog` 计数。相关套件：`test_battle_glass` 16、`test_ui_asset_catalog` 39、`test_battle_ui_decoupling` 135、`test_story_view` 23、`test_objective_prompt` 11、`test_ui_hud_layout` 26、`test_hud_layout` 22、`test_ui_battle_undo` 35 全绿。
- 实拍（本地留档 `_vendor/glass_evidence/`，按“真机截图不入库”）：`实装_深色_特训_1920x1080.png`、`实装_深色_3v3_1920x1080.png`、`实装_深色_特训_超宽2560x1080.png`、`实装_深色_特训_4x3_1024x768.png`；另验证长文本+完成按钮（自动缩字号，文字不压花边/按钮）。
- 门禁：重签 `volume_fingerprints.json`；`check_volumes -Scope shared` PASS；全量 **251 套件 / 10,059 断言 / 0 失败 / WALL 55.9s**。
- 未验证/后续：GL 性能/GPU 未实测（每玻璃面板仍各一个全屏 BackBufferCopy + 13-tap）；仅技能条/任务面板接入深色，其余局内件仍浅色（后续逐批迁移并同步做三线素材）；薇斯纳/奥黛塔线尚未有关卡，映射/素材就绪但未在真实关卡实拍（当前三关全 vodyanitsa）；极长任务文本自动缩字号到 11px 的可读性未由用户验收；4 档宽高比已实拍 1920×1080 / 2560×1080 / 1024×768，1280×1024(5:4) 未单独截图（自动化套件通过）。

## 11. 第二轮：边缘漏填补洞算法 + 浅烟玻璃（用户反馈 2026-12-27）

用户反馈：① 内部填充色太深，要显著更轻、更浅；② 填充方案在边缘有明显未填充部位，在深色不透明填充下很明显；要求改进填充算法（可联网搜索并固化文档），并用更轻/更浅/更透明的填充提高容错。§10 的深色 token 与 mask 结果以本节为准。

### 11.1 边缘漏填的根因

- 旧算法（§8/§10）：反向泛洪从画布四边找外部；`interior` 只保留**与中心连通**的透明区；`silhouette = barrier_d ∪ main_interior`；SDF 只由这个轮廓计算。
- 花边是镂空 openwork：缠绕藤蔓/冰晶与框架之间围出大量**封闭透明小孔**（既不通中心也不通外面）。它们既不在 `main_interior` 也不在 `barrier_d`，于是被当成外部（R=0 / SDF<0）→ 玻璃填充在靠近花边的边缘留下明显空洞；填充越深越不透明，空洞越显眼。
- 第二轮统计：6 张最终素材中，被漏掉的封闭小孔 59–99 处/张，面积 395–4349 px（如水系技能条 59 处 / 2160 px，水系任务面板 93 处 / 810 px，奥黛塔技能条 82 处 / 4349 px）。

### 11.2 联网调研与算法选择（已固化）

- **SciPy `ndimage.binary_fill_holes`**（https://docs.scipy.org/doc/scipy-1.11.2/reference/generated/scipy.ndimage.binary_fill_holes.html）：对二值对象从边界泛洪，所有“到不了边界”的孔洞都补入对象——正好对应“封闭镂空小孔”。同参考中的 `binary_fill_holes(input, structure)` 与 `binary_closing` 组合是标准形态学补洞做法。
- **OpenCV 轮廓/泛洪补洞**（`floodFill`/`findContours`+`drawContours`）：工业上同样用“外部泛洪 + 不可达为孔 / 外轮廓填充”来填内部孔洞，和 §8 反向泛洪是同一原理，只是旧实现只取了「中心连通内部」而漏掉四周封闭孔。
- **火山引擎《如何用Python检测带缺口的图像轮廓并填补缺口？》**（https://www.volcengine.com/article/1654470）：强调先把轮廓缺口闭合（形态学膨胀/闭运算）再做内外点判定；对应本项目保留的 `close_max` 3×3 膨胀补断点（1–2px 生成缺口）。
- **Apple Liquid Glass（WWDC25 session 219）/ Materials 思路**：材料层应是“透光 + 取背景色 + 轻量调色”，深色模式也不是用重色涂满；越浅/越透明的填充对边缘误差越宽容（少量漏填不会形成明显黑边/黑块），与用户判断一致。
- 结论：**轮廓先闭合断点 → 反向泛洪得到主内部 → 以「主内部 ∪ 闭合包线」为初版轮廓 → `binary_fill_holes` 把全部封闭镂空小孔并入 → 在新轮廓上重算 SDF/R**。不引入手绘轮廓/手工拼装（仍只处理管线生成的整图）。

### 11.3 实现与结果

- `game/tools/ui_glass_mask.py`：新增 `filled_silhouette = ndimage.binary_fill_holes(silhouette0)`、`filled_holes = filled_silhouette & ~silhouette0`、8 连通孔洞计数；R=补洞后轮廓覆盖率，G=补洞后轮廓的 SDF；B=`repaired ∪ filled_holes`（审计带）；预览图用黄色高亮补洞。
- meta 新字段：`main_interior_px`（=旧 `interior_px`，中心连通透明区）、`filled_holes_px`、`filled_holes_count`、`fill_region_px`（= `silhouette_px`）；`channels.B = repaired_gap_and_filled_hole_px`；`interior_px` 保留旧语义（用于内部透明占比与最小面积校验）。
- `ui_glass_mask_selftest.py`：8→**10 项**（新增合成“包线带内封闭镂空孔”自测：不计入 center interior、但补洞后进入 R/SDF 且 `filled_holes_px ≥ 48`、`filled_holes_count ≥ 1`）；10/10 通过。
- 6 张最终素材重新导出（素材 PNG 字节不变；遮罩/meta 更新）：全部 `rounds=0 / repaired=0 / warnings=[] / touches_canvas_edge=false`；补洞统计：

| 素材 | 补洞处数 | 补洞面积 px | 新轮廓 `silhouette_px` | 中心内部 `interior_px` |
|---|---|---|---|---|
| 沃雅妮莎技能条 `hud_skill_strip.png` | 59 | 2160 | 116746 | 94846 |
| 沃雅妮莎任务面板 `story_objective_panel.png` | 93 | 810 | 25910 | 18321 |
| 薇斯纳技能条 `lines/vesna/hud_skill_strip.png` | 99 | 3571 | 114464 | 90708 |
| 薇斯纳任务面板 `lines/vesna/story_objective_panel.png` | 75 | 395 | 25972 | 18867 |
| 奥黛塔技能条 `lines/odette/hud_skill_strip.png` | 82 | 4349 | 135073 | 113581 |
| 奥黛塔任务面板 `lines/odette/story_objective_panel.png` | 60 | 735 | 25234 | 18352 |

  *注：新轮廓 = 主内部 ∪ 闭合包线 ∪ 封闭镂空孔；`interior_px` 仍只统计中心连通透明区（旧语义），`silhouette_px` = `interior_px` + 包线/补断点 + `filled_holes_px`。补洞只增加填充覆盖，不改变素材 PNG 与透明内部。

### 11.4 浅烟玻璃（更轻、更浅、更透明）

- `BattleStyle.GLASS_PALETTES` 三线同步调整（降低着色占比 + 提高 tint 明度）：

| token | 旧（§10） | 新（§11） |
|---|---|---|
| tint（沃雅妮莎） | `#0B1C2E` (0.043,0.11,0.18) | `#406B8F` (0.25,0.42,0.56) |
| tint（薇斯纳） | `#0E1D17` (0.055,0.114,0.09) | `#3D6B57` (0.24,0.42,0.34) |
| tint（奥黛塔） | `#1A132B` (0.102,0.075,0.17) | `#5C4A80` (0.36,0.29,0.50) |
| tint_strength / glass_floor / dimming | 0.60–0.62 / 0.44–0.46 (+卡面 0.04) / 0.14 | **0.32 / 0.18 (+卡面 0.03) / 0.02** |
| spec_strength / inner_glow / blur_px | 0.55 / 0.045 / 10 | 0.50 / 0.025 / 11 |
| 有效 tint 覆盖（hud） | ≈ 1-(1-0.60)(1-0.44) = 77.6% | **≈ 1-(1-0.32)(1-0.18) = 44.2%**（卡面 46.3%） |

- 即约 **64% 的模糊地图背景可见**（旧约 22%），颜色显著偏浅偏灰蓝；同时把技能槽/完成按钮三态底色与边框一并提亮、降 alpha（`chamfer.slot` / `story_view.objective_button` 金标同步）。
- 星白文字增加深墨描影（`GLASS_TEXT_SHADOW_COLOR = #04090F, α0.80`，任务正文 1px 偏移 / outline 3；完成按钮 outline 2），保证浅色/半透明玻璃与地形亮部上的可读性。
- 新增守卫：`test_battle_glass` 16 项保持全绿，断言三线 tint 明度 0.2–0.55、`tint_strength` 0.2–0.4、`glass_floor` 0.08–0.24、`tint_strength+glass_floor ≤0.6`、`dimming ≤0.05`、`filled_holes_px>0`、`filled_holes_count>0`、`silhouette_px>interior_px`、`channels.B` 契约、文字描影 α≥0.5。相关 8 套件（glass 16 / catalog 39 / decoupling 135 / story_view 23 / objective_prompt 11 / ui_hud_layout 26 / hud_layout 22 / ui_battle_undo 35）**258 项 0 失败**。
- 实拍（本地留档 `_vendor/glass_evidence/`）：`实装_浅烟玻璃_特训_1920x1080.png`、`实装_浅烟玻璃_3v3_1920x1080.png`、`实装_浅烟玻璃_任务面板_完成按钮.png`；放大检查技能条左端/任务面板：填充已到达花边镂空带内沿，无空洞；任务长文本+完成按钮不重叠、不压花边。
- **未做/待办**：按用户“先不用忙着跑全量测试”，本轮只跑了相关 8 套件 258 项；**全量门禁未重跑**（上轮全量 251 套件 / 10,059 断言 / 0 失败 / WALL 55.9s 为深色接入批次的基线），`volume_fingerprints.json` 已按本轮文件重签；GL 性能/GPU 未实测；其他浅色组件仍待迁移；薇斯纳/奥黛塔线仍为储备（未实拍）。
