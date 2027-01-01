# -*- coding: utf-8 -*-
"""Prepare web assets for the GitHub Pages site from official project assets.
Only format conversion / size optimization is performed; no compositing or new artwork.
"""
import json, os, shutil, sys
from pathlib import Path
from PIL import Image
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]   # D:/Genshin_chess
SITE = ROOT / "site"
PUB = SITE / "public"
TMP = Path(os.environ.get("TEMP", ".")) / "lf_site_fonts"

def to_woff2(src: Path, dst: Path):
    dst.parent.mkdir(parents=True, exist_ok=True)
    font = TTFont(str(src))
    font.flavor = "woff2"
    font.save(str(dst))
    print("font", dst.name, dst.stat().st_size)

def image_to_webp(src: Path, dst: Path, max_w: int, quality: int = 82):
    dst.parent.mkdir(parents=True, exist_ok=True)
    im = Image.open(src)
    if im.mode not in ("RGB", "RGBA"):
        im = im.convert("RGBA" if "A" in im.getbands() else "RGB")
    w, h = im.size
    if w > max_w:
        nh = round(h * max_w / w)
        im = im.resize((max_w, nh), Image.LANCZOS)
    im.save(dst, "WEBP", quality=quality, method=5)
    print("img", dst.name, im.size, dst.stat().st_size)

# ---------- fonts ----------
to_woff2(ROOT / "game/assets/fonts/SourceHanSansCN-Regular.otf", PUB / "fonts/SourceHanSansCN-Regular.woff2")
to_woff2(TMP / "SourceHanSansCN-Bold.otf", PUB / "fonts/SourceHanSansCN-Bold.woff2")
to_woff2(TMP / "JetBrainsMono-Regular.ttf", PUB / "fonts/JetBrainsMono-Regular.woff2")
to_woff2(TMP / "JetBrainsMono-Medium.ttf", PUB / "fonts/JetBrainsMono-Medium.woff2")
to_woff2(TMP / "JetBrainsMono-Bold.ttf", PUB / "fonts/JetBrainsMono-Bold.woff2")
to_woff2(ROOT / "game/assets/fonts/LXGWWenKaiLite-Regular.ttf", PUB / "fonts/LXGWWenKaiLite-Regular.woff2")

lic = PUB / "fonts/licenses"
lic.mkdir(parents=True, exist_ok=True)
for src, name in [
    (TMP / "JetBrainsMono-OFL.txt", "JetBrainsMono-OFL.txt"),
    (ROOT / "game/assets/fonts/licenses/SourceHanSans-OFL.txt", "SourceHanSans-OFL.txt"),
    (ROOT / "game/assets/fonts/licenses/LXGWWenKaiLite-OFL.txt", "LXGWWenKaiLite-OFL.txt"),
]:
    shutil.copyfile(src, lic / name)
    print("license", name)

# ---------- images ----------
manifest = []
def add(src_rel, out_rel, max_w, kind, note):
    src = ROOT / src_rel
    dst = PUB / out_rel
    image_to_webp(src, dst, max_w)
    manifest.append({
        "out": "assets/" + out_rel.replace("assets/", ""),
        "source": src_rel,
        "kind": kind,
        "license": "project-owned",
        "note": note,
    })

add("game/assets/ui/story/Fairy_Village_1.png", "assets/hero/fairy_village_1.webp", 1800, "hero", "第一章 妖精村官方剧情插画")
add("game/assets/ui/story/Fairy_Village_1.png", "assets/gallery/fairy_village_1.webp", 1400, "gallery", "第一章 妖精村官方剧情插画")
add("game/assets/ui/story/Vodyanitsa_Alignment_2.png", "assets/gallery/vodyanitsa_alignment_2.webp", 1400, "gallery", "官方剧情群像插画")
add("game/assets/ui/story/Militia_brokein.png", "assets/gallery/militia_brokein.webp", 1400, "gallery", "官方剧情插画")
add("game/assets/ui/splash/lunar_flare_splash_bg.png", "assets/gallery/lunar_flare_splash_bg.webp", 1400, "gallery", "Lunar-Flare Studios 启动画面背景")
add("game/assets/ui/kit/ui_bg_level_select.png", "assets/gallery/ui_bg_level_select.webp", 1400, "gallery", "选关界面背景")

# avatars for codex units
units_dir = ROOT / "game/data/units"
avatar_dir = ROOT / "game/assets/ui/avatar/avatar_pic"
codex_units = []
for p in sorted(units_dir.glob("*.json")):
    if p.name.startswith("_"):
        continue
    data = json.loads(p.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or "codex" not in data:
        continue
    uid = data.get("id") or p.stem
    avatar = data.get("avatar")
    src = avatar_dir / f"{avatar}.png"
    if not src.exists():
        print("MISSING avatar", uid, avatar)
        continue
    out_rel = f"assets/avatars/{uid}.webp"
    im = Image.open(src)
    if im.mode != "RGBA":
        im = im.convert("RGBA")
    im.thumbnail((192, 192), Image.LANCZOS)
    dst = PUB / out_rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, "WEBP", quality=88, method=5)
    codex_units.append(uid)
    manifest.append({
        "out": out_rel,
        "source": f"game/assets/ui/avatar/avatar_pic/{avatar}.png",
        "kind": "avatar",
        "license": "project-owned",
        "note": f"{uid} 头像（游戏图鉴头像优化版）",
    })
print("avatars", len(codex_units))

(PUB / "assets/asset_manifest.json").write_text(json.dumps({
    "schema_version": 1,
    "note": "Web-optimized copies of project-owned official assets. Source paths are repo-relative.",
    "items": manifest,
}, ensure_ascii=False, indent=2), encoding="utf-8")
print("manifest items", len(manifest))
