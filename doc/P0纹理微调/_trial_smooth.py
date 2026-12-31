"""P0 本地微调试做：mossy + mud（不调用生成；只在本地处理母版并出候选对比）。

用法：python -X utf8 doc/P0纹理微调/_trial_smooth.py
输出：doc/P0纹理微调/trial/{candidates,boards}
"""
from __future__ import annotations

import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "game" / "tools" / "map_assets"))
from hd_geometry import make_lod  # noqa: E402

OUT = Path(__file__).resolve().parent / "trial"
CAND = OUT / "candidates"
BOARDS = OUT / "boards"
CAND.mkdir(parents=True, exist_ok=True)
BOARDS.mkdir(parents=True, exist_ok=True)

ASSETS = ["mossy", "mud"]
LEVELS = ["M", "S", "XS"]  # 中（保凹凸） / 强（目标） / 极强
LEVEL_CN = {"M": "中（保凹凸）", "S": "强（目标）", "XS": "极强"}

# 每档参数：预填核 + 三尺度保真系数 + 负侧额外压缩 + 颗粒回加 + 色度保真
PARAMS = {
    "M": dict(med=3, close=9, gl=0.65, gln=0.45, gm=0.78, gmn=0.55, gh=0.55, ghn=0.22, grain=0.14,
              cl=0.78, cm=0.72, ch=0.55),
    "S": dict(med=7, close=17, gl=0.38, gln=0.20, gm=0.52, gmn=0.28, gh=0.30, ghn=0.05, grain=0.06,
              cl=0.60, cm=0.55, ch=0.38),
    "XS": dict(med=15, close=31, gl=0.14, gln=0.07, gm=0.22, gmn=0.08, gh=0.10, ghn=0.015, grain=0.018,
               cl=0.24, cm=0.22, ch=0.14),
}


def ellipse(k: int) -> np.ndarray:
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))


def median_wrap(img8: np.ndarray, k: int) -> np.ndarray:
    pad = k + 1
    p = cv2.copyMakeBorder(img8, pad, pad, pad, pad, cv2.BORDER_WRAP)
    out = cv2.medianBlur(p, k)
    return out[pad:-pad, pad:-pad]


def close_wrap(img8: np.ndarray, k: int) -> np.ndarray:
    pad = k + 1
    p = cv2.copyMakeBorder(img8, pad, pad, pad, pad, cv2.BORDER_WRAP)
    out = cv2.morphologyEx(p, cv2.MORPH_CLOSE, ellipse(k))
    return out[pad:-pad, pad:-pad]


def smooth_master(rgb: np.ndarray, p: dict) -> np.ndarray:
    """rgb uint8 2048 -> 处理后的 RGB uint8（wrap 环绕；Lab 只处理 L 与色度）。"""
    rgb_f = rgb.astype(np.float32) / 255.0
    lab = cv2.cvtColor(rgb_f, cv2.COLOR_RGB2LAB)
    L0 = lab[..., 0].astype(np.float32)
    a0 = lab[..., 1].astype(np.float32)
    b0 = lab[..., 2].astype(np.float32)

    # 1) 暗坑/细划痕预填：中值去小黑点 + 闭运算填暗坑/暗划痕（wrap）
    L8 = np.clip(np.rint(L0 * 2.55), 0, 255).astype(np.uint8)
    L8 = median_wrap(L8, p["med"])
    L8 = close_wrap(L8, p["close"])
    Lp = L8.astype(np.float32) / 2.55

    # 2) 多尺度频率分离（L）：low=大花斑 / mid=粗团块 / high=细纹残差
    G16 = gaussian_filter(Lp, 16.0, mode="wrap")
    low = gaussian_filter(Lp, 64.0, mode="wrap")
    low_dev = low - float(low.mean())
    mid = G16 - low
    high = Lp - G16
    grain = L0 - gaussian_filter(L0, 10.0, mode="wrap")
    grain_pos = np.maximum(grain, 0.0)

    def asym(d: np.ndarray, pos_g: float, neg_g: float) -> np.ndarray:
        return pos_g * np.maximum(d, 0.0) + neg_g * np.minimum(d, 0.0)

    Lout = (
        float(L0.mean())
        + asym(low_dev, p["gl"], p["gln"])
        + asym(mid, p["gm"], p["gmn"])
        + asym(high, p["gh"], p["ghn"])
        + p["grain"] * grain_pos
    )

    # 3) 色度花斑轻压（保留均值/整体色相）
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
    out = np.clip(np.rint(rgb2 * 255.0), 0, 255).astype(np.uint8)
    return out


def metrics(rgb256: np.ndarray) -> dict:
    """在 256 LOD 上量：总 std、低频 std、暗残差、暗点占比、均值、接缝。"""
    g = cv2.cvtColor(rgb256, cv2.COLOR_RGB2GRAY).astype(np.float32)
    g_soft = gaussian_filter(g, 2.0, mode="wrap")
    hf = g - g_soft
    rel = -hf / np.maximum(g, 1.0)
    lf = gaussian_filter(g, 20.0, mode="wrap")
    seam_lr = float(np.abs(rgb256[:, 0].astype(np.float32) - rgb256[:, -1].astype(np.float32)).mean())
    seam_tb = float(np.abs(rgb256[0, :].astype(np.float32) - rgb256[-1, :].astype(np.float32)).mean())
    return dict(
        std=round(float(g.std()), 2),
        lf_std=round(float(lf.std()), 2),
        hf_std=round(float(hf.std()), 2),
        dark99=round(float(np.percentile(rel, 99) * 100), 1),
        dark995=round(float(np.percentile(rel, 99.5) * 100), 1),
        dark12=round(float((rel > 0.12).mean() * 100), 2),
        mean=[round(float(x), 1) for x in rgb256.reshape(-1, 3).mean(axis=0)],
        seam_lr=round(seam_lr, 2),
        seam_tb=round(seam_tb, 2),
    )


FONT = "C:/Windows/Fonts/msyh.ttc"


def font(size: int) -> ImageFont.FreeTypeFont:
    try:
        return ImageFont.truetype(FONT, size)
    except Exception:
        return ImageFont.load_default()


def label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str, size: int = 20, fill=(240, 240, 240)) -> None:
    draw.text(xy, text, font=font(size), fill=fill)


def tiled(im: Image.Image, n: int, cell: int) -> Image.Image:
    tile = im.resize((cell, cell), Image.Resampling.LANCZOS)
    out = Image.new("RGB", (cell * n, cell * n))
    for y in range(n):
        for x in range(n):
            out.paste(tile, (x * cell, y * cell))
    return out


def actual_scale(im: Image.Image) -> Image.Image:
    """32px 逻辑格：256 LOD 降采样为 32，再按 8×8 铺回 256（游戏内实际尺度）。"""
    small = im.resize((32, 32), Image.Resampling.LANCZOS)
    out = Image.new("RGB", (256, 256))
    for y in range(8):
        for x in range(8):
            out.paste(small, (x * 32, y * 32))
    return out


def build_board(name: str, before256: Image.Image, cand256: dict[str, Image.Image], before_metrics: dict, cand_metrics: dict) -> None:
    cols = [("微调前", before256)] + [(f"{LEVEL_CN[l]}", cand256[l]) for l in LEVELS]
    margin = 16
    gap = 12
    label_h = 34
    row1_h = 256
    row2_cell = 144
    row2_h = row2_cell * 3
    row3_h = 256
    col_w = max(row2_h, 256)
    W = margin * 2 + len(cols) * col_w + (len(cols) - 1) * gap
    H = margin + label_h + 22 + row1_h + 18 + label_h + row2_h + 18 + label_h + row3_h + 18 + 24
    board = Image.new("RGB", (W, H), (22, 22, 24))
    d = ImageDraw.Draw(board)
    label(d, (margin, 8), f"{name} · 256 LOD（上）/ 3×3 铺贴（中）/ 32px 实际尺度（下）", 20)
    y0 = margin + label_h + 22
    x = margin
    positions = []
    for label_text, im in cols:
        label(d, (x + (col_w - 150) // 2, y0 - 24), label_text, 18)
        tile256 = im.copy()
        board.paste(tile256, (x + (col_w - 256) // 2, y0))
        positions.append(x)
        x += col_w + gap
    # row2 3x3
    y2 = y0 + row1_h + 18 + label_h
    for idx, (label_text, im) in enumerate(cols):
        x2 = positions[idx] + (col_w - row2_h) // 2
        board.paste(tiled(im, 3, row2_cell), (x2, y2))
    # row3 32px actual
    y3 = y2 + row2_h + 18 + label_h
    for idx, (label_text, im) in enumerate(cols):
        x3 = positions[idx] + (col_w - 256) // 2
        board.paste(actual_scale(im), (x3, y3))
    board.save(BOARDS / f"{name}_compare.jpg", quality=93)
    # 指标表（给审核看）
    lines = [f"{name} 指标（256 LOD）"]
    keys = ["std", "lf_std", "hf_std", "dark99", "dark995", "dark12", "mean", "seam_lr", "seam_tb"]
    header = "指标".ljust(10) + "".join(f"{t:>18}" for t, _ in [("微调前", None)] + [(LEVEL_CN[l], None) for l in LEVELS])
    lines.append(header)
    for k in keys:
        row = k.ljust(10) + f"{str(before_metrics[k]):>18}"
        row += "".join(f"{str(cand_metrics[l][k]):>18}" for l in LEVELS)
        lines.append(row)
    (BOARDS / f"{name}_metrics.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    for name in ASSETS:
        master = Image.open(ROOT / "game" / "assets_map_master" / "tiles" / f"{name}.png").convert("RGBA")
        before256 = Image.open(ROOT / "game" / "assets_map_master" / "lod256" / "tiles" / f"{name}.png").convert("RGB")
        rgb = np.asarray(master.convert("RGB"))
        before_m = metrics(np.asarray(before256))
        cands: dict[str, Image.Image] = {}
        cand_m: dict[str, dict] = {}
        for level in LEVELS:
            out = smooth_master(rgb, PARAMS[level])
            out_master = Image.fromarray(out, "RGB").convert("RGBA")
            out_lod = make_lod(out_master, 32, 32, 8).convert("RGB")
            out_master.save(CAND / f"{name}_{level}_master.png", optimize=False)
            out_lod.save(CAND / f"{name}_{level}_lod256.png", optimize=False)
            # 768 母版预览（看大图）
            out_master.convert("RGB").resize((768, 768), Image.Resampling.LANCZOS).save(
                CAND / f"{name}_{level}_master768.jpg", quality=93)
            cands[level] = out_lod
            cand_m[level] = metrics(np.asarray(out_lod))
        build_board(name, before256, cands, before_m, cand_m)
        print(f"=== {name} ===")
        print("before:", before_m)
        for level in LEVELS:
            print(level, cand_m[level])


if __name__ == "__main__":
    main()
