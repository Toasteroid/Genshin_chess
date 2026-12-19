#!/usr/bin/env python3
"""Enemy pawn sheet -> cut pieces -> baked (256 canvas) pawn layers.

Source: game/assets/ui/pawns/enemy/*.png (transparent-background sheets).

Humanoid sheets (1999x1493) are laid out 3 columns x 2 rows:
    row 0 = headgear (east / south / north)
    row 1 = apparel  (east / south / north)
Pieces are separated by TRANSPARENT background, not by a straight grid line:
we label connected alpha components and group them by the cell their centroid
falls into (small detached bits, e.g. flame tips, join the cell they live in).
The two landcruiser sheets are 3-view vehicles (3 sprites, text labels dropped).

Baking rules (the game's shared pawn alignment, see pawn_sprite.gd):
  * common layers (body/head) are 128x128 preset white models, shifted by
    LAYER_DY_RATIO on head/hair/headgear (-0.25 of canvas height = -64px on 256);
  * character layers (apparel/headgear) live on a 256x256 canvas and share the
    same normalized pawn space, so 256 = 2x resolution of the same rectangle;
  * the body decides the world scale and the ground line:
      - body content height -> content scale, body bottom -> FEET_OFFSET_Y;
  * apparel is drawn with dy=0 and must cover the body:
      uniform scale s so that piece height * s == body content height,
      horizontal centre on the body centre, bottom on the body bottom;
  * headgear (the sheet's row 0 = hat/mask/collar drawing, already including the
    head) is drawn with dy=-0.25; it gets the SAME uniform scale s (keeps the
    artwork's own head:body proportion), its bbox centre sits on the preset
    head's content centre (unshifted 256 space).
  * unit JSON then uses the preset body + preset head (head_scale to fit behind
    the artwork head) + these two baked character layers.

Outputs:
  enemy/cut/<base>_headgear_{east,south,north}.png   (tight crop, original px)
  enemy/cut/<base>_apparel_{east,south,north}.png
  enemy/done/<base>_apparel_{east,south,north}.png   (256x256, aligned)
  enemy/done/<base>_headgear_{east,south,north}.png
  vehicles: enemy/cut/<base>_{south,east,north}.png and same names in done/
"""
from __future__ import annotations

import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ENEMY = os.path.join(ROOT, "assets", "ui", "pawns", "enemy")
PAWNS = os.path.join(ROOT, "assets", "ui", "pawns")
CUT_DIR = os.path.join(ENEMY, "cut")
DONE_DIR = os.path.join(ENEMY, "done")

CANVAS = 256
ALPHA_THRESHOLD = 8
MIN_COMPONENT = 200

# direction of the 3 sheet columns for humanoid sheets (right-facing = east)
HUMANOID_COLS = ["east", "south", "north"]
# vehicles: order of the 3 views left -> right in the sheet
VEHICLES = {
    "fatui_landcruiser": ["south", "north", "east"],        # down, up, right
    "fatui_landcruiser_mini": ["south", "east", "north"],   # down, right, up
}
# doc: windfae artillery/guerrilla/priest/self_destructor use the female base
FEMALE_BODY = {"windfae_artillery", "windfae_guerrilla", "windfae_priest", "windfae_self_destructor"}
# Windfae row-0 is hair + circlet only (no face/helmet): the preset head stays and
# the artwork goes into the "hair" layer. Fatui row-0 is a full helmet/mask head.
WINDFAE = {"windfae_artillery", "windfae_engineer", "windfae_guerrilla", "windfae_priest",
           "windfae_self_destructor", "windfae_shieldman", "windfae_spearman", "windfae_teleporter"}
# 2026-12-14 用户给的调参器 JSON（windfae_artillery 的 type_corrections）反推：
# 调参器状态 (dx, dy, 1, 1) == 游戏 layer_fit 参数；head/hair 默认 dy = LAYER_DY_RATIO = -0.25。
# 反推公式（sx=sy=1 → 纯平移）：Δpng = ( dx*256 , (dy - 默认dy)*256 )，即
#   head: (dx*256, (dy + 0.25)*256)；hair 同理；apparel/headgear 无变化。
# 以「炮兵当前烘焙状态」为基线（head/hair 已各 +19px）：Δ 相加 → 绝对偏移如下（256 画布 px）。
# 用户口径：先套给**所有冬契军**统一使用（之后个别单位再单独调）。
#   south: head dx -0.0048 dy -0.1948 → Δ(-1.2288, +14.1312)；hair dx 0 dy -0.1276 → Δ(0, +31.3344)
#   east : head dx  0.0468 dy -0.2377 → Δ(+11.9808, +3.1488)；hair dx -0.0074 dy -0.1515 → Δ(-1.8944, +25.216)
#   north: head dx -0.0073 dy -0.2013 → Δ(-1.8688, +12.4672)；hair dx  0.0049 dy -0.1281 → Δ(+1.2544, +31.2064)
WINDFAE_HEAD_OFFSET = {   # (dx, dy) 相对 (hcx_s, hcy_s)：19 + Δ
    "south": (-1.2288, 33.1312),
    "east": (11.9808, 22.1488),
    "north": (-1.8688, 31.4672),
}
WINDFAE_HAIR_OFFSET = {   # (dx, dy) 相对 (head_cx, head_cy)：19 + Δ
    "south": (0.0, 50.3344),
    "east": (-1.8944, 44.216),
    "north": (1.2544, 50.2064),
}
WINDFAE_ALIGN_META = os.path.join(ROOT, "tools", "asset_tools", "enemy_windfae_align_meta.json")
# 用户（调参器导出，绝对状态）逐单位覆盖：{unit: {dir: {layer: [dx, dy, sx, sy]}}}；烘焙时反推进 PNG。
# 这是**烘焙输入**，不是运行时数据；所有偏移都烧进 done/<unit>_{head,hair}_*.png。
WINDFAE_CORRECTIONS = os.path.join(ROOT, "tools", "asset_tools", "enemy_windfae_corrections.json")
WINDFAE_OTHER_LAYER_DEFAULT = {"apparel": [0.0, 0.0, 1.0, 1.0], "headgear": [0.0, -0.25, 1.0, 1.0],
                              "weapon": [0.1, 0.06, 0.45, 0.45]}
# 2026-12-14 用户口径（愚人众对齐）：头盔整块往下一些（256 画布 px，三个方向同值）
FATUI_HEAD_SHIFT = 12
# head_scale per Windfae unit so the preset face fills the artwork's face opening.
# 2026-12-14 用户口径：脚部条方案作废（衣摆与脚部条之间出现大空隙）。
# 现在：愚人众 = 正常放置 preset 身体，身体的**超出衣物且不属于下方脚部的部分用遮罩裁掉**；
# 遮罩保留 = (被衣物盖住的像素) ∪ (body 底端向上 FEET_ZONE px 的脚部区)。衣物不抬衣摆。
FATUI = [
    "fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_biochemicals",
    "fatui_blizzard_artillery", "fatui_commander", "fatui_commissar", "fatui_ghost",
    "fatui_guerrilla", "fatui_holyfool", "fatui_houndtrainer", "fatui_ironcurtain",
    "fatui_line_infantry", "fatui_meteorology", "fatui_mutant", "fatui_psychics",
    "fatui_towerguard", "fatui_windcavalry",
]
TUNER_MANIFEST = os.path.join(ROOT, "tools", "asset_tools", "enemy_tuner_manifest.json")
NAMES_CN = {
    "fatui_7thguard_arsonist": "愚人众第七近卫军纵火者", "fatui_7thguard_captain": "愚人众第七近卫军队长",
    "fatui_biochemicals": "愚人众生化兵", "fatui_blizzard_artillery": "愚人众暴风雪炮手",
    "fatui_commander": "愚人众指挥官", "fatui_commissar": "愚人众政委", "fatui_ghost": "幽灵",
    "fatui_guerrilla": "愚人众游击兵", "fatui_holyfool": "圣愚", "fatui_houndtrainer": "愚人众战犬训练师",
    "fatui_ironcurtain": "铁幕", "fatui_line_infantry": "愚人众线列军", "fatui_meteorology": "愚人众工程兵",
    "fatui_mutant": "异变者", "fatui_psychics": "愚人众第七近卫军灵能士兵",
    "fatui_towerguard": "愚人众第七近卫军塔卫", "fatui_windcavalry": "愚人众第七近卫军翼骑兵",
    "windfae_artillery": "冬契军炮兵", "windfae_engineer": "冬契军工程师", "windfae_guerrilla": "冬契军游击兵",
    "windfae_priest": "冬契军牧师", "windfae_self_destructor": "冬契军突进者", "windfae_shieldman": "冬契军盾卫",
    "windfae_spearman": "冬契军长矛兵", "windfae_teleporter": "冬契军唤风者",
}
WINDFAE_HEAD_SCALE = {
    "windfae_artillery": 0.45, "windfae_engineer": 0.45, "windfae_guerrilla": 0.45,
    "windfae_priest": 0.45, "windfae_self_destructor": 0.45, "windfae_shieldman": 0.45,
    "windfae_spearman": 0.45, "windfae_teleporter": 0.45,
}
COMMON_SUFFIX = {"south": "front", "east": "side", "north": "back"}
CHAR_SUFFIX = {"south": "south", "east": "east", "north": "north"}

# LAYER_DY_RATIO in pawn_sprite.gd (-0.25 of canvas height)
HEAD_SHIFT = int(round(-0.25 * CANVAS))


# ---------------------------------------------------------------- segmentation

def connected_components(mask: np.ndarray):
    """4/8-connected components of a boolean mask via row-run union-find."""
    h, w = mask.shape
    parent = []
    runs = []
    prev = []

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra

    for y in range(h):
        row = mask[y]
        if not row.any():
            prev = []
            continue
        xs = np.flatnonzero(np.diff(np.concatenate(([0], row.view(np.int8), [0]))))
        cur = []
        j = 0
        for s, e in zip(xs[0::2].tolist(), xs[1::2].tolist()):
            lab = len(parent)
            parent.append(lab)
            runs.append((y, s, e, lab))
            while j < len(prev) and prev[j][1] < s:
                j += 1
            k = j
            while k < len(prev) and prev[k][0] <= e:
                union(lab, prev[k][2])
                k += 1
            cur.append((s, e, lab))
        prev = cur

    comps = {}
    for (y, s, e, lab) in runs:
        r = find(lab)
        c = comps.get(r)
        if c is None:
            comps[r] = [y, s, e, y + 1, e - s]
        else:
            if s < c[1]:
                c[1] = s
            if e > c[2]:
                c[2] = e
            if y + 1 > c[3]:
                c[3] = y + 1
            c[4] += e - s
    # c = [y0, x0, x1, y1, area]
    return [c for c in comps.values() if c[4] >= MIN_COMPONENT]


def alpha_mask(im: Image.Image) -> np.ndarray:
    return np.asarray(im.convert("RGBA"))[:, :, 3] > ALPHA_THRESHOLD


def group_humanoid(im: Image.Image):
    """{direction: ...} -> cells[(kind, direction)] = (x0, y0, x1, y1) tight bbox."""
    comps = connected_components(alpha_mask(im))
    if len(comps) < 6:
        raise RuntimeError("expected >=6 components, got %d" % len(comps))
    H, W = alpha_mask(im).shape
    order = sorted(comps, key=lambda c: -c[4])
    mains = order[:6]
    cells = {}
    for c in mains:
        y0, x0, x1, y1, area = c
        cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
        col = min(2, max(0, int(cx / (W / 3.0))))
        row = min(1, max(0, int(cy / (H / 2.0))))
        key = (row, col)
        if key in cells:
            raise RuntimeError("two main components in cell %s" % (key,))
        cells[key] = [x0, y0, x1, y1]
    if len(cells) != 6:
        raise RuntimeError("main components do not fill the 3x2 grid: %s" % sorted(cells))
    for c in order[6:]:
        y0, x0, x1, y1, area = c
        cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
        col = min(2, max(0, int(cx / (W / 3.0))))
        row = min(1, max(0, int(cy / (H / 2.0))))
        b = cells[(row, col)]
        b[0] = min(b[0], x0)
        b[1] = min(b[1], y0)
        b[2] = max(b[2], x1)
        b[3] = max(b[3], y1)
    out = {}
    for (row, col), box in cells.items():
        kind = "headgear" if row == 0 else "apparel"
        out[(kind, HUMANOID_COLS[col])] = tuple(box)
    return out


def group_vehicle(im: Image.Image, order):
    """3 largest components left -> right mapped by 'order' (vehicle view order)."""
    comps = connected_components(alpha_mask(im))
    comps = sorted(comps, key=lambda c: -c[4])[:3]
    comps.sort(key=lambda c: c[1])  # by x0
    out = {}
    for d, c in zip(order, comps):
        y0, x0, x1, y1, _area = c
        out[d] = (x0, y0, x1, y1)
    return out


# ---------------------------------------------------------------- image helpers

def premultiply(im: Image.Image) -> Image.Image:
    a = np.asarray(im.convert("RGBA")).astype(np.float32) / 255.0
    a[:, :, :3] *= a[:, :, 3:4]
    return Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGBA")


def unpremultiply(im: Image.Image) -> Image.Image:
    a = np.asarray(im.convert("RGBA")).astype(np.float32) / 255.0
    al = a[:, :, 3:4]
    rgb = np.where(al > 1e-4, a[:, :, :3] / np.maximum(al, 1e-4), 0.0)
    # drop LANCZOS ringing (alpha < 8/255) so the saved PNG's used_rect stays
    # exactly inside the rounded target box
    al = np.where(al >= (ALPHA_THRESHOLD / 255.0), al, 0.0)
    out = np.concatenate([np.clip(rgb, 0, 1), al], axis=2)
    return Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")


def resize_clean(im: Image.Image, size) -> Image.Image:
    pm = premultiply(im)
    pm = pm.resize(size, Image.LANCZOS)
    return unpremultiply(pm)


def tight_bbox(im: Image.Image):
    """Bbox of every pixel with alpha > 0 - exactly Godot's Image.get_used_rect()
    (PawnSprite.used_rect_of). The alignment reference frame MUST use the same
    threshold as the runtime or the feet/head anchors are off by 1-2 px."""
    m = np.asarray(im.convert("RGBA"))[:, :, 3] > 0
    ys, xs = np.nonzero(m)
    if len(xs) == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def crop_piece(sheet: Image.Image, box, pad=4) -> Image.Image:
    x0, y0, x1, y1 = box
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(sheet.width, x1 + pad)
    y1 = min(sheet.height, y1 + pad)
    return sheet.crop((x0, y0, x1, y1))


def preset_bbox(rel: str):
    """Content bbox (x0, y0, x1, y1) of a 128 preset layer, in 256 canvas space."""
    im = Image.open(os.path.join(PAWNS, rel)).convert("RGBA")
    b = tight_bbox(im)
    scale = CANVAS / float(im.width)
    return tuple(int(round(v * scale)) for v in b)


def reference(body: str, head: str, direction: str):
    suffix = COMMON_SUFFIX[direction]
    body_box = preset_bbox("preset/bodies/%s_%s.png" % (body, suffix))
    head_box = preset_bbox("preset/heads/%s/%s_%s.png" % ("female" if body == "naked_female" else "male", head, suffix))
    head_final = (head_box[0], head_box[1] + HEAD_SHIFT, head_box[2], head_box[3] + HEAD_SHIFT)
    return body_box, head_box, head_final


# ---------------------------------------------------------------- baking

def bake_layer(src_piece: Image.Image, scale: float, target_center, target_bottom=None,
               dy_shift: int = 0):
    """Uniform-scale src_piece and place it on a 256 canvas.

    target_center = (cx, cy) in FINAL (post LAYER_DY_RATIO) canvas space.
    target_bottom = y of the piece's bottom edge in final space (optional, used
    for apparel); dy_shift = LAYER_DY_RATIO in pixels (content must be pushed
    down by -dy_shift so the runtime's shift lands it on target).
    """
    w, h = src_piece.size
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    resized = resize_clean(src_piece, (nw, nh))
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    cx, cy = target_center
    px = cx - nw / 2.0
    if target_bottom is not None:
        py_final = target_bottom - nh
    else:
        py_final = cy - nh / 2.0
    py = py_final - dy_shift
    canvas.alpha_composite(resized, (int(round(px)), int(round(py))))
    return canvas, (px, py)


BODY_MASK_META = os.path.join(ROOT, "tools", "asset_tools", "enemy_body_mask_meta.json")
_BODY_MASK_META = {}
LEAK_GAP_FRAC = 0.12     # 底部脚部区内允许被衣带/腰封隔开的连续「无露出」行数上限（占身体高度）
BOTTOM_TOL_FRAC = 0.12   # 最底露出行必须离身体底边不超过这个比例，否则视为「不是底部脚部」→ 不露


def _body_leak_mask(body_alpha: np.ndarray, app_solid: np.ndarray, body_box) -> np.ndarray:
    """「正常叠放时身体会露出来」的像素：在每行衣物水平轮廓 [xmin,xmax] 之内、且衣物透明；
    或衣物在该行没有像素时（衣物底边以下）的身体像素。轮廓之外的身体像素不算 leak（会被裁掉）。"""
    y0, y1, x0, x1 = body_box[1], body_box[3], body_box[0], body_box[2]
    rows_any = app_solid.any(axis=1)
    leak = np.zeros((CANVAS, CANVAS), dtype=bool)
    for y in range(CANVAS):
        if rows_any[y]:
            xs = np.nonzero(app_solid[y])[0]
            lo, hi = int(xs.min()), int(xs.max()) + 1
            seg = np.zeros(CANVAS, dtype=bool)
            seg[lo:hi] = True
            leak[y, lo:hi] = seg[lo:hi] & (~app_solid[y, lo:hi]) & body_alpha[y, lo:hi]
        elif y > (int(np.nonzero(rows_any)[0].max()) if rows_any.any() else -1):
            leak[y, :] = body_alpha[y, :]
    return leak


def _flood_from(mask: np.ndarray, seeds) -> np.ndarray:
    """4/8 连通填充：返回 mask 中包含 seeds 的所有像素（纯 Python 栈，256×256 规模够用）。"""
    out = np.zeros_like(mask)
    stack = [(int(y), int(x)) for (y, x) in seeds]
    for (y, x) in stack:
        out[y, x] = True
    while stack:
        y, x = stack.pop()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ny, nx = y + dy, x + dx
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not out[ny, nx]:
                    out[ny, nx] = True
                    stack.append((ny, nx))
    return out


def _masked_body(base: str, direction: str, body: str, body_box, apparel_baked: Image.Image):
    """完整 preset 身体正常叠放 + 轮廓遮罩（用户 2026-12-14 最终口径）：
      1) leak = 身体 ∩ ( 该行衣物水平轮廓之内且衣物透明 )（正常叠放时身体会露出的像素）；
      2) 保留 / 露出：只有「从最底露出行连通上去的那一片 leak」（衣摆开口里的腿/脚），
         竖向允许被衣带/腰封隔开 ≤ gap 的断行；其他 leak（臂洞、腰侧缝、领口缝…）全部裁掉；
      3) 被衣物盖住的像素保留（不可见）；最后 3 行兜底保留（底边锚点不变）。
    返回 (图, {"top":..,"bottom":..})。"""
    y0, y1 = body_box[1], body_box[3]
    im = Image.open(os.path.join(PAWNS, "preset", "bodies", "%s_%s.png" % (body, COMMON_SUFFIX[direction]))).convert("RGBA")
    big = im.resize((CANVAS, CANVAS), Image.NEAREST)
    body_arr = np.asarray(big).copy()
    body_alpha = body_arr[:, :, 3] > 0
    app_arr = np.asarray(apparel_baked.convert("RGBA"))
    app_solid = app_arr[:, :, 3] >= 16
    rows_any = app_solid.any(axis=1)
    extent = np.zeros((CANVAS, CANVAS), dtype=bool)
    for y in range(CANVAS):
        if rows_any[y]:
            xs = np.nonzero(app_solid[y])[0]
            extent[y, int(xs.min()):int(xs.max()) + 1] = True
    garment_bottom = int(np.nonzero(rows_any)[0].max()) if rows_any.any() else -1
    for y in range(garment_bottom + 1, CANVAS):
        extent[y, :] = True   # 衣物底边以下：脚部
    leak = body_alpha & extent & ~app_solid
    body_h = y1 - y0
    leak_rows = np.nonzero(leak.any(axis=1))[0]
    zone_top, zone_bottom = -1, -1
    kept_leak = np.zeros_like(leak)
    if len(leak_rows) > 0 and int(leak_rows.max()) >= y1 - int(round(BOTTOM_TOL_FRAC * body_h)):
        gap_allow = max(1, int(round(LEAK_GAP_FRAC * body_h)))
        half = max(1, gap_allow // 2)
        dil = leak.copy()
        for k in range(1, half + 1):
            dil[:-k] |= leak[k:]
            dil[k:] |= leak[:-k]
        b_row = int(leak_rows.max())
        seeds = [(b_row, int(x)) for x in np.nonzero(leak[b_row])[0]]
        comp = _flood_from(dil, seeds)
        kept_leak = leak & comp
        kr = np.nonzero(kept_leak.any(axis=1))[0]
        zone_top, zone_bottom = int(kr.min()), int(kr.max())
    keep = body_alpha & (app_solid | kept_leak)
    # 兜底：身体最后 3 行永远保留 → 遮罩身体底边 == preset 身体底边（PawnSprite 的 bodyBottomFrac 锚点）
    keep[y1 - 3:y1, :] |= body_alpha[y1 - 3:y1, :]
    body_arr[~keep] = 0
    # 兜底行也算脚部区（meta 与可见像素口径一致）
    if zone_top < 0:
        zone_top = y1 - 3
    zone_top = min(zone_top, y1 - 3)
    zone_bottom = max(zone_bottom, y1 - 1)
    visible_px = int(((body_arr[:, :, 3] > 0) & ~app_solid).sum())
    return Image.fromarray(body_arr, "RGBA"), {"top": int(zone_top), "bottom": int(zone_bottom), "visible_px": visible_px}


def load_windfae_corrections():
    if not os.path.exists(WINDFAE_CORRECTIONS):
        return {}
    with open(WINDFAE_CORRECTIONS, "r", encoding="utf-8") as fh:
        return json.load(fh)


def apply_tuner_state(img: Image.Image, dx: float, dy: float, sx: float, sy: float,
                      default_dy: float) -> Image.Image:
    """把调参器层状态 (dx, dy, sx, sy) 反推烘进 256 画布 PNG（运行时零 layer_fit）：
        p' = 128 + (p - 128) * (sx, sy) + (dx*256, (dy - default_dy)*256)
    绕画布中心缩放再平移；之后按默认 fit（dx=0, dy=default_dy, s=1）画出来 == 调参器里看到的样子。"""
    if abs(dx) < 1e-9 and abs(dy - default_dy) < 1e-9 and abs(sx - 1.0) < 1e-9 and abs(sy - 1.0) < 1e-9:
        return img
    w, h = img.size
    nw = max(1, int(round(w * sx)))
    nh = max(1, int(round(h * sy)))
    resized = resize_clean(img, (nw, nh))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = (w - nw) / 2.0 + dx * w
    py = (h - nh) / 2.0 + (dy - default_dy) * h
    out.alpha_composite(resized, (int(round(px)), int(round(py))))
    return out


def _tight(im: Image.Image) -> Image.Image:
    b = tight_bbox(im)
    return im.crop(b) if b is not None else im


def bake_unit(base: str, cells, pieces, body: str, head: str):
    """pieces: {(kind, direction): tight cropped source image}."""
    baked = {}
    report = []
    for direction in ["south", "east", "north"]:
        body_box, head_box, head_final = reference(body, head, direction)
        body_w = body_box[2] - body_box[0]
        body_h = body_box[3] - body_box[1]
        body_cx = (body_box[0] + body_box[2]) / 2.0
        head_cx = (head_final[0] + head_final[2]) / 2.0
        head_cy = (head_final[1] + head_final[3]) / 2.0

        app = _tight(pieces[("apparel", direction)])
        # uniform scale that covers the preset body in BOTH dimensions (no stretch):
        # height fit (bottom on the body bottom) and width fit (art must wrap the body),
        # take the larger so the skin-tinted preset body never pokes out at the sides.
        s_h = body_h / float(app.height)
        s_w = body_w / float(app.width)
        s_app = max(s_h, s_w)
        w_ratio = (app.width * s_app) / body_w
        # 不抬衣摆：衣摆底边 = 身体底边（脚部靠遮罩从衣摆下连续露出）
        app_baked, _ = bake_layer(app, s_app, (body_cx, 0),
                                  target_bottom=body_box[3], dy_shift=0)

        hg = _tight(pieces[("headgear", direction)])
        if base in WINDFAE:
            wf_hdx, wf_hdy = WINDFAE_HEAD_OFFSET[direction]
            wf_adx, wf_ady = WINDFAE_HAIR_OFFSET[direction]
            hg_baked, _ = bake_layer(hg, s_app, (head_cx + wf_adx, head_cy + wf_ady), dy_shift=HEAD_SHIFT)
        else:
            wf_hdx, wf_hdy = 0.0, float(FATUI_HEAD_SHIFT)
            hg_baked, _ = bake_layer(hg, s_app, (head_cx, head_cy + FATUI_HEAD_SHIFT), dy_shift=HEAD_SHIFT)
        if base in WINDFAE:
            # 冬契军：烘焙 preset 头（head_scale × 2 → 256 空间，位置 = 缩放后的头心 + 下移量），
            # 不再用运行时 head_scale（否则无法下移；layer_fit 禁用）
            hs = WINDFAE_HEAD_SCALE.get(base, 0.45)
            hcx_s = CANVAS * 0.5 + ((head_box[0] + head_box[2]) / 2.0 - CANVAS * 0.5) * hs
            hcy_s = CANVAS * 0.5 + ((head_box[1] + head_box[3]) / 2.0 - CANVAS * 0.5) * hs + HEAD_SHIFT
            gender = "female" if base in FEMALE_BODY else "male"
            hkind = "female_average_normal" if base in FEMALE_BODY else "male_average_normal"
            him = Image.open(os.path.join(PAWNS, "preset", "heads", gender, "%s_%s.png" % (hkind, COMMON_SUFFIX[direction]))).convert("RGBA")
            head_baked, _ = bake_layer(_tight(him), hs * (CANVAS / float(him.width)),
                                       (hcx_s + wf_hdx, hcy_s + wf_hdy), dy_shift=HEAD_SHIFT)
            baked[("head", direction)] = head_baked

        baked[("apparel", direction)] = app_baked
        baked[("headgear", direction)] = hg_baked
        # 愚人众：正常身体 + 遮罩裁剪（超出衣物、且不在下方脚部区的身体像素全部透明）
        if base not in WINDFAE:
            body_baked, zone = _masked_body(base, direction, body, body_box, app_baked)
            baked[("body", direction)] = body_baked
            _BODY_MASK_META.setdefault(base, {})[direction] = zone
        report.append({
            "direction": direction, "scale": round(s_app, 5),
            "apparel_src": (app.width, app.height),
            "apparel_w_ratio": round(w_ratio, 3),
            "headgear_src": (hg.width, hg.height),
            "body_box": body_box, "head_final": head_final,
        })
    return baked, report


# ---------------------------------------------------------------- main flow

def process(write: bool, preview_dir: str | None):
    os.makedirs(CUT_DIR, exist_ok=True)
    os.makedirs(DONE_DIR, exist_ok=True)
    names = sorted(f for f in os.listdir(ENEMY) if f.endswith(".png"))
    assert len(names) == 27, "expected 27 enemy sheets, got %d" % len(names)
    reports = []
    _BODY_MASK_META.clear()
    corr = load_windfae_corrections()
    for name in names:
        base = name[:-4]
        sheet = Image.open(os.path.join(ENEMY, name)).convert("RGBA")
        if base in VEHICLES:
            cells = group_vehicle(sheet, VEHICLES[base])
            for d, box in cells.items():
                piece = crop_piece(sheet, box)
                if write:
                    piece.save(os.path.join(CUT_DIR, "%s_%s.png" % (base, d)))
                    piece.save(os.path.join(DONE_DIR, "%s_%s.png" % (base, d)))
                reports.append((base, "vehicle", d, piece.size, tuple(box)))
            print("VEHICLE %-28s %s" % (base, {d: b for d, b in cells.items()}))
            continue
        cells = group_humanoid(sheet)
        pieces = {}
        for key, box in cells.items():
            pieces[key] = crop_piece(sheet, box)
        body = ("naked_female" if base in FEMALE_BODY else "naked_male") if base in WINDFAE else "naked_thin"
        head = "female_average_normal" if base in FEMALE_BODY else "male_average_normal"
        baked, rep = bake_unit(base, cells, pieces, body, head)
        if base in WINDFAE:
            for direction in ["south", "east", "north"]:
                cdir = corr.get(base, {}).get(direction, {})
                for lname, want in WINDFAE_OTHER_LAYER_DEFAULT.items():
                    st = cdir.get(lname)
                    if st is not None:
                        got = [float(st[0]), float(st[1]), float(st[2]), float(st[3])]
                        if any(abs(a - b) > 1e-6 for a, b in zip(got, want)):
                            raise RuntimeError("%s/%s 非 head/hair 层有修正 %s=%s，烘焙管线不支持" % (base, direction, lname, got))
                for lname, kind in (("head", "head"), ("hair", "headgear")):
                    st = cdir.get(lname)
                    if st is None:
                        continue
                    baked[(kind, direction)] = apply_tuner_state(
                        baked[(kind, direction)], float(st[0]), float(st[1]),
                        float(st[2]), float(st[3]), -0.25)
        if write:
            for (kind, d), img in pieces.items():
                img.save(os.path.join(CUT_DIR, "%s_%s_%s.png" % (base, kind, d)))
            for (kind, d), img in baked.items():
                if kind == "body":
                    img.save(os.path.join(DONE_DIR, "%s_body_%s.png" % (base, COMMON_SUFFIX[d])))
                elif kind == "head":
                    img.save(os.path.join(DONE_DIR, "%s_head_%s.png" % (base, COMMON_SUFFIX[d])))
                elif kind == "headgear":
                    if base in WINDFAE:
                        # hair + circlet -> "hair" layer (south/east/north suffix)
                        img.save(os.path.join(DONE_DIR, "%s_hair_%s.png" % (base, d)))
                    else:
                        # full helmet head -> "head" layer (common front/side/back suffix)
                        img.save(os.path.join(DONE_DIR, "%s_head_%s.png" % (base, COMMON_SUFFIX[d])))
                else:
                    img.save(os.path.join(DONE_DIR, "%s_%s_%s.png" % (base, kind, d)))
        for r in rep:
            reports.append((base, "humanoid", r["direction"], r["scale"], r["apparel_w_ratio"],
                            r["apparel_src"], r["headgear_src"]))
        print("HUMANOID %-27s body=%-12s dirs=%s" % (base, body, ",".join(sorted(d for (_k, d) in pieces))))
        for r in rep:
            print("   %-5s s=%.4f app=%s wratio=%.3f hg=%s" % (
                r["direction"], r["scale"], r["apparel_src"], r["apparel_w_ratio"], r["headgear_src"]))
    if write:
        write_tuner_manifest()
        with open(BODY_MASK_META, "w", encoding="utf-8") as fh:
            json.dump({"gap_frac": LEAK_GAP_FRAC, "bottom_tol_frac": BOTTOM_TOL_FRAC, "zones": _BODY_MASK_META}, fh, ensure_ascii=False, indent=1)
        with open(WINDFAE_ALIGN_META, "w", encoding="utf-8") as fh:
            json.dump({"head_scale": WINDFAE_HEAD_SCALE, "head_offset": WINDFAE_HEAD_OFFSET, "hair_offset": WINDFAE_HAIR_OFFSET,
                       "corrections": corr, "fatui_head_shift": FATUI_HEAD_SHIFT}, fh, ensure_ascii=False, indent=1)
        print("windfae align meta ->", WINDFAE_ALIGN_META)
        print("body mask meta ->", BODY_MASK_META, len(_BODY_MASK_META))
    if preview_dir:
        render_previews(preview_dir)
    return reports


# ---------------------------------------------------------------- preview (runtime math)

def pawn_dict(base: str):
    """The pawn dict that the unit JSON will use for this enemy."""
    body = "naked_female" if base in FEMALE_BODY else "naked_male"
    done = "res://assets/ui/pawns/enemy/done/"
    if base in WINDFAE:
        return {
            "body": "res://assets/ui/pawns/preset/bodies/" + body,
            "head": done + base + "_head",
            "hair": done + base + "_hair",
            "apparel": done + base + "_apparel",
            "show_body": False,
            "tints": {"head": "#F1D9C6"},
        }
    # Fatui: body layer = 正常放置的 preset 身体 + 遮罩（只留被衣物盖住的部分 ∪ 底端脚部区）。
    return {
        "body": done + base + "_body",
        "head": done + base + "_head",
        "apparel": done + base + "_apparel",
        "tints": {"body": "#F1D9C6"},
    }


def _used_rect_of(path):
    im = Image.open(path).convert("RGBA")
    a = np.asarray(im)[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    if len(xs) == 0:
        return None
    return {"x": int(xs.min()), "y": int(ys.min()), "w": int(xs.max() - xs.min() + 1),
            "h": int(ys.max() - ys.min() + 1), "imgW": im.width, "imgH": im.height}


def write_tuner_manifest():
    """Manifest for the character tuner (game/tools/pawn_tuner.html):
    enemy presets (all 25 humanoids, grouped by type) + used-rect bboxes of every image
    they reference. Read by game/tools/sync/sync_enemy_tuner.mjs."""
    rel_pref = "res://assets/ui/pawns/"
    tuner_pref = "../assets/ui/pawns/"
    presets = {}
    bboxes = {}

    def add_bbox(res_path):
        real = os.path.join(ROOT, res_path[len("res://"):])
        name = os.path.basename(real)
        if name in bboxes or not os.path.exists(real):
            return
        r = _used_rect_of(real)
        if r:
            bboxes[name] = r

    def layer_file_names(base_res, layer):
        if "/preset/" in base_res:
            use_common = True
        elif layer in ("body", "head"):
            use_common = True
        else:
            use_common = False
        suffix = COMMON_SUFFIX if use_common else CHAR_SUFFIX
        return [base_res + "_" + suffix[d] + ".png" for d in ["south", "east", "north"]]

    for base in FATUI + sorted(WINDFAE):
        p = pawn_dict(base)
        bases = {}
        for layer in ["body", "head", "hair", "apparel", "headgear"]:
            if layer in p and str(p[layer]).startswith(rel_pref):
                bases[layer] = tuner_pref + str(p[layer])[len(rel_pref):]
                for f in layer_file_names(str(p[layer]), layer):
                    add_bbox(f)
        entry = {
            "label": NAMES_CN.get(base, base),
            "type": "fatui" if base in FATUI else "windfae",
            "bases": bases,
            "dy": {"head": -0.25, "hair": -0.25, "headgear": -0.25},
            "hidden": [] if base in FATUI else ["body"],
            "weapon": "",
        }
        if "head_scale" in p:
            entry["head_scale"] = float(p["head_scale"])
        presets[base] = entry
    with open(TUNER_MANIFEST, "w", encoding="utf-8") as fh:
        json.dump({"presets": presets, "bboxes": bboxes}, fh, ensure_ascii=False, indent=1)
    print("tuner manifest ->", TUNER_MANIFEST, "(presets %d, bboxes %d)" % (len(presets), len(bboxes)))


SHOWCASE_MANIFEST = os.path.join(ROOT, "tools", "asset_tools", "enemy_showcase_manifest.json")


def write_showcase_manifest():
    """实机验收场景（game/tools/showcase/enemy_showcase.tscn）用：25 个人形 + 2 载具 × 3 视图。
    人形给的是与运行时完全一致的 pawn dict（PawnSprite.setup 直接吃）；载具给 done/ 三视图路径。"""
    entries = []
    for base in FATUI:
        entries.append({"id": base, "cn": NAMES_CN.get(base, base), "group": "fatui",
                        "kind": "humanoid", "pawn": pawn_dict(base)})
    for base in sorted(WINDFAE):
        entries.append({"id": base, "cn": NAMES_CN.get(base, base), "group": "windfae",
                        "kind": "humanoid", "pawn": pawn_dict(base)})
    for base, cn in (("fatui_landcruiser", "陆巡舰"), ("fatui_landcruiser_mini", "小型陆巡舰")):
        views = {d: "res://assets/ui/pawns/enemy/done/%s_%s.png" % (base, d) for d in ["south", "east", "north"]}
        entries.append({"id": base, "cn": cn, "group": "vehicle", "kind": "vehicle", "views": views})
    with open(SHOWCASE_MANIFEST, "w", encoding="utf-8") as fh:
        json.dump({"entries": entries, "dirs": ["south", "east", "north"],
                   "dir_cn": {"south": "正面", "east": "右侧", "north": "背面"}}, fh, ensure_ascii=False, indent=1)
    print("showcase manifest ->", SHOWCASE_MANIFEST, "(entries %d)" % len(entries))


def render_previews(out_dir: str):
    from compose_pawn import contact_sheet
    os.makedirs(out_dir, exist_ok=True)
    names = sorted(f[:-4] for f in os.listdir(ENEMY) if f.endswith(".png") and f[:-4] not in VEHICLES)
    for d in ["south", "east", "north"]:
        entries = [(b, pawn_dict(b), d) for b in names]
        contact_sheet(entries, os.path.join(out_dir, "sheet_%s.png" % d), cols=5, zoom=6)
    print("previews:", len(names), "units x 3 dirs ->", out_dir)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="write cut/ and done/ PNGs")
    ap.add_argument("--preview", default=None, help="compose preview sheet into this folder")
    ap.add_argument("--manifest", action="store_true", help="只重生 showcase manifest（不写 PNG）")
    args = ap.parse_args()
    if args.manifest:
        write_showcase_manifest()
    else:
        process(args.write, args.preview)