# -*- coding: utf-8 -*-
"""Prepare the website's web images from the project's own official art.
Only resizing and WebP encoding, no compositing or generated illustration.
"""
import json, os
from pathlib import Path
from PIL import Image

here = Path(__file__).resolve().parent
SITE = here.parent
ROOT = SITE.parent
PUB = SITE / "public/assets"
STORY = ROOT / "game/assets/ui/story"
AVATAR_SRC = ROOT / "game/assets/ui/avatar/avatar_pic"
UNITS = json.loads((SITE / "src/data/generated/units.json").read_text(encoding="utf-8"))["units"]

def save_webp(src, dst, max_w, quality=82, crop=None):
    im = Image.open(src)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGBA", im.size, (7, 20, 33, 255))
        bg.alpha_composite(im)
        im = bg.convert("RGB")
    else:
        im = im.convert("RGB")
    if crop:
        w, h = im.size
        s = min(w, h)
        left = (w - s) // 2
        top = (h - s) // 2
        im = im.crop((left, top, left + s, top + s))
    if im.width > max_w:
        im = im.resize((max_w, round(im.height * max_w / im.width)), Image.LANCZOS)
    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, "WEBP", quality=quality, method=6)
    return im.width, im.height

items = []
manifest_path = PUB / "asset_manifest.json"
manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
existing = {it["out"]: it for it in manifest["items"]}

# 1) gallery + hero + chapter art from official story illustrations
for p in sorted([f for f in STORY.iterdir() if f.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp")]):
    name = p.stem.lower()
    w, h = save_webp(p, PUB / "gallery" / (name + ".webp"), 1400, 82)
    items.append({"out": "assets/gallery/" + name + ".webp", "source": "game/assets/ui/story/" + p.name, "kind": "gallery", "license": "gemini-hydrogen", "note": p.stem})
    if name == "fairy_village_1":
        save_webp(p, PUB / "hero" / "fairy_village_1.webp", 1920, 84)

# 1b) chapter art supplied from backgrounds/ (Vodyanitsa_Alignment_3 / 4)
BG = ROOT / "backgrounds"
for name in ("Vodyanitsa_Alignment_3", "Vodyanitsa_Alignment_4"):
    p = BG / (name + ".png")
    if p.exists():
        save_webp(p, PUB / "gallery" / (name.lower() + ".webp"), 1400, 82)
        items.append({"out": "assets/gallery/" + name.lower() + ".webp", "source": "backgrounds/" + p.name, "kind": "gallery", "license": "gemini-hydrogen", "note": name})

# 1c) official studio emblem for the home preloader
LOGO_SRC = ROOT / "game/assets/ui/splash/lunar_flare_studios_logo.png"
if LOGO_SRC.exists():
    im = Image.open(LOGO_SRC).convert("RGBA")
    if im.width > 512:
        im = im.resize((512, 512), Image.LANCZOS)
    dst = PUB / "splash" / "lunar_flare_studios_logo.webp"
    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, "WEBP", quality=92, method=6)
    items.append({"out": "assets/splash/lunar_flare_studios_logo.webp", "source": "game/assets/ui/splash/lunar_flare_studios_logo.png", "kind": "splash", "license": "project-own", "note": "Lunar-Flare Studios 官方徽记（游戏内源资产优化版）"})

# 2) character avatars, square 420px
srcs = {f.stem.lower(): f for f in AVATAR_SRC.glob("*.png")}
for u in UNITS:
    key = str(u.get("avatarKey") or u.get("id") or "").lower()
    src = srcs.get(key) or srcs.get(str(u.get("id", "")).lower())
    if not src:
        continue
    w, h = save_webp(src, PUB / "avatars" / (u["id"] + ".webp"), 420, 84, crop=True)

# 3) rebuild manifest, keeping existing entries (UI bgs etc.)
keep = {k: v for k, v in existing.items() if k.startswith("assets/gallery/lunar_flare") or k.startswith("assets/gallery/ui_bg") or k.startswith("assets/gallery/vodyanitsa_alignment_") or k.startswith("assets/splash/") or k.startswith("assets/avatars/")}
for it in items:
    keep[it["out"]] = it
for u in UNITS:
    k = "assets/avatars/" + u["id"] + ".webp"
    if (PUB / "avatars" / (u["id"] + ".webp")).exists() and k not in keep:
        keep[k] = {"out": k, "source": "game/assets/ui/avatar/avatar_pic/" + str(u.get("avatarKey", u["id"])) + ".png", "kind": "avatar", "license": "gemini-hydrogen", "note": u.get("displayName", u["id"])}
manifest["items"] = sorted(keep.values(), key=lambda x: x["out"])
manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print("gallery+hero done:", len(items), "| manifest items:", len(manifest["items"]))