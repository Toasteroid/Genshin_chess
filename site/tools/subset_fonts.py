# -*- coding: utf-8 -*-
"""Subset the self-hosted webfonts to the characters used by the generated site.
Run after tools/build.mjs, then rebuild so dist/ picks up the smaller fonts.
Requires fontTools + brotli.
"""
import os, subprocess, sys
from pathlib import Path

here = Path(__file__).resolve().parent
SITE = here.parent
ROOT = SITE.parent
DIST = SITE / "dist"
FONTS = SITE / "public/fonts"
TMP = Path(os.environ.get("TEMP", ".")) / "lf_site_fonts"

chars = set(chr(c) for c in range(0x20, 0x7F))
texts = []
for p in DIST.rglob("*.html"):
    texts.append(p.read_text(encoding="utf-8"))
for p in (SITE / "src/content").rglob("*"):
    if p.is_file():
        texts.append(p.read_text(encoding="utf-8"))
for p in [SITE / "src/content/pages.mjs"]:
    if p.exists():
        texts.append(p.read_text(encoding="utf-8"))
for t in texts:
    chars.update(ch for ch in t if ch not in "\r\n\t")
chars.update("，。！？；：、“”‘’（）《》【】—…×→←↑↓↗↘▸■□●○")
chars.discard("·")
chars.add(" ")
chars_file = SITE / "src/fonts.chars.txt"
chars_file.write_text("".join(sorted(chars)), encoding="utf-8")
print("unique chars", len(chars))

jobs = [
    (ROOT / "game/assets/fonts/SourceHanSansCN-Regular.otf", FONTS / "SourceHanSansCN-Regular.woff2"),
    (TMP / "SourceHanSansCN-Bold.otf", FONTS / "SourceHanSansCN-Bold.woff2"),
    (TMP / "JetBrainsMono-Regular.ttf", FONTS / "JetBrainsMono-Regular.woff2"),
    (TMP / "JetBrainsMono-Medium.ttf", FONTS / "JetBrainsMono-Medium.woff2"),
    (TMP / "JetBrainsMono-Bold.ttf", FONTS / "JetBrainsMono-Bold.woff2"),
    (ROOT / "game/assets/fonts/LXGWWenKaiLite-Regular.ttf", FONTS / "LXGWWenKaiLite-Regular.woff2"),
    (ROOT / "game/assets/fonts/SourceHanSerifCN-SemiBold.otf", FONTS / "SourceHanSerifCN-SemiBold.woff2"),
    (TMP / "SourceHanSerifCN-Bold.otf", FONTS / "SourceHanSerifCN-Bold.woff2"),
    (ROOT / "game/assets/fonts/BebasNeue-Regular.ttf", FONTS / "BebasNeue-Regular.woff2"),
]
for src, dst in jobs:
    if not src.exists():
        print("MISSING", src)
        continue
    cmd = [sys.executable, "-m", "fontTools.subset", str(src), "--text-file=" + str(chars_file),
           "--flavor=woff2", "--layout-features=*", "--output-file=" + str(dst)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print("FAIL", dst.name, r.stderr[-300:])
    else:
        print("ok", dst.name, dst.stat().st_size)