#!/usr/bin/env python3
"""QA helper: compose an enemy pawn the way PawnSprite (scripts/ui/battle/pawn_sprite.gd) does.

Reads a unit's pawn dict (JSON) exactly like the game:
  * layer_path(): body/head (and any */preset/*) use front/side/back;
    apparel/hair/headgear use south/east/north; west mirrors east.
  * LAYER_DY_RATIO: head/hair/headgear shifted by -0.25 of canvas height.
  * canvas_rect(): body decides feet/scale; content union decides world size
    (height <= 1.6 cells, front/back width <= 1.0 cell, side <= 3.0).
Used only for visual QA (contact sheets); no game code reads this file.
"""
from __future__ import annotations

import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RES = ROOT
LAYER_ORDER = ["body", "apparel", "head", "hair", "headgear", "weapon"]
LAYER_DY_RATIO = {"head": -0.25, "hair": -0.25, "headgear": -0.25}
COMMON_SUFFIX = {"south": "front", "east": "side", "north": "back"}
CHAR_SUFFIX = {"south": "south", "east": "east", "north": "north"}
HEIGHT_CELLS = 1.6
MAX_WIDTH_CELLS = 1.0
SIDE_MAX_WIDTH_CELLS = 3.0
CELL = 32.0
FEET_OFFSET_Y = 6.0
WEAPON_DEFAULT_FIT = {"dx": 0.10, "dy": 0.06, "sx": 0.45, "sy": 0.45, "rot": -18.0}


def res_path(res: str) -> str:
    assert res.startswith("res://")
    return os.path.join(RES, res[len("res://"):])


def layer_path(base: str, layer: str, direction: str) -> str:
    if not base:
        return ""
    if layer == "weapon":
        return base + ".png"
    use_common = layer in ("body", "head") or "/preset/" in base
    suffix = (COMMON_SUFFIX if use_common else CHAR_SUFFIX)[direction]
    return "%s_%s.png" % (base, suffix)


def load_layer(base: str, layer: str, direction: str, canvas: int = 256):
    if not base:
        return None
    path = res_path(layer_path(base, layer, direction))
    if not os.path.exists(path):
        return None
    im = Image.open(path).convert("RGBA")
    if im.size != (canvas, canvas):
        im = im.resize((canvas, canvas), Image.LANCZOS)
    return im


def _fit_entry(pawn: dict, layer: str, direction: str) -> dict:
    raw = pawn.get("layer_fit", {})
    if not isinstance(raw, dict) or not raw:
        return {}
    table = raw
    if any(k in raw for k in ("south", "east", "north")):
        key = direction
        table = raw.get(key) or raw.get("*") or {}
    entry = table.get(layer) if isinstance(table, dict) else None
    return entry if isinstance(entry, dict) else {}


def layer_fit(pawn: dict, layer: str, direction: str):
    base_scale = float(pawn.get("head_scale", 1.0)) if layer == "head" else 1.0
    dx = 0.0
    dy = float(LAYER_DY_RATIO.get(layer, 0.0))
    sx = base_scale
    sy = base_scale
    d = _fit_entry(pawn, layer, direction)
    if d:
        dx = float(d.get("dx", dx))
        dy = float(d.get("dy", dy))
        sx = float(d.get("sx", sx))
        sy = float(d.get("sy", sy))
    return dx, dy, sx, sy


def bbox_frac(im: Image.Image):
    a = im.split()[3].point(lambda v: 255 if v > 8 else 0)
    b = a.getbbox()
    if b is None:
        return None
    w, h = im.size
    return (b[0] / w, b[1] / h, b[2] / w, b[3] / h)


def frac_rect(im, fit):
    b = bbox_frac(im)
    if b is None:
        return None
    dx, dy, sx, sy = fit
    return ((b[0] - 0.5) * sx + 0.5 + dx, (b[1] - 0.5) * sy + 0.5 + dy,
            (b[2] - b[0]) * sx, (b[3] - b[1]) * sy)


def active_layers(pawn: dict, direction: str):
    show_body = bool(pawn.get("show_body", True))
    order = [n for n in (pawn.get("layer_order") or LAYER_ORDER) if n in LAYER_ORDER]
    if "weapon" not in order and pawn.get("weapon"):
        order.append("weapon")
    out = []
    for layer in order:
        if layer == "body" and not show_body:
            continue
        if layer == "weapon":
            if not pawn.get("weapon"):
                continue
            below = list(pawn.get("weapon_below_dirs", []))
            if direction in below:
                out.insert(0, "weapon")
            else:
                out.append("weapon")
            continue
        if load_layer(pawn.get(layer, ""), layer, direction) is not None:
            out.append(layer)
    return out


def _tint(pawn: dict, layer: str):
    tints = pawn.get("tints", {})
    raw = tints.get(layer) if isinstance(tints, dict) else None
    if not raw:
        return (255, 255, 255, 255)
    s = str(raw)
    if s.startswith("#") and len(s) == 7:
        return (int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16), 255)
    return (255, 255, 255, 255)


def _apply_tint(im: Image.Image, rgb):
    if rgb[:3] == (255, 255, 255):
        return im
    r, g, b, a = im.split()
    r = r.point(lambda v: int(round(v * rgb[0] / 255.0)))
    g = g.point(lambda v: int(round(v * rgb[1] / 255.0)))
    b = b.point(lambda v: int(round(v * rgb[2] / 255.0)))
    return Image.merge("RGBA", (r, g, b, a))


def render_normalized(pawn: dict, direction: str, canvas: int = 256):
    """All active layers composited in the shared normalized canvas (256)."""
    content = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    for layer in active_layers(pawn, direction):
        if layer == "weapon":
            continue  # previews of the body layers; weapons have their own anchors
        im = load_layer(pawn.get(layer, ""), layer, direction, canvas)
        if im is None:
            continue
        im = _apply_tint(im, _tint(pawn, layer))
        dx, dy, sx, sy = layer_fit(pawn, layer, direction)
        if abs(sx - 1.0) > 1e-6 or abs(sy - 1.0) > 1e-6:
            w, h = im.size
            nw, nh = max(1, int(round(w * sx))), max(1, int(round(h * sy)))
            im2 = im.resize((nw, nh), Image.LANCZOS)
            tmp = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
            tmp.alpha_composite(im2, ((canvas - nw) // 2, (canvas - nh) // 2))
            im = tmp
        if abs(dy) > 1e-6:
            tmp = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
            tmp.alpha_composite(im, (0, int(round(dy * canvas))))
            im = tmp
        content.alpha_composite(im)
    return content


def union_bounds(pawn: dict, direction: str, canvas: int = 256):
    u = None
    show_body = bool(pawn.get("show_body", True))
    for layer in active_layers(pawn, direction):
        if layer == "weapon":
            continue
        im = load_layer(pawn.get(layer, ""), layer, direction, canvas)
        if im is None:
            continue
        r = frac_rect(im, layer_fit(pawn, layer, direction))
        if r is None:
            continue
        if u is None:
            u = list(r)
        else:
            x0 = min(u[0], r[0]); y0 = min(u[1], r[1])
            x1 = max(u[0] + u[2], r[0] + r[2]); y1 = max(u[1] + u[3], r[1] + r[3])
            u = [x0, y0, x1 - x0, y1 - y0]
    return u


def board_tile(pawn: dict, direction: str, zoom: int = 8, canvas: int = 256):
    """Render the pawn exactly at board scale: 1 cell wide, 2 cells tall,
    unit origin (cell centre) at (16, 48) so the whole pawn is visible."""
    content = render_normalized(pawn, direction, canvas)
    u = union_bounds(pawn, direction, canvas)
    cw, ch = int(CELL), int(CELL) * 2
    tile = Image.new("RGBA", (cw, ch), (60, 60, 70, 255))
    if u is not None:
        body = load_layer(pawn.get("body", ""), "body", direction, canvas)
        body_frac = bbox_frac(body)[3] if body is not None else 1.0
        max_w = SIDE_MAX_WIDTH_CELLS if direction == "east" else MAX_WIDTH_CELLS
        by_h = (HEIGHT_CELLS * CELL) / u[3] if u[3] > 0 else 0.0
        by_w = (max_w * CELL) / u[2] if u[2] > 0 else 0.0
        world = min(by_h, by_w)
        # canvas_rect.position = (-world/2, FEET_OFFSET_Y - body_bottom_frac*world) relative to cell centre
        origin_x, origin_y = cw / 2.0, ch / 2.0 + CELL / 2.0  # centre of bottom cell (48)
        left = origin_x - world / 2.0
        top = origin_y + FEET_OFFSET_Y - body_frac * world
        img = content.resize((max(1, int(round(world))), max(1, int(round(world)))), Image.LANCZOS)
        tile.alpha_composite(img, (int(round(left)), int(round(top))))
    return tile.convert("RGB").resize((cw * zoom, ch * zoom), Image.LANCZOS)


def contact_sheet(entries, out_path, cols=5, zoom=6):
    """entries: [(label, pawn_dict, direction)]."""
    from PIL import ImageDraw
    tiles = []
    for label, pawn, direction in entries:
        t = board_tile(pawn, direction, zoom)
        tiles.append((label, t))
    tw, th = tiles[0][1].size
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * (th + 16)), (24, 24, 30))
    dr = ImageDraw.Draw(sheet)
    for i, (label, t) in enumerate(tiles):
        r, c = divmod(i, cols)
        sheet.paste(t, (c * tw, r * (th + 16)))
        dr.text((c * tw + 4, r * (th + 16) + th + 2), label[:40], fill=(225, 225, 225))
    sheet.save(out_path)
    return sheet.size


if __name__ == "__main__":
    # usage: compose_pawn.py <unit.json> <direction> <out.png>
    unit_path, direction, out = sys.argv[1:4]
    with open(res_path(unit_path) if unit_path.startswith("res://") else unit_path, encoding="utf-8") as fh:
        unit = json.load(fh)
    board_tile(unit.get("pawn", {}), direction, 8).save(out)
    print("saved", out)