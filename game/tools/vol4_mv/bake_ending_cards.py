from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
import numpy as np, os, shutil

ROOT = r"D:\Genshin_chess"
FONT = os.path.join(ROOT, "game", "assets", "fonts", "BebasNeue-Regular.ttf")
# 源图优先用随仓库保留的大理石源（tools/vol4_mv/tex/marble.png），否则回落到 game_material 任务目录
MARBLE = os.path.join(ROOT, "game", "tools", "vol4_mv", "tex", "marble.png")
if not os.path.exists(MARBLE):
    MARBLE = r"C:\Users\DELL\.dsh\game-material-master\image-jobs\imy5gj66l8cf482\out\img-01.png"
OUTDIR = os.path.join(ROOT, "game", "assets", "video", "ending")
TOOLS_TEX = os.path.join(ROOT, "game", "tools", "vol4_mv", "tex")
PREVIEW = os.path.join(ROOT, "doc", "关卡说明", "第一次军事演习-下", "MV结尾字幕卡预览.png")
W, H = 1920, 1080
os.makedirs(OUTDIR, exist_ok=True)
marble = Image.open(MARBLE).convert("RGB")
MW, MH = marble.size

def text_mask(text, font, tracking, cw, lh):
    mask = Image.new("L", (cw, lh), 0)
    d = ImageDraw.Draw(mask)
    widths = [d.textlength(ch, font=font) for ch in text]
    total = sum(widths) + tracking * max(0, len(text) - 1)
    x = (cw - total) / 2.0
    asc, desc = font.getmetrics()
    top = (lh - (asc + desc)) / 2.0
    y = top + asc
    for ch, w in zip(text, widths):
        d.text((x, y), ch, font=font, fill=255, anchor="ls")
        x += w + tracking
    return mask

def render_line(canvas, text, y_base, size, track_em, tex_y):
    font = ImageFont.truetype(FONT, size)
    cw, lh = W, int(size * 1.7)
    tracking = track_em * size
    mask = text_mask(text, font, tracking, cw, lh)
    ty = tex_y % max(1, MH - lh - 1)
    crop = marble.crop((0, ty, cw, ty + lh))
    arr = np.asarray(crop).astype(np.float32)
    # 2026-12-27 修：旧版 arr*1.06+10 + hi*78 把字面洗成纯白（中心 255,255,254），大理石纹看不到。
    # 现在：高对比拉伸大理石纹（保留亮白金底 + 清晰灰金/褐金纹路），高光只加一点点。
    arr = np.clip((arr - 186.0) * 2.35 + 196.0, 32.0, 248.0)
    m = np.asarray(mask).astype(np.float32) / 255.0
    blur = np.asarray(mask.filter(ImageFilter.GaussianBlur(2.2))).astype(np.float32) / 255.0
    hi = np.clip(m - blur, 0, 1)
    # 外发光（暖金，收一点避免冲淡字面纹路）
    gl = np.asarray(mask.filter(ImageFilter.GaussianBlur(20))).astype(np.float32) * 0.30
    glow = Image.new("RGBA", (cw, lh), (255, 196, 112, 0)); glow.putalpha(Image.fromarray(np.clip(gl, 0, 255).astype(np.uint8)))
    # 投影（深棕黑）
    sh = np.asarray(ImageChops.offset(mask, 0, 8).filter(ImageFilter.GaussianBlur(7))).astype(np.float32) * 0.9
    shd = Image.new("RGBA", (cw, lh), (24, 16, 7, 0)); shd.putalpha(Image.fromarray(np.clip(sh, 0, 255).astype(np.uint8)))
    # 字面：大理石 + 少量内缘高光
    face = np.zeros((lh, cw, 4), np.float32)
    face[..., :3] = np.clip(arr + hi[..., None] * 26.0, 0, 255)
    face[..., 3] = m * 255.0
    line_img = Image.new("RGBA", (cw, lh), (0, 0, 0, 0))
    line_img = Image.alpha_composite(line_img, glow)
    line_img = Image.alpha_composite(line_img, shd)
    line_img = Image.alpha_composite(line_img, Image.fromarray(np.clip(face, 0, 255).astype(np.uint8), "RGBA"))
    top = int(y_base - lh * 0.5 - size * 0.32)
    canvas.alpha_composite(line_img, (0, top))

def make_card(lines, out_name, divider_after_idx):
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    for i, (text, y_base, size, track) in enumerate(lines):
        render_line(canvas, text, y_base, size, track, 120 + i * 210)
        if i in divider_after_idx:
            y = y_base + 42
            d.line([(W // 2 - 250, y), (W // 2 + 250, y)], fill=(196, 166, 104, 190), width=3)
            d.line([(W // 2 - 250, y + 8), (W // 2 + 250, y + 8)], fill=(120, 96, 54, 110), width=1)
    out = os.path.join(OUTDIR, out_name)
    canvas.save(out, "PNG")
    shutil.copy2(out, os.path.join(TOOLS_TEX, out_name))
    print("saved", out_name)

make_card([
    ("Welcome to", 415, 120, 0.12),
    ("Snezhnaya", 628, 216, 0.085),
], "card1.png", {1})
make_card([
    ("Lunar-Flare Studios", 500, 146, 0.085),
    ("Presents", 682, 118, 0.12),
], "card2.png", {1})
# 预览：在深色底上展示两张字幕卡（裁到文字区域，避免大片空白）
prev = Image.new("RGB", (1920, 1080), (10, 8, 8))
for idx, name in enumerate(("card1.png", "card2.png")):
    card = Image.open(os.path.join(OUTDIR, name)).convert("RGBA")
    crop = card.crop((260, 250, 1660, 800)).resize((1400, 550), Image.LANCZOS)
    prev.paste(crop, (260, 10 + idx * 540), crop)
prev.save(PREVIEW, "PNG")
print("preview ->", PREVIEW)
