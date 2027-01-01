# 站点（GitHub Pages）预览版 · 霜夜映画

《寂静的春天 / The Silent Spring》的 GitHub Pages 展示站源码。当前为 **v5「霜夜映画 / Frost Cinema」**（2027-01-01），零外部依赖（只用 Node 内置模块），不需要 npm install。

视觉方向与五站调研见 `doc/网站/游戏官网设计学习_五站调研与Pages迁移.md`，设计决策见 `doc/网站/GitHubPages_设计方案.md` v5，开场体验调研见 `doc/网站/Splash与开场体验调研.md`，美学库风格条目为 `霜夜映画 · 电影感游戏官网`（`ba0eef17-55df-41f4-bc8e-48d76b075cb0`）。

## 命令

在仓库根目录执行：

- 同步游戏数据：`node site/tools/sync_content.mjs`（读取 campaign / maps / units / skills，写 site/src/data/generated/*.json）
- 生成页面：`node site/tools/build.mjs`（按数据自动生成全部页面 + 404 + sitemap.xml + robots.txt 到 site/dist）
- 站点守卫：`node site/tools/check_site.mjs`（全部检查通过才部署；检查项数量随章节与页面自动变化）
- 本地预览：`cd site && node tools/serve.mjs`，然后打开 http://127.0.0.1:8899/Genshin_chess/
- 素材预处理：`python site/tools/prepare_assets.py`（把官方剧情插画、背景素材与界面背景压成 WebP，重生成 420px 头像，更新 asset_manifest.json）
- 字体子集化：先 build，再 `python site/tools/subset_fonts.py`，再 build（新增用字后需重跑；包含思源宋体 SemiBold/Bold、思源黑体、Bebas Neue、JetBrains Mono、霞鹜文楷）
- 或直接 `cd site && npm run build:all`（package.json 只是把上述命令串起来）
- 导出文案总表：`node site/tools/export_copy_sheet.mjs`（生成 `doc/网站/GitHubPages_文案总表.md`，供人工修改后回填；会覆盖旧文件）

## 硬性规则

1. 前端任何用户可见内容（标题、正文、导航、按钮、标签、占位符、Splash、meta description、alt、aria-label、404）**不得出现间隔号 U+00B7 与竖线 |**。数据源里的这两个字符由 `clean()` 在输出时转写；`check_site.mjs` 扫描所有 HTML 可见文本与关键属性，发现即失败。需要分隔时用 `/`、`//`、`—`、`，` 或 HTML 结构。
2. 站点数据是派生数据，真相在 `game/data`。不要在页面模板里手抄章节、角色或关键数字；数字来自 `facts.json`（带 measured_at）。
3. 占位符统一用 `placeholder()`（页面中 `data-placeholder`）并在 `src/data/placeholders.json` 登记；未发布时下载按钮不得是链接（`release.json` 状态驱动）。
4. 颜色只能来自 `src/styles/tokens.css`；`site.css`、`splash.css` 与内联样式不得出现裸 hex。字体只使用自托管 OFL 子集，HFPoet 不进入站点。
5. 站点图像只使用项目自有官方美术（尺寸/格式优化或裁切显示）；需要新的插画性美术时按 AGENTS §0.3 走 `game_material` 管线并先得到用户确认，不手拼。
6. Splash 只在首页渲染；次级页面不播。首页 `?splash=0` 跳过、`?splash=1` 重播；带 hash 跳过；`prefers-reduced-motion` 跳过（强制重播时为静态卡）。

## 新增章节（通用章节扩展机制）

章节不再写死在页面代码里。sync_content.mjs 会自动遍历 game/data/campaign/campaign.json 的全部节点，并读取 src/content/chapters/<关卡 ID>.json 合并为 src/data/generated/chapters.json。

- 新增一章的最小流程：登记 campaign 节点与地图 → 运行 node site/tools/sync_content.mjs → build → check_site。不做任何页面代码修改，站点就会自动生成章节卡片、章节索引行、章节详情页、上一篇/下一篇翻页与首页展示台标签。
- 站内文案与配图放 src/content/chapters/<关卡 ID>.json：slug、en、kindZh、kindEn、spoiler、tagline、highlights、art、screenshots。没有配置文件时使用安全兜底（slug 取自关卡 ID、类型取自 clear.type、导语取自 campaign 描述、亮点自动列地图数据、默认剧透折叠、章节视觉用 assets/chapter_placeholder.svg）。字段说明见 src/content/chapters/README.md。
- 剧透提示语按当前章节动态显示「第N章」；关卡数据中没有 BOSS 位阶单位时不出现 BOSS 字样。
- 首页展示台标签列使用自动流式列（grid-auto-flow: column），标签数量不再写死在 CSS。
- 守卫按 campaign 实际节点数校验章节顺序 / slug 唯一性 / 元数据完整性 / 章节页是否存在，并校验站点数据与游戏单位图鉴一致；不再写死 5 章、27 角色等数字。
- 新图片登记：把图放进 public/assets/gallery/，在章节 JSON 里写路径，并在 public/assets/asset_manifest.json 登记来源与许可（backgrounds/ 来源的图已由 prepare_assets.py 支持）。

## 目录

- `tools/sync_content.mjs` 游戏数据桥接与事实数字（自动发布全部 campaign 章节 + 读取章节配置）
- `tools/build.mjs` 生成入口（`tools/pages/*.mjs` 逐页生成）
- `tools/lib/core.mjs` 布局、页头页脚、SEO、Markdown、Splash 标记
- `tools/lib/ui.mjs` 共用组件（章节大卡、肖像卡、占位符、统计条等）
- `tools/check_site.mjs` 站点守卫
- `tools/serve.mjs` 本地预览服务器（支持 /Genshin_chess/ 子路径）
- `tools/prepare_assets.py` 官方素材 WebP 化与头像生成
- `tools/subset_fonts.py` 字体子集化
- `src/styles/tokens.css` 设计令牌与 @font-face（唯一颜色真源）
- `src/styles/site.css` 霜夜映画版式与组件样式
- `src/styles/splash.css` Splash 样式（仅首页内联）
- `src/scripts/app.js` Splash、固定页头、主视觉轮播、章节展示台、筛选、灯箱、移动菜单
- `src/content/pages.mjs` 页面文案；`src/content/devlog/*.md` 开发日志
- `src/data/gallery.json`（22 项：18 张自有插画/界面 + 4 占位）、`release.json`、`placeholders.json` 与 `generated/`
- `public/` 字体、WebP 插画与 420px 头像、资产清单（构建时复制到 dist）
- `public/fonts/licenses/` OFL 许可原文（思源黑体/宋体、JetBrains Mono、霞鹜文楷、Bebas Neue）

## 部署

`.github/workflows/pages.yml` 在 push 到 master 时依次执行 sync → build → check → 上传 `site/dist` 到 GitHub Pages。GitHub 仓库 Settings → Pages 的 Source 需设为 GitHub Actions（本仓库部署时切换为 workflow 构建）。
