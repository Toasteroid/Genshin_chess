# -*- coding: utf-8 -*-
"""头像自动裁切：头部检测 -> 统一构图裁切 -> 512×512 avatar_pic / avatar_circle。

背景（2026-12-27 用户报障）：
  旧头像从立绘固定顶部裁 680×680（或从全身图固定顶部截取），对“头不在顶部正中”的角色
  （如枪举过头顶的 fatui_mutant、持盾的 fatui_towerguard、宽幅立绘里人物很小的 Linnea 等）
  会裁到躯干/武器或切掉头顶，导致图鉴、行动轴、HUD 头像歪斜/缺头。

算法（详见 doc/头像自动裁切_头部检测方案与记录.md）：
  1) 主检测：YOLOv11n 动漫头部检测模型（Library-Mutsumi/anime_head_detection v2.0_n_yv11，ONNX）
     输出完整头部框（含头发/帽子/头盔，类别 head）。
  2) 兜底：OpenCV YuNet 人脸多尺度（640/900/1280 + 上半区先验，外扩成头部框）；
     用于半写实画风/模型漏检的面部。
  2.5) 人工复核覆盖（最后手段）：仅当全部检测器失败/误检时，在 MANUAL_OVERRIDES 登记
     源图头部框 + 复核备注（当前仅 fatui_mutant：装甲恶魔头盔 + 举枪，检测器均误检）。
  3) 再兜底：lbpcascade_animeface Haar 级联（动漫正脸）→ 外扩成头部框（YuNet 采用 640/900/1280 多尺度 + 头部先验，避免枪口/反光被误判为脸）。
  4) 最后兜底：alpha 轮廓形态学开运算 + 最大连通域顶部（无脸头盔/机甲等）。
  任何一步失败都会打印原因并以非零码退出，不静默使用错误裁切。

统一构图（保证所有使用处都成立）：
  - 输出 512×512；头部框（检测所得完整头部）在输出中：
      top = 10% 高度，head_height = 48% 高度，head_width ≤ 58%，水平中心 = 50%。
    这样：
      · HeroPortrait（圆/方/菱形内窗）头部居中可见；
      · 图鉴/剧情圆形头像（avatar_circle）头部居中偏上、下方留肩；
      · TurnOrderBar 顶部 62% 横条裁切（HEAD_CROP_HEIGHT_RATIO=0.62）完整包含整个头部（10%~58%）。
  - 源图越界处以透明像素补齐；缩放用预乘 alpha 的 Lanczos，避免黑/白边。

用法（需要 python 含 opencv-python、onnxruntime、numpy、Pillow；本机 D:\Python\python.exe）：
  D:\Python\python.exe game/tools/avatar_head_crop.py              # 预览：输出到临时目录，不改资产
  D:\Python\python.exe game/tools/avatar_head_crop.py --apply      # 写入资产 + avatar_heads.json（先备份旧头像到 _vendor）
可选参数：--model-dir <dir>（默认 _vendor/avatar_head_models，缺失自动下载并校验 SHA256）
          --preview <png>（修正前后对比 sheet，默认 doc/头像自动裁切_修正前后对比.png，仅 --apply 时写）
          --temp-dir <dir>（预览输出目录）
"""
import argparse, hashlib, json, os, shutil, sys, urllib.request
from io import BytesIO
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # D:/Genshin_chess
GAME = os.path.join(ROOT, "game")
AVATAR = os.path.join(GAME, "assets", "ui", "avatar")
SRC_DIR = os.path.join(AVATAR, "full_pic_in_scenerio")
PIC_DIR = os.path.join(AVATAR, "avatar_pic")
CIRCLE_DIR = os.path.join(AVATAR, "avatar_circle")
META_PATH = os.path.join(GAME, "data", "ui", "avatar_heads.json")
BACKUP_DIR = os.path.join(ROOT, "_vendor", "avatar_before_head_crop")
DEFAULT_MODEL_DIR = os.path.join(ROOT, "_vendor", "avatar_head_models")
DEFAULT_PREVIEW = os.path.join(ROOT, "doc", "头像自动裁切_修正前后对比.png")

OUT_SIZE = 512
# 保持既有契约：部分早期头像为 256×256（test_ui_battle_hero_portrait 等守卫锁定），其余为 512×512。
PIC_SIZE_OVERRIDES = {"Anisya": 256, "Layla-shield": 256, "Linnea-support": 256, "Maxim": 256,
    "Nicole-shield": 256, "Sandrone-strike": 256, "Vesna-strike": 256, "Vodyanitsa-support": 256}
CIRCLE_SIZE_OVERRIDES = {"Layla-shield": 256, "Linnea-support": 256, "Nicole-shield": 256,
    "Sandrone-strike": 256, "Vesna-strike": 256, "Vodyanitsa-support": 256}


def pic_size(key):
    return int(PIC_SIZE_OVERRIDES.get(key, OUT_SIZE))


def circle_size(key):
    return int(CIRCLE_SIZE_OVERRIDES.get(key, OUT_SIZE))
COMPOSITION = {"center_x": 0.50, "head_top": 0.10, "head_height": 0.48, "head_width_max": 0.58, "action_axis_crop_ratio": 0.62}
CIRCLE_COMPOSITION = {"center_x": 0.50, "head_center_y": 0.49, "head_height": 0.68, "head_width_max": 0.66}

MODELS = {
    "head_yolo": {
        "file": "head_detect_v2.0_n_yv11.onnx",
        "sha256": "687139561504725ba838b3913a90e2c515d412e6edc3a14e2fac1907dfa4ff7d",
        "urls": [
            "https://huggingface.co/Library-Mutsumi/anime_head_detection/resolve/main/head_detect_v2.0_n_yv11/model.onnx",
            "https://hf-mirror.com/Library-Mutsumi/anime_head_detection/resolve/main/head_detect_v2.0_n_yv11/model.onnx",
        ],
    },
    "yunet": {
        "file": "face_detection_yunet_2023mar.onnx",
        "sha256": "8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4",
        "urls": [
            "https://media.githubusercontent.com/media/opencv/opencv_zoo/main/models/face_detection_yunet/face_detection_yunet_2023mar.onnx",
        ],
    },
    "anime_cascade": {
        "file": "lbpcascade_animeface.xml",
        "sha256": "9376d30ac38db6bda2a68b88b3b76bbd7e6aa33af47f7f5c76bc88ca75f1ce30",
        "urls": ["https://raw.githubusercontent.com/nagadomi/lbpcascade_animeface/master/lbpcascade_animeface.xml"],
    },
}

# avatar_pic 输出名 -> 源立绘（相对 full_pic_in_scenerio）
PIC_SOURCES = {
    # 假人（training_dummy / vol4_training_dummy*）与 alyosha / fae_survivor 单位配置用的是 "Alyosha"；
    # vol1/vol2 地图内联条目与旧名用 "Alyosha-strike"（同一个源立绘：阿廖莎）。
    "Alyosha": "npc/npc_Alyosha_Lindbeck_V.png",
    "Alyosha-strike": "npc/npc_Alyosha_Lindbeck_V.png",
    "Anisya": "npc/npc_Anisya_Gorbunov_IV.png",
    # vol4 三名新民兵（Jeremia / Semion / Yevgeniya）：HUD 大头像 + 行动轴横版头像使用 avatar_pic。
    "Jeremia": "npc/npc_Jeremia_Chernienko_IV.png",
    "Semion": "npc/npc_Semion_Eghove_XIII.png",
    "Yevgeniya": "npc/npc_Yevgeniya_Shalaev_IX.png",
    "Layla-shield": "Layla-shield.png",
    "Linnea-support": "Linnea-support.png",
    "Maxim": "npc/npc_Maxim_Kozyrev_X.png",
    "Nicole-shield": "Nicole-shield.png",
    "Prasatige-shield": "npc/npc_Prasatige_Novia_VI.png",
    "Sandrone-strike": "Sandrone-strike.png",
    "Vesna-strike": "Vesna-strike.png",
    "Visage-strike": "npc/npc_Visage_Petrov_III.png",
    "Vodyanitsa-support": "Vodyanitsa-support.png",
    "fatui_7thguard_arsonist": "enemy/fatui_7thguard_arsonist.png",
    "fatui_7thguard_captain": "enemy/fatui_7thguard_captain.png",
    "fatui_blizzard_artillery": "enemy/fatui_blizzard_artillery.png",
    "fatui_ghost": "enemy/fatui_ghost.png",
    "fatui_guerrilla": "enemy/fatui_guerrilla.png",
    "fatui_line_infantry": "enemy/fatui_line_infantry.png",
    "fatui_mutant": "enemy/fatui_mutant.png",
    "fatui_towerguard": "enemy/fatui_towerguard.png",
    # vol5 新敌人（用户 2026-12-30：(3) 图鉴缺新敌人条目）：从各自立绘自动裁头 → avatar_pic / avatar_circle
    "fatui_biochemicals": "enemy/fatui_biochemicals.png",
    "fatui_commander": "enemy/fatui_commander.png",
    "fatui_commissar": "enemy/fatui_commissar.png",
    "fatui_houndtrainer": "enemy/fatui_houndtrainer.png",
    "fatui_meteorology": "enemy/fatui_meteorology.png",
    "fatui_psychics": "enemy/fatui_psychics.png",
    # 战犬哈士奇（用户 2026-12-30 审核通过 game_material job imy9np4w74601fb → enemy/fatui_husky.png）
    "fatui_husky": "enemy/fatui_husky.png",
    # 薇斯纳 Alter（BOSS，用户 2026-12-30 审核通过 game_material job imy9ou28ab52803 头肩像 → enemy/Vesna_Alter_head.png，已去绿幕残色）
    "Vesna_Alter": "enemy/Vesna_Alter_head.png",
}
# avatar_circle 输出名 -> 源（"pic" 表示由新 avatar_pic 烘培；否则为 NPC 立绘相对路径）
CIRCLE_SOURCES = {
    "Alyosha": "npc/npc_Alyosha_Lindbeck_V.png",
    # 旧键 Alyosha-strike（vol1/vol2 地图内联条目）同样补齐圆头像，保证两种头像都有配置。
    "Alyosha-strike": "pic",
    "Anisya": "npc/npc_Anisya_Gorbunov_IV.png",
    "Jeremia": "npc/npc_Jeremia_Chernienko_IV.png",
    "Maxim": "npc/npc_Maxim_Kozyrev_X.png",
    "Prasatige": "npc/npc_Prasatige_Novia_VI.png",
    "Semion": "npc/npc_Semion_Eghove_XIII.png",
    "Visage": "npc/npc_Visage_Petrov_III.png",
    "Yevgeniya": "npc/npc_Yevgeniya_Shalaev_IX.png",
    "Layla-shield": "pic", "Linnea-support": "pic", "Nicole-shield": "pic",
    "Prasatige-shield": "pic", "Sandrone-strike": "pic", "Vesna-strike": "pic",
    "Visage-strike": "pic", "Vodyanitsa-support": "pic",
    "fatui_7thguard_arsonist": "pic", "fatui_7thguard_captain": "pic",
    "fatui_blizzard_artillery": "pic", "fatui_ghost": "pic",
    "fatui_guerrilla": "pic", "fatui_line_infantry": "pic",
    "fatui_mutant": "pic", "fatui_towerguard": "pic",
    "fatui_biochemicals": "pic", "fatui_commander": "pic", "fatui_commissar": "pic",
    "fatui_houndtrainer": "pic", "fatui_meteorology": "pic", "fatui_psychics": "pic",
    "fatui_husky": "pic",
    "Vesna_Alter": "pic",
}

# 人工复核覆盖（最后手段，仅当所有检测器都失败/误检时使用；必须记录 bbox 来源与复核备注）。
# fatui_mutant（变异体）：红色恶魔头盔 + 举过头的巨型枪管——YOLOv11n（n/s 两档）、YuNet 多尺度、
# lbpcascade 与 alpha 轮廓都会漏检或误检（YuNet 把右侧毛领当脸；YOLO 无输出；alpha 顶部是枪口）。
# 2026-12-27 重新按源图 1792×2400 目视复核：头部（含头冠/双角与下颌）约 x825..1085, y370..710。
MANUAL_OVERRIDES = {
    "enemy/fatui_mutant.png": {
        "bbox": [825.0, 370.0, 260.0, 340.0],
        "note": "人工目视复核：YOLO(n/s)/YuNet/级联/alpha 均误检（枪管/毛领），按源图 1792×2400 标注头盔含角与下颌范围",
    },
}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_models(model_dir):
    os.makedirs(model_dir, exist_ok=True)
    paths = {}
    for key, spec in MODELS.items():
        path = os.path.join(model_dir, spec["file"])
        ok = os.path.exists(path) and sha256_file(path) == spec["sha256"]
        if not ok:
            last = None
            for url in spec["urls"]:
                try:
                    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                    data = urllib.request.urlopen(req, timeout=120).read()
                    if sha256_file_bytes(data) != spec["sha256"]:
                        last = "sha256 mismatch from " + url
                        continue
                    with open(path, "wb") as f:
                        f.write(data)
                    ok = True
                    break
                except Exception as exc:  # noqa
                    last = "%s: %s" % (type(exc).__name__, exc)
            if not ok:
                raise RuntimeError("模型下载失败 %s（%s）；可手动放到 %s" % (spec["file"], last, model_dir))
        paths[key] = path
    return paths


def sha256_file_bytes(data):
    return hashlib.sha256(data).hexdigest()


class HeadDetector:
    def __init__(self, models):
        import cv2, onnxruntime as ort
        self.cv2 = cv2
        self.sess = ort.InferenceSession(models["head_yolo"], providers=["CPUExecutionProvider"])
        self.inp = self.sess.get_inputs()[0]
        self.yunet_path = models["yunet"]
        self.anime = cv2.CascadeClassifier(models["anime_cascade"])
        if self.anime.empty():
            print("[warn] lbpcascade_animeface 加载失败，将跳过该兜底")

    def load_rgb(self, path):
        # 检测输入用原图 RGB（忽略 alpha，与检测器训练/验证口径一致；透明区 RGB 残留不参与构图）；
        # alpha 仅用于无脸兜底与最终裁切。
        img = Image.open(path).convert("RGBA")
        arr = np.asarray(img).astype(np.float32) / 255.0
        rgb = arr[..., :3].copy()
        return img, rgb, arr[..., 3]

    def yolo_heads(self, rgb, threshold):
        cv2 = self.cv2
        h, w = rgb.shape[:2]
        size = 640
        r = min(size / w, size / h)
        nw, nh = int(round(w * r)), int(round(h * r))
        bgr = cv2.cvtColor((rgb * 255.0).astype(np.uint8), cv2.COLOR_RGB2BGR)
        res = cv2.resize(bgr, (nw, nh), interpolation=cv2.INTER_AREA if r < 1 else cv2.INTER_LINEAR)
        canvas = np.full((size, size, 3), 114, dtype=np.uint8)
        dx, dy = (size - nw) // 2, (size - nh) // 2
        canvas[dy:dy + nh, dx:dx + nw] = res
        x = canvas[:, :, ::-1].astype(np.float32) / 255.0
        x = np.transpose(x, (2, 0, 1))[None]
        out = self.sess.run(None, {self.inp.name: x})[0]
        pred = np.squeeze(out, 0)
        if pred.shape[0] < pred.shape[1]:
            pred = pred.T
        dets = []
        for row in pred:
            conf = float(row[4]) * (float(row[5]) if row.shape[0] > 5 else 1.0)
            if conf < threshold:
                continue
            cx, cy, bw, bh = [float(v) for v in row[:4]]
            dets.append([(cx - bw / 2 - dx) / r, (cy - bh / 2 - dy) / r, bw / r, bh / r, conf])
        return nms(dets)

    def yunet_faces(self, rgb, threshold=0.5):
        """多尺度 YuNet：大尺度容易把发光枪口/护甲反光当脸（fatui_7thguard_arsonist 事故），
        因此汇总 640/900/1280 三档并按「头部先验」（中心在画面上半区、靠中轴）筛选，再用置信度排序。"""
        cv2 = self.cv2
        h, w = rgb.shape[:2]
        raw = []
        for maxside in (640, 900, 1280):
            scale = min(1.0, maxside / max(h, w))
            sw, sh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
            small = cv2.resize((rgb * 255.0).astype(np.uint8), (sw, sh), interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_LINEAR)
            bgr = cv2.cvtColor(small, cv2.COLOR_RGB2BGR)
            det = cv2.FaceDetectorYN_create(self.yunet_path, "", (sw, sh), threshold, 0.3, 5000)
            ok, faces = det.detect(bgr)
            if faces is None:
                continue
            for face in faces:
                x, y, fw, fh = [float(v) / scale for v in face[:4]]
                raw.append([x, y, fw, fh, float(face[-1])])
        # 去掉跨尺度重复（同位置保留高分）
        raw.sort(key=lambda d: -d[4])
        dedup = []
        for d in raw:
            dup = False
            for k in dedup:
                ix = max(0.0, min(d[0] + d[2], k[0] + k[2]) - max(d[0], k[0]))
                iy = max(0.0, min(d[1] + d[3], k[1] + k[3]) - max(d[1], k[1]))
                inter = ix * iy
                if inter / max(1e-6, d[2] * d[3] + k[2] * k[3] - inter) > 0.4:
                    dup = True
                    break
            if not dup:
                dedup.append(d)
        # 头部先验：人脸中心必须在上半区（<0.55H）且水平不出画面中段太远
        kept = []
        for d in dedup:
            cx = (d[0] + d[2] * 0.5) / max(1.0, w)
            cy = (d[1] + d[3] * 0.5) / max(1.0, h)
            if cy <= 0.55 and 0.12 <= cx <= 0.88:
                kept.append(d)
        return sorted(kept if kept else dedup, key=lambda d: -d[4])

    def anime_faces(self, rgb):
        cv2 = self.cv2
        h, w = rgb.shape[:2]
        scale = min(1.0, 900.0 / max(h, w))
        sw, sh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        small = cv2.resize((rgb * 255.0).astype(np.uint8), (sw, sh), interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_LINEAR)
        gray = cv2.cvtColor(small, cv2.COLOR_RGB2GRAY)
        out = []
        if not self.anime.empty():
            for (x, y, fw, fh) in self.anime.detectMultiScale(gray, scaleFactor=1.08, minNeighbors=4, minSize=(28, 28)):
                out.append([x / scale, y / scale, fw / scale, fh / scale, 0.9])
        return sorted(out, key=lambda d: -d[2] * d[3])

    def alpha_head(self, rgb, alpha):
        """无脸/机甲兜底：对 alpha 做开运算去掉细长武器/飘带，取最大连通域的顶部作为头顶。"""
        cv2 = self.cv2
        h, w = alpha.shape
        mask = (alpha > 0.12).astype(np.uint8) * 255
        scale = min(1.0, 900.0 / max(h, w))
        sw, sh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        small = cv2.resize(mask, (sw, sh), interpolation=cv2.INTER_NEAREST)
        k = max(3, int(round(min(sw, sh) * 0.016)) | 1)
        kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))
        opened = cv2.morphologyEx(small, cv2.MORPH_OPEN, kernel)
        n, labels, stats, _ = cv2.connectedComponentsWithStats(opened, 8)
        if n <= 1:
            return None
        best = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        comp = (labels == best)
        ys, xs = np.where(comp)
        top = int(ys.min())
        # 头部宽度：顶部往下 8% 身高范围内连通域的宽度；高度取 0.8×宽度或按 1.2×宽度估计
        body_h = int(ys.max() - ys.min() + 1)
        band = comp[top:min(sh, top + max(2, int(body_h * 0.08))), :]
        bxs = np.where(band.any(axis=0))[0]
        if len(bxs) == 0:
            return None
        hw = max(8.0, float(bxs.max() - bxs.min() + 1))
        hh = max(10.0, hw * 0.95)
        cx = float(bxs.min() + bxs.max()) * 0.5
        return [cx - hw * 0.5, float(top), hw, hh, 0.0]

    def detect_head(self, path, override=None):
        img, rgb, alpha = self.load_rgb(path)
        if override is not None:
            info = {"bbox": [round(float(v), 1) for v in override["bbox"]], "confidence": 0.0,
                    "method": "manual_override_reviewed", "box_kind": "head",
                    "reviewed": True, "note": str(override.get("note", ""))}
            return info, img
        yolo = self.yolo_heads(rgb, 0.50)
        if yolo:
            # 取「最靠上」的头部候选（同分看置信度）：ghost 的毛领与头盔都拿到 0.61，取最上=头盔；
            # Vesna 的两个候选（头部 vs 下方装饰）取最上=头部；houndtrainer 取人类而非猎犬。
            d = min(yolo, key=lambda v: (v[1] + v[3] * 0.5, -v[4]))
            return self._tag(d, "yolo_head", "head"), img
        yolo_low = self.yolo_heads(rgb, 0.30)
        yunet = self.yunet_faces(rgb, 0.50)
        if yunet:
            f = yunet[0]
            head = face_to_head(f)
            return self._tag(head, "yunet_face_expand", "face"), img
        if yolo_low:
            d = min(yolo_low, key=lambda v: (v[1] + v[3] * 0.5, -v[4]))
            return self._tag(d, "yolo_head_low_conf", "head"), img
        anime = self.anime_faces(rgb)
        if anime:
            head = face_to_head(anime[0])
            return self._tag(head, "anime_cascade_expand", "face"), img
        head = self.alpha_head(rgb, alpha)
        if head is not None:
            return self._tag(head, "alpha_silhouette", "head_estimate"), img
        raise RuntimeError("头部检测失败：%s" % path)

    def _tag(self, box, method, kind):
        return {"bbox": [round(float(v), 1) for v in box[:4]], "confidence": round(float(box[4]), 3), "method": method, "box_kind": kind}


def face_to_head(face):
    x, y, fw, fh, score = face
    cx = x + fw * 0.5
    hw = fw * 1.75
    hh = fh * 1.95
    hx = cx - hw * 0.5
    hy = y - fh * 0.55
    return [hx, hy, hw, hh, score]


def nms(dets, iou_thr=0.45):
    keep = []
    for d in sorted(dets, key=lambda v: -v[4]):
        ok = True
        for k in keep:
            ix = max(0.0, min(d[0] + d[2], k[0] + k[2]) - max(d[0], k[0]))
            iy = max(0.0, min(d[1] + d[3], k[1] + k[3]) - max(d[1], k[1]))
            inter = ix * iy
            iou = inter / max(1e-6, d[2] * d[3] + k[2] * k[3] - inter)
            if iou > iou_thr:
                ok = False
                break
        if ok:
            keep.append(d)
    return keep


def crop_rect_for_head(head_bbox):
    hx, hy, hw, hh = head_bbox
    side = max(hh / COMPOSITION["head_height"], hw / COMPOSITION["head_width_max"])
    side = max(side, 16.0)
    cx = hx + hw * 0.5
    left = int(round(cx - side * COMPOSITION["center_x"]))
    top = int(round(hy - side * COMPOSITION["head_top"]))
    side_i = int(round(side))
    return [left, top, side_i, side_i]


def circle_crop_rect_for_head(head_bbox):
    hx, hy, hw, hh = head_bbox
    side = max(hh / CIRCLE_COMPOSITION["head_height"], hw / CIRCLE_COMPOSITION["head_width_max"])
    side = max(side, 16.0)
    cx = hx + hw * 0.5
    cy = hy + hh * 0.5
    left = int(round(cx - side * CIRCLE_COMPOSITION["center_x"]))
    top = int(round(cy - side * CIRCLE_COMPOSITION["head_center_y"]))
    side_i = int(round(side))
    return [left, top, side_i, side_i]


def premult_resize(img, size):
    arr = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    alpha = arr[..., 3:4]
    prem = np.concatenate([arr[..., :3] * alpha, alpha], axis=-1)
    chans = []
    for c in range(4):
        pil = Image.fromarray(prem[..., c], mode="F")
        chans.append(np.asarray(pil.resize((size, size), Image.LANCZOS)))
    out = np.stack(chans, axis=-1)
    a = np.clip(out[..., 3:4], 0.0, 1.0)
    rgb = np.where(a > 1e-5, out[..., :3] / np.maximum(a, 1e-5), 0.0)
    out = np.concatenate([np.clip(rgb, 0.0, 1.0), a], axis=-1)
    return Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), mode="RGBA")


def crop_source(img, crop_rect):
    x, y, w, h = crop_rect
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sx0, sy0 = max(0, x), max(0, y)
    sx1, sy1 = min(img.width, x + w), min(img.height, y + h)
    if sx1 > sx0 and sy1 > sy0:
        canvas.paste(img.crop((sx0, sy0, sx1, sy1)), (sx0 - x, sy0 - y))
    return canvas


def circle_mask(size):
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    return mask.resize((size, size), Image.LANCZOS)


def apply_circle(pic_img):
    img = pic_img.copy().convert("RGBA")
    mask = circle_mask(img.width)
    r, g, b, a = img.split()
    a = Image.fromarray((np.asarray(a).astype(np.float32) * np.asarray(mask).astype(np.float32) / 255.0 + 0.5).astype(np.uint8), mode="L")
    img.putalpha(a)
    return img


def output_head_norm(crop_rect, head_bbox):
    x, y, side, _ = crop_rect
    hx, hy, hw, hh = head_bbox
    return {
        "x": round((hx - x) / side, 4), "y": round((hy - y) / side, 4),
        "w": round(hw / side, 4), "h": round(hh / side, 4),
        "cx": round((hx + hw * 0.5 - x) / side, 4), "cy": round((hy + hh * 0.5 - y) / side, 4),
    }


def draw_preview_row(draw, y, key, cells, cell=96, label_w=220):
    draw.text((6, y + 4), key, fill=(235, 235, 235))
    for i, (title, img) in enumerate(cells):
        x = label_w + i * (cell + 6)
        if img is None:
            draw.text((x + 4, y + 4), "MISSING", fill=(255, 90, 90))
            continue
        im = img.copy().convert("RGBA")
        # 行动轴模拟：顶部 62% 横条
        if title == "action62":
            im = im.crop((0, 0, im.width, int(round(im.height * 0.62))))
            bg = Image.new("RGBA", (cell, int(round(cell * 0.62))), (45, 52, 64, 255))
            thumb = im.resize((cell, int(round(cell * 0.62))), Image.LANCZOS)
            bg.paste(thumb, (0, 0), thumb)
            draw._image.paste(bg.convert("RGB"), (x, y))
            continue
        bg = Image.new("RGBA", (cell, cell), (52, 58, 68, 255))
        thumb = im.resize((cell, cell), Image.LANCZOS)
        bg.paste(thumb, (0, 0), thumb)
        draw._image.paste(bg.convert("RGB"), (x, y))
    return y + cell + 8


def build_preview(path, outputs, old_pics, old_circles):
    keys = sorted(outputs["pics"].keys())
    cell, label_w, header = 96, 220, 26
    width = label_w + 5 * (cell + 6) + 10
    height = header + len(keys) * (cell + 8) + 10
    canvas = Image.new("RGB", (width, height), (30, 32, 38))
    draw = ImageDraw.Draw(canvas)
    draw._image = canvas
    for i, title in enumerate(["旧 avatar_pic", "新 avatar_pic", "行动轴顶部62%", "旧 circle", "新 circle"]):
        draw.text((label_w + i * (cell + 6), 6), title, fill=(255, 220, 130))
    y = header
    for key in keys:
        old_pic = old_pics.get(key)
        new_pic = outputs["pics"][key]
        old_c = old_circles.get("circle/" + key)
        new_c = outputs["circles"].get(key)
        y = draw_preview_row(draw, y, key, [("old_pic", old_pic), ("new_pic", new_pic), ("action62", new_pic), ("old_c", old_c), ("new_c", new_c)], cell, label_w)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    canvas.save(path)
    print("PREVIEW", path, canvas.size)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--model-dir", default=DEFAULT_MODEL_DIR)
    ap.add_argument("--temp-dir", default=os.path.join(ROOT, "_vendor", "avatar_head_preview"))
    ap.add_argument("--preview", default=DEFAULT_PREVIEW)
    ap.add_argument("--skip-preview", action="store_true")
    args = ap.parse_args()
    models = ensure_models(args.model_dir)
    det = HeadDetector(models)
    out_dir = AVATAR if args.apply else args.temp_dir
    pic_out_dir = os.path.join(out_dir, "avatar_pic")
    circle_out_dir = os.path.join(out_dir, "avatar_circle")
    os.makedirs(pic_out_dir, exist_ok=True)
    os.makedirs(circle_out_dir, exist_ok=True)
    old_pics, old_circles = {}, {}
    for key in PIC_SOURCES:
        p = os.path.join(PIC_DIR, key + ".png")
        if os.path.exists(p):
            old_pics[key] = Image.open(p).convert("RGBA")
    for key in CIRCLE_SOURCES:
        p = os.path.join(CIRCLE_DIR, key + ".png")
        if os.path.exists(p):
            old_circles["circle/" + key] = Image.open(p).convert("RGBA")
    outputs = {"pics": {}, "circles": {}}
    meta = {
        "schema_version": 1,
        "generated_by": "game/tools/avatar_head_crop.py",
        "algorithm": "YOLOv11n head detector (anime_head_detection v2.0_n_yv11; topmost head candidate) -> YuNet multi-scale face fallback -> lbpcascade_animeface -> alpha silhouette -> reviewed manual override (fatui_mutant only)",
        "composition": COMPOSITION,
        "circle_composition": CIRCLE_COMPOSITION,
        "output_size": [OUT_SIZE, OUT_SIZE],
        "models": {k: {"file": v["file"], "sha256": v["sha256"]} for k, v in MODELS.items()},
        "outputs": {},
    }
    pic_detections = {}
    for key, rel in PIC_SOURCES.items():
        src = os.path.join(SRC_DIR, rel)
        if not os.path.exists(src):
            raise RuntimeError("源立绘不存在：%s" % src)
        info, img = det.detect_head(src, MANUAL_OVERRIDES.get(rel))
        crop = crop_rect_for_head(info["bbox"])
        size = pic_size(key)
        out_img = premult_resize(crop_source(img, crop), size)
        outputs["pics"][key] = out_img
        pic_detections[key] = (src, img, info, crop)
        meta["outputs"]["avatar_pic/%s.png" % key] = {
            "source": "res://assets/ui/avatar/full_pic_in_scenerio/" + rel,
            "source_size": [img.width, img.height],
            "method": info["method"], "confidence": info["confidence"],
            "head_bbox": info["bbox"], "crop_rect": crop,
            "output_head": output_head_norm(crop, info["bbox"]),
            "size": [size, size],
        }
        if info.get("reviewed"):
            meta["outputs"]["avatar_pic/%s.png" % key]["reviewed"] = True
            meta["outputs"]["avatar_pic/%s.png" % key]["note"] = info.get("note", "")
    for key, rel in CIRCLE_SOURCES.items():
        rel_path = PIC_SOURCES[key] if rel == "pic" else rel
        if rel_path in pic_detections:
            src, img, info, _pic_crop = pic_detections[rel_path]
        else:
            src = os.path.join(SRC_DIR, rel_path)
            if not os.path.exists(src):
                raise RuntimeError("源立绘不存在：%s" % src)
            info, img = det.detect_head(src, MANUAL_OVERRIDES.get(rel_path))
        crop = circle_crop_rect_for_head(info["bbox"])
        csize = circle_size(key)
        circle = apply_circle(premult_resize(crop_source(img, crop), csize))
        meta["outputs"]["avatar_circle/%s.png" % key] = {
            "source": "res://assets/ui/avatar/full_pic_in_scenerio/" + rel_path,
            "source_size": [img.width, img.height],
            "method": info["method"], "confidence": info["confidence"],
            "head_bbox": info["bbox"], "crop_rect": crop,
            "output_head": output_head_norm(crop, info["bbox"]),
            "size": [csize, csize], "circle": True,
        }
        if info.get("reviewed"):
            meta["outputs"]["avatar_circle/%s.png" % key]["reviewed"] = True
            meta["outputs"]["avatar_circle/%s.png" % key]["note"] = info.get("note", "")
        outputs["circles"][key] = circle
    # 校验构图
    problems = []
    for name, entry in meta["outputs"].items():
        oh = entry["output_head"]
        is_circle = bool(entry.get("circle", False))
        if is_circle:
            ok = (0.44 <= oh["cx"] <= 0.56 and oh["y"] >= 0.08 and oh["y"] + oh["h"] <= 0.90 and oh["w"] <= 0.68)
        else:
            ok = (0.44 <= oh["cx"] <= 0.56 and 0.04 <= oh["y"] <= 0.14 and 0.48 <= oh["y"] + oh["h"] <= 0.62 and oh["w"] <= 0.62)
        if not ok:
            problems.append((name, oh))
    print("OUTPUTS pics=%d circles=%d problems=%d" % (len(outputs["pics"]), len(outputs["circles"]), len(problems)))
    for k, v in meta["outputs"].items():
        if not k.startswith("avatar_pic/"):
            continue
        print("  %-38s %-24s conf=%.2f head=%s" % (k, v["method"], v["confidence"], [round(x, 2) for x in [v["output_head"]["x"], v["output_head"]["y"], v["output_head"]["w"], v["output_head"]["h"]]]))
    if problems:
        print("COMPOSITION_PROBLEMS", json.dumps(problems, ensure_ascii=False))
        raise SystemExit(2)
    if args.apply and not os.path.isdir(BACKUP_DIR):
        # 首次 --apply：在覆盖前把旧头像备份到 _vendor（已忽略目录），便于对比/回滚
        os.makedirs(os.path.join(BACKUP_DIR, "avatar_pic"), exist_ok=True)
        os.makedirs(os.path.join(BACKUP_DIR, "avatar_circle"), exist_ok=True)
        for key in PIC_SOURCES:
            p = os.path.join(PIC_DIR, key + ".png")
            if os.path.exists(p):
                shutil.copy2(p, os.path.join(BACKUP_DIR, "avatar_pic", key + ".png"))
        for key in CIRCLE_SOURCES:
            p = os.path.join(CIRCLE_DIR, key + ".png")
            if os.path.exists(p):
                shutil.copy2(p, os.path.join(BACKUP_DIR, "avatar_circle", key + ".png"))
    for key, img in outputs["pics"].items():
        img.save(os.path.join(pic_out_dir, key + ".png"), optimize=True)
    for key, img in outputs["circles"].items():
        img.save(os.path.join(circle_out_dir, key + ".png"), optimize=True)
    if args.apply:
        with open(META_PATH, "w", encoding="utf-8") as f:
            json.dump(meta, f, ensure_ascii=False, indent=2)
        print("APPLIED", len(outputs["pics"]), "pics,", len(outputs["circles"]), "circles; meta ->", META_PATH)
    if not args.skip_preview:
        preview = args.preview if args.apply else os.path.join(args.temp_dir, "avatar_head_preview.png")
        build_preview(preview, outputs, old_pics, old_circles)
    print("DONE")


if __name__ == "__main__":
    main()
