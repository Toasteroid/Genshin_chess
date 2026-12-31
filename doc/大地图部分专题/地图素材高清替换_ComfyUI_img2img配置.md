# 地图素材高清替换：ComfyUI img2img + ControlNet 家具视角锁配置

> 日期：2026-12-31
> 目的：家具 N/E/S 正交三视图在 Ark Seedream 参考图模式下反复斜视；改用 **ComfyUI + SDXL + ControlNet Canny + img2img**（旧单视图作 init image + Canny 轮廓锁 + 低 denoise），通过 `game_material` 的 `custom` 后端调用，只允许轮廓内加细节/色系。
> 机器：RTX 3090 24GB / 63GB RAM / D 盘 635GB 空闲；Python 3.10.8；Git 可用。安装位置 `D:\AI\ComfyUI`（不在仓库内）。

## 1. 安装内容（2026-12-31）

- ComfyUI：`git clone --depth 1 https://github.com/comfyanonymous/ComfyUI.git D:\AI\ComfyUI`。
- 虚拟环境：`D:\AI\ComfyUI\.venv`（Python 3.10）。
- PyTorch：`torch 2.11.0+cu128` + `torchvision 0.26.0+cu128` + `torchaudio 2.11.0+cu128`（从 SJTU PyTorch 镜像下载 wheel，`D:\AI\wheels`；PyTorch 官方源/ModelScope 下载较慢，SJTU ~5MB/s）。
- 其余依赖：`requirements.txt`（去掉 torch/torchvision/torchsde 后从阿里云 PyPI 镜像安装）。
- 模型（ModelScope 下载，~24MB/s）：
  - `D:\AI\ComfyUI\models\checkpoints\sd_xl_base_1.0.safetensors`（SDXL base 1.0，6.94GB）。
  - `D:\AI\ComfyUI\models\controlnet\controlnet-canny-sdxl-1.0.safetensors`（xinsir ControlNet Canny SDXL，2.5GB）。
- 启动（后台，不要关闭）：
  ```
  D:\AI\ComfyUI\.venv\Scripts\python.exe D:\AI\ComfyUI\main.py --listen 127.0.0.1 --port 8188 --disable-auto-launch
  ```
  健康检查：`GET http://127.0.0.1:8188/system_stats`。

## 2. game_material 配置（custom 后端）

配置文件：`C:\Users\DELL\.dsh\game-material-master\config.json`；原始备份：`doc/家具波_样张/comfy/config_before_comfy_20261231.json`。

| 键 | 值 |
|---|---|
| `imageProvider` | `custom` |
| `customProtocol` | `comfyui` |
| `customBaseUrl` | `http://127.0.0.1:8188` |
| `customModel` | `sd_xl_base_1.0.safetensors`（仅元数据；checkpoint 由 workflow 固定） |
| `customSize` | `1024x1024` |
| `customDenoising` | `0.72`（img2img 强度；越低越像旧图；v1=0.55 模糊、v3=0.90 丢形） |
| `customSteps` / `customCfgScale` / `customSampler` | `30` / `7.0` / `dpmpp_2m` |
| `customWorkflow` | `doc/家具波_样张/comfy/workflow_img2img_sdxl_controlnet.json` 的 JSON |
| `customNegativePrompt` | 写实/3D/厚涂/像素/斜视/3-4/旋转/改变视角/透视/多视图/标签/文字/背景/阴影等 |
| `keyBackdrop` / `keyColor` | `color` / `#00FF00`（ComfyUI 输出绿幕；job `keying.enabled=true` 自动抠成透明） |
| `customTimeoutMs` | `300000` |

> 注意：`keyBackdrop=transparent` 只支持 Ark Seedream 5.5；custom/ComfyUI 必须用纯色幕布 + 抠像。当前已改为绿幕；切回 Ark 时记得把 `imageProvider=ark`、`keyBackdrop=transparent`。

## 3. Workflow（`workflow_img2img_sdxl_controlnet.json`）

`CheckpointLoaderSimple`（SDXL base）
→ `CLIPTextEncode` 正/负（`{{prompt}}` / `{{negative_prompt}}`）
→ `LoadImage`（`{{image}}` = 旧单视图 init）
→ `ImageScale`（`{{width}}`×`{{height}}` = 1024，lanczos）
→ `Canny`（0.08 / 0.25）→ `ControlNetLoader`（canny SDXL）→ `ControlNetApplyAdvanced`（strength 0.65；v1 曾 0.85）
→ `VAEEncode`（1024 init）→ `KSampler`（seed `{{seed}}` / steps `{{steps}}` / cfg `{{cfg}}` / sampler `dpmpp_2m` + `karras` / denoise `{{denoising}}`）
→ `VAEDecode` → `SaveImage`。

- 占位符由 `game_material` ComfyUI 协议替换；上传的 refs 第一张替换 `{{image}}`。
- 旧单视图 init 先合成在 **#00FF00 绿幕 1024×1024** 上（`init_armchair_{E,S}_green1024.png`），prompt 要求绿幕；输出后插件 `keying` 自动抠像。
- 低 denoise（0.55）+ ControlNet Canny 0.85：旧轮廓/视角锁住，模型只在轮廓内补细节/色系。

## 4. 测试（2026-12-31，已跑通，质量待调）

### 4.1 连接/管线

- ComfyUI 0.50.0 启动成功：`http://127.0.0.1:8188`；`/api/object_info/Canny` 可用（需 `kornia`，已装）；`game_material` 通过 `custom`/`comfyui` 提交、上传 init、轮询、取图、`keying` 自动抠像全链路已跑通。
- 已生成 E 侧视 3 次（`reviewMode=manual`，无自动重试），job：`imybmk4xm454ca4`（v1）、`imybmnxb523a932`（v2）、`imybmojk307bfb9`（v3）；产物 `armchair_E_img2img_raw.png`（v1）、`armchair_E_img2img_v2.png`、`armchair_E_img2img_v3.png`。
- 抠像：`keying.enabled=true` 自动把绿幕抠成透明；`backgroundFraction` 0.47–0.52；四角透明。

### 4.2 结果与问题

- **v1（denoise 0.55 / ControlNet 0.85）**：E 侧视**视角正确锁住**（背靠左、坐垫右；无 3/4），但几乎只是旧图放大——**没有手绘细节**，偏模糊。
- **v2（denoise 0.72 / ControlNet 0.65，加细节/锐利负向）**：视角仍锁住，细节略增但**仍明显模糊**；SDXL base 在低 denoise + 32×32 旧图上加不出布纹/木纹/水彩质感。
- **v3（denoise 0.90 / ControlNet 0.55）**：**失去椅子**，模型跑成瓶状物——denoise 过高 + ControlNet 偏弱，说明“锁视角”和“加细节”在 SDXL base 上很难同时满足。
- 结论：**管线已配置成功**（这是关键）；但 **SDXL base 1.0 不适合做这套手绘家具重绘**。需要：
  1. 换更强的**插画向 SDXL checkpoint**（如 DreamShaper XL / Juggernaut XL，~6.9GB）；和/或
  2. 改用 **ControlNet Lineart / SoftEdge / Depth**（比 Canny 更适合“旧图轮廓 + 重新绘制材质”）；和/或
  3. 换 SD1.5 水彩/插画模型 + 对应 ControlNet（体积小、风格更稳）；
  4. 调 denoise/CN 权重需要在 0.7–0.8 / 0.7–0.8 之间；当前 base 模型即使调参也难出好质感。
- **当前未达到“可替换 B5 样张”的质量**；已停止继续生成，不再盲试。E 侧视仅证明管线/视角锁可行；S 前视未测（等换模型后再测）。
- 注意：ComfyUI 启动日志提示 PyTorch CUDA 12.8 < 13.0「性能会较差」；RTX 3090 实际 1024×1024 / 30 steps 单张约 50–70s（含首次模型加载）；可后续换 cu130 版 PyTorch。

## 5. 回滚

- 恢复 `config.json` 备份 → 回到 `imageProvider=ark`、`keyBackdrop=transparent`。
- 停 ComfyUI 进程即可；安装目录 `D:\AI\ComfyUI` 可保留或删除。
- 本配置不改仓库运行时代码/数据；仅本地工具与 `game_material` 配置。


## 6. 后续结论（2026-12-31）

- 本地 ComfyUI + SDXL/Animagine 路线验证后**放弃**：v1–v5（base）锁形但模糊/丢形；Animagine 锁形但卡通木块感、绿幕溢色；达不到可交付手绘家具。`game_material` 配置已恢复为 Ark 备份。
- 改走 MiniMax-H3-Image 图片编辑：6 次调用全部成功（armchair/crate N/E/S），见 `地图素材高清替换_MiniMax家具视图_记录.md`。
- 本机 ComfyUI 安装保留（`D:\AI\ComfyUI`、`start_comfy.ps1`/`stop_comfy.ps1`），作为备用；当前未运行也无妨。
