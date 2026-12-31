"""Geometry / aspect ratio / master + LOD helpers for map HD assets."""
from __future__ import annotations

from math import gcd
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image


class GeometryError(ValueError):
    pass


def aspect_contract(w0: int, h0: int) -> tuple[int, int]:
    g = gcd(w0, h0)
    return (w0 // g, h0 // g)


def check_ratio(W: int, H: int, w0: int, h0: int) -> bool:
    return W * h0 == H * w0 and W % w0 == 0 and H % h0 == 0


def require_ratio(W: int, H: int, w0: int, h0: int, label: str = "image") -> None:
    if not check_ratio(W, H, w0, h0):
        raise GeometryError(
            label + ": ratio mismatch " + str((W, H)) + " vs original " + str((w0, h0))
            + " (need W*h0 == H*w0 and integer multiples)"
        )


def master_plan_for_asset(w0: int, h0: int, cls: str, image_w: int, image_h: int,
                          config: dict) -> dict[str, Any]:
    """Validate a generated image and return the lossless master crop plan.

    P0/P1 (T1/T2) are strict: generated image must already be the 1:1 2K square
    (2048x2048), because cropping would break periodicity / edge continuity.
    T0/T3 may be cropped by an integer multiple from a proportional bucket.
    """
    geo = config.get("geometry", {})
    runtime = config.get("runtime", {})
    expected_side = int(runtime.get("expected_master_p0p1", 2048))
    if cls in ("T1", "T2"):
        if image_w != image_h:
            raise GeometryError("T1/T2 requires square 2K generation, got " + str((image_w, image_h)))
        if image_w != expected_side:
            raise GeometryError("T1/T2 requires " + str(expected_side) + "x" + str(expected_side) + ", got " + str((image_w, image_h)))
        W = w0 * int(runtime.get("master_scale_p0p1", 64))
        H = h0 * int(runtime.get("master_scale_p0p1", 64))
        require_ratio(W, H, w0, h0, "master plan")
        if (W, H) != (image_w, image_h):
            raise GeometryError("unexpected T1/T2 master size " + str((W, H)) + " from original " + str((w0, h0)))
        return {"crop": None, "master_size": [W, H], "master_scale": W // w0,
                "bucket": [image_w, image_h], "generated_size": [image_w, image_h]}
    # generic T0/T3: choose an integer multiple inside the generated bucket
    p, q = aspect_contract(w0, h0)
    bucket_error = abs((image_w / image_h) / (p / q) - 1.0)
    tol = float(geo.get("crop_aspect_tolerance", 0.10))
    if bucket_error > tol + 1e-9:
        raise GeometryError(
            "bucket aspect error " + format(bucket_error, ".3f") + " exceeds tolerance " + str(tol)
            + " for generated " + str((image_w, image_h)) + " vs " + str((p, q))
        )
    k = min(image_w // w0, image_h // h0)
    max_side = int(runtime.get("master_max_side", 2048))
    min_side = int(runtime.get("master_min_side", 1024))
    while k > 0 and max(w0 * k, h0 * k) > max_side:
        k -= 1
    if k <= 0:
        raise GeometryError("generated image too small for integer crop")
    W, H = w0 * k, h0 * k
    if max(W, H) < min_side:
        raise GeometryError("master max side " + str(max(W, H)) + " below min " + str(min_side))
    require_ratio(W, H, w0, h0, "master plan")
    left = (image_w - W) // 2
    top = (image_h - H) // 2
    return {"crop": [left, top, left + W, top + H], "master_size": [W, H], "master_scale": k,
            "bucket": [image_w, image_h], "generated_size": [image_w, image_h]}


def apply_master_plan(img: Image.Image, pl: dict, w0: int, h0: int) -> Image.Image:
    if img.mode != "RGBA":
        img = img.convert("RGBA")
    if pl.get("crop"):
        img = img.crop(tuple(pl["crop"]))
    W, H = pl["master_size"]
    if img.size != (W, H):
        raise GeometryError("master size mismatch after crop: " + str(img.size) + " vs " + str((W, H)))
    require_ratio(W, H, w0, h0, "master")
    return img


def make_lod(master: Image.Image, w0: int, h0: int, s: int = 8) -> Image.Image:
    """Premultiplied-alpha Lanczos LOD; output size is (w0*s, h0*s)."""
    if master.mode != "RGBA":
        master = master.convert("RGBA")
    W, H = w0 * s, h0 * s
    require_ratio(W, H, w0, h0, "lod")
    arr = np.asarray(master, dtype=np.uint8)
    if int(arr[..., 3].min()) == 255:
        return master.convert("RGB").convert("RGBA").resize((W, H), Image.Resampling.LANCZOS)
    rgb = arr[..., :3].astype(np.float64) / 255.0
    alpha = arr[..., 3].astype(np.float64) / 255.0
    premul = np.clip(rgb * alpha[..., None] * 255.0, 0, 255).astype(np.uint8)
    premul_img = Image.fromarray(premul, "RGB").resize((W, H), Image.Resampling.LANCZOS)
    alpha_img = Image.fromarray(arr[..., 3], "L").resize((W, H), Image.Resampling.LANCZOS)
    pm = np.asarray(premul_img, dtype=np.float64)
    al = np.asarray(alpha_img, dtype=np.float64)
    out_rgb = np.zeros_like(pm)
    nz = al > 0.0
    out_rgb[nz] = np.clip(pm[nz] / (al[nz][:, None] / 255.0), 0, 255)
    out = np.zeros((H, W, 4), dtype=np.uint8)
    out[..., :3] = np.rint(out_rgb).astype(np.uint8)
    out[..., 3] = np.rint(al).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def validate_runtime_texture(actual_size: tuple[int, int], w0: int, h0: int, s: int = 8) -> None:
    W, H = w0 * s, h0 * s
    require_ratio(actual_size[0], actual_size[1], w0, h0, "runtime")
    if actual_size != (W, H):
        raise GeometryError("runtime size " + str(actual_size) + " != expected " + str((W, H)))
