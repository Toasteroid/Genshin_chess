# 地图战术 UI 定制化 · 设计规范与解耦交接

> 日期：2026-12-27（第 11 阶段；用户二次授权：离开数小时，自主完成战术地图 UI 定制化，回来后统一验收）
> 用户原话摘要：「可以对地图的战术部分（也就是角色移动的蓝黄线、标识的绿线和红线、探身射击线、瞄准线等这些 UI）进行定制化改造。规则和之前一样：尽量多用全新定制的图片和素材，自主决策。遇到拿不准的问题先看文档，文档里面没有的就新建一个文档然后自己决策，写进新文档里面。整体风格应该和其他 UI 保持一致，也就是克制、精美、唯美，符合 Galgame 设计规范文档要求的素材。保持整体设计的高度一致性。一个红线：替换任何 UI 层的东西都不应该影响战斗的逻辑……因此，这些部分可能会需要进一步的解耦合。」

## 0. 一句话结论

把棋盘战术高亮层从「硬编码颜色 + 纯 draw_line」升级为 **「苍星霜轨」皮肤**：所有颜色 / 线宽 / 虚线节奏 / 装饰素材 / 回退策略收进唯一皮肤入口 `TacticalOverlayStyle`，所有绘制收进纯表现 `TacticalOverlayPainter`；**几何与语义完全不变**（RangeOutline 的边界/内缩/圆角，AimLine.blocked_ranges 的「红段 ⇔ LoS 不通」），**素材缺失/替换/删除只会退化为矢量线，战斗逻辑不受影响**。新美术全部走 `game_material` 图片管线整图生成（自主选优、`selection: auto_under_user_free_hand`，用户回来统一验收）。

## 1. 授权与红线（2026-12-27）

| 项 | 口径 |
|---|---|
| 范围 | 棋盘战术 UI：移动可达范围（蓝=1AP / 黄=全AP 描边）、绿色射程/技能候选/落点虚线、红色目标/撤退区/阻挡段、探身箭头、瞄准虚线、悬停/目标/选中标记、命中率标签、掩体边界（半橙虚线 / 全橙实线 + 阴影斜线） |
| 素材 | 尽量使用**全新定制素材**（`game_material` 图片模块，每件单独生成 2 候选，自主择优并登记 job/候选/sha256/refs） |
| 决策 | 拿不准先查文档；文档没有的写入本文件并自行决策 |
| 风格 | 与既有 UI 一致：克制、精美、唯美、Galgame 设计规范（晨雪玻璃 / 苍星冰花母题、纤细线饰、不压主体） |
| **红线** | **替换任何 UI 层素材/渲染不得影响战斗逻辑，替换瞄准线素材不得让战斗崩盘** → 先解耦、缺图安全回退、加守卫测试 |
| 既有不变量 | 红段 ⇔ LoS 不通（R-48）；探身箭头/瞄准线起点用判定格（R-46/47）；蓝/黄/绿/红/青的战术色相语义保留；BoardView 仍是「不读逻辑状态的纯画布」 |

## 2. 现状调查（2026-12-27）

### 2.1 绘制脚本与职责

| 脚本 | 职责 | 现状 |
|---|---|---|
| `battle_board_presenter.gd` | 表现层：把选择/范围/瞄准线/探身箭头算好推给 BoardView（用 `CombatLineOfSight` / `MoveRange` / `AttackPreview` 等逻辑只读入口） | 逻辑→表现的薄适配；本次**不改逻辑** |
| `board_view.gd` (421 行) | 棋盘高亮纯画布：可达格两档描边 / 撤退区 / 射程绿虚线 / 技能方向 / 候选格 / 目的地 / 瞄准虚线 / 悬停框 / 目标框 / 探身箭头 / 命中率 Label | 所有颜色/线宽/尺寸硬编码在文件顶部，`_draw` 直接调 RangeOutline/AimLine |
| `range_outline.gd` (351 行) | 连通区域边界 → 内缩 → 圆角闭环几何（纯几何）+ draw_region/draw_dashed_region 三遍辉光 | 颜色由调用方传入；几何有单元测试（test_ui_battle_geometry） |
| `aim_line.gd` (135 行) | blocked_ranges（与 LoS 等价的红段区间，纯几何）+ draw 虚线 | draw 用 `draw_line` 逐段画；红/蓝颜色由 BoardView 传入 |
| `cover_overlay.gd` (124 行) | 掩体边界独立静态层：半掩体橙虚线、全掩体橙实线、内部斜线（3 次 draw_multiline） | 颜色/线宽/虚线硬编码在文件内 |
| `selection_marker.gd` (41 行) | 选中单位四角发光（挂 BoardView 之下，只表现） | 颜色/线宽/arm 硬编码；三遍 draw_line |
| `retreat_marker.gd` (26 行) | 撤退留痕 `>>`（只表现） | 颜色/字号硬编码 |
| `move_range.gd` | 可达格分档数据（逻辑侧提供） | 不在皮肤范围 |
| `water_overlay.gd` | 水面视觉层（地图美术） | 非战术高亮，本次不动 |

### 2.2 现状硬编码样式

- 移动范围：`ONE_AP_LINE #52B8FF`（蓝）/ `ALL_AP_LINE #FFC73F`（黄）；描边内缩 3px、凸角圆角 8px、主宽 2.5px，三遍辉光（α 0.10 ×4.5 宽、0.22 ×2.4 宽、主体）。
- 武器射程：绿 `#4DFF6B` 虚线（dash 8）；技能候选格：更亮绿 `#5CFF94`（dash 6）；技能方向格：`Color(0.35,0.92,1.0)`。
- 撤退区：红 `#FF4740` 宽 4.0；目的地：同红 2.5；选中单位四角：红 `#FF1F1A`。
- 瞄准线：正常蓝 `#73CCFF`、阻挡段红 `#FF4D47`，dash 7 / gap 5 / 宽 2.0；探身箭头：青 `#73F2FF`，线 3px，实心三角头 7px。
- 悬停框：白 0.55 / 2px；目标框：红 `#F2594D` / 2px。
- 掩体：橙 `#FF942E`，半掩体 dash 7/gap 5、宽 2.2；斜线 α 0.28。
- 命中率标签：绿色 18px 字 + 深绿描边 4px（无底板）。
- 选中标记：红 `#FF1F1A` 四角三遍发光线（arm 30% 边长）。
- 撤退标记：`>>` 青绿 `#73F2BF` 16px。

## 3. 设计：苍星霜轨（Star-Frost Tactical Overlay）

### 3.1 视觉母题（对齐晨雪玻璃 / 苍星冰花）

- **三层线**：外层**辉光**（同色系低透明、宽）→ **主彩线**（高对比战术色）→ **霜白内芯**（极细 `#F4FBFF` 高透明，像晨雪玻璃的霜白描边）。既保留 XCOM 式高对比，又贴合全局「浅冰白 + 深蓝墨 + 霜白细线」语言。
- **线饰**：只在连通区域外圈的**凸角**放极小的「苍星/六角霜花」角饰（生成素材，按范围色 modulate；约 cell 的 40% 大，12–16px），沿长直边稀疏点缀「星屑」（生成素材，极淡，≤ 每区域 24 个，按固定步长与确定性偏移）。
- **端点饰**：瞄准线起点放「霜星」、终点放「冰晶准星」（生成素材）；探身箭头尖端用「冰晶箭头」素材；选中单位四角用「霜枝角括号」素材（绯晶红着色，保留「选中」红语义）。
- **虚线**：保持 dash/gap 语义；主色 + 霜白芯；阻挡段绯红；线段上叠一层「光尘笔刷」贴图（可用时），不可用即回落为矢量虚线。
- **命中率**：深色半透明晨雪玻璃切角小牌（复用现有 `ChamferStyleBox`）+ 霜绿/琥珀字，提升暗底可读性。
- 克制：所有装饰透明度低、面积小，不遮挡单位/地形/图标；不改变任何轮廓尺寸与判定。

### 3.2 色板 Token（保留色相语义）

| 语义 | Token | 主色 | 辉光/备注 |
|---|---|---|---|
| 1AP 移动范围 | `ONE_AP_ACCENT` | `#7AD9FF` 霜蓝 | 深一档蓝 `#2E9BDB` 辉光 + 霜白内芯 |
| 全 AP 移动范围 | `ALL_AP_ACCENT` | `#FFD37A` 琥珀金 | 金橙 `#D8963A` 辉光（与掩体橙拉开） |
| 武器射程 | `WEAPON_RANGE_ACCENT` | `#77F0AE` 翠星绿 | 深绿 `#26B877` 辉光，虚轨 |
| 技能候选/落点 | `SKILL_CANDIDATE_ACCENT` | `#9CFFD0` 极光青绿 | `#38D79A` 辉光，虚轨更密 |
| 技能方向 | `SKILL_DIRECTION_ACCENT` | `#8BE8FF` 冰青 | `#2FA6D8` 辉光 |
| 撤退区 / 目的地 | `DANGER_ACCENT` | `#FF7280` 绯晶红 | `#D93B57` 辉光（比旧纯红更柔） |
| 瞄准线（通） | `AIM_OK_ACCENT` | `#9EE2FF` 冰蓝 | 霜白内芯 |
| 瞄准线（阻挡） | `AIM_BLOCKED_ACCENT` | `#FF6B78` 绯红 | 与危险红同族，明显区别于通段 |
| 探身箭头 | `PEEK_ACCENT` | `#A8F1FF` 冰青 | `#37B6DB` 辉光 |
| 悬停框 | `HOVER_ACCENT` | `#F4FBFF` 霜白 α0.60 | 细 2px |
| 目标框 | `TARGET_ACCENT` | `#FF6B78` 绯红 | 2px |
| 选中四角 | `SELECTED_ACCENT` | `#FF6B78` 绯红（霜枝角括号贴图着色） | 保留红色选中语义 |
| 掩体边界 | `COVER_ACCENT` | `#FFA24A` 暖橙 | 斜线 α 0.22；半虚/全实不变 |
| 命中率（对敌） | `HIT_CHANCE_TEXT` | `#B9FFCE` 霜绿 | 深蓝墨底板 + 霜白细边 |
| 撤退留痕 | `RETREAT_ACCENT` | `#8DF5D0` 霜青绿 | 沿用 `>>` |

> 色相语义不变：蓝/黄=移动两档、绿=可选目标、红=危险/阻挡、青=探身、橙=掩体。所有值写入皮肤金标 `tests/fixtures/tactical_overlay_skin_golden.json` 对拍。

### 3.3 几何（不变）

- 范围描边：内缩 3px / 凸角半径 8px / 主宽 2.5px，辉光 2 层（主宽 ×4.2 α0.12、×2.2 α0.24）。
- 虚线：武器射程 dash 8；候选格 dash 6；掩体 dash 7 / gap 5；瞄准线 dash 7 / gap 5 / 宽 2.0。
- 锐角/凹角保持尖角；只画连通域外圈（与原行为一致）。
- **AimLine.blocked_ranges / is_blocked / RangeOutline 全部几何函数零改动**（现有 test_ui_battle_geometry 作为契约）。

## 4. 解耦架构（红线的落地点）

### 4.1 新增两个文件（都在 scripts/ui/battle/，纯表现，不引用逻辑）

1. `tactical_overlay_style.gd`（`class_name` 不使用，preload 使用）— **战术高亮层唯一皮肤入口**：
   - 颜色 token、线宽/虚线节奏、角饰/星屑尺寸、命中率标签字号；
   - 新素材 key 列表 `catalog_keys()` 与 `overlay_texture(key) -> Texture2D`（走 `UiStyleClass.ui_texture`，不写 `res://assets/ui/` 字面量）；
   - **安全回退**：`overlay_texture()` 找不到 key/贴图/加载失败时返回 `null` 并 push_warning（只警告一次），**绝不 return 错误/中断**；调用方统一走「有贴图用贴图，无贴图用矢量」；
   - `set_texture_override_for_tests(key, texture)` + `clear_texture_overrides_for_tests()`：测试用「强制缺图/换图」钩子（纯表现状态，不参与玩法）。
2. `tactical_overlay_painter.gd`（`RangeOutline` 之外的新增纯绘制工具，静态函数、无状态、不引用逻辑）：
   - `draw_range(canvas, component, accent, opts)`：调用 RangeOutline 几何（boundary_loops/simplify/inset_loop/outer_loop/stroke_loop）画三层线 + 凸角星饰 + 星屑；
   - `draw_aim_line(canvas, from_px, to_px, blocked_ranges, opts)`：沿用 AimLine 的 dash 游标与 is_blocked 判定：每段画辉光/主色/霜芯 + 可选光尘贴图；端点霜星/准星贴图；缺图回落原 `draw_line`；
   - `draw_peek_arrow(canvas, from_px, to_px, opts)`：辉光 + 主线 + 冰晶箭头贴图（缺图回落三角）；
   - `draw_selection_corners(canvas, rect, opts)`：霜枝角括号贴图（缺图回落原四角发光线）；
   - `draw_hit_label_style(label)` / 命中牌由 style 工厂 `hit_chip_style()`（复用 `chamfer_style_box.gd` 的切角玻璃）。

### 4.2 改造范围（只动表现）

- `board_view.gd`：删除顶部颜色/几何硬编码 → 改用 TacticalOverlayStyle token；`_draw` / 子绘制函数改调 TacticalOverlayPainter；命中率 Label 加切角玻璃底板；**所有 set_* / 状态 / 坐标 / 几何语义不变**。
- `cover_overlay.gd`：颜色/线宽/虚线改读 TacticalOverlayStyle；保持 3 次 draw_multiline 的批量绘制与几何逻辑；不引入逐段贴图（性能优先）。
- `selection_marker.gd`：改调 painter.draw_selection_corners；set_cell API 不变。
- `retreat_marker.gd`：颜色/字号读 TacticalOverlayStyle；文本仍 `>>`。
- `aim_line.gd`：**仅保留/不变**；`draw()` 保持旧签名可用（内部可选转调 painter 风格绘制，缺省参数时保持旧行为），几何函数零改动。
- `range_outline.gd`：几何函数零改动；旧 `draw_region/draw_dashed_region` 保留（供旧调用/测试兼容，不删除公共函数）。
- `battle_board_presenter.gd` / `battle_scene.gd` / 逻辑层：**不改**（验证「换皮不动骨」）。

### 4.3 红线守卫（新套件 `test_tactical_overlay_style.gd`）

1. **样式唯一入口**：board_view / cover_overlay / selection_marker / retreat_marker / range_outline / aim_line 不直接含素材路径 `res://assets/ui/`（与既有 decoupling 守卫一致），颜色/皮肤 token 来自 TacticalOverlayStyle（允许 painter 内为透明度计算做 `Color(accent.r,…)` 派生）。
2. **缺图不崩**：把 6 个 overlay 素材全部 override 成 `null` → 实例化真实战斗/棋盘，铺开移动范围、绿射程、瞄准线、探身、掩体、选中标记并 await 帧：无脚本错误、`aim_blocked_count`/`has_aim_line`/`has_peek_arrow`/范围格数量与有图时一致（表现状态不变）。
3. **逻辑等价**：`AimLine.blocked_ranges` 与 `CombatLineOfSight.has_clear_los` 对拍（既有 test_ui_battle_geometry 已覆盖，本次保持全绿）；BoardView 仍不引用战斗规则/动作。
4. **金标对拍**：`tactical_overlay_skin_golden.json` 记录色板/线宽/虚线/尺寸/素材 key；测试逐项比对 token 与 painter 使用的值。
5. **素材完整性**：新 key 过 `test_ui_asset_catalog`（登记/文件存在/尺寸/provenance job+候选+sha256+refs/auto_under_user_free_hand），BattleStyle 的 catalog_keys 仍 39，新 key 由 TacticalOverlayStyle.catalog_keys() 守卫。

## 5. 新素材清单（`game_material.image`，2 候选/件，自主择优）

| key | 文件（`game/assets/ui/board/`） | 建议画布 | 用途 | 风格提示词要点 |
|---|---|---|---|---|
| `board.corner_star` | `corner_star.png` | 256×256 | 范围描边凸角星饰 / 起点星 | 纯透明底、白色/冰蓝极细线的六角霜花+四芒星，中心留空，2D 平涂细线、无文字 |
| `board.corner_bracket` | `corner_bracket.png` | 256×256 | 选中单位四角霜枝角括号 | 透明底、白色/冰蓝细线 L 形角括号 + 小霜花/星芒（左上角方向），2D 平涂、无文字 |
| `board.aim_reticle` | `aim_reticle.png` | 512×512 | 瞄准线终点准星 | 透明底、冰蓝/白细线双层圆环 + 四芒星刻线，中心空，2D 细线、无文字 |
| `board.aim_origin` | `aim_origin.png` | 256×256 | 瞄准线起点霜星 | 透明底、六瓣霜花 + 细星轨，白色/冰蓝细线，无文字 |
| `board.peek_arrow` | `peek_arrow.png` | 256×256 | 探身箭头尖端 | 透明底、白色/冰蓝细线冰晶箭头（朝右），细长锐利，无文字 |
| `board.sparkle` | `sparkle.png` | 128×128 | 描边/瞄准线星屑 | 透明底、白色/冰蓝四芒小星 + 一点霜尘，极简，无文字 |

> 处理：保持透明底；必要时 alpha 预乘 Lanczos 缩到目标尺寸；命名与目录固定；provenance 记 job_id / index / approved:true / source_sha256 / sha256 / refs（参考已有晨雪玻璃/冰花素材）。用户回来统一验收；若某件不满意，可只替换该 PNG（key 不变）或临时移除（缺图自动回退矢量线，不影响战斗）。

## 6. 验收口径（用户回来）

1. 真实章节战斗（vol1/vol3/3v3）中：选中单位 → 移动范围（蓝/黄三层线 + 凸角星饰 + 稀疏星屑）、绿射程/候选虚轨、选中四角霜枝括号、悬停/目标框、掩体橙线。
2. 瞄准线：通段冰蓝 + 阻挡段绯红，起点霜星、终点准星，阻挡段仍精确对应 LoS 不通；探身箭头冰晶头。
3. 删除/替换任一 overlay PNG（或清空对应 catalog 项）后进战斗：界面退化为矢量线、不报错、战斗可正常走完（缺图不崩）。
4. 门禁：新增套件 + 既有全量全绿；实拍与对比图入 `doc/`。

## 7. 自主决策记录

- D-01：不修改任何几何/判定函数（RangeOutline / AimLine.blocked_ranges），只替换渲染与色板 → 规则等价 0 风险。
- D-02：皮肤独立成 `tactical_overlay_style.gd`（battle_style.gd 已 815 行，超 §8.6 800 行阈值；不继续膨胀；新增守卫把两者都纳入唯一入口）。
- D-03：新美术走 `game_material` 整图生成；透明底装饰素材用预乘 Lanczos 缩放到契约尺寸；自主选优并登记 `auto_under_user_free_hand`，用户回后统一验收/可单件替换。
- D-04：缺图回退到矢量线是硬要求（红线）；装饰全部可缺省（贴图 null 跳过装饰），基础线永不依赖贴图。
- D-05：装饰密度克制（角饰仅凸角、星屑按固定步长且每区域上限 24），性能与可读性优先；掩体保持批量 draw_multiline。
- D-06：命中率标签用切角玻璃小牌（复用 ChamferStyleBox，不新增美术），保证暗底可读与全局风格一致。

## 8. 实施结果（2026-12-27 第 11 阶段完成）

### 8.1 最终素材（5 件，均 `game_material.image`，自主择优；清单 122→127 key / 152→157 文件）

> 修正：原计划 6 件（含 `board.aim_origin` 独立起点星）；实拍后决定 **起点复用 `board.corner_star`**（同一枚六角霜花星饰放大到 28px 作瞄准线起点），最终 5 件、`TacticalOverlayStyle.catalog_keys()` 5 个 key。`selection: auto_under_user_free_hand`，provenance 记 job / 候选 / 前后 sha256 / refs（2 张已验收晨雪玻璃参考图），用户回来统一验收，可单件替换。

| key | 文件（`game/assets/ui/board/`） | 最终尺寸 | job / 候选 | 用途 |
|---|---|---|---|---|
| `board.corner_star` | `corner_star.png` | 256×256 | `imy42tuxje976b1` #1 | 范围描边凸角星饰（11px）+ 瞄准线起点霜星（28px） |
| `board.corner_bracket` | `corner_bracket.png` | 256×256 | `imy42tuxje976b1` #0 | 选中单位四角霜枝角括号（18px，四角旋转复用） |
| `board.aim_reticle` | `aim_reticle.png` | 512×512 | `imy42uf9xae575b` #1 | 瞄准线终点冰晶准星（48px，套在目标单位外围） |
| `board.peek_arrow` | `peek_arrow.png` | 256×256 | `imy42uvih90d651` #0 | 探身箭头冰晶箭头头（28px，朝右） |
| `board.sparkle` | `sparkle.png` | 128×128 | `imy42v6cj57dbb4` #0 | 描边/瞄准线稀疏星屑（6px，确定性步长 & 每区域上限 24） |

### 8.2 实际落地与调参

- 新增 `tactical_overlay_style.gd` / `tactical_overlay_painter.gd`；`board_view.gd` / `cover_overlay.gd` / `selection_marker.gd` / `retreat_marker.gd` 改用 skin 入口与 painter；`aim_line.gd` / `range_outline.gd` / `battle_board_presenter.gd` / 逻辑层 **0 改动**；BoardView 不再出现裸 `Color(`。
- 三层线：外辉光 ×2（宽 ×4.2 α0.12 / ×2.2 α0.24）→ 主彩线 2.5 → 霜白内芯宽 ×0.26（α0.80）。首轮实拍内芯过粗导致蓝/黄发白，已调细。
- 星饰只加在 **实线范围**（移动蓝/黄、撤退区、目的地）的凸角，尺寸 13→**11**、α0.80→**0.68**；虚线射程/候选格去掉角饰避免「花环」噪声；星屑 7→**6**、α0.55→0.50。
- 瞄准线：冰蓝通段 / 绯红阻挡段（沿用 AimLine.blocked_ranges 与 is_blocked 语义），起点霜星 28、终点准星 48（先画在棋盘地面层，单位外露出环形）；探身箭头 28px 冰晶箭头头；选中四角 18px 霜枝括号（旧版三遍线保留为缺图回退）。
- 命中率标签：深蓝墨切角玻璃牌（ChamferStyleBox）+ 霜绿字 + 18px 描边 2；位置 (-34,-90)。
- **贴图预热（重要实拍教训）**：在 `_draw` 内首次 `load` CompressedTexture2D 会先用白色占位纹理画一次且不自动重绘 → 首轮实拍全成「实心色块」。修复：`TacticalOverlayStyle` 缓存贴图并在 `prewarm()` 预热；`BattleView._ready` / `SelectionMarker._ready` 在首帧绘制前调用 `prewarm()`。此后实拍正常。
- 金标 `tests/fixtures/tactical_overlay_skin_golden.json`：19 个色板 token、40 项几何/尺寸、命中牌、5 个素材（path/尺寸/job/候选）。
- 验证：`test_tactical_overlay_style.gd` **16 项**全绿（含 5 素材全部置空 → 真实 3v3 战斗推进 + 状态不变 + 覆盖层节点回退不崩；源码边界无素材路径/无裸 Color/不引用逻辑类）；`test_ui_asset_catalog` 37 项（157 文件/127 key）；`test_battle_ui_decoupling` 134 项；`test_ui_battle_geometry` 34（几何零改动）；`test_cover_overlay` 8 / `test_selection_marker_layer` 7 / `test_ui_battle_move_range` 33 / `test_ui_battle_scene_flow` 117 / `test_hud_layout` 22 / `test_character_skill_panel` 18 全绿。全量门禁 **248 套件 / 10,018 断言 / 0 失败 / WALL 46.2s**（check_volumes -Scope shared PASS，指纹重签，ARCH_GUARD / COMMIT_GUARD PASS）。
- 实拍：`doc/战斗内UI替换_第十一批_战术高亮_苍星霜轨_3v3_1920x1080.png`（移动蓝/黄 + 绿射程 + 瞄准线 + 准星 + 探身箭头 + 目标框）、`doc/战斗内UI替换_第十一批_战术高亮_苍星霜轨_vol1妖精村_1920x1080.png`（真实章节 + 掩体边界 + 阻挡红段）；修改前对照见第十批 `战斗内UI替换_第十批_切角次级面板_vol1妖精村_3v3_1920x1080.png`。
- 工具：`tools/showcase/tactical_overlay_shot.gd`（真实场景 + 真实 presenter 入口实拍）。

### 8.3 决策补记

- D-07：贴图必须在 `_ready` 前预热（draw 内首次 load 会画白占位）；`prewarm()` 由 overlay 节点 `_ready` 调用，缺图也在此刻静默记录。
- D-08：aim_origin 复用 corner_star，素材 5 件；准星 48px 套在目标外侧，弥补地面层被单位遮挡。
- D-09：装饰只给实线范围，虚线范围不加角饰/星屑，克制优先。
- D-10：范围线保色相、去白化（内芯 ×0.26 / α0.80、角饰 11px / α0.68、星屑 6px / α0.50）。
- D-11：命中率牌复用既有 `chamfer_style_box.gd`，不新增美术。
