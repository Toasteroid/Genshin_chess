# REGRESSIONS — 当前生效的坑（精简版）

> 完整账本（2026-11-24 起每起报障的根因/引入/守卫）见 `doc/文档历史/20281129_2227_详细/REGRESSIONS.md`。
> 这里只留**今天仍会踩**的条目；修过的、只影响已删模块的都不在。

## 一、流程与命令

- **全量回归只走并行脚本** `run_all_tests.ps1`；串行循环 + 没退出的 Godot 进程会把 17s 拖到 200s+ 并吞输出。
  跑前后数进程，wall>60s 先查泄漏。
- **headless 的 parse error 常表现为“进程不退出”**：看到 hang 先怀疑编译错误，再怀疑死循环。
- `cd game` 后不能再传 `--path game`（会 Invalid project path）；命令统一在仓库根、`--path game`。
- PowerShell 里不要内联复杂 JS/JSON（引号转义会吃掉内容）；写临时 `.mjs` 跑完删。
- 改到 `battle.tscn`/`battle_scene.gd` 这类被大量套件实例化的生产脚本，先跑一个真场景单套件再全量。

## 二、Godot / UI

- `Control.set_anchors_preset(PRESET_FULL_RECT)` **只设 anchors 会把 size 归零**（对话框曾被挤成竖线）；
  一律 `set_anchors_and_offsets_preset`。
- 异形边框（`chat_frame` 493×293）必须九宫格（角 36），直接拉伸角会变形。
- `TextureRect` 的 `minimum_size` 会把 size 夹回贴图尺寸；放大背景要 `EXPAND_IGNORE_SIZE`。
- 4:3 下背景要 cover 填充（只按宽度算会露黑边）。
- 剧情大图先烘培（去白底/裁内容/≤1400px）再进场景；原始 6000×3000 会吃爆显存。
- typed 对象上不存在的成员只报 warning（`UnitState.max_ap` 曾一直没报错，运行才炸）。
- 对话 UI 里 `say` 是阻塞动作，靠 `world.dialogue_busy()`；纯对话场景要自己 `runner.tick(delta)`。

## 三、数据与关卡

- **新增武器只放 JSON 不够**：必须登记 `data/weapons/_index.json`（曾报「武器不存在：standard_pistol」）。
- 单文件关卡判定：只有带 `layers`/`size` 的文件才当地图；旧 `skirmish_3v3` 不能被当 0×0 地图。
- 波次单位是模板、不写 `unit_id`（每波从 1 编号会撞初始单位）。
- 友军**不进波次数据**（会被「敌人锚点都在左上角」守卫当敌人）；由剧本 `spawn_unit`。
- 关掉常规胜负（`victory_enabled`）会让「三波清空→判胜」的 await 永久挂起；要用数据开关 `script.victory`。
- 第三波撤场后波次系统会继续刷下一波（撤场 = 清空当前波）；演出关不要依赖“撤场=不再刷”。
- `cell_reached` 别直接指门格（关门地形不可站），用 radius 1 站门口相邻格。
- 编辑器挪家具/椅子：落点必须校验**墙层 + 地面材质**（曾把 4 把椅子挪进墙里）；工具先 `--dry`。

## 四、编辑器 / 地图

- 门朝向唯一来源 `door_orient.mjs`（奇数=竖门）；导入必须恢复 `door_rotations`，导出前跑 `normalizeDoors()`。
- 地面贴图不能取模（`(x+3y)%4==0` 是 45° 斜线）；用二维值噪声成块。
- 家具朝向：`_back` 朝北、`_front` 朝南、`_side` 只朝东；不能朝西的椅子靠镜像位解决。
- Ctrl+C 复制要按当前工具图层取对象（曾永远复制地皮）；镜像全链路 `flip_x/flip_y`。
- 整图家具按原图尺寸铺格，sync 会合并 `new_furniture_catalog.json`，别只扫家具目录。

## 五、工作流

- 用户报障先复现再修，入账本（现象/根因/引入 commit/守卫）；修完给断言输出。
- 改用户资产（地图/素材）前先 dry-run 把 diff 给用户看。
