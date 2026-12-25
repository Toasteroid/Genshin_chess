# 图鉴 UI 改造：动态档案与正面矩形结构（已实装）

> 日期：2026-12-26
> 状态：**已实装并接入生产场景**。`scenes/ui/codex.tscn` / `scripts/ui/codex_page.gd` 与配套组件、单位/技能 JSON、正式素材库、U 编号入库均已完成；全量套件与真实点击测试通过（见 §七）。
> 美术：U03/U61b/U62/U63/U56–U58 均由 `game_material` image 管线整图生成并审核入库，不使用旧素材拼贴成新框。
> 硬规则：见 [AGENTS.md](../AGENTS.md) §0.3 规则 **2.1「禁止用现有资源生成新资源」**。

## 预览

主预览（角色页，默认收拢；左书脊位置与第一轮一致；展开箭头已移到技能条垂直中心）：

![图鉴方案预览](图鉴UI改造_方案预览.png)

补充状态：

![敌人页与血霜效果](图鉴UI改造_方案预览_敌人血霜.png)

![技能展开状态](图鉴UI改造_方案预览_技能展开.png)

生产页实装截图（`codex.tscn`，1920×1080）：

![图鉴页实装截图](图鉴UI改造_实装预览.png)

本轮使用的新美术为 U03 背景、U61b 大舞台框、U62 右侧卷宗框、U63 技能条框、U56–U58 头像索引三态；均为 `game_material` 新图。U55 原舞台框因边框过厚停用、U60 斜卷宗框停用、U59 自生成技能条停用、`geo.route_button` 斜技能条停用；旧 UI 的 `select_pawns_frame` 等一律不用。候选与旧 job 保留在任务目录，不删除。其余使用共享页面组件（`geo.sheet`、`ScreenFrostFrame`、返回按钮、属性/元素图标、`kit.pill`、`kit.divider`、`kit.skill_icon_frame`、字体）和内容图（立绘、头像、技能图标），没有把旧素材拆件拼成新素材。

---

## 一、最终版式修正

1. **舞台框显示尺寸放大**：U61b 750×750；右侧卷宗使用 U62 正面竖长方形框 685.71×750。标题下细线从 270 收短到 190；内容区左移到 x=250、右缘到 x=1698。底部头像环从 88 缩到 72，为展示框让出高度。
2. **右侧全部是正面矩形**：卷宗 U62、技能条 U63 上下边水平、左右边垂直；不使用 U60 斜框、`geo.route_button` 斜条、`select_pawns_frame` 等旧 UI。三条技能条使用同一张 U63（560×140）、同一左右边界、内边距、图标位与箭头位置。
3. **名字/图标/展开区全部在各自框内**：名字/数值/分隔线在卷宗内容 560 宽基础上再左缩进 48px；技能条内为图标、名称、CD/AP 标签、描述与箭头；展开后的完整描述、长简介与台词出现在该条正下方的同宽正面矩形详情抽屉（560 宽，半透明浅玻璃底 + 细直边）。
4. **立绘固定区 + 细边大内窗**：立绘先裁掉四周透明留白（只去透明边，不改画面），再以 `KEEP_ASPECT_CENTERED` 严格缩放进固定矩形 **560×480**（书页坐标 345,213），任何立绘不得越出。舞台框 U61b 内窗包住该固定区。
5. **卷宗滚动条**：框内竖向滚动条；槽位书页坐标 x=1630..1654（线条中心 1642）、y=184..746，与右框边平行且全程在框内；复用现有 `kit.scroll_track` / `kit.scroll_grabber` 三态样式。
6. **每个技能各自展开**：`long_description` / `lines` 落在技能 JSON；默认收拢，展开后显示该技能自己的「长简介」与「台词」。同时抽屉展示完整 `description`；条目框内只显示最多 3 行短描述，超出用省略号截断，解决极长描述溢出问题。
7. **展开箭头位置**：每个技能条右侧 26×26 圆形箭头，圆心位于条框垂直中心（本地 `(490,57)`，条框高 140）。
8. **头像索引在内容区底部**：单行 72px 圆形头像、横向可滚动；条目未溢出时把手占满轨道，溢出时按比例缩短。
9. **敌人页四边结霜改血霜**：只在“敌人”页签激活的结霜层上叠加血红色渐变；书页、立绘框、卷宗、文字不受影响。基础层与血霜层都是共享 `ScreenFrostFrame`，血霜层 `draw_trim=false`，只绘制结霜。
10. **无技能单位显示 NO SKILL**：单位没有任何技能时，卷宗技能区显示 `NO SKILL`，不伪造空白技能框。
11. **立绘/模型切换动效**：0.28s 霜融交叉淡化（旧层/新层双像交叉 + 局部霜纹 shader），限制在 560×480 舞台内；模型层支持旋转。当前项目没有全局“减少动态效果”开关，未接入降级分支。
12. **中文名与正式 NPC 迁移**：`vodyanitsa` / `vesna` 用 `codex.display_name` 显示「沃雅妮莎」「薇斯纳」；`yevgeniya`、`jeremia`、`semion` 已迁移为正式单位与 9 个技能 JSON，不挂关卡、不进战斗/选人。

---

## 二、版式与功能清单

### 2.1 版式尺寸（1920×1080 基准，书页 1728×920）

| 区块 | 位置/尺寸（书页坐标） | 说明 |
|---|---|---|
| 左书脊 | 标题、副题、角色/NPC/敌人、返回主页 | 不放人数统计 |
| 舞台框 | 750×750，x=250, y=78 | U61b 正面细边大内窗 |
| 立绘固定区 | 560×480，位置 (345, 213) | 透明边裁切 + contain |
| 卷宗框 | 685.71×750，x=1012, y=78 | U62 正面竖向矩形 |
| 卷宗内容 | 560×620，页面坐标 (1074.857, 146) | `DossierScroll`；名字区再左右缩进 48px |
| 卷宗滚动条 | 槽位 x=1630..1654（线在1642），y=184..746 | 与右框边平行，在框内 |
| 技能条 | 560×140 | U63 正面矩形；图标在左、文字在中、箭头在右 |
| 技能详情抽屉 | 每行正下方同宽 560 | `SkillDetailDrawer`；完整描述 + 长简介 + 台词 |
| 头像索引 | 底部，72px 头像 | `kit.codex_token` 三态；横向滚动 |
| 背景 | U03 | 雪窗档案室；共享 `geo.sheet` 半透明书页 |

### 2.2 功能保留/变更

| 功能 | 取舍 | 实现 |
|---|---|---|
| 三个页签 | 保留 | 左书脊真实 Button；敌人页签触发血霜 |
| 条目浏览 | 变更 | 底部可滚动 72px 圆形头像索引，替代旧四列卡片与空槽 |
| 立绘/模型 | 保留并强化 | 默认大立绘；真实点击「立绘/模型」切换；模型可旋转 |
| 技能 | 保留并重排 | U63 条框 + 图标框 + 名称/标签/描述（最多 3 行）+ 展开箭头；展开详情在正下方 |
| 长简介与台词 | 新增 | 技能 JSON 可选 `long_description` / `lines`；当前只有 Vodyanitsa 3 个技能有正文 |
| 无技能单位 | 新增 NO SKILL | `fatui_line_infantry` 等无技能条目 |
| 数值 | 保留 | 7 项数值与现有图标 |
| 页签/索引人数统计 | 移除 | 无「共 N 条」等画面可推导信息 |
| 搜索、排序、收藏、解锁、配装 | 不做 | 图鉴仍是只读展示页 |

当前图鉴条目：角色 2、NPC 8、敌人 8（含第三卷第 5–8 号敌人）；3 位文档 NPC 已迁移。

---

## 三、动态数据方案（已实装）

### 3.1 单位与页签

- 单位 JSON 增加只读 `codex` 块：`tab`（characters/npcs/enemies）、`order`、可选 `display_name`；本轮 18 个条目带 `codex`，6 个占位/技术单位（`fae_survivor`、`training_dummy`、`layla`、`linnea`、`nicole`、`sandrone`）不带。
- `CodexCatalog` 扫描 `data/units`，只取有 `codex` 块的单位，按 `order` 排序；技能通过 `ContentRegistry.expand_skills()` 读取并展开为字典。
- `vodyanitsa` / `vesna` 的中文 `display_name`；其他单位用已有中文 `name`。
- `yevgeniya`、`jeremia`、`semion` 已转为正式单位 JSON（含 `volume: shared`、属性、武器、`pawn` 预设层、`pressure`、`ai_profile: default`、`codex`），并新增 9 个技能 JSON；不挂任何关卡、不进战斗/选人。
- 旧 `data/codex/codex.json` / `data/codex/npc_docs.json` 已删除，`ContentFamilies` 移除 `codex` 全局数据族，`data/codex/` 目录删除；`test_architecture.mjs` 的禁令表新增「图鉴不得回退旧静态清单」守卫。

### 3.2 技能长简介与台词

字段（技能 JSON 顶层，可选）：

```json
"long_description": "技能长简介文案……",
"lines": ["台词一……", "台词二……"]
```

- 现有 `description` 继续作为技能机制短描述；`quote` 保留。
- 图鉴详情抽屉**始终**包含该技能的完整 `description`；`long_description` / `lines` 非空时才追加对应区块。
- 当前已写入：`vodyanitsa_charm`、`vodyanitsa_coronation`、`vodyanitsa_sea_foe` 三个技能；其余 40 个技能暂无长简介/台词，点击箭头仍能看到完整机制描述，不显示伪造占位。后续文案可直接补到对应技能 JSON，无需改 UI。
- 这些字段不参与战斗公式、AI 或技能触发；但会进入内容指纹（`VolumeFingerprint._normalize` 只忽略 `_` 开头键）。

### 3.3 其他动态结论

- 43 个技能都有非空 `description`；图鉴不依赖旧静态清单。
- 完整立绘按内容约定解析：角色 `full_pic_in_scenerio/<avatar>.png`，NPC `full_pic_in_scenerio/npc/npc_<name_en 空格换下划线>.png`，敌人 `full_pic_in_scenerio/enemy/<avatar>.png`；缺失时记录错误并退回头像。
- 单位/技能 JSON 的额外展示块不影响战斗读取，但改变内容指纹；四卷指纹已重签。
- UI 依赖方向：`codex_page` / 组件 → `CodexCatalog` → 单位/技能 JSON；`CodexCatalog` 不引用任何 UI，无反向依赖、无环。`CodexPage` 持有当前页签、选中单位与下一次选择的视图偏好；实际视图模式由 `CodexStage` 持有，成功切换后页面读取它；技能抽屉展开状态由 `CodexDossier` 在当前单位生命周期内持有。

---

## 四、表现层特效

### 4.1 敌人页：只在结霜层生效的血霜

- 基础 `ScreenFrostFrame` 负责共享四边结霜与细切角线；
- 额外一层 `ScreenFrostFrame`（`draw_trim=false`、`draw_frost=true`）挂专用 shader：用屏幕 UV 到四边距离 + 低频噪声 + 阈值，只在结霜纹样上把颜色混向血红（`blood_color` / `blood_glow`）；
- 敌人页签激活时 shader `strength` 在 0.32s 内升到 0.98，切回角色/NPC 淡出到 0；书页、书脊、舞台、卷宗、文字不受影响；
- 测试断言：overlay 在敌人页强度到位、封面/切页后回落、`draw_trim=false` / `draw_frost=true`、shader 参数存在、overlay 为页面最上层。

### 4.2 立绘/模型切换：霜融交叉淡化

- 舞台内保留独立的立绘画布层与模型层；切换时旧层 alpha 1→0、新层 0→1，同时舞台局部叠加带噪声的霜纹遮罩（shader `progress` 0→1）；总时长 0.28s；连续切换时先杀掉旧 tween 再以最新一次为准；
- 模型层用真实 `PawnPreview`，按内容占比框缩放并定位在固定 560×480 区内；旋转按钮真实点击后重新适配；`south → east → north → west` 循环；
- 测试断言：真实点击模型后模型层可见、旋转按钮可见、真实点击旋转改变朝向、切回立绘后层次正确。

---

## 五、素材与审核记录（已入库）

以下 7 张都在 2026-12-25 由 `game_material` image 管线以无参考图整图 prompt 生成；审核模式 auto，每张 2 候选；采用候选已审核通过；源文件完整复制进 `game/assets/ui/kit/`，未改色/裁切/拼装。

| 编号 | key / 状态 | Job | 采用候选 | 源尺寸 | 备注 |
|---|---|---|---|---:|---|
| U03 | `kit.background.codex` | `imy38s8n6c33754` | #0 | 2560×1440 | #1 保留 |
| U61b | `kit.codex_stage` | `imy39sufoa47171` | #1 | 2048×2048 | 旧 U55 `imy38s8l11a5a17` / 初版 U61 `imy39ruzh8df60d` 保留不用 |
| U56 | `kit.codex_token` / `normal` | `imy38s8nwa8830a` | #1 | 1024×1024 | #0 保留 |
| U57 | `kit.codex_token` / `hover` | `imy38s8ol39cc42` | #1 | 1024×1024 | #0 保留 |
| U58 | `kit.codex_token` / `selected` | `imy38s8pb8bd7b9` | #0 | 1024×1024 | #1 保留 |
| U62 | `kit.codex_dossier` | `imy3a3mkk3eb676` | #0 | 2048×2240 | 旧 U60 `imy38wscm04f439` 停用 |
| U63 | `kit.codex_skill_row` | `imy3a3ml9f4728c` | #1 | 2048×512 | 旧 U59 自生成技能条停用 |

- **5 个 key / 7 张文件**：`kit.background.codex`、`kit.codex_stage`、`kit.codex_dossier`、`kit.codex_skill_row`、`kit.codex_token`（normal/hover/selected 三态）。
- 入库文件名：`ui_bg_codex.png`、`ui_codex_stage.png`、`ui_codex_dossier.png`、`ui_codex_skill_row.png`、`ui_codex_token_normal.png`、`ui_codex_token_hover.png`、`ui_codex_token_selected.png`。
- 源文件 sha256 与 provenance 已写入 `data/ui/ui_asset_catalog.json`，`test_ui_asset_catalog` 校验 job / 候选 / approved / 路径 / sha256 / 尺寸。清单由 103 key / 131 文件 → **108 key / 138 文件**；该测试 24 → **26 项**。
- 右侧技能条与卷宗框不再复用 `route_button` 或旧 UI 素材：两者都是新生成的正面长方形。
- 技能图标框复用 `kit.skill_icon_frame`；头像索引滚动条为 8px 细轨（`StyleBoxFlat`），卷宗滚动条复用现有 `kit.scroll_track` / `kit.scroll_grabber` 组件。

---

## 六、仍待补的内容

1. **敌人技能单张图标缺口**：幽灵等多数敌人的技能 `icon` 为空或指向特效序列目录；当前技能条显示空白图标框（`kit.skill_icon_frame` 仍在），不伪造“未知技能”占位图，也没有把立绘/特效序列裁成图标。需要补各敌人技能图标或另行生成统一占位图时，仍走 `game_material` 并登记。
2. **长简介/台词覆盖**：目前只有 Vodyanitsa 3 个技能有 `long_description` / `lines`；其余技能详情抽屉只有完整 `description`。后续补文案可直接写 JSON，不需要改代码。
3. **减少动态效果降级**：项目当前没有全局开关；若后续加入，可在 `CodexStage` / `CodexPage` 读取后把 0.28s 切换和 0.32s 血霜改为即时或 0.08s。
4. 选人页仍为旧 UI，不在本次图鉴范围内。

---

## 七、实施与验证记录

### 7.1 代码与数据

- 重写：[`codex_catalog.gd`](../game/scripts/systems/campaign/codex_catalog.gd)；重写 [`codex_page.gd`](../game/scripts/ui/codex_page.gd)；新增 [`codex_stage.gd`](../game/scripts/ui/codex_stage.gd)、[`codex_dossier.gd`](../game/scripts/ui/codex_dossier.gd)、[`codex_skill_row.gd`](../game/scripts/ui/codex_skill_row.gd)、[`codex_roster.gd`](../game/scripts/ui/codex_roster.gd)。
- 数据：18 个单位加 `codex` 块；新增 3 个单位/9 个技能；Vodyanitsa 3 技能加长字段；删除 `data/codex/`；`ContentFamilies` 移除 `codex`。
- 素材：7 张新 PNG 入库 `game/assets/ui/kit/` 并导入；catalog + provenance；`test_ui_asset_catalog` 断言。
- 守卫：`test_architecture.mjs` 禁令表防旧 `data/codex/*.json` 回退；`test_codex_page` 用真实视口点击（`root.push_input`，事件坐标）覆盖页签、头像索引、展开箭头、模型切换、旋转、返回主页；`test_ui_aspect` 把 `codex.tscn` 加入四档分辨率覆盖。

### 7.2 本批实测

- `test_codex_page.gd`：**46 项 / 0 失败**。
- `test_ui_asset_catalog.gd`：**26 项 / 0 失败**。
- `test_ui_aspect.gd`：**70 项 / 0 失败**（含 codex 在 1920×1080 / 1920×1440 / 1920×1536 / 2560×1080 下按钮均在视口内）。
- `test_architecture.mjs`：**10 项 / 0 失败**（含新增禁令）。
- `test_content_pipeline.gd`：**19 项 / 0 失败**；`test_volume_audit.gd`：**25 项 / 0 失败**；`test_volume_fingerprints.gd`：**23 项 / 0 失败**。
- `volume_digest.gd -- compare`：**42/42 一致**（展示字段与实际战斗引用未改变内容 digest）。
- 全量并行（最终门禁内）：**244 套件 / 9,756 断言 / 0 失败 / WALL 111.2s（ARCH_GUARD=PASS，COMMIT_GUARD=PASS，SMOKE_EXIT=0）**。
- `check_volumes.ps1 -Scope shared`：**PASS（254s）**；指纹 4/4、digest 42/42、flow 71/71、存档对拍 20/20、大地图 parity 11/11。
- 四卷指纹已在删除旧 `codex` 数据族、加入 `codex` 字段/新单位技能/新素材 catalog 后重新签发；基线文件 `game/tests/fixtures/volume_fingerprints.json` 已更新。

### 7.3 人工验收路径

1. 进游戏 → 主页 → 图鉴。
2. 在左书脊点「角色 / NPC / 敌人」，确认页签色与标题同步；敌人页四边结霜变为血霜，角色/NPC 页恢复。
3. 点底部圆形头像，确认右侧姓氏中文名、数值、技能条与立绘替换；在最底部无技能敌人「愚人众线列军」看到 `NO SKILL`。
4. 点任意技能条右侧箭头（位于条框中点），确认正下方出现同宽详情抽屉（完整描述 + 长简介 + 台词），再点收起；展开另一条只保留该条。
5. 角色页点「模型」，确认 0.28s 霜融切换后出现小人；点右上角「↻」旋转；再点「立绘」返回。
6. 点「返回主页」应回到主页场景。
