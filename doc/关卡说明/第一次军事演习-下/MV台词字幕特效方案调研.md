# MV 台词字幕特效：调研与实现方案（vol4《第一次军事演习·下》）

> 来源需求：`doc/关卡说明/第一次军事演习-下/MV台词.md`。
> 结论：**台词不烘进视频**（视频本身较糊，也便于后续改字/改时间）；在游戏内由 `StoryVideoPlayer` 以**视频开始播放的同一时刻为 0 秒**，按绝对时间轴叠加中英双语字幕条，并带入场（金线横扫显形）与退场（火焰燃尽）特效。

## 1. 需求拆解

| 项 | 来源 | 落地 |
|---|---|---|
| 时间轴 | MV台词.md 10 条 `台词：分.秒.毫秒~分.秒.毫秒：中文 /English` | 生成器 `vol4_trainground.mjs` 直接解析 MV台词.md → `video` 动作的 `subtitles` 数组（`from/to/cn/en`，秒） |
| 不烘进视频 | 用户 2026-12-27 | 字幕是运行时叠加层（`MvSubtitleOverlay`），视频 OGV 不变 |
| 与视频开始同一时刻 | 用户 2026-12-27 | `StoryVideoPlayer.play()` 起播视频的同一调用里创建字幕层；`_process(delta)` 以起播时刻为 0 累加，`update_time(t)` 取 `from ≤ t < to` 的台词 |
| 中文/英文字体 | MV台词.md | 中文 = 主界面标题字体 `SourceHanSerifCN-SemiBold.otf`（`data/ui/typography.json` 的 `home_title_zh`/`menu`）；英文 = `BebasNeue-Regular.ttf` |
| 所有文字加粗 | MV台词.md | 烘焙时用同色加宽描边（字体本身无 Bold 字重）：中文 +2px、英文 +1px，实测笔画明显加粗 |
| 生图底版（血迹/铁锈/金色阳光） | MV台词.md；2026-12-27 用户换版：**血红色和铁锈色为主体，金色纹路游走其间作点缀** | game_material image 管线 job `imy5o9otidacd73`（旧 job `imy5jx2bi935365` 停用；提示词：以深红干涸血迹与大面积灰黑、暗褐斑驳铁锈铁板为绝对主体，铆钉/剥落漆皮/硝烟质感，少量纤细金色纹路如细裂纹、镶金细丝在锈迹与血迹间游走作点缀，不出现大面积金光/金色光束/明亮阳光；横向宽幅、中央略暗、苏联革命宣传画与旧金属海报质感）。产出 3136×1344，烘焙时取中段偏下裁成 1600×230 横幅（适度提亮 + 中央压暗 + 左右羽化） |
| 边缘立体 + 阴影 | MV台词.md | 烘焙（PIL）：外发光（暖橙）→ 下偏移投影 → 深色外描边 → 右下 5 层暗青铜挤出（立体）→ 上暖白下金铜的竖向渐变字面 + 顶部高光 |
| 苏联革命风格 | MV台词.md | 底版（血迹/铁锈/阳光/铆钉铁板）+ 金铜渐变字 + 上下两条细金线；红名 `█████` 不靠字体（Bebas Neue 无此字会出豆腐块；思源宋体的 █ 是全角实心块会变成一个巨大亮块），改为**手绘 5 段暗红黑涂黑条 + 细金边**，中英一致 |
| 入场：先一笔线 → 线扭曲组成文字 | MV台词.md（参考做法） | `shaders/mv_subtitle_fx.gdshader`：`reveal` 0→1 时一条带噪声调制的白热金线从左向右扫过（`line_x`），线左侧显形、线附近带正弦扭曲并随进度平复；扫描线本身有细亮芯 + 柔和外晕 |
| 退场：被火焰燃烧殆尽 | MV台词.md | 同一 shader：`burn` 0→1 时噪声阈值场 `d=(1-x)·0.62+n·0.38` 从右向左推进，`d<thr` 的区域被烧掉（alpha 0），燃烧前沿 `edge` 染橙红火光 + 白热芯，烧尽处留一点暗红余烬；`burn=1` 整条消失 |

## 2. 调研参考（技术选型依据）

- 溶解/燃烧类消散的通用做法是**噪声阈值 + 边缘发光/上色**：`d = noise(uv)`、`clip(d - progress)`，并在阈值附近叠加高亮色形成火线。参考 Godot 社区 dissolve shader 示例（[C11-CRUNCH-ARCADE dissolve.gdshader](https://github.com/CODECRUNCHWORLDWIDE/C11-CRUNCH-ARCADE/blob/main/curriculum/week-10-shaders-and-visual-effects/03-exercises/exercise-03-dissolve.gdshader)）与 VFX dissolve 构建块说明（[summerengine vfx-dissolve](https://github.com/summerengine/docs/blob/c7a2cabd45eb036e74998c5cbde61e77c3ecdfde/skills/vfx-dissolve.mdx)、[noise-3d-fbm](https://github.com/summerengine/docs/blob/ac4b128ca163f789df6b601a0bf6dea5cffa4d67/skills/vfx-dissolve/building-blocks/noise-3d-fbm.mdx)）。
- 文字/字幕的「线扫显形 + 扭曲成字」在动效模板里通常拆成 wipe（遮罩横扫）+位移扭曲 + 线发光三层（参考 [Envato Typography Dynamic Minimalism](https://elements.envato.com/typography-dynamic-minimalism-FHZA3RA)、[新片场 AE 字幕模板示例](https://stock.xinpianchang.com/ae/details/Iv9JtOqwG48jkzy.html)）；本项目用一张烘焙字幕条 + 单个 canvas_item shader 完成同样三层，不引入视频/插件依赖。
- 选型：**烘焙字幕条（Pillow，同结尾字幕卡的既有管线）+ 运行时 canvas_item shader**，而不是在 Godot 里用 Label 拼多层 + Tween。理由：立体挤出/渐变/大理石式质感在烘焙时可控且可复现；运行时只需要两个 uniform（reveal/burn），入场与燃尽可以精确对齐时间轴（前一条在 `to` 前 0.55s 烧尽、后一条在 `to`=`from` 准时显形，首尾相接无空窗）。

## 3. 实现清单

| 文件 | 作用 |
|---|---|
| `game/tools/mapgen/vol4_trainground.mjs` | 解析 MV台词.md → `vol4_8_epilogue` 的 `video` 动作写入 `subtitles`（10 条） |
| `game/scripts/ui/battle/story_action_port.gd` | `video_requested(path, skippable, flag, subtitles)`（具名参数，校验时间区间/文本非空，失败拒并留痕） |
| `game/scripts/ui/battle/battle_story_host.gd` / `battle_scene.gd` | 把 `subtitles` 透传给唯一视频播放层；`layer.play(path, skippable, subtitles)` |
| `game/scripts/ui/battle/story_video_player.gd` | 起播同一时刻建 `MvSubtitleOverlay`；`_process` 累计 `_elapsed` → `update_time`；播完/跳过/黑幕保持时隐藏字幕 |
| `game/scripts/ui/battle/mv_subtitle_overlay.gd` | 字幕层状态机：`state_at(t)` 纯计算（可见性/入场/退场进度/贴图路径）、`update_time(t)` 刷新贴图与 shader uniform |
| `game/shaders/mv_subtitle_fx.gdshader` | 入场金线横扫 + 轻微扭曲；退场 fbm 噪声阈值火焰燃尽 |
| `game/tools/vol4_mv/bake_subtitle_cards.py` | 从地图 video 步骤读取时间轴 → 生成 `game/assets/video/subtitles/sub_01..10.png`（1600×230）与预览图 |
| `game/assets/video/subtitles/sub_01..10.png` | 烘焙字幕条（底版来自 job `imy5o9otidacd73`，字体为项目已有字体） |
| `game/tools/vol4_mv/subtitle_preview.tscn/.gd` | 工具场景：Movie Maker 录制入场/燃尽帧用于视觉验收（不进内容指纹） |

时间常量：`REVEAL_SECONDS = 0.45`（入场）、`BURN_SECONDS = 0.55`（退场）；字幕条 1600×230，底部居中、距底 54px（1920×1080 逻辑画布）；`res://assets/video/` 归 vol4（`asset_ownership.json` 已声明），无需新增归属。

## 4. 复现 / 验证

1. 重新生成地图（含时间轴）：`node game/tools/mapgen/vol4_trainground.mjs`
2. 重烘字幕条与预览：`D:\Python\python.exe game/tools/vol4_mv/bake_subtitle_cards.py` → `game/assets/video/subtitles/*.png`、`doc/关卡说明/第一次军事演习-下/MV台词字幕预览.png`
3. Godot 导入：`godot --headless --path game --import`
4. 测试：`test_vol4_mv_subtitles.gd`（21 项：时间轴与 MV台词.md 逐条一致、10 张 1600×230 贴图、红名涂黑条像素检查、shader 加载、`state_at` 入场/退场/切条边界、`update_time` 贴图与 uniform、真实场景尾声 `video_requested` 捕获 10 条字幕且首条 16.652s/末条 104.252s）；`test_vol4_click_flow.gd` 也断言 video 请求携带 10 条字幕。
5. 视觉验收（实际渲染）：`godot --path game --write-movie <avi> --fixed-fps 10 --quit-after 40 res://tools/vol4_mv/subtitle_preview.tscn` → 抽帧见 `doc/关卡说明/第一次军事演习-下/MV台词字幕特效预览.png`（入场线扫 → 完整字幕 → 火焰燃尽 → 下一条入场）。本批已录并核对：金线从左向右扫过、线后文字显形；燃尽从右向左以火线推进、烧尽处透明。

## 5. 可调项与边界

- 所有时间轴/台词文字唯一来源 = `doc/关卡说明/第一次军事演习-下/MV台词.md`（改 md → 重跑生成器 + 烘焙脚本即可）。
- 入场/燃尽时长、字幕条尺寸与位置是 `MvSubtitleOverlay` 顶部常量；底版图/文字卡要调风格时改 `bake_subtitle_cards.py` 后重烘。
- 字幕只在视频真实播放时显示；headless 测试与用户跳过视频时不显示（与视频层同生共灭）。
- 视频本身仍为 1280×720 OGV（字幕为 1920×1080 逻辑画布上的矢量级清晰叠加，不受视频清晰度影响）。

---

## 2026-12-27 第二次修正（用户口径）：底版叠在字幕文字本身 + 结束报幕外挂化

### 1. 台词字幕：字形填充底版（不是下方铺横幅）

- 旧版把底版裁成 1600×230 横幅铺在文字下面；用户明确纠正：「要通过底版将底部的字幕本身叠住，也就是字幕的汉字/字幕所占的区域变成底版的颜色，而不是在下面铺一层底版」。
- 新烘焙（`tools/vol4_mv/bake_subtitle_cards.py`）：每行从底版（血锈铁板 + 金色细纹，job imy5o9otidacd73）裁一条同宽高比纹理 → gamma 提亮 + 竖向明暗（保证暗色底版上的可读性）→ 用字形遮罩填进字面；外加暖红金外发光、下偏移投影、深色外描边、右下 5 层暗青铜挤出、内缘高光；`█████` 仍为 5 段暗红黑涂黑条 + 金边。卡片背景透明、无底板；1600×230 尺寸与叠加位置不变。预览：`MV台词字幕预览.png`、`MV台词字幕特效预览.png`（Movie Maker 录屏抽帧）。
- 特效用 shader 不变：`mv_subtitle_fx.gdshader`（reveal/burn/fbm），`MvSubtitleOverlay.state_at/update_time` 时间轴不变（16.652s 起 10 条至 104.252s）。

### 2. 结尾报幕：不压进视频，改运行时外挂层

- 旧版把结尾两屏（Welcome to / Snezhnaya、Lunar-Flare Studios / Presents）合成进 `vol4_mv.ogv` 结尾段；且烘焙时高光叠加过量 + 大理石源偏亮 → 字面洗成近纯白（中心 255,255,254），720p 视频压缩后更看不出纹理。
- 新烘焙（`tools/vol4_mv/bake_ending_cards.py`）：高对比大理石纹 `(arr-186)*2.35+196`、内缘高光 26、外发光 0.30；输出运行时资源 `game/assets/video/ending/card1.png / card2.png`（1920×1080 RGBA）与预览 `MV结尾字幕卡预览.png`；工具源目录同步一份。
- 视频：`vol4_mv.ogv` 结尾段自 104.252s 用 ffmpeg `drawbox` 剪成纯黑（保留开头/分镜画面；ffmpeg libtheora q3，时长 121.63s；106.5s 帧均值 1.0、20s 帧均值 125.4）。`tools/vol4_mv/mv_ending.gd` 只画黑。
- 运行时：新增 `scripts/ui/battle/mv_ending_overlay.gd`（`MvEndingOverlay`）；剧本 vol4_8_epilogue 的 video 动作新增 `ending: { start: 104.252, fade_in: 0.9, fade_out: 0.7, cards: [{texture: card1.png, in: 105.352, out: 111.552}, {texture: card2.png, in: 113.052, out: 121.152}] }`；`StoryActionPort.video_requested(path, skippable, flag, subtitles, ending)` → `StoryVideoPlayer.play(path, skippable, subtitles, ending)`；start 之前不激活（不挡视频），start 之后先画纯黑盖住视频，再按 alpha 淡入/淡出两屏卡（与旧 MV 结尾段逐帧一致）。视频结束/跳过仍走黑幕保持（防 settle_4 闪回）。

### 3. 新增/更新守卫与手动验收

- `test_vol4_mv_subtitles` 23：新增「字幕条目透明无横幅、字形由底版纹理填充（色差像素/亮度标准差）」。
- `test_vol4_mv_ending` 20：ending 数据 / 1920×1080 卡 / 大理石均值·饱和度·暗纹·标准差阈值 / overlay 时间轴边界 / 真实尾声捕获 ending。
- 手动验收：游戏内选 vol4 → 尾声 MV：① 16.6s 起台词字形内部有血锈/金纹色差且无底板横幅；② 104.25s 后黑场出现 Welcome to Snezhnaya（白金色大理石纹清晰）→ 约 111.5s 淡出 → 113.05s 起 Lunar-Flare Studios / Presents → 约 121.15s 淡出；③ 视频结束后黑幕保持到选关，不闪 settle_4 CG；④ 若把 OGV 当普通视频播放，结尾段应为纯黑（报幕只在游戏运行时叠加）。
