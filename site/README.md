# 站点（GitHub Pages）预览版

《寂静的春天 / The Silent Spring》的 GitHub Pages 展示站源码。当前为 2027-01-01 预览版，零外部依赖（只用 Node 内置模块），不需要 npm install。

## 命令

在仓库根目录执行：

- 同步游戏数据：`node site/tools/sync_content.mjs`（读取 campaign / maps / units / skills，写 site/src/data/generated/*.json）
- 生成页面：`node site/tools/build.mjs`（生成 47 个页面 + 404 + sitemap.xml + robots.txt 到 site/dist）
- 站点守卫：`node site/tools/check_site.mjs`（3800+ 项检查；任意失败则不部署）
- 本地预览：`cd site && node tools/serve.mjs`，然后打开 http://127.0.0.1:8899/Genshin_chess/
- 字体子集化：先 build，再 `python site/tools/subset_fonts.py`，再 build（内容新增汉字后需重跑）
- 素材预处理（仅格式/尺寸优化）：`python site/tools/prepare_assets.py`

也可以直接 `cd site && npm run build:all`（package.json 里的脚本只是串起上述命令）。

## 硬性规则

1. 前端任何用户可见的内容（标题、正文、导航、按钮、标签、占位符、Splash 日志、meta description、alt、aria-label、404）**不得出现间隔号 U+00B7 与竖线 |**。数据源若带有它们，`clean()` 会在输出时转成空格或斜杠；`check_site.mjs` 会扫描所有 HTML 的可见文本与关键属性，发现即失败。需要分隔时用 `/`、`//`、`—`、`，` 或 HTML 结构。
2. 站点数据是派生数据，真相在 `game/data`。不要在 HTML 模板里手抄章节、角色或关键数字；数字来自 `src/data/generated/facts.json`（带 measured_at）。
3. 占位符统一用 `PlaceholderSlot`（页面中 `data-placeholder`）并在 `src/data/placeholders.json` 登记；未发布时下载按钮不得是链接（`release.json` 状态驱动）。
4. 颜色只能来自 `src/styles/tokens.css`；`site.css`、`splash.css` 与内联样式不得出现裸 hex。字体不使用 HFPoet。
5. Splash 只在首页渲染；次级页面不播。首页 `?splash=0` 跳过、`?splash=1` 重播；带 hash 跳过；`prefers-reduced-motion` 跳过（强制重播时为静态卡）。

## 目录

- `tools/sync_content.mjs` 游戏数据桥接与事实数字
- `tools/build.mjs` 生成入口（`tools/pages/*.mjs` 逐页生成）
- `tools/lib/core.mjs` 布局、页头页脚、SEO、Markdown、Splash 标记
- `tools/lib/ui.mjs` 共用组件（章节行、单位卡、占位符、统计条等）
- `tools/check_site.mjs` 站点守卫
- `tools/serve.mjs` 本地预览服务器（支持 /Genshin_chess/ 子路径）
- `src/styles/tokens.css` 设计令牌与 @font-face（唯一颜色真源）
- `src/styles/site.css` 布局与组件样式
- `src/styles/splash.css` Splash 样式（仅首页内联）
- `src/scripts/app.js` Splash 跳过/会话、移动菜单、筛选、灯箱
- `src/content/pages.mjs` 页面文案；`src/content/devlog/*.md` 开发日志
- `src/data/gallery.json`、`release.json`、`placeholders.json` 与 `generated/`
- `public/` 字体、优化后的官方图片、头像与资产清单（构建时复制到 dist）

## 部署

`.github/workflows/pages.yml` 会在 push 到 master 时同步数据、构建、跑守卫并上传 site/dist 到 GitHub Pages。首次使用需要在 GitHub 仓库 Settings → Pages 里把 Source 设为 GitHub Actions。
