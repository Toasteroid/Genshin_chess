"""P0 floor (T1 self-tiling) processing: opaque frame cleanup + seam repair + outputs."""
from __future__ import annotations

from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

from hd_geometry import make_lod
from hd_seam import repair_t1, seam_metrics

FLOOR_P0_NAMES = [
    "soil", "mud", "marsh", "woodfloor", "tilestone", "watershallowramp", "mossy",
    "flagstone", "soilrich", "waterdeepramp", "packeddirt", "pavedtile", "carpet",
    "gravel", "ocean",
]


class FloorError(ValueError):
    pass


def find_opaque_inset(rgba: np.ndarray, max_inset: int = 512) -> int:
    """Minimum centered inset (square) whose interior is fully opaque; 0 if already opaque."""
    alpha = rgba[..., 3]
    H, W = alpha.shape
    if int(alpha.min()) == 255:
        return 0
    if H != W:
        raise FloorError("floor raw must be square, got " + str((W, H)))
    for s in range(0, int(max_inset) + 1):
        if int(rgba[s:H - s, s:W - s, 3].min()) == 255:
            return s
    raise FloorError("no fully opaque centered square within inset " + str(max_inset))


def clean_floor_frame(img: Image.Image, max_inset_frac: float = 0.10) -> tuple[Image.Image, dict[str, Any]]:
    """Remove a transparent/dark generation frame by cropping the opaque square and rescaling.

    Floors must be full-bleed opaque; Seedream sometimes returns a thin transparent frame.
    Only a thin frame is auto-corrected; a large frame is severe and must be regenerated.
    """
    rgba = np.asarray(img.convert("RGBA"), dtype=np.uint8)
    H, W = rgba.shape[:2]
    if H != W:
        raise FloorError("floor raw must be square, got " + str((W, H)))
    if int(rgba[..., 3].min()) == 255:
        return img.convert("RGBA"), {"trimmed": False, "inset": 0, "area_frac": 1.0}
    inset = find_opaque_inset(rgba)
    limit = int(round(W * float(max_inset_frac)))
    if inset > limit:
        raise FloorError("transparent frame inset " + str(inset) + "px exceeds limit " + str(limit) + "px")
    inner = img.convert("RGBA").crop((inset, inset, W - inset, H - inset))
    out = inner.resize((W, H), Image.Resampling.LANCZOS)
    arr = np.asarray(out, dtype=np.uint8).copy()
    arr[..., 3] = 255
    out = Image.fromarray(arr, "RGBA")
    area_frac = float((W - 2 * inset) * (H - 2 * inset)) / float(W * H)
    return out, {"trimmed": True, "inset": int(inset), "area_frac": round(area_frac, 5),
                 "rescale": round(float(W) / float(W - 2 * inset), 5)}


def process_floor(raw_img: Image.Image, name: str, config: dict,
                  expected_side: int = 2048) -> dict[str, Any]:
    """Deterministic P0 floor pipeline: square 2K -> opaque cleanup -> T1 seam repair.

    Returns {"ok": bool, ...}. On failure "image" is None and "failures" explains why.
    """
    img = raw_img.convert("RGBA")
    if img.size != (expected_side, expected_side):
        return {"ok": False, "image": None, "failures": ["unexpected raw size " + str(img.size)],
                "repair_used": "none", "frame": None}
    try:
        cleaned, frame = clean_floor_frame(img)
    except FloorError as exc:
        return {"ok": False, "image": None, "failures": ["alpha frame: " + str(exc)],
                "repair_used": "none", "frame": None}
    before = seam_metrics(cleaned, config)
    res = repair_t1(cleaned, name, config)
    record: dict[str, Any] = {
        "ok": bool(res["ok"]),
        "repair_used": res["repair_used"],
        "frame": frame,
        "seam_before": before,
        "seam_after": res["after"],
        "band_repaint": float(res.get("band_repaint", 0.0)),
        "post_mirror_detrend_sigma": res.get("post_mirror_detrend_sigma"),
        "failures": list(res.get("failures", [])),
        "image": None,
    }
    if res["ok"] and res.get("image") is not None:
        out = res["image"].convert("RGBA")
        arr = np.asarray(out, dtype=np.uint8).copy()
        if int(arr[..., 3].min()) != 255:
            arr[..., 3] = 255
            out = Image.fromarray(arr, "RGBA")
        record["image"] = out
        record["seam_final"] = seam_metrics(out, config)
        if not record["seam_final"]["pass"]:
            record["ok"] = False
            record["failures"].append("post-opacity seam check failed: " + ",".join(record["seam_final"]["failures"]))
            record["image"] = None
    return record


def make_runtime_lod(master: Image.Image) -> Image.Image:
    """Runtime 256x256 LOD (8x logical 32px cell) from the 2048 master."""
    if master.size != (2048, 2048):
        raise FloorError("master must be 2048x2048, got " + str(master.size))
    lod = make_lod(master, 32, 32, 8)
    if lod.size != (256, 256):
        raise FloorError("unexpected LOD size " + str(lod.size))
    return lod


def save_floor_outputs(master: Image.Image, master_path: Path | str, lod_path: Path | str) -> None:
    master_path = Path(master_path)
    lod_path = Path(lod_path)
    master_path.parent.mkdir(parents=True, exist_ok=True)
    lod_path.parent.mkdir(parents=True, exist_ok=True)
    master.convert("RGBA").save(master_path, "PNG", optimize=False)
    make_runtime_lod(master).save(lod_path, "PNG", optimize=False)


def edge_band_compare(master: Image.Image) -> dict[str, float]:
    """Simple raw edge difference at 256 (diagnostic, not a gate)."""
    arr = np.asarray(master.convert("RGB").resize((256, 256), Image.Resampling.LANCZOS), dtype=np.float64)
    return {
        "lr": round(float(np.abs(arr[:, 0] - arr[:, -1]).mean()), 3),
        "tb": round(float(np.abs(arr[0, :] - arr[-1, :]).mean()), 3),
    }
