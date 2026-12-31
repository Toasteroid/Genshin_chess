"""P0 本地微调：批量候选（强 S；结构类做掩码保护；水体不动）。

不调用生成；只在本地处理母版，输出候选到 doc/P0纹理微调/batch/。
用法：python -X utf8 doc/P0纹理微调/_batch_smooth.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "game" / "tools" / "map_assets"))
from hd_geometry import make_lod  # noqa: E402

OUT = Path(__file__).resolve().parent / "batch"
CAND = OUT / "candidates"
BOARDS = OUT / "boards"
CAND.mkdir(parents=True, exist_ok=True)
BOARDS.mkdir(parents=True, exist_ok=True)

S = dict(med=7, close=17, gl=0.38, gln=0.20, gm=0.52, gmn=0.28, gh=0.30, ghn=0.05, grain=0.06,
         cl=0.60, cm=0.55, ch=0.38)
# 结构类轻调：只清极小暗点/轻压花斑，保留木纹/砖面/针织起伏
LIGHT = dict(med=3, close=5, gl=0.80, gln=0.72, gm=0.88, gmn=0.80, gh=0.82, ghn=0.62, grain=0.30,
             cl=0.88, cm=0.84, ch=0.72)
# 针织/石砖轻调：不做预填、不压高频，只轻压大块色调；砖缝/砖缘/针织孔隙原样保留
TONE = dict(med=0, close=0, gl=0.82, gln=0.82, gm=1.0, gmn=1.0, gh=1.0, ghn=1.0, grain=0.0,
            cl=0.95, cm=0.98, ch=1.0)

# mask 配置：结构缝/边缘/暗隙的连通域过滤 + 羽化
MASK_CFG = {
    "gravel": dict(hat_k=25, t_dark=10, t_bright=10, t_grad=24, min_dim=34, min_area=160, dilate=5, feather=3.0),
    "woodfloor": dict(hat_k=25, t_dark=9, t_bright=9, t_grad=0, min_dim=120, min_area=600, dilate=4, feather=3.0),
    "tilestone": dict(hat_k=27, t_dark=9, t_bright=9, t_grad=0, min_dim=140, min_area=800, dilate=4, feather=3.0),
}
# pavedtile 用几何带：2×2 大方格砖缝/砖缘在 0 与 1024（wrap）；保护缝两侧 58px，砖面内强压
PAVED_SEAM = dict(half=58, feather=4.0)

# name -> (recipe, mask_mode)
ASSETS = {
    "mossy": ("S", None),
    "mud": ("S", None),
    "soil": ("S", None),
    "marsh": ("S", None),
    "soilrich": ("S", None),
    "packeddirt": ("S", None),
    "pavedtile": ("S", "paved_band"),
    "gravel": ("S", "detect"),
    "woodfloor": ("LIGHT", "joint"),
    "tilestone": ("TONE", None),
    "carpet": ("TONE", None),
}
RECIPES = {"S": S, "LIGHT": LIGHT, "TONE": TONE}
DESC = {
    "mossy": "S 强", "mud": "S 强", "soil": "S 强", "marsh": "S 强", "soilrich": "S 强", "packeddirt": "S 强",
    "pavedtile": "S 强 · 砖缝/砖缘保护", "gravel": "S 强 · 卵石轮廓/石间保护",
    "woodfloor": "轻调 · 板缝/木纹保护", "tilestone": "轻调 · 砖缝/砖缘原样保留", "carpet": "轻调 · 针织孔隙原样保留",
}


def ellipse(k: int) -> np.ndarray:
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))


def pad_wrap(img: np.ndarray, pad: int) -> np.ndarray:
    return cv2.copyMakeBorder(img, pad, pad, pad, pad, cv2.BORDER_WRAP)


def median_wrap(img8: np.ndarray, k: int) -> np.ndarray:
    pad = k + 1
    p = pad_wrap(img8, pad)
    return cv2.medianBlur(p, k)[pad:-pad, pad:-pad]


def close_wrap(img8: np.ndarray, k: int) -> np.ndarray:
    pad = k + 2
    p = pad_wrap(img8, pad)
    return cv2.morphologyEx(p, cv2.MORPH_CLOSE, ellipse(k))[pad:-pad, pad:-pad]


def open_wrap(img8: np.ndarray, k: int) -> np.ndarray:
    pad = k + 2
    p = pad_wrap(img8, pad)
    return cv2.morphologyEx(p, cv2.MORPH_OPEN, ellipse(k))[pad:-pad, pad:-pad]


def structure_mask(rgb: np.ndarray, cfg: dict) -> tuple[np.ndarray, np.ndarray]:
    """返回 (mask 0..1 float, 0/1 硬 mask)。wrap 环绕；保留长连通的结构（缝/缘/暗隙）。"""
    g = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    pad = 200
    gp = pad_wrap(g, pad)
    k = cfg["hat_k"]
    bh = cv2.morphologyEx(gp, cv2.MORPH_CLOSE, ellipse(k)).astype(np.float32) - gp.astype(np.float32)
    th = gp.astype(np.float32) - cv2.morphologyEx(gp, cv2.MORPH_OPEN, ellipse(k)).astype(np.float32)
    gx = cv2.Sobel(gp, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(gp, cv2.CV_32F, 0, 1, ksize=3)
    grad = cv2.magnitude(gx, gy)
    raw = (((bh >= cfg["t_dark"]) | (th >= cfg["t_bright"]) | (grad >= cfg["t_grad"])).astype(np.uint8))
    # 只保留足够长/大的连通结构（缝、缘、暗隙）；小暗坑/小黑点进不去 mask → 被平滑掉
    num, labels, stats, _ = cv2.connectedComponentsWithStats(raw, 8)
    keep = np.zeros_like(raw)
    for i in range(1, num):
        x, y, w, h, area = [int(v) for v in stats[i]]
        if max(w, h) >= cfg["min_dim"] or area >= cfg["min_area"]:
            keep[labels == i] = 1
    # 膨胀收边 + 轻微闭运算填结构内部小缝
    keep = cv2.dilate(keep, ellipse(cfg["dilate"]), iterations=1)
    hard = keep[pad:-pad, pad:-pad].astype(np.float32)
    soft = gaussian_filter(hard, float(cfg["feather"]), mode="wrap")
    return soft, hard


def joint_mask(rgb: np.ndarray, cfg: dict) -> tuple[np.ndarray, np.ndarray]:
    """只保留长条暗缝/亮缘（板缝、砖缝）；小暗坑不进 mask。wrap 环绕。"""
    g = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    pad = 200
    gp = pad_wrap(g, pad)
    k = cfg["hat_k"]
    bh = cv2.morphologyEx(gp, cv2.MORPH_CLOSE, ellipse(k)).astype(np.float32) - gp.astype(np.float32)
    th = gp.astype(np.float32) - cv2.morphologyEx(gp, cv2.MORPH_OPEN, ellipse(k)).astype(np.float32)
    raw = ((bh >= cfg["t_dark"]) | (th >= cfg["t_bright"])).astype(np.uint8)
    num, labels, stats, _ = cv2.connectedComponentsWithStats(raw, 8)
    keep = np.zeros_like(raw)
    for i in range(1, num):
        _, _, w, h, area = [int(v) for v in stats[i]]
        if max(w, h) >= cfg["min_dim"] or area >= cfg["min_area"]:
            keep[labels == i] = 1
    keep = cv2.dilate(keep, ellipse(cfg["dilate"]), iterations=1)
    hard = keep[pad:-pad, pad:-pad].astype(np.float32)
    soft = gaussian_filter(hard, float(cfg["feather"]), mode="wrap")
    return soft, hard


def paved_band_mask(size: int = 2048, half: int = 58, feather: float = 4.0) -> tuple[np.ndarray, np.ndarray]:
    """pavedtile 的 2×2 砖缝/砖缘保护带（缝在坐标 0 与 size/2，wrap）。"""
    y, x = np.mgrid[0:size, 0:size]
    dx = np.minimum(np.minimum(x, size - x), np.abs(x - size // 2))
    dy = np.minimum(np.minimum(y, size - y), np.abs(y - size // 2))
    hard = ((dx < half) | (dy < half)).astype(np.float32)
    soft = gaussian_filter(hard, float(feather), mode="wrap")
    return soft, hard


def smooth_rgb(rgb: np.ndarray, p: dict) -> np.ndarray:
    """Lab 亮度 + 色度；wrap；返回 RGB uint8（均值回锚到原图）。"""
    rgb_f = rgb.astype(np.float32) / 255.0
    lab = cv2.cvtColor(rgb_f, cv2.COLOR_RGB2LAB)
    L0 = lab[..., 0].astype(np.float32)
    a0 = lab[..., 1].astype(np.float32)
    b0 = lab[..., 2].astype(np.float32)

    L8 = np.clip(np.rint(L0 * 2.55), 0, 255).astype(np.uint8)
    if p["med"] > 0:
        L8 = median_wrap(L8, p["med"])
    if p["close"] > 0:
        L8 = close_wrap(L8, p["close"])
    Lp = L8.astype(np.float32) / 2.55

    G16 = gaussian_filter(Lp, 16.0, mode="wrap")
    low = gaussian_filter(Lp, 64.0, mode="wrap")
    low_dev = low - float(low.mean())
    mid = G16 - low
    high = Lp - G16
    grain = np.maximum(L0 - gaussian_filter(L0, 10.0, mode="wrap"), 0.0)

    def asym(d: np.ndarray, pg: float, ng: float) -> np.ndarray:
        return pg * np.maximum(d, 0.0) + ng * np.minimum(d, 0.0)

    Lout = (float(L0.mean()) + asym(low_dev, p["gl"], p["gln"]) + asym(mid, p["gm"], p["gmn"])
            + asym(high, p["gh"], p["ghn"]) + p["grain"] * grain)

    a_low = gaussian_filter(a0, 64.0, mode="wrap")
    b_low = gaussian_filter(b0, 64.0, mode="wrap")
    a_mid = gaussian_filter(a0, 16.0, mode="wrap") - a_low
    b_mid = gaussian_filter(b0, 16.0, mode="wrap") - b_low
    a_high = a0 - gaussian_filter(a0, 16.0, mode="wrap")
    b_high = b0 - gaussian_filter(b0, 16.0, mode="wrap")
    a_out = float(a0.mean()) + p["cl"] * (a_low - float(a_low.mean())) + p["cm"] * a_mid + p["ch"] * a_high
    b_out = float(b0.mean()) + p["cl"] * (b_low - float(b_low.mean())) + p["cm"] * b_mid + p["ch"] * b_high

    lab2 = np.stack([Lout, a_out, b_out], axis=-1).astype(np.float32)
    rgb2 = cv2.cvtColor(lab2, cv2.COLOR_LAB2RGB)
    out = np.clip(rgb2 * 255.0, 0, 255).astype(np.float32)
    return out


def reanchor(out_f: np.ndarray, orig_rgb: np.ndarray) -> np.ndarray:
    diff = orig_rgb.reshape(-1, 3).astype(np.float32).mean(axis=0) - out_f.reshape(-1, 3).astype(np.float32).mean(axis=0)
    return np.clip(np.rint(out_f + diff), 0, 255).astype(np.uint8)


def metrics(rgb256: np.ndarray, mask_full: np.ndarray | None = None, before_master: np.ndarray | None = None,
            after_master: np.ndarray | None = None) -> dict:
    g = cv2.cvtColor(rgb256, cv2.COLOR_RGB2GRAY).astype(np.float32)
    g_soft = gaussian_filter(g, 2.0, mode="wrap")
    hf = g - g_soft
    rel = -hf / np.maximum(g, 1.0)
    lf = gaussian_filter(g, 20.0, mode="wrap")
    seam_lr = float(np.abs(rgb256[:, 0].astype(np.float32) - rgb256[:, -1].astype(np.float32)).mean())
    seam_tb = float(np.abs(rgb256[0, :].astype(np.float32) - rgb256[-1, :].astype(np.float32)).mean())
    m = dict(
        std=round(float(g.std()), 2), lf_std=round(float(lf.std()), 2), hf_std=round(float(hf.std()), 2),
        dark99=round(float(np.percentile(rel, 99) * 100), 1),
        dark995=round(float(np.percentile(rel, 99.5) * 100), 1),
        dark12=round(float((rel > 0.12).mean() * 100), 2),
        mean=[round(float(x), 1) for x in rgb256.reshape(-1, 3).mean(axis=0)],
        seam_lr=round(seam_lr, 2), seam_tb=round(seam_tb, 2),
    )
    if mask_full is not None and before_master is not None and after_master is not None:
        mb = cv2.cvtColor(before_master, cv2.COLOR_RGB2GRAY).astype(np.float32)
        ma = cv2.cvtColor(after_master, cv2.COLOR_RGB2GRAY).astype(np.float32)
        msk = mask_full > 0.5
        gb = cv2.magnitude(cv2.Sobel(mb, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(mb, cv2.CV_32F, 0, 1, ksize=3))
        ga = cv2.magnitude(cv2.Sobel(ma, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(ma, cv2.CV_32F, 0, 1, ksize=3))
        m["mask_ratio"] = round(float(msk.mean() * 100), 1)
        m["struct_grad_keep"] = round(float(ga[msk].mean() / max(gb[msk].mean(), 1e-6)), 3)
        m["struct_mean_delta"] = round(float(ma[msk].mean() - mb[msk].mean()), 2)
        # 面内指标（排除保护带）：看强压是否真的落在“面内”而不是被结构吞掉
        m256 = cv2.resize(mask_full, (256, 256), interpolation=cv2.INTER_AREA)
        inner = m256 < 0.5
        if inner.any():
            m["inner_std"] = round(float(g[inner].std()), 2)
            m["inner_lf_std"] = round(float(lf[inner].std()), 2)
            m["inner_dark12"] = round(float((rel[inner] > 0.12).mean() * 100), 2)
    return m


FONT = "C:/Windows/Fonts/msyh.ttc"


def font(size: int):
    try:
        return ImageFont.truetype(FONT, size)
    except Exception:
        return ImageFont.load_default()


def label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str, size: int = 18, fill=(238, 238, 238)) -> None:
    draw.text(xy, text, font=font(size), fill=fill)


def tiled(im: Image.Image, n: int, cell: int) -> Image.Image:
    tile = im.resize((cell, cell), Image.Resampling.LANCZOS)
    out = Image.new("RGB", (cell * n, cell * n))
    for y in range(n):
        for x in range(n):
            out.paste(tile, (x * cell, y * cell))
    return out


def actual_scale(im: Image.Image) -> Image.Image:
    small = im.resize((32, 32), Image.Resampling.LANCZOS)
    out = Image.new("RGB", (256, 256))
    for y in range(8):
        for x in range(8):
            out.paste(small, (x * 32, y * 32))
    return out


def build_board(name: str, before256: Image.Image, after256: Image.Image, before_m: dict, after_m: dict) -> None:
    cols = [("微调前", before256), (DESC[name], after256)]
    margin, gap, label_h = 16, 14, 34
    row1_h = 256
    row2_cell = 160
    row2_h = row2_cell * 3
    row3_h = 256
    col_w = max(row2_h, 256)
    W = margin * 2 + len(cols) * col_w + gap
    H = margin + label_h + 20 + row1_h + 16 + label_h + row2_h + 16 + label_h + row3_h + 16
    board = Image.new("RGB", (W, H), (22, 22, 24))
    d = ImageDraw.Draw(board)
    label(d, (margin, 8), f"{name} · 256 LOD（上）/ 3×3 铺贴（中）/ 32px 实际尺度（下）", 19)
    y0 = margin + label_h + 20
    xs = []
    for i, (text, im) in enumerate(cols):
        x = margin + i * (col_w + gap)
        xs.append(x)
        label(d, (x + (col_w - 80) // 2, y0 - 24), text, 17)
        board.paste(im, (x + (col_w - 256) // 2, y0))
    y2 = y0 + row1_h + 16 + label_h
    for i, (_, im) in enumerate(cols):
        board.paste(tiled(im, 3, row2_cell), (xs[i] + (col_w - row2_h) // 2, y2))
    y3 = y2 + row2_h + 16 + label_h
    for i, (_, im) in enumerate(cols):
        board.paste(actual_scale(im), (xs[i] + (col_w - 256) // 2, y3))
    board.save(BOARDS / f"{name}_compare.jpg", quality=93)

    keys = ["std", "lf_std", "hf_std", "dark99", "dark995", "dark12", "mean", "seam_lr", "seam_tb",
            "mask_ratio", "struct_grad_keep", "struct_mean_delta", "inner_std", "inner_lf_std", "inner_dark12"]
    lines = [f"{name} 指标（256 LOD；结构类只看趋势，不替代肉眼）", f"{'指标':<12}{'微调前':>22}{'候选':>22}"]
    for k in keys:
        if k in before_m or k in after_m:
            lines.append(f"{k:<12}{str(before_m.get(k, '-')):>22}{str(after_m.get(k, '-')):>22}")
    (BOARDS / f"{name}_metrics.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    summary: dict[str, dict] = {}
    overview_items = []
    for name, (recipe, mask_mode) in ASSETS.items():
        master = Image.open(ROOT / "game" / "assets_map_master" / "tiles" / f"{name}.png").convert("RGBA")
        before256 = Image.open(ROOT / "game" / "assets_map_master" / "lod256" / "tiles" / f"{name}.png").convert("RGB")
        rgb = np.asarray(master.convert("RGB"))
        p = RECIPES[recipe]
        out_f = smooth_rgb(rgb, p)
        mask_soft = None
        mask_hard = None
        if mask_mode == "paved_band":
            mask_soft, mask_hard = paved_band_mask(2048, PAVED_SEAM["half"], PAVED_SEAM["feather"])
        elif mask_mode == "detect":
            mask_soft, mask_hard = structure_mask(rgb, MASK_CFG[name])
        elif mask_mode == "joint":
            mask_soft, mask_hard = joint_mask(rgb, MASK_CFG[name])
        if mask_mode:
            out_f = out_f * (1.0 - mask_soft[..., None]) + rgb.astype(np.float32) * mask_soft[..., None]
            # 结构掩码调试图：红=保护
            dbg = (rgb.astype(np.float32) * 0.55 + np.array([255, 40, 40], dtype=np.float32) * 0.45 * mask_soft[..., None])
            Image.fromarray(np.clip(dbg, 0, 255).astype(np.uint8)).resize((512, 512), Image.Resampling.LANCZOS).save(
                BOARDS / f"{name}_mask.jpg", quality=92)
        out = np.clip(np.rint(out_f), 0, 255).astype(np.uint8)
        out_master = Image.fromarray(out, "RGB").convert("RGBA")
        lod = make_lod(out_master, 32, 32, 8).convert("RGB")
        # 母版/LOD 落候选（不碰正式资产）
        out_master.save(CAND / f"{name}_S_master.png", optimize=False)
        lod.save(CAND / f"{name}_S_lod256.png", optimize=False)
        out_master.convert("RGB").resize((768, 768), Image.Resampling.LANCZOS).save(
            CAND / f"{name}_S_master768.jpg", quality=93)
        if mask_mode:
            bm = metrics(np.asarray(before256), mask_hard, rgb, out)
            am = metrics(np.asarray(lod), mask_hard, rgb, out)
        else:
            bm = metrics(np.asarray(before256))
            am = metrics(np.asarray(lod))
        build_board(name, before256, lod, bm, am)
        summary[name] = dict(recipe=recipe, mask=mask_mode, before=bm, after=am)
        overview_items.append((name, before256, lod))
        print(f"=== {name} ===")
        print("  before:", bm)
        print("  after :", am)

    (OUT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    # 总览：11 张 before/after 256（缩小到 128）
    cols = 4
    rows = (len(overview_items) + cols - 1) // cols
    cw, ch = 2 * 128 + 6, 128
    margin, top, gapx, gapy = 18, 74, 18, 26
    W = margin * 2 + cols * cw + (cols - 1) * gapx
    H = top + rows * (ch + 24) + margin
    ov = Image.new("RGB", (W, H), (22, 22, 24))
    d = ImageDraw.Draw(ov)
    label(d, (margin, 10), "P0 本地微调 · 批量候选总览（每组左=微调前 / 右=候选；256→128 缩放）", 20)
    for i, (name, before, after) in enumerate(overview_items):
        r, c = i // cols, i % cols
        x = margin + c * (cw + gapx)
        y = top + r * (ch + 24)
        label(d, (x, y - 22), name, 16)
        ov.paste(before.resize((128, 128), Image.Resampling.LANCZOS), (x, y))
        ov.paste(after.resize((128, 128), Image.Resampling.LANCZOS), (x + 134, y))
    ov.save(OUT / "overview.jpg", quality=93)


if __name__ == "__main__":
    main()
