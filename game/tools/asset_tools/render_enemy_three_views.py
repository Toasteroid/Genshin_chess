#!/usr/bin/env python3
"""Render contact sheets: every enemy's 3 views (south / east / north) at true board scale.

Uses the same geometry as PawnSprite (through compose_pawn.board_tile):
  * 25 humanoids: pawn dict from enemy_pawns.pawn_dict() (fatui = art head layer,
    windfae = hair layer + preset head); show_body false as decided.
  * 2 landcruisers: the 3 cropped views mapped to south / east / north
    (landcruiser: down, up, right ; mini: down, right, up) - scaled to fit a tile.
Outputs to doc/enemy_pawns_preview/ (QA previews, not runtime assets).
"""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFont

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import compose_pawn as cp  # noqa: E402
import enemy_pawns as ep  # noqa: E402

DOC = os.path.dirname(os.path.dirname(os.path.dirname(TOOLS)))
OUT_DIR = os.path.join(DOC, "doc", "enemy_pawns_preview")
FONT_CJK = os.path.join(DOC, "game", "assets", "fonts", "SourceHanSansCN-Regular.otf")
FONT_LATIN = os.path.join(DOC, "fonts", "cambria.ttc")

NAMES_CN = {
    "fatui_7thguard_arsonist": "愚人众第七近卫军纵火者",
    "fatui_7thguard_captain": "愚人众第七近卫军队长",
    "fatui_biochemicals": "愚人众生化兵",
    "fatui_blizzard_artillery": "愚人众暴风雪炮手",
    "fatui_commander": "愚人众指挥官",
    "fatui_commissar": "愚人众政委",
    "fatui_ghost": "幽灵",
    "fatui_guerrilla": "愚人众游击兵",
    "fatui_holyfool": "圣愚",
    "fatui_houndtrainer": "愚人众战犬训练师",
    "fatui_ironcurtain": "铁幕",
    "fatui_landcruiser": "陆巡舰",
    "fatui_landcruiser_mini": "小型陆巡舰",
    "fatui_line_infantry": "愚人众线列军",
    "fatui_meteorology": "愚人众工程兵",
    "fatui_mutant": "异变者",
    "fatui_psychics": "愚人众第七近卫军灵能士兵",
    "fatui_towerguard": "愚人众第七近卫军塔卫",
    "fatui_windcavalry": "愚人众第七近卫军翼骑兵",
    "windfae_artillery": "冬契军炮兵",
    "windfae_engineer": "冬契军工程师",
    "windfae_guerrilla": "冬契军游击兵",
    "windfae_priest": "冬契军牧师",
    "windfae_self_destructor": "冬契军突进者",
    "windfae_shieldman": "冬契军盾卫",
    "windfae_spearman": "冬契军长矛兵",
    "windfae_teleporter": "冬契军唤风者",
}

FATUI = [
    "fatui_7thguard_arsonist", "fatui_7thguard_captain", "fatui_biochemicals",
    "fatui_blizzard_artillery", "fatui_commander", "fatui_commissar", "fatui_ghost",
    "fatui_guerrilla", "fatui_holyfool", "fatui_houndtrainer", "fatui_ironcurtain",
    "fatui_line_infantry", "fatui_meteorology", "fatui_mutant", "fatui_psychics",
    "fatui_towerguard", "fatui_windcavalry",
]
WINDFAE = ["windfae_artillery", "windfae_engineer", "windfae_guerrilla", "windfae_priest",
           "windfae_self_destructor", "windfae_shieldman", "windfae_spearman", "windfae_teleporter"]
DIRS = [("south", "正面"), ("east", "右侧"), ("north", "背面")]
BG = (18, 18, 24)
PANEL = (34, 34, 44)
TEXT = (232, 232, 236)
DIM = (150, 150, 162)


def _font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.load_default()


def _fit_font(draw, text, path, size, max_width):
    while size > 10:
        f = _font(path, size)
        w = draw.textlength(text, font=f)
        if w <= max_width:
            return f
        size -= 1
    return _font(path, 10)


def make_humanoid_sheet(units, out_path, cols=None, zoom=5, title=""):
    cols = cols or len(units)
    tw, th = 32 * zoom, 64 * zoom
    head_h, cap_h, row_label_w = 80, 34, 46
    rows = len(DIRS)
    W = row_label_w + cols * tw + 16
    H = head_h + rows * (th + cap_h) + 12
    img = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(img)
    f_title = _font(FONT_CJK, 22)
    f_cap = _font(FONT_CJK, 15)
    f_sub = _font(FONT_LATIN, 11)
    dr.text((14, 12), title, fill=TEXT, font=f_title)
    for c, base in enumerate(units):
        x = row_label_w + c * tw
        name = NAMES_CN.get(base, base)
        f_name = _fit_font(dr, name, FONT_CJK, 16, tw - 8)
        dr.text((x + tw // 2, 62), name, fill=TEXT, font=f_name, anchor="mm")
        pawn = ep.pawn_dict(base)
        for r, (d, label) in enumerate(DIRS):
            y = head_h + r * (th + cap_h)
            tile = cp.board_tile(pawn, d, zoom)
            # dark checker-free panel behind each tile
            dr.rectangle([x + 2, y + 2, x + tw - 2, y + th - 2], fill=PANEL)
            img.paste(tile, (x, y))
            dr = ImageDraw.Draw(img)
            dr.text((x + 4, y + th + 4), base, fill=DIM, font=f_sub)
            if c == 0:
                dr.text((8, y + th // 2), label, fill=TEXT, font=f_cap)
            # thin column separator
        if cols > 1 and c < cols - 1:
            dr.line([x + tw - 1, head_h, x + tw - 1, H - 8], fill=(55, 55, 68), width=1)
        dr.line([row_label_w, head_h - 2, W - 10, head_h - 2], fill=(55, 55, 68), width=1)
    img.save(out_path)
    print("sheet:", out_path, img.size)
    return img.size


def make_vehicle_sheet(out_path, zoom=1):
    views = [("south", "向下行驶 / down"), ("east", "向右行驶 / right"), ("north", "向上行驶 / up")]
    box_w, box_h = 420, 420
    head_h, cap_h, row_label_w = 58, 34, 100
    W = row_label_w + len(views) * box_w + 16
    rows = ["fatui_landcruiser", "fatui_landcruiser_mini"]
    H = head_h + len(rows) * (box_h + cap_h) + 12
    img = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(img)
    f_title = _font(FONT_CJK, 22)
    f_cap = _font(FONT_CJK, 15)
    f_sub = _font(FONT_CJK, 13)
    dr.text((14, 12), "陆巡舰 3 视图（左→右：down / up / right；mini：down / right / up）", fill=TEXT, font=f_title)
    for r, base in enumerate(rows):
        y0 = head_h + r * (box_h + cap_h)
        dr.text((8, y0 + box_h // 2), NAMES_CN[base], fill=TEXT, font=f_cap, anchor="lm")
        for c, (d, label) in enumerate(views):
            x = row_label_w + c * box_w
            dr.rectangle([x + 2, y0 + 2, x + box_w - 2, y0 + box_h - 2], fill=PANEL)
            src = Image.open(os.path.join(ep.DONE_DIR, "%s_%s.png" % (base, d))).convert("RGBA")
            s = min((box_w - 16) / src.width, (box_h - 16) / src.height)
            nw, nh = max(1, int(src.width * s)), max(1, int(src.height * s))
            small = src.resize((nw, nh), Image.LANCZOS)
            panel = Image.new("RGBA", (box_w, box_h), PANEL + (255,))
            panel.alpha_composite(small, ((box_w - nw) // 2, (box_h - nh) // 2))
            img.paste(panel.convert("RGB"), (x, y0))
            dr = ImageDraw.Draw(img)
            dr.text((x + 6, y0 + box_h + 4), "%s / %s" % (base, label), fill=DIM, font=f_sub)
    img.save(out_path)
    print("sheet:", out_path, img.size)
    return img.size


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    fatui_sheets = [FATUI[0:6], FATUI[6:12], FATUI[12:17]]
    for i, group in enumerate(fatui_sheets):
        make_humanoid_sheet(group, os.path.join(OUT_DIR, "fatui_%d.png" % (i + 1)),
                            title="愚人众 三视图（%d/3）  正面 · 右侧 · 背面" % (i + 1))
    make_humanoid_sheet(WINDFAE[0:4], os.path.join(OUT_DIR, "windfae_1.png"), title="冬契军 三视图（1/2）  正面 · 右侧 · 背面")
    make_humanoid_sheet(WINDFAE[4:8], os.path.join(OUT_DIR, "windfae_2.png"), title="冬契军 三视图（2/2）  正面 · 右侧 · 背面")
    make_vehicle_sheet(os.path.join(OUT_DIR, "vehicles.png"))
    print("done ->", OUT_DIR)