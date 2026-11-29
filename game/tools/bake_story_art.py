# -*- coding: utf-8 -*-
"""烘培剧情圆形头像：avatar_pic/<Name>.png (256) -> avatar_circle/<Name>.png（抗锯齿圆形 alpha）。

背景大图（full_pic_in_scenerio）不再用于剧情对话（用户 2026-11-29 决定：对话只放头像框，不放大立绘）。
"""
import os
from PIL import Image, ImageDraw

ROOT = "game/assets/ui/avatar"
SRC_PIC = os.path.join(ROOT, "avatar_pic")
OUT_CIRCLE = os.path.join(ROOT, "avatar_circle")
os.makedirs(OUT_CIRCLE, exist_ok=True)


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


for name in sorted(f for f in os.listdir(SRC_PIC) if f.lower().endswith(".png")):
    bake_circle(name)
