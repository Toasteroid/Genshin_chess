"""Map HD v2: family atlas generation support, splitting, deterministic correction, OAG validation."""
from __future__ import annotations

import json
import math
import shutil
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hd_spec import GAME_ROOT, runtime_path, load_config
from hd_alpha import alpha_pair_edge
from hd_t2_edges import (canonical_edge_band, canonicalize_straight, conform_edge_to_canonical,
                         conform_piece_variant, seam_pair_pass)

STAGING = Path(__file__).resolve().parent / "_staging" / "family_v2"
FAMILIES = {
  "bricks": "assets/ui/wall/wall_atlas_bricks",
  "Picket_Planks": "assets/ui/fence/Picket_Planks",
}
OLD_DOOR = "assets/ui/wall/door_doorsimple.png"
CELLS = 4


def make_old_atlas_ref(family: str, out_path: Path, size: int = 2048) -> Path:
    folder = GAME_ROOT / FAMILIES[family]
    cell = size // CELLS
    atlas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for r in range(CELLS):
        for c in range(CELLS):
            p = folder / ("r%dc%d.png" % (r, c))
            im = Image.open(p).convert("RGBA").resize((cell, cell), Image.Resampling.NEAREST)
            atlas.paste(im, (c * cell, r * cell), im)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(out_path)
    return out_path


def make_old_piece_ref(rel_res: str, out_path: Path, size: int = 2048) -> Path:
    im = Image.open(runtime_path(rel_res)).convert("RGBA").resize((size, size), Image.Resampling.NEAREST)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    im.save(out_path)
    return out_path


def split_atlas(img: Image.Image, cell_size: int = 512) -> dict[str, Image.Image]:
    im = img.convert("RGBA")
    if im.size != (cell_size * CELLS, cell_size * CELLS):
        raise ValueError("atlas must be 2048x2048 for 512 cells, got " + str(im.size))
    cells: dict[str, Image.Image] = {}
    for r in range(CELLS):
        for c in range(CELLS):
            label = "r%dc%d" % (r, c)
            cells[label] = im.crop((c * cell_size, r * cell_size, (c + 1) * cell_size, (r + 1) * cell_size))
    return cells


def cell_is_severe(cell: Image.Image) -> tuple[bool, str]:
    arr = np.asarray(cell.convert("RGBA"), dtype=np.float64)
    alpha = arr[..., 3] / 255.0
    cov = float((alpha > 0.5).mean())
    if cov < 0.02:
        return True, "empty (opaque coverage < 2%)"
    if cov > 0.97:
        return True, "opaque full-cell background (coverage > 97%)"
    return False, ""


def center_cell(cell: Image.Image, max_shift_frac: float = 0.12) -> tuple[Image.Image, dict[str, Any]]:
    arr = np.asarray(cell.convert("RGBA"), dtype=np.uint8)
    alpha = arr[..., 3] > 127
    ys, xs = np.where(alpha)
    if len(xs) == 0:
        return cell, {"shifted": False}
    H, W = alpha.shape
    cx = (xs.min() + xs.max()) / 2.0
    cy = (ys.min() + ys.max()) / 2.0
    dx = int(round(W / 2.0 - cx))
    dy = int(round(H / 2.0 - cy))
    if abs(dx) > W * max_shift_frac or abs(dy) > H * max_shift_frac or (dx == 0 and dy == 0):
        return cell, {"shifted": False, "dx": dx, "dy": dy}
    out = np.zeros_like(arr)
    src_x0 = max(0, -dx); src_x1 = min(W, W - dx)
    src_y0 = max(0, -dy); src_y1 = min(H, H - dy)
    out[src_y0 + dy:src_y1 + dy, src_x0 + dx:src_x1 + dx, :] = arr[src_y0:src_y1, src_x0:src_x1, :]
    return Image.fromarray(out, "RGBA"), {"shifted": True, "dx": dx, "dy": dy}


def wall_band_mask(size: int, side: str) -> np.ndarray:
    """Boolean mask (shape HxW) for fixed 22/32 wall inner band along edge axis."""
    a = int(round(5.0 * size / 32.0)); b = int(round(27.0 * size / 32.0))
    m = np.zeros((size, size), dtype=bool)
    if side in ("E", "W"):
        m[a:b, :] = True
    else:
        m[:, a:b] = True
    return m


def normalize_wall_band_alpha(img: Image.Image, side: str) -> Image.Image:
    """For wall-family connecting side: alpha = 255 on the 22px inner band, 0 outside (RGB untouched)."""
    arr = np.asarray(img.convert("RGBA"), dtype=np.float64)
    H, W = arr.shape[:2]
    out = arr.copy()
    if side in ("E", "W"):
        b = int(round(0.125 * W))
        if side == "W":
            region = (slice(None), slice(0, b))
            m = wall_band_mask(H, "W")[:, :b]
        else:
            region = (slice(None), slice(W - b, W))
            m = wall_band_mask(H, "E")[:, W - b:W]
    else:
        b = int(round(0.125 * H))
        if side == "N":
            region = (slice(0, b), slice(None))
            m = wall_band_mask(W, "N")[:b, :]
        else:
            region = (slice(H - b, H), slice(None))
            m = wall_band_mask(W, "S")[H - b:H, :]
    out[region[0], region[1], 3] = np.where(m, 255.0, 0.0)
    return Image.fromarray(np.clip(np.rint(out), 0, 255).astype(np.uint8), "RGBA")


def fix_family(family: str, atlas: Image.Image, cfg: dict) -> dict[str, Any]:
    outdir = STAGING / family
    if outdir.exists():
        shutil.rmtree(outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    raw_cells = split_atlas(atlas, int(cfg["family_atlas"]["cell_size"]))
    cells: dict[str, Image.Image] = {}
    severe: dict[str, str] = {}
    corrections: dict[str, Any] = {}
    for label, cell in raw_cells.items():
        bad, why = cell_is_severe(cell)
        if bad:
            severe[label] = why
            cells[label] = cell
            continue
        c2, info = center_cell(cell)
        corrections[label] = {"center": info}
        cells[label] = c2
    if severe:
        return {"family": family, "severe": severe, "cells": {}, "corrections": corrections}
    is_wall = family in ("bricks", "planks")
    # straight canonical bands
    c_r1c2 = cells["r1c2"]
    c_r2c1 = cells["r2c1"]
    band_px = int(cfg["family_atlas"]["band_px"])
    if is_wall:
        c_r1c2 = normalize_wall_band_alpha(c_r1c2, "E"); c_r1c2 = normalize_wall_band_alpha(c_r1c2, "W")
        c_r2c1 = normalize_wall_band_alpha(c_r2c1, "N"); c_r2c1 = normalize_wall_band_alpha(c_r2c1, "S")
    fixed_r1c2, v_band, info_v = canonicalize_straight(c_r1c2, "x", band_px)
    fixed_r2c1, h_band, info_h = canonicalize_straight(c_r2c1, "y", band_px)
    if is_wall:
        # enforce fixed 22px alpha band on canonical bands
        H = W = cells["r1c2"].size[1]
        a = int(round(5.0 * H / 32.0)); b = int(round(27.0 * H / 32.0))
        v_band = v_band.copy(); h_band = h_band.copy()
        v_band[..., 3] = 0.0; v_band[a:b, :, 3] = 255.0
        h_band[..., 3] = 0.0; h_band[:, a:b, 3] = 255.0
        fixed_r1c2, _ = conform_edge_to_canonical(c_r1c2, "W", v_band, band_px)
        fixed_r1c2, _ = conform_edge_to_canonical(fixed_r1c2, "E", v_band, band_px)
        fixed_r2c1, _ = conform_edge_to_canonical(c_r2c1, "N", h_band, band_px)
        fixed_r2c1, _ = conform_edge_to_canonical(fixed_r2c1, "S", h_band, band_px)
    cells["r1c2"] = fixed_r1c2
    cells["r2c1"] = fixed_r2c1
    for label in cells:
        if label in ("r1c2", "r2c1"):
            continue
        fixed, reps = conform_piece_variant(cells[label], label, cfg, v_band, h_band, band_px)
        if is_wall:
            # enforce 22px band on every connecting edge of walls
            for side in cfg["role_labels"][label]["connect"]:
                band = v_band if side in ("E", "W") else h_band
                fixed, _ = conform_edge_to_canonical(fixed, side, band, band_px)
                fixed = normalize_wall_band_alpha(fixed, side)
        cells[label] = fixed
        corrections[label] = {"edges": reps}
    for label, cell in cells.items():
        cell.save(outdir / (label + ".png"))
    # preview atlas
    prev = Image.new("RGB", (1024, 1024), (28, 28, 32))
    for r in range(4):
        for c in range(4):
            label = "r%dc%d" % (r, c)
            im = cells[label].convert("RGBA")
            for cy in range(0, 256, 16):
                for cx in range(0, 256, 16):
                    if (cx // 16 + cy // 16) % 2 == 0:
                        for yy in range(cy, min(cy + 16, 256)):
                            pass
            thumb = im.resize((252, 252), Image.Resampling.LANCZOS)
            tile = Image.new("RGBA", (256, 256), (48, 50, 56, 255))
            prev.paste(tile, (c * 256, r * 256))
            prev.paste(thumb, (c * 256 + 2, r * 256 + 2), thumb)
    prev.save(outdir / "family_preview.jpg", quality=90)
    (outdir / "family_meta.json").write_text(json.dumps({"family": family, "is_wall": is_wall, "band_px": band_px,
        "v_info": info_v, "h_info": info_h, "corrections": corrections}, ensure_ascii=False, indent=2), encoding="utf-8")
    return {"family": family, "severe": {}, "outdir": str(outdir), "cells": cells, "is_wall": is_wall}


def validate_family_edges(family: str, cells: dict[str, Image.Image], cfg: dict) -> dict[str, Any]:
    from hd_adjacency import build_oag
    from hd_spec import load_plan
    plan = load_plan(); oag = build_oag(cfg, plan)
    path_to_piece = {}
    for a in plan["assets"]:
        if a["class"] == "T2" and a.get("family") == family:
            path_to_piece["res://assets/" + a["master_rel"]] = a["piece"]
    total = 0; failed = []
    for e in oag["p1_p1_edges"]:
        if e["family_a"] != family or e["family_b"] != family:
            continue
        pa = "res://assets/" + e["a"]; pb = "res://assets/" + e["b"]
        if pa not in path_to_piece or pb not in path_to_piece:
            continue
        total += 1
        ok, m = seam_pair_pass(cells[path_to_piece[pa]], cells[path_to_piece[pb]], e["side"], cfg)
        if not ok:
            failed.append({"a": e["a"], "b": e["b"], "side": e["side"], "m": m})
    # straight periodic
    self_checks = {}
    for piece, side in (("r1c2", "E"), ("r2c1", "S")):
        if piece in cells:
            ok, m = seam_pair_pass(cells[piece], cells[piece], side, cfg)
            self_checks[piece] = {"ok": ok, "m": m}
    return {"family": family, "same_family_oag_edges": total, "failed": failed, "failed_count": len(failed), "self_checks": self_checks}


def normalize_door(img: Image.Image, cfg: dict) -> tuple[Image.Image, dict[str, Any]]:
    """Crop alpha bbox and fit the door art into the fixed horizontal wall/door band (full width, 22/32 height)."""
    rgba = img.convert("RGBA")
    arr = np.asarray(rgba)
    alpha = arr[..., 3]
    ys, xs = np.where(alpha > 20)
    if len(xs) == 0:
        return rgba, {"ok": False, "reason": "empty door"}
    W, H = rgba.size
    box = (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)
    crop = rgba.crop(box)
    a = int(round(5.0 * H / 32.0)); b = int(round(27.0 * H / 32.0))
    target_w = W; target_h = b - a
    scaled = crop.resize((target_w, target_h), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(scaled, (0, a), scaled)
    # report band alpha coverage at E/W edges
    oa = np.asarray(out)
    edge_cols = np.concatenate([oa[:, :max(1, W // 32), 3].ravel(), oa[:, -max(1, W // 32):, 3].ravel()])
    return out, {"ok": True, "source_bbox": box, "target_band_rows": [a, b - 1], "inner_width_ratio": 22.0 / 32.0,
                 "edge_alpha_min": int(edge_cols.min()), "edge_alpha_mean": round(float(edge_cols.mean()), 2)}
