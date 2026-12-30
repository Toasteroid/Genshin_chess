# Galgame 中文字体替换说明

> 日期：2026-12-24（字体专项）
> 触发：用户询问「Galgame 常用哪些中文字体」，批准按推荐方案继续替换，并要求替换后把主页中文标题「寂静的春天」与上方英文标题居中对齐。
> 边界：背景、标题字号、菜单语义与跳转不变；**不改英文标题字体的 HFPoet**（用户要求中文标题与它对齐）。全局默认 UI 字体会影响所有 GUI 控件——这是本次有意为之，已用全量门禁验证。

## 1. 最终分工

| 用途 | 字体 | 授权 | 接入位置 |
|---|---|---|---|
| 英文主页标题、欢迎页英文标题与开场白 | **HFPoet**（沿用，不替换） | 待核对（本轮未改） | `typography.json` 的 `en.font`，`home_title` / `title` 配置 |
| 主页中文标题「寂静的春天」 | **Source Han Serif CN SemiBold**（思源宋体） | SIL OFL 1.1 | `typography.json` 的 `home_title_zh.font` |
| 主页六枚菜单文字 | **Source Han Serif CN SemiBold** | SIL OFL 1.1 | `typography.json` 的 `menu.font`，经 `MenuBarItem.label_font` |
| 全局默认 GUI 字体（各页面 Label/Button/CheckBox/对话框等默认文本、`ThemeDB.fallback_font`） | **Source Han Sans CN Regular**（思源黑体） | SIL OFL 1.1 | `project.godot` 的 `[gui] theme/custom_font` |
| 欢迎页中文字幕/旁白 | **LXGW WenKai Lite Regular**（霞鹜文楷轻便版） | SIL OFL 1.1 | `typography.json` 的 `zh.font`；既有 `text_oblique.gdshader` 斜切保留 |
| 血条/伤害数字 | Cambria Math（既有） | 既有，未改 | 既有配置 |
| 已退役 | `STKaiti.ttf`（华文楷体，商用字库） | — | 已从 `game/assets/fonts/` 删除；外部源目录 `fonts/STKaiti.ttf` 未动 |

选择理由：思源宋体是中文 Galgame/视觉小说标题常用的刻本/宋体气质，清冷、克制，和 HFPoet 的英式手写体搭配后中文不会抢英文的视觉重心；思源黑体保证界面小字清晰；霞鹜文楷接近「电影字幕的楷体」，保留原有黑边字幕的斜切观感，同时换成 OFL 字体。

## 2. 字体文件与来源

| 文件（`game/assets/fonts/`） | 大小 | SHA256 | 来源 |
|---|---|---|---|
| `SourceHanSerifCN-SemiBold.otf` | 11,771,824 | `50D3F12201CE2DD840650B6BFA47EBB8572ECF767EEC0E5CCB20A247B5BFA805` | [adobe-fonts/source-han-serif](https://github.com/adobe-fonts/source-han-serif) 的 `release` 分支 `SubsetOTF/CN/` |
| `SourceHanSansCN-Regular.otf` | 8,429,224 | `E2BC8A2E7F37474B774FFF8DB758681ECE40BB6947A90D571BCE9DD60671A8E4` | [adobe-fonts/source-han-sans](https://github.com/adobe-fonts/source-han-sans) 的 `release` 分支 `SubsetOTF/CN/` |
| `LXGWWenKaiLite-Regular.ttf` | 13,949,472 | `F799A538A3355877E597A0AE04050E897932C9AE7689EB9227C2953C5DD549EA` | [lxgw/LxgwWenKai-Lite](https://github.com/lxgw/LxgwWenKai-Lite) Release v1.530 |

许可证全文（随工程分发时必须保留）：

- [SourceHanSerif-OFL.txt](../game/assets/fonts/licenses/SourceHanSerif-OFL.txt)（Adobe，保留名称 `Source`）
- [SourceHanSans-OFL.txt](../game/assets/fonts/licenses/SourceHanSans-OFL.txt)（Adobe，保留名称 `Source`）
- [LXGWWenKaiLite-OFL.txt](../game/assets/fonts/licenses/LXGWWenKaiLite-OFL.txt)（LXGW，保留名称等见原文）

三款字体均未修改、未改名、未单独售卖；仅与项目一起嵌入/分发，符合 SIL OFL 1.1。若日后做子集化或改字，需重新核对 OFL 的保留名称条款。

## 3. 接线与实现

- **全局默认字体**：`game/project.godot` 新增
  ```ini
  [gui]
  theme/custom_font="res://assets/fonts/SourceHanSansCN-Regular.otf"
  ```
  探针确认 `ThemeDB.fallback_font` 变为 `Source Han Sans CN`；无显式字体覆盖的 Label/Button/CheckBox 以及 `_draw()` 中读 `ThemeDB.fallback_font` 的自定义绘制文本都随之切换。
- **`typography.json`**：
  - `zh.font` = `res://assets/fonts/LXGWWenKaiLite-Regular.ttf`；`zh.families` 同步改为 `LXGW WenKai Lite` / `LXGW WenKai` 作为系统字体回退名（不再是 STKaiti/KaiTi）。`font_size=32`、`skew=0.18`、颜色与描边不变。
  - `home_title_zh.font` = `res://assets/fonts/SourceHanSerifCN-SemiBold.otf`；字号仍为 58。
  - `menu.font` = `res://assets/fonts/SourceHanSerifCN-SemiBold.otf`；字号仍为 48。
  - `en.font` 仍为 `HFPoet.ttf`；`title` / `home_title` 字号不变。
- **`TextStyle`**：
  - `build_chinese_font(typography, profile="zh")` 支持按 profile 取字体；文件加载失败时 `push_warning` 并回退 `zh.families` 的 SystemFont（不再静默）。
  - 新增 `style_plain_chinese(label, font, typography, profile)`（不斜切、设字号/颜色/可选描边）；原 `style_native_chinese` 仅被主页调用，已由它取代。
  - 欢迎页仍走 `style_chinese`（斜切保留）；英文标题仍走 `style_english`。
- **中文标题居中**（`home_page.gd` 的 `_center_chinese_title_under_english`）：
  - 用 `Label.get_theme_font("font")` 拿到英文标题字体、用 `get_theme_font_size("font_size")` 拿到 112px；`font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)` 算出英文实际文字宽度 703px；
  - 把 `TitleBlock`（VBoxContainer）的 `offset_right` 设为 `offset_left + ceil(宽度)`，使容器宽度恰好等于英文文字宽度；
  - `TitleEn` 保持左对齐（因此英文视觉位置不变），`TitleZh` 设为水平居中。这样中文以英文的**实际文字宽度**为基准居中，而不是以整个宽 1220px 的旧容器居中。
  - 探针实测：`TitleEn` 与 `TitleZh` 的 rect 中心均为 x=479.50，差值 0.000；`TitleZh` 字体为 `Source Han Serif CN SemiBold` 58px。
- **主页菜单**：`home_page._build_menu` 读取 `menu.font` 并赋给 `MenuBarItem.label_font`；主页菜单文字为 Source Han Serif CN SemiBold 48px。按钮底图、斜排坐标、点击语义不变。
- **工具**：`game/tools/showcase/enemy_showcase.gd` 与 `game/tools/asset_tools/render_enemy_three_views.py` 的字体路径由 STKaiti 改为 `SourceHanSansCN-Regular.otf`，避免旧字体删除后工具断链。
- **边界与依赖**：新增字体/全局主题属于数据与表现配置；`scripts/core`、`scripts/systems` 无反向依赖 UI；没有新增 Autoload、管理器或平行字体系统；没有改变任何游戏状态所有者。

## 4. 验证

- 探针（临时，已删除）：
  - `ThemeDB.fallback_font = Source Han Sans CN`；主页 DevModeCheck 的字体 = `Source Han Sans CN`；
  - `TitleEn` 字体 `HFPoet` 112px，宽 703px，中心 x=479.50；`TitleZh` 字体 `Source Han Serif CN SemiBold` 58px，中心 x=479.50，差 0.000；
  - 主页菜单首项 Label 字体 `Source Han Serif CN SemiBold` 48px；欢迎页中文字幕字体 `LXGW WenKai Lite` 32px；欢迎页英文标题仍为 `HFPoet`。
- 单套件：`test_home_continue` 8、`test_home_dev_mode` 15、`test_ui_aspect` 61 全绿；`test_resource_refs` 767（与替换前相同）。
- 实拍：主页 4:3（1024×768）与 16:9（1280×720）、欢迎页 4:3；标题中文已居中；欢迎页中文字幕使用霞鹜文楷；菜单文字使用思源宋体。
- 卷指纹：全部 4 卷 + shared 重签（全局 `typography.json` 变化）；digest 42/42 未变化。
- 全量门禁（最终冻结代码复跑）：`check_volumes.ps1 -Scope shared` **PASS（247s）**：审计 0 违规；指纹 4/4；digest 42/42；战斗核心对拍 71/71；存档 20/20；大地图 parity 11/11；全量 **240 套件 / 9,633 断言 / 0 失败 / WALL 106.7s**；ARCH_GUARD/COMMIT_GUARD PASS、SMOKE_EXIT=0。套件数与断言数均未变化（本次未新增测试）。
- 详见 `doc/20261130_2251/DECISIONS.md` 一三二与 `CHANGELOG.md`。

## 5. 未验证/后续

- 英文题字 `HFPoet.ttf` 的授权来源尚未核对，本轮按用户要求保留；若项目公开发行需单独确认。
- 全局默认字体切换会影响所有页面与战斗内自定义绘制文本；已通过 `test_ui_aspect`（欢迎/主页/设置/选关）与全量结构/行为测试，但**未逐页截图肉眼复核**其他页面；后续 P1/P2 页面改版时应一起复核。
- 菜单 48px / 标题 58px 是沿用旧字号；若希望中文标题更醒目，可在 `typography.json` 调整，需重跑截图与卷指纹。
- `STKaiti.ttf` 已删；外部 `fonts/STKaiti.ttf` 未动。是否清理外部源目录由用户决定。
