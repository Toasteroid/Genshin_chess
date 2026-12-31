"""Alpha silhouette contract checks for T2 wall/fence pieces and T0 sprites."""
from __future__ import annotations

from typing import Any

import numpy as np
from PIL import Image


def _alpha_array(img: Image.Image) -> np.ndarray:
    return np.asarray(img.convert("RGBA"), dtype=np.float64)[..., 3]


def _downscale_alpha(alpha: np.ndarray, size: tuple[int, int]) -> np.ndarray:
    img = Image.fromarray(np.clip(np.rint(alpha), 0, 255).astype(np.uint8), "L")
    return np.asarray(img.resize(size, Image.Resampling.LANCZOS), dtype=np.float64)


def alpha_metrics(master: Image.Image, old: Image.Image, config: dict | None = None) -> dict[str, Any]:
    """Compare HD master alpha to the original 32x32 logical alpha at display scale."""
    master_rgba = master.convert("RGBA")
    old_rgba = old.convert("RGBA")
    w0, h0 = old_rgba.size
    old_alpha = _alpha_array(old_rgba)
    new_alpha = _downscale_alpha(_alpha_array(master_rgba), (w0, h0))
    fg_old = old_alpha > 127.0
    fg_new = new_alpha > 127.0
    inter = int(np.logical_and(fg_old, fg_new).sum())
    union = int(np.logical_or(fg_old, fg_new).sum())
    iou = float(inter / union) if union > 0 else 1.0
    cov_old = float(fg_old.mean())
    cov_new = float(fg_new.mean())
    cov_delta = abs(cov_new - cov_old)

    def bbox(mask: np.ndarray):
        ys, xs = np.where(mask)
        if xs.size == 0:
            return None
        return [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]

    b_old = bbox(fg_old)
    b_new = bbox(fg_new)
    if b_old is None and b_new is None:
        bbox_delta = 0
    elif b_old is None or b_new is None:
        bbox_delta = max(w0, h0)
    else:
        bbox_delta = max(abs(b_old[i] - b_new[i]) for i in range(4))
    semi = (old_alpha > 25.5) & (old_alpha < 229.5)
    semi_mean = float(np.abs(new_alpha[semi] - old_alpha[semi]).mean()) if semi.any() else 0.0

    # Green spill check near transparent/edge pixels of the HD master
    arr = np.asarray(master_rgba, dtype=np.float64)
    rgb = arr[..., :3]
    a = arr[..., 3]
    near_edge = (a > 0.0) & (a < 254.0)
    if near_edge.any():
        spill = (rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2])) > 24.0
        green_spill_ratio = float((spill & near_edge).sum() / near_edge.sum())
    else:
        green_spill_ratio = 0.0

    thresholds = ((config or {}).get("t2", {}).get("thresholds", {}) if config else {})
    t = {
        "alpha_iou": float(thresholds.get("alpha_iou", 0.98)),
        "bbox_delta": int(thresholds.get("bbox_delta", 1)),
        "coverage_delta": float(thresholds.get("coverage_delta", 0.02)),
        "semi_alpha_mean": float(thresholds.get("semi_alpha_mean", 8.0)),
        "green_spill_ratio": float(thresholds.get("green_spill_ratio", 0.01)),
    }
    checks = {
        "alpha_iou": iou >= t["alpha_iou"],
        "bbox_delta": bbox_delta <= t["bbox_delta"],
        "coverage_delta": cov_delta <= t["coverage_delta"],
        "green_spill_ratio": green_spill_ratio <= t["green_spill_ratio"],
    }
    failures = [k for k, v in checks.items() if not v]
    return {
        "alpha_iou": round(iou, 5), "bbox_old": b_old, "bbox_new": b_new,
        "bbox_delta": bbox_delta, "coverage_old": round(cov_old, 5),
        "coverage_new": round(cov_new, 5), "coverage_delta": round(cov_delta, 5),
        "semi_alpha_mean": round(semi_mean, 4), "green_spill_ratio": round(green_spill_ratio, 5),
        "checks": checks, "pass": len(failures) == 0, "failures": failures,
        "thresholds": t,
    }


def alpha_pair_edge(master_a: Image.Image, master_b: Image.Image, side: str,
                    check_scale: int = 256, strip: int = 4) -> dict[str, Any]:
    """Compare the facing edges of two T2 pieces at check_scale (per logical cell)."""
    a = np.asarray(master_a.convert("RGBA").resize((check_scale, check_scale), Image.Resampling.LANCZOS), dtype=np.float64)
    b = np.asarray(master_b.convert("RGBA").resize((check_scale, check_scale), Image.Resampling.LANCZOS), dtype=np.float64)
    S = int(strip)
    if side == "E":
        sa, sb = a[:, -S:, :], b[:, :S, :]
    elif side == "W":
        sa, sb = a[:, :S, :], b[:, -S:, :]
    elif side == "S":
        sa, sb = a[-S:, :, :], b[:S, :, :]
    elif side == "N":
        sa, sb = a[:S, :, :], b[-S:, :, :]
    else:
        raise ValueError("unknown side: " + side)
    alpha_a = sa[..., 3] / 255.0
    alpha_b = sb[..., 3] / 255.0
    rgba_pm_a = sa[..., :3] * alpha_a[..., None]
    rgba_pm_b = sb[..., :3] * alpha_b[..., None]
    # Seam continuity = strip-mean color continuity (premultiplied over the edge band)
    rgb_pair = float(np.abs(rgba_pm_a.mean(axis=(0, 1)) - rgba_pm_b.mean(axis=(0, 1))).mean())
    alpha_pair = abs(float(sa[..., 3].mean() - sb[..., 3].mean()))
    # Silhouette profile overlap along the edge (per-row for E/W, per-column for N/S)
    if side in ("E", "W"):
        prof_a = (sa[..., 3] > 127.0).mean(axis=1)
        prof_b = (sb[..., 3] > 127.0).mean(axis=1)
    else:
        prof_a = (sa[..., 3] > 127.0).mean(axis=0)
        prof_b = (sb[..., 3] > 127.0).mean(axis=0)
    overlap = float(max(0.0, 1.0 - np.abs(prof_a - prof_b).mean()))
    return {"rgb_pair": round(rgb_pair, 4), "alpha_pair": round(alpha_pair, 4),
            "silhouette_overlap_edge": round(overlap, 4)}
