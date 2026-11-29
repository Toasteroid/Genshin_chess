# -*- coding: utf-8 -*-
"""烘培剧情立绘与圆形头像（白底去背 + 裁边 + 缩放到最长边 1400）。"""
import os
from PIL import Image, ImageDraw

ROOT = "game/assets/ui/avatar"
SRC_FULL = os.path.join(ROOT, "full_pic_in_scenerio")
SRC_PIC = os.path.join(ROOT, "avatar_pic")
OUT_FULL = os.path.join(ROOT, "scenario")
OUT_CIRCLE = os.path.join(ROOT, "avatar_circle")
os.makedirs(OUT_FULL, exist_ok=True)
os.makedirs(OUT_CIRCLE, exist_ok=True)


def downscale(img: Image.Image, longest: int) -> Image.Image:
    if max(img.size) <= longest:
        return img
    scale = longest / float(max(img.size))
    return img.resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))), Image.LANCZOS)


def transparent_edges(img: Image.Image) -> Image.Image:
    """把与画布边缘连通的近白背景变透明（保留角色内部的白色高光）。"""
    rgba = img.convert("RGBA")
    if rgba.getchannel("A").getextrema()[0] < 250:
        return rgba  # 本来就有透明像素
    w, h = rgba.size
    corners = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
    for seed in corners:
        r, g, b, a = rgba.getpixel(seed)
        if r > 240 and g > 240 and b > 240:
            ImageDraw.floodfill(rgba, seed, (0, 0, 0, 0), thresh=28)
    return rgba


def bake_full(name: str) -> None:
    img = Image.open(os.path.join(SRC_FULL, name))
    img = downscale(img, 1600)
    img = transparent_edges(img)
    bbox = img.getchannel("A").getbbox()
    if bbox is not None:
        pad = 6
        img = img.crop((max(0, bbox[0] - pad), max(0, bbox[1] - pad),
                        min(img.width, bbox[2] + pad), min(img.height, bbox[3] + pad)))
    if max(img.size) > 1400:
        img = downscale(img, 1400)
    out = os.path.join(OUT_FULL, name)
    img.save(out, optimize=True)
    print("scenario", name, img.size, round(os.path.getsize(out) / 1024), "KB")


def bake_circle(name: str) -> None:
    img = Image.open(os.path.join(SRC_PIC, name)).convert("RGBA")
    size = min(img.size)
    img = img.crop(((img.width - size) // 2, (img.height - size) // 2,
                    (img.width + size) // 2, (img.height + size) // 2))
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    img.putalpha(mask.resize((size, size), Image.LANCZOS))
    out = os.path.join(OUT_CIRCLE, name)
    img.save(out, optimize=True)
    print("circle", name, img.size, round(os.path.getsize(out) / 1024), "KB")


for name in sorted(f for f in os.listdir(SRC_FULL) if f.lower().endswith(".png")):
    bake_full(name)
for name in sorted(f for f in os.listdir(SRC_PIC) if f.lower().endswith(".png")):
    bake_circle(name)
