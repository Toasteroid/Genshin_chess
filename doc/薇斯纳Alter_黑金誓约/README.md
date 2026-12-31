# 薇斯纳 Alter · 黑金誓约（图鉴立绘接入记录）

> 状态：**已接入**（2026-12-31 用户审核通过并授权「整个替换，保留原图作为备份」；透明徽章 v2 已整张替换图鉴立绘；头像/Head 不动；原图已备份；见文末 v3 接入记录）。

- 概念：**黑金·第七近卫军的誓约**（纹章式背景，用户 2026-12-31 选定）。
- 生成：`game_material` image，job `imybd4xon5d6a1f`，1 张（count=1，2K 自定义 `1792×2400`，manual，未重试）；提示词见 `prompt.txt`；背景为**纯背景**，不含主角。
- 背景原图：`bg_raw.png`（1792×2400 RGBA；外沿有透明像素 + 生成自带的细金边）；`bg_clean.png`：透明外沿填深黑、内缩 18px 裁切后缩放回 1792×2400。
- 立绘：使用现有 `game/assets/ui/avatar/full_pic_in_scenerio/enemy/Vesna_Alter.png`（1792×2400 RGBA，sha `3208b849d93f5bb63e2709de6ba52b6dd9b328a2d0f539aef6735d0efd165ce9`，**未改色、未裁切、未重绘**）。
- 合成：本地 Pillow 把原立绘 alpha 叠到生成背景上（只做预览；新美术只有管线生成的背景）；`preview_v1.jpg` / `preview_v1.png`（1792×2400）。
- 审核入口：http://localhost/?dsh-gmm=1&module=image&job=imybd4xon5d6a1f
- 背景/预览 sha：bg_raw `d138dda73a63854695183183e344d8b9393af4b9e015c0671767d1d65e47e5b6`；bg_clean `e79d6dd75016ea18a53da7706cf63f38da675bf483c11e3db4596465fab91c85`；preview `5430edca3292d323bf3f7191b40162092726968915ef7b38d2675fceb1590512`。
- 观感要点：VII 七芒星/星盘/月桂/金翼/黑色军旗（暗红衬里）/风暴丝带/黑金近卫剪影/金尘余烬+少量雪；黑金为主。生成图自带一圈细金边（原提示词要求无边框，模型仍加了装饰边）；若用户不要，可零成本裁切，不必重新生成。
- 下一步（等用户审核）：若通过，再决定接入方式（替换 `Vesna_Alter.png` 或另存 `Vesna_Alter_bg`/分层背景；保留头像/Head 与其他使用点不变；补 catalog/provenance/测试后再提交）；当前未改任何游戏运行时文件。


## v2 · 透明底徽章版（2026-12-31，用户要求可进图鉴）

- 新增生成：job `imybda23w3a4632`（`Vesna_Alter_黑金誓约_透明徽章_v2`，1 张，count=1，1792×2400，19.6s，manual，未重试）；提示词 `prompt_transparent.txt`。
- 背景：**透明底**竖向椭圆/拱形黑金纹章徽章（VII 七芒星/星盘/月桂/金羽 + 黑金军旗/暗红衬里 + 风暴丝带 + 左右下角黑金近卫剪影 + 金尘/余烬/雪粒）；徽章之外 alpha=0，无矩形底/无外框/无白边；`bg_transparent_raw.png` → `bg_transparent_clean.png`（仅把 alpha=0 的 RGB 清零）。
- 合成：原 `Vesna_Alter.png`（未改）alpha 叠在透明徽章上 → `preview_transparent.png`（1792×2400 RGBA；alpha 0–255；透明占比约 0.391；四角 alpha=0；bbox (45, 0, 1715, 2400)）。
- 审阅：`preview_transparent_on_dark.jpg`（深底看透明效果）、`preview_codex.jpg`（用 `ui_bg_codex.png` + `ui_codex_stage.png` 按 560×480 立绘区模拟的图鉴页效果，非真实游戏截图）。
- 审核入口：http://localhost/?dsh-gmm=1&module=image&job=imybda23w3a4632
- sha：bg_transparent_raw `e6497b7447b75666db9fe30f84101eb6719da3b39be5918c66d78e07be9fb375`；bg_transparent_clean `408e3746b18c332e463ce6e6935510fac913cefd2f1fc789fa44eefa5c4ee6ec`；preview_transparent `2a5d2e11156371a6d864cfc3a74d6ead0c1003f33015a92e38bed359e16f82ce`。
- 当前仍未接入游戏、未 approve、未提交；待用户审核 v2 透明版。

## v3 · 接入（2026-12-31，用户「同意。允许接入。」＋「整个替换，保留原图作为备份。」）

- **替换**：`game/assets/ui/avatar/full_pic_in_scenerio/enemy/Vesna_Alter.png` 已整张替换为 `preview_transparent.png`（原立绘 + 透明黑金徽章；1792×2400 RGBA；sha `2a5d2e11156371a6d864cfc3a74d6ead0c1003f33015a92e38bed359e16f82ce`）；图鉴 `CodexStage._cropped_art` 仍按 alpha 裁边后放入 560×480 立绘区。
- **原图备份**（sha `3208b849d93f5bb63e2709de6ba52b6dd9b328a2d0f539aef6735d0efd165ce9`）：
  - `_rollback/Vesna_Alter_original_20261231.png`（本地回滚备份，gitignored）；
  - `doc/薇斯纳Alter_黑金誓约/Vesna_Alter_original.png`（随文档入库的备份）。
- **不动**：`Vesna_Alter_head.png`、`avatar_pic/Vesna_Alter.png`、`avatar_circle/Vesna_Alter.png`、玩家 `Vesna-strike` 均未改；`avatar_heads.json` 未改。
- **守卫**：`test_vesna_alter_assets.gd` 新增「图鉴立绘 = 黑金誓约透明徽章合成版（1792×2400、四角透明、sha 2a5d…；原立绘已备份）」；`test_vesna_alter_assets` 13/0、`test_codex_page` 49/0（18 条目真实点击）、`test_volume_fingerprints` 25/0（指纹不变）。
- **全量回归**：`run_all_tests.ps1` **356 套件 / 12,098 断言 / 0 失败 / WALL 122.2s**（ARCH_GUARD / FRESH_GUARD / COMMIT_GUARD=PASS，SMOKE_EXIT=0）。
- **回滚**：`Copy-Item _rollback/Vesna_Alter_original_20261231.png game/assets/ui/avatar/full_pic_in_scenerio/enemy/Vesna_Alter.png`，或 `Copy-Item doc/薇斯纳Alter_黑金誓约/Vesna_Alter_original.png ...`，然后 `--import`；或 Git revert 接入提交。
- **生成记录**：背景候选 job `imybda23w3a4632`（透明徽章 v2，1 张，未重试，manual）；v1 不透明预览 job `imybd4xon5d6a1f` 仅作方案留档，未接入。
