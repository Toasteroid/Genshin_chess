"""T1 self-tiling metrics and deterministic repairs (detrend + mirror cross-fade)."""
from __future__ import annotations

from typing import Any

import numpy as np
from PIL import Image


class SeamError(ValueError):
    pass


def _clamp_int(v: float, lo: int, hi: int) -> int:
    return max(lo, min(hi, int(round(v))))


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    if edge1 <= edge0:
        return np.ones_like(x)
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def premult_resize(img: Image.Image, L: int) -> tuple[np.ndarray, np.ndarray]:
    """Return (premultiplied RGB float array 0..255, alpha float array 0..255), shape LxL."""
    rgba = np.asarray(img.convert("RGBA"), dtype=np.float64)
    alpha = rgba[..., 3] / 255.0
    rgb = rgba[..., :3]
    premul = (rgb * alpha[..., None]).astype(np.float32)
    pm_img = Image.fromarray(np.clip(np.rint(premul), 0, 255).astype(np.uint8), "RGB").resize((L, L), Image.Resampling.LANCZOS)
    a_img = Image.fromarray(np.rint(rgba[..., 3]).astype(np.uint8), "L").resize((L, L), Image.Resampling.LANCZOS)
    return np.asarray(pm_img, dtype=np.float64), np.asarray(a_img, dtype=np.float64)


def _wrap_box3x3(arr: np.ndarray) -> np.ndarray:
    if arr.ndim == 2:
        padded = np.pad(arr, ((1, 1), (1, 1)), mode="wrap")
        acc = np.zeros_like(arr, dtype=np.float64)
        for dy in range(3):
            for dx in range(3):
                acc += padded[dy:dy + arr.shape[0], dx:dx + arr.shape[1]]
        return acc / 9.0
    padded = np.pad(arr, ((1, 1), (1, 1), (0, 0)), mode="wrap")
    acc = np.zeros_like(arr, dtype=np.float64)
    for dy in range(3):
        for dx in range(3):
            acc += padded[dy:dy + arr.shape[0], dx:dx + arr.shape[1], :]
    return acc / 9.0


def _strip_scores(rgb: np.ndarray, alpha: np.ndarray, S: int) -> tuple[float, float, float, float]:
    left = rgb[:, :S, :].mean(axis=(0, 1))
    right = rgb[:, -S:, :].mean(axis=(0, 1))
    top = rgb[:S, :, :].mean(axis=(0, 1))
    bottom = rgb[-S:, :, :].mean(axis=(0, 1))
    rgb_h = float(np.abs(left - right).mean())
    rgb_v = float(np.abs(top - bottom).mean())
    a_left = alpha[:, :S].mean()
    a_right = alpha[:, -S:].mean()
    a_top = alpha[:S, :].mean()
    a_bottom = alpha[-S:, :].mean()
    alpha_h = float(abs(a_left - a_right))
    alpha_v = float(abs(a_top - a_bottom))
    return (rgb_h + rgb_v) / 2.0, (alpha_h + alpha_v) / 2.0, max(rgb_h, rgb_v), max(alpha_h, alpha_v)


def _rescore_3x3(rgb: np.ndarray, alpha: np.ndarray, S: int) -> tuple[float, float]:
    L = rgb.shape[0]
    tiled_rgb = np.tile(rgb, (3, 3, 1))
    tiled_a = np.tile(alpha, (3, 3))
    scores = []
    for boundary in (L, 2 * L):
        left_rgb = tiled_rgb[:, boundary - S:boundary, :].mean(axis=(0, 1))
        right_rgb = tiled_rgb[:, boundary:boundary + S, :].mean(axis=(0, 1))
        top_rgb = tiled_rgb[boundary - S:boundary, :, :].mean(axis=(0, 1))
        bottom_rgb = tiled_rgb[boundary:boundary + S, :, :].mean(axis=(0, 1))
        s1 = (float(np.abs(left_rgb - right_rgb).mean()) + float(np.abs(top_rgb - bottom_rgb).mean())) / 2.0
        left_a = tiled_a[:, boundary - S:boundary].mean()
        right_a = tiled_a[:, boundary:boundary + S].mean()
        top_a = tiled_a[boundary - S:boundary, :].mean()
        bottom_a = tiled_a[boundary:boundary + S, :].mean()
        s2 = (abs(float(left_a - right_a)) + abs(float(top_a - bottom_a))) / 2.0
        scores.append((s1, s2))
    return float(np.mean([s[0] for s in scores])), float(np.max([s[0] for s in scores]))


def _edge_outlier(rgb: np.ndarray, alpha: np.ndarray) -> float:
    seam_v = np.abs(rgb[:, 0, :] - rgb[:, -1, :]).mean(axis=1)
    seam_h = np.abs(rgb[0, :, :] - rgb[-1, :, :]).mean(axis=1)
    seam = np.concatenate([seam_v, seam_h])
    internal_x = np.abs(rgb[:, 1:, :] - rgb[:, :-1, :]).mean(axis=2).ravel()
    internal_y = np.abs(rgb[1:, :, :] - rgb[:-1, :, :]).mean(axis=2).ravel()
    internal = np.concatenate([internal_x, internal_y])
    seam_p95 = float(np.percentile(seam, 95))
    if seam_p95 <= 1e-6:
        return 0.0
    internal_p95 = float(np.percentile(internal, 95))
    return seam_p95 / max(internal_p95, 1.0)


def _lowfreq_range(img: Image.Image) -> float:
    rgba = np.asarray(img.convert("RGBA"), dtype=np.float64)
    alpha = rgba[..., 3] / 255.0
    premul = rgba[..., :3] * alpha[..., None]
    pm_img = Image.fromarray(np.clip(np.rint(premul), 0, 255).astype(np.uint8), "RGB").resize((16, 16), Image.Resampling.BOX)
    arr = np.asarray(pm_img, dtype=np.float64)
    lum = 0.2126 * arr[..., 0] + 0.7152 * arr[..., 1] + 0.0722 * arr[..., 2]
    return float(lum.max() - lum.min())


def seam_metrics(img: Image.Image, config: dict) -> dict[str, Any]:
    cfg = config["t1"]
    th = cfg["thresholds"]
    result: dict[str, Any] = {}
    failures: list[str] = []
    lf = _lowfreq_range(img)
    result["lowfreq_range"] = lf
    if lf > float(th["lowfreq_range"]):
        failures.append("lowfreq_range " + format(lf, ".3f") + " > " + str(th["lowfreq_range"]))
    for L in cfg["check_scales"]:
        rgb, alpha = premult_resize(img, int(L))
        S = _clamp_int(int(L) / int(cfg["strip_divisor"]), int(cfg["strip_min"]), int(cfg["strip_max"]))
        rgb_b = _wrap_box3x3(rgb)
        a_b = _wrap_box3x3(alpha)
        rgb_score, alpha_score, rgb_max, alpha_max = _strip_scores(rgb_b, a_b, S)
        rescore3, rescore3_max = _rescore_3x3(rgb_b, a_b, S)
        outlier = _edge_outlier(rgb, alpha)
        key = "L" + str(L)
        t = th[key]
        entry = {
            "rgb": round(rgb_score, 4), "alpha": round(alpha_score, 4),
            "rgb_max": round(rgb_max, 4), "alpha_max": round(alpha_max, 4),
            "rescore3": round(rescore3, 4), "rescore3_max": round(rescore3_max, 4),
            "outlier": round(outlier, 4), "strip": S, "check_size": int(L),
            "pass": True, "failures": [],
        }
        if rgb_score > float(t["rgb"]):
            entry["failures"].append("rgb")
            entry["pass"] = False
        if alpha_score > float(t["alpha"]):
            entry["failures"].append("alpha")
            entry["pass"] = False
        if rescore3 > float(t["rescore3"]):
            entry["failures"].append("rescore3")
            entry["pass"] = False
        if outlier > float(t["outlier"]):
            entry["failures"].append("outlier")
            entry["pass"] = False
        result[key] = entry
        if not entry["pass"]:
            failures.append(key + ":" + ",".join(entry["failures"]))
    result["pass"] = len(failures) == 0
    result["failures"] = failures
    return result


def toroidal_detrend(img: Image.Image, sigma_frac: float = 0.08) -> Image.Image:
    """Remove broad lighting/vignette in the wrapped (toroidal) domain; alpha unchanged."""
    rgba_in = img.convert("RGBA")
    arr = np.asarray(rgba_in, dtype=np.float64) / 255.0
    rgb = arr[..., :3]
    alpha = arr[..., 3]
    H, W = rgb.shape[:2]
    F = np.fft.rfft2(rgb, axes=(0, 1))
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.rfftfreq(W)[None, :]
    sigma = max(1.0, float(sigma_frac) * min(W, H))
    G = np.exp(-2.0 * (np.pi ** 2) * (sigma ** 2) * (fx ** 2 + fy ** 2))
    low = np.fft.irfft2(F * G[..., None], s=(H, W), axes=(0, 1))
    mean = rgb.mean(axis=(0, 1), keepdims=True)
    out_rgb = np.clip(rgb - low + mean, 0.0, 1.0)
    out = np.zeros_like(arr)
    out[..., :3] = out_rgb
    out[..., 3] = alpha
    return Image.fromarray(np.rint(out * 255.0).astype(np.uint8), "RGBA")


def roll_mirror_crossfade(img: Image.Image, band_frac: float = 1.0 / 16.0,
                          min_band_px: int = 4, max_band_px: int = 128,
                          center_weight: float = 0.5) -> tuple[Image.Image, dict[str, Any]]:
    """Offset-by-half + local mirror cross-fade; alpha unchanged, outside band bit-identical."""
    rgba = np.asarray(img.convert("RGBA"), dtype=np.uint8)
    H, W = rgba.shape[:2]
    if H < 8 or W < 8:
        raise SeamError("image too small for mirror cross-fade")
    h = _clamp_int(min(W, H) * float(band_frac), int(min_band_px), int(max_band_px))
    rgb = rgba[..., :3].astype(np.float64)
    alpha = rgba[..., 3]
    rolled = np.roll(np.roll(rgb, H // 2, axis=0), W // 2, axis=1)
    yy, xx = np.mgrid[0:H, 0:W]
    dx = np.abs((xx + 0.5) - W / 2.0)
    dy = np.abs((yy + 0.5) - H / 2.0)
    wx = float(center_weight) * (1.0 - _smoothstep(0.0, float(h), dx))
    wy = float(center_weight) * (1.0 - _smoothstep(0.0, float(h), dy))
    mask_x = dx < float(h)
    mask_y = dy < float(h)
    band_mask = mask_x | mask_y
    before = rolled.copy()
    mirror_x = rolled[:, ::-1, :]
    step1 = rolled * (1.0 - wx[..., None]) + mirror_x * wx[..., None]
    mirror_y = step1[::-1, :, :]
    step2 = step1 * (1.0 - wy[..., None]) + mirror_y * wy[..., None]
    after = step2
    out_rgb = np.roll(np.roll(after, -(H // 2), axis=0), -(W // 2), axis=1)
    out = np.zeros_like(rgba)
    out[..., :3] = np.clip(np.rint(out_rgb), 0, 255).astype(np.uint8)
    out[..., 3] = alpha
    # bit-identical promise: pixels outside band in rolled space are untouched, so after roll-back
    # the same is true relative to the original image. (alpha was never blended and rolls back.)
    diff = np.abs(after - before)
    band_repaint = float(diff[band_mask].mean() / 255.0 * 100.0) if band_mask.any() else 0.0
    band_area_fraction = float(band_mask.mean())
    metrics = {
        "band_half_px": h, "band_repaint": round(band_repaint, 4),
        "band_area_fraction": round(band_area_fraction, 4),
        "band_area_warning": band_area_fraction > 0.30,
    }
    return Image.fromarray(out, "RGBA"), metrics


def blend_axis_seam(img: Image.Image, axis: str, band_frac: float = 1.0 / 16.0,
                     min_band_px: int = 4, max_band_px: int = 128,
                     center_weight: float = 0.5) -> tuple[Image.Image, dict[str, Any]]:
    """One-axis roll + mirror cross-fade for T2 straight runs (E-W: axis=x, N-S: axis=y).

    Only RGB is blended; alpha is preserved exactly so the sprite silhouette stays intact.
    Pixels outside the outer edge band remain bit-identical.
    """
    if axis not in ("x", "y"):
        raise SeamError("axis must be x or y")
    rgba = np.asarray(img.convert("RGBA"), dtype=np.uint8)
    H, W = rgba.shape[:2]
    rgb = rgba[..., :3].astype(np.float64)
    alpha = rgba[..., 3]
    if axis == "x":
        rolled = np.roll(rgb, W // 2, axis=1)
        h = _clamp_int(W * float(band_frac), int(min_band_px), int(max_band_px))
        xx = np.arange(W, dtype=np.float64)
        d = np.abs((xx + 0.5) - W / 2.0)
        w = float(center_weight) * (1.0 - _smoothstep(0.0, float(h), d))
        band_mask = d < float(h)
        mirror = rolled[:, ::-1, :]
        step = rolled * (1.0 - w[None, :, None]) + mirror * w[None, :, None]
        out_rgb = np.roll(step, -(W // 2), axis=1)
        band_area = float(band_mask.mean())
    else:
        rolled = np.roll(rgb, H // 2, axis=0)
        h = _clamp_int(H * float(band_frac), int(min_band_px), int(max_band_px))
        yy = np.arange(H, dtype=np.float64)
        d = np.abs((yy + 0.5) - H / 2.0)
        w = float(center_weight) * (1.0 - _smoothstep(0.0, float(h), d))
        band_mask = d < float(h)
        mirror = rolled[::-1, :, :]
        step = rolled * (1.0 - w[:, None, None]) + mirror * w[:, None, None]
        out_rgb = np.roll(step, -(H // 2), axis=0)
        band_area = float(band_mask.mean())
    diff = np.abs(step - rolled)
    band_repaint = float(diff[:, band_mask, :].mean() / 255.0 * 100.0) if axis == "x" else float(diff[band_mask, :, :].mean() / 255.0 * 100.0)
    out = np.zeros_like(rgba)
    out[..., :3] = np.clip(np.rint(out_rgb), 0, 255).astype(np.uint8)
    out[..., 3] = alpha
    return Image.fromarray(out, "RGBA"), {
        "axis": axis, "band_half_px": h, "band_repaint": round(band_repaint, 4),
        "band_area_fraction": round(band_area, 4),
    }


def repair_t1(img: Image.Image, material_name: str, config: dict) -> dict[str, Any]:
    """Deterministic T1 repair chain: detrend, then (if allowed) mirror cross-fade."""
    before = seam_metrics(img, config)
    if before["pass"]:
        return {"ok": True, "image": img.copy(), "repair_used": "none", "before": before,
                "after": before, "band_repaint": 0.0, "mirror": None, "failures": []}
    cfg = config["t1"]
    mirror_allowed = material_name in cfg.get("mirror_allowed_names", [])
    sigma_frac = float(cfg.get("detrend", {}).get("sigma_frac", 0.08))
    detrended = toroidal_detrend(img, sigma_frac)
    after_detrend = seam_metrics(detrended, config)
    if after_detrend["pass"]:
        return {"ok": True, "image": detrended, "repair_used": "detrend", "before": before,
                "after": after_detrend, "band_repaint": 0.0, "mirror": None, "failures": []}
    attempts = ["detrend_failed:" + ",".join(after_detrend["failures"])]
    if not mirror_allowed:
        attempts.append("mirror_disallowed_for_" + material_name)
        return {"ok": False, "image": None, "repair_used": "detrend_only_failed", "before": before,
                "after": after_detrend, "band_repaint": 0.0, "mirror": None, "failures": attempts}
    mcfg = cfg.get("mirror", {})
    mirrored, minfo = roll_mirror_crossfade(
        detrended, band_frac=float(mcfg.get("band_frac", 1.0 / 16.0)),
        min_band_px=int(mcfg.get("min_band_px", 4)), max_band_px=int(mcfg.get("max_band_px", 128)),
        center_weight=float(mcfg.get("center_weight", 0.5)),
    )
    after_mirror = seam_metrics(mirrored, config)
    band_limit = float(cfg["thresholds"]["band_repaint"])
    ok = bool(after_mirror["pass"]) and minfo["band_repaint"] <= band_limit
    repair_used = "detrend+mirror" if ok else "mirror_rejected"
    extra: dict[str, Any] = {}
    # Seam is already repaired by mirror; only the flat-light lowfreq gate may remain.
    # A further toroidal detrend keeps periodicity and does not touch the mirror band.
    lowfreq_only = bool(after_mirror["failures"]) and all(
        f.startswith("lowfreq_range") for f in after_mirror["failures"])
    if not ok and lowfreq_only and minfo["band_repaint"] <= band_limit:
        for sig in cfg.get("post_mirror_detrend_sigmas", [0.06, 0.05, 0.04, 0.03]):
            post = toroidal_detrend(mirrored, float(sig))
            post_metrics = seam_metrics(post, config)
            if post_metrics["pass"]:
                mirrored = post
                after_mirror = post_metrics
                ok = True
                repair_used = "detrend+mirror+detrend"
                extra["post_mirror_detrend_sigma"] = float(sig)
                break
        if not ok:
            attempts.append("post_mirror_detrend_failed")
    if not ok:
        attempts.append("mirror_failed:" + ",".join(after_mirror["failures"]))
        if minfo["band_repaint"] > band_limit:
            attempts.append("band_repaint " + format(minfo["band_repaint"], ".3f") + " > " + str(band_limit))
    result = {"ok": ok, "image": mirrored if ok else None,
              "repair_used": repair_used if ok else "mirror_rejected",
              "before": before, "after": after_mirror, "band_repaint": minfo["band_repaint"],
              "mirror": minfo, "failures": attempts}
    result.update(extra)
    return result
