# 章节站点配置（Chapter site configs）

每个 campaign 节点对应一个以关卡 ID 命名的 JSON 文件：`<level_id>.json`（如 `winter_palace_plaza.json`）。
`site/tools/sync_content.mjs` 会自动读取本目录，把所有 campaign 节点合成为 `site/src/data/generated/chapters.json`。

## 新增一章的最小流程

1. 在 `game/data/campaign/campaign.json` 中登记节点，并提供 `game/data/maps/<level_id>.json`。
2. 在本目录新增 `<level_id>.json`（可省略；省略时站点使用自动兜底：slug 取关卡 ID、英文名取关卡 ID 大写、类型取自 `clear.type`、导语取 campaign 描述、亮点自动列地图数据、默认启用剧透折叠、默认使用章节占位图）。
3. 运行 `node site/tools/sync_content.mjs && node site/tools/build.mjs && node site/tools/check_site.mjs`。
4. 若要真实配图：把图片放入 `site/public/assets/gallery/`，在 JSON 的 `art` 与 `screenshots[].img` 写相对路径，并在 `site/public/assets/asset_manifest.json` 登记来源与许可。

## 字段说明

- `levelId`：campaign 节点 ID（文件名与之一致；脚本以文件名为准亦可）。
- `slug`：章节页 URL，`intro/chapters/<slug>/`，全站唯一，小写英文与连字符。
- `en`：章节卡片与页头的英文标题。
- `kindZh` / `kindEn`：章节类型标签（不写时按 `clear.type` 自动映射：annihilation 歼灭型、rescue 营救型、defense 防御型、survival 生存型、riot 作乱）。
- `spoiler`：是否默认折叠故事梗概、规则亮点与登场敌人；不写时默认 `true`。
- `tagline`：章节页头与故事梗概下的一句话导语；不写时使用 campaign 节点描述。
- `tags`：章节标签数组（预留字段，当前页面未渲染）。
- `highlights`：规则与要点亮点数组；不写时按地图数据自动生成。
- `art`：章节页头与章节卡片图，`{ img, alt, width?, height? }`；不写时使用内置章节占位图。
- `screenshots`：画面区数组，每项 `{ id, img?, alt?, width?, height?, caption, meta }`；有 `img` 显示真实图片，没有则显示占位框。
- `spoilerNote`：可选的剧透提示备注（当前模板使用动态章节号与 BOSS 检测生成提示，不读取该字段）。

剧透提示语不再写死章节号：页面按当前章节序号自动显示「第X章」，并在关卡数据含 BOSS 位阶单位时才提及 BOSS。
