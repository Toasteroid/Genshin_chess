# 地图素材高清替换：MiniMax H3-Image 家具 N/E/S 视图验证记录

> 日期：2026-12-31
> 结论：**本地 SDXL/ComfyUI 路线放弃；MiniMax-H3-Image 图片编辑路线验证成功**：armchair、crate、diningchair、shelf 各 N/E/S 三视图，**12 次调用全部一次成功、无重试**；视角/轮廓锁定正确、手绘质感明显好于本地模型；多格家具（shelf 2×1 / 1×2）整图生成+切片也验证通过。当前**未接入、未提交**，待用户授权后批量。

## 1. 为什么放弃本地 ComfyUI/SDXL

- 已装好 ComfyUI 0.50 + torch 2.11 cu128 + SDXL base + ControlNet Canny + Animagine XL 3.1，`game_material` custom 全链路跑通（img2img + ControlNet + 绿幕 + 自动抠像）。
- 但实测：
  - SDXL base + 低 denoise：视角锁住但只是旧图放大、模糊无细节；中 denoise 仍模糊；高 denoise（0.82–0.90）丢椅子/跑成瓶状物（中文 prompt 也不行；改英文后仍在椅子/瓶之间漂移）。
  - Animagine XL 3.1：能锁形，但出木质切块/卡通感，缺布艺/木纹细节；绿幕还带来绿色溢色。
  - 本地 3090 单张 1024×1024、30 steps 约 50–190s；反复调参仍达不到可交付手绘家具质量。
- 已恢复 `game_material` 配置为原始 Ark 备份（`doc/家具波_样张/comfy/config_before_comfy_20261231.json`）；ComfyUI 安装与启动/停止脚本保留在 `D:\AI\ComfyUI`、`D:\AI\start_comfy.ps1`/`stop_comfy.ps1`，仅作备用。

## 2. MiniMax H3-Image 图片编辑

- 接口：`POST https://api.minimaxi.com/v1/images/edits`；`model: MiniMax-H3-Image`；`prompt` + `images: [{image_url: "data:image/png;base64,..."}]`；`size: 1024x1024`；`response_format: b64_json`。
- 官方限制（文档）：1–16 张参考图；不支持 mask 局部编辑、不支持透明背景；同步接口、最长 600s、非幂等；返回 `revised_prompt`。
- 做法：把旧单视图（`armchair_back/side/front`、`crate_a_r0`）放大到 1024 并合成在纯绿幕 `#00FF00` 上；prompt 严格锁定“镜头方位/正交/约 45°/无 3/4/外轮廓/比例/部件位置；只在轮廓内加手绘水彩细节/布纹/缝线/木纹/霜白”；输出绿幕后本地绿幕抠像（与 P2/P3 的 `keyGreen` 同口径）。
- 调用：armchair 3 + crate 3 + diningchair 3 + shelf 3 = **12 次**，全部一次成功，无重试（用户允许失败重试 2 次；实际未用）；未走 `game_material`（插件目前只有 MiniMax 视频，无图片后端）。

## 3. 结果

### armchair（整套 N/E/S，成功）

- N 后视、E 右侧视、S 前视全部视角正确；靠背/两翼对称、侧面正对、正面正对；无 3/4、无文字/标签。
- 手绘质感：钢笔淡彩 + 水彩铺色 + 细线，布艺织纹/缝线/木脚/霜白清楚；比旧图细节大幅提升。
- 审核板：`doc/家具波_样张/minimax/review_armchair_NES.jpg`；透明 PNG：`armchair_{N,E,S}_keyed_1024.png`；原图：`armchair_{N,E,S}_raw_1024.jpg`。
- 透明占比：N 36.1%、E 45.7%、S 28.2%（S 正面体积大）。

### crate_a（整套 N/E/S，成功但为平面立面）

- N/E/S 都是正对单面的正交立面（无 3/4、无斜视）；S 带底座/铁箍，E 右侧板，N 背面木板；材质/铁件/霜白与旧 r0 同系。
- **差异**：没有 45° 顶盖窄条（旧 r0 是平面图，MiniMax 保留平面）；若必须带顶条需再调提示词/参考。
- 审核板：`doc/家具波_样张/minimax/review_crate_NES.jpg`；透明 PNG：`crate_{N,E,S}_keyed_1024.png`。

### diningchair（整套 N/E/S，成功）

- 无扶手椭圆靠背餐椅：N 后视（拱形靠背背面+坐垫背面）、E 右侧视（靠背弧线+座面）、S 前视（正面椭圆软包座面+靠背）；全部视角正确、无 3/4。
- 审核板：`review_diningchair_NES.jpg`；透明图：`diningchair_{N,E,S}_keyed_1024.png`。

### shelf（多格家具，整套 N/E/S，成功）

- 2×1 / 1×2 书架：N 后视 2048×1024（两格宽）、E 右侧视 1024×2048（两格高）、S 前视 2048×1024（两格宽）；整图生成后切回 1024×1024 单元（`shelf_{N,S}_r0c{0,1}_keyed_1024.png`、`shelf_E_r{0,1}c0_keyed_1024.png`）。
- 审核板：`review_shelf_NES.jpg`；内容为木架+书本+摆件，风格与 armchair 一致；验证了“整家具对象”多格路线可行。
- 接入时：2×1 的 N/S 运行时 512×256（两格 256 宽）、E 256×512；切片/清单规则待定。

### 风格观察（待用户定）

- MiniMax 输出更偏**钢笔淡彩/清晰线稿**，P2 植被是**柔光水彩/低对比**；两者都可归“手绘”，但质感不完全一样。
- 若用户要更接近 P2：可把提示词改成“soft watercolor washes, no hard ink outline, low contrast, no specular highlights”，并压白/压高光再试 1 套（armchair）。
- crate 平面立面是否接受、或要 45° 顶条，也请一并定。

## 4. 下一步（待确认）

1. 用户确认 MiniMax 这套画风/视角（armchair、crate、diningchair、shelf 四套样张已出；待授权自动批量）。
2. 盘点 B5 top 20 → 整家具对象清单（同对象多件/多向合并：床、架、水草、餐椅、木箱、桶、烛台、桌、罐、靶、植物等）；每对象 N/E/S 三视图；多格家具的整图/切片规则。
3. 批量 MiniMax（每对象 3 视图；armchair/crate 样张计入）；并发受 API 限流；自动门禁（尺寸/透明/键控/单面视角人工抽检）+ 对比板。
4. 通过后接入/测试/commit + push；`game_material` 无 MiniMax 图片后端，批量用本地脚本直调 API（记录 request_id/revised_prompt），或另做插件后端。
