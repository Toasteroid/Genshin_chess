"""T2 variant edge standardization: canonical seam bands, RGBA edge conformance, straight repair."""
from __future__ import annotations

from typing import Any

import numpy as np
from PIL import Image

from hd_alpha import alpha_pair_edge
from hd_seam import blend_axis_seam

SIDE_INDEX = {"N": 0, "S": 1, "E": 2, "W": 3}


def straight_axis(piece: str | None, connect: list[str] | None = None) -> str | None:
    if piece == "r1c2" or (connect is not None and set(connect) == {"E", "W"}):
        return "x"
    if piece == "r2c1" or (connect is not None and set(connect) == {"N", "S"}):
        return "y"
    return None


def connect_sides(cfg: dict, piece: str) -> list[str]:
    return list(cfg["role_labels"][piece]["connect"])


def canonical_edge_band(img: Image.Image, side: str, band_px: int = 256) -> np.ndarray:
    """RGBA edge band in boundary-to-inward order (0..255 float)."""
    arr = np.asarray(img.convert("RGBA"), dtype=np.float64)
    H, W = arr.shape[:2]
    b = max(1, min(int(band_px), W, H))
    if side == "E":
        return arr[:, W - b:W, :][:, ::-1, :].copy()
    if side == "W":
        return arr[:, :b, :].copy()
    if side == "S":
        return arr[H - b:H, :, :][::-1, :, :].copy()
    if side == "N":
        return arr[:b, :, :].copy()
    raise ValueError("unknown side " + side)


def _cos_weights(b: int) -> np.ndarray:
    d = np.arange(b, dtype=np.float64)
    return 0.5 * (1.0 + np.cos(np.pi * d / max(b - 1, 1)))


def conform_edge_to_canonical(img: Image.Image, side: str, canonical_band: np.ndarray,
                              band_px: int | None = None) -> tuple[Image.Image, dict[str, Any]]:
    """Blend RGB+alpha on one connecting side toward a canonical RGBA edge band.

    Only the connecting side band is touched; alpha, silhouette and pixels outside the band stay unchanged.
    """
    rgba = np.asarray(img.convert("RGBA"), dtype=np.uint8)
    arr = rgba.astype(np.float64)
    H, W = arr.shape[:2]
    band = np.asarray(canonical_band, dtype=np.float64)
    b = int(band.shape[0] if side in ("E", "W") else band.shape[1])
    if band_px is not None:
        b = min(int(band_px), b)
    b = max(1, min(b, W, H))
    w = _cos_weights(b)
    out = arr.copy()
    if side == "W":
        target = band[:, :b, :]
        out[:, :b, :] = arr[:, :b, :] * (1.0 - w[None, :, None]) + target * w[None, :, None]
        region = (slice(None), slice(0, b))
    elif side == "E":
        target = band[:, :b, :][:, ::-1, :]
        ww = w[::-1]
        out[:, W - b:W, :] = arr[:, W - b:W, :] * (1.0 - ww[None, :, None]) + target * ww[None, :, None]
        region = (slice(None), slice(W - b, W))
    elif side == "N":
        target = band[:b, :, :]
        out[:b, :, :] = arr[:b, :, :] * (1.0 - w[:, None, None]) + target * w[:, None, None]
        region = (slice(0, b), slice(None))
    elif side == "S":
        target = band[:b, :, :][::-1, :, :]
        ww = w[::-1]
        out[H - b:H, :, :] = arr[H - b:H, :, :] * (1.0 - ww[:, None, None]) + target * ww[:, None, None]
        region = (slice(H - b, H), slice(None))
    else:
        raise ValueError("unknown side " + side)
    diff = np.abs(out[region[0], region[1], :] - arr[region[0], region[1], :])
    repaint = float(diff.mean() / 255.0 * 100.0)
    result = np.clip(np.rint(out), 0, 255).astype(np.uint8)
    return Image.fromarray(result, "RGBA"), {"side": side, "band_px": b, "band_repaint": round(repaint, 4)}


def canonicalize_straight(img: Image.Image, axis: str, band_px: int = 256) -> tuple[Image.Image, np.ndarray, dict[str, Any]]:
    """Make both facing edges of a straight piece share one family canonical RGBA band."""
    if axis == "x":
        band = (canonical_edge_band(img, "E", band_px) + canonical_edge_band(img, "W", band_px)) / 2.0
        out, i1 = conform_edge_to_canonical(img, "W", band, band_px)
        out, i2 = conform_edge_to_canonical(out, "E", band, band_px)
        return out, band, {"axis": "x", "band_px": i1["band_px"], "repaint_w": i1["band_repaint"], "repaint_e": i2["band_repaint"]}
    if axis == "y":
        band = (canonical_edge_band(img, "S", band_px) + canonical_edge_band(img, "N", band_px)) / 2.0
        out, i1 = conform_edge_to_canonical(img, "N", band, band_px)
        out, i2 = conform_edge_to_canonical(out, "S", band, band_px)
        return out, band, {"axis": "y", "band_px": i1["band_px"], "repaint_n": i1["band_repaint"], "repaint_s": i2["band_repaint"]}
    raise ValueError("unknown axis " + axis)


def conform_piece_variant(img: Image.Image, piece: str, cfg: dict,
                          canonical_v: np.ndarray, canonical_h: np.ndarray,
                          band_px: int | None = None) -> tuple[Image.Image, list[dict[str, Any]]]:
    """Conform every declared connecting side of a variant to the family canonical bands.

    E/W connections use canonical_v (from horizontal straight r1c2); N/S use canonical_h (from vertical r2c1).
    Non-connecting sides keep their free redesigned silhouette/decorations.
    """
    bpx = int(band_px if band_px is not None else cfg.get("t2", {}).get("edge_band", {}).get("band_px", 256))
    out = img
    reports: list[dict[str, Any]] = []
    for side in connect_sides(cfg, piece):
        band = canonical_v if side in ("E", "W") else canonical_h
        out, info = conform_edge_to_canonical(out, side, band, bpx)
        reports.append(info)
    return out, reports


def seam_pair_pass(img_a: Image.Image, img_b: Image.Image, side: str, cfg: dict) -> tuple[bool, dict]:
    th = cfg["t2"]["edge_thresholds"]
    m = alpha_pair_edge(img_a, img_b, side, cfg["t2"]["check_scale"], cfg["t2"]["strip"])
    ok = (m["rgb_pair"] <= float(th["rgb_pair"]) and m["alpha_pair"] <= float(th["alpha_pair"])
          and m["silhouette_overlap_edge"] >= float(th["silhouette_overlap"]))
    return ok, m
