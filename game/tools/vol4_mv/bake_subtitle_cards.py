# -*- coding: utf-8 -*-
"""vol4 结尾 MV 台词字幕条烘焙（不烘进视频；由 StoryVideoPlayer / MvSubtitleOverlay 按时间轴叠加）。

2026-12-27 用户口径（第二次修正）：底版不是铺在文字「下面」的一条背景横幅，而是**叠在字幕文字本身上** ——
字幕汉字/英文所占的区域直接呈底版的颜色（血红色与铁锈色为主体，金色细纹游走作点缀），
文字本身即由底版贴图填充（类似结尾字幕卡的白金大理石填充），外加立体描边、投影与暖色外发光。

输入：
  - 台词时间轴：game/data/maps/fairy_village_trainground_2.json 的 vol4_8_epilogue video 步骤 subtitles
  - 底版：game/tools/vol4_mv/tex/subtitle_band.png（game_material image 管线产出，job imy5o9otidacd73）
  - 字体：assets/fonts/SourceHanSerifCN-SemiBold.otf（主界面中文标题字体）/ BebasNeue-Regular.ttf（英文）
输出：
  - game/assets/video/subtitles/sub_01.png … sub_10.png（1600×230 RGBA：透明底 + 底版纹理填充的字 + 立体描边/阴影）
  - doc/关卡说明/第一次军事演习-下/MV台词字幕预览.png（三条字幕叠在深色底上的效果预览）
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
import numpy as np, json, os

ROOT = r"D:\Genshin_chess"
GAME = os.path.join(ROOT, "game")
MAP_PATH = os.path.join(GAME, "data", "maps", "fairy_village_trainground_2.json")
BASE_PATH = os.path.join(GAME, "tools", "vol4_mv", "tex", "subtitle_band.png")
FONT_CN = os.path.join(GAME, "assets", "fonts", "SourceHanSerifCN-SemiBold.otf")
FONT_EN = os.path.join(GAME, "assets", "fonts", "BebasNeue-Regular.ttf")
OUT_DIR = os.path.join(GAME, "assets", "video", "subtitles")
PREVIEW_PATH = os.path.join(ROOT, "doc", "关卡说明", "第一次军事演习-下", "MV台词字幕预览.png")
W, H = 1600, 230

def load_subtitles():
    data = json.load(open(MAP_PATH, encoding="utf-8"))
    for ch in data["script"]["chapters"]:
        if ch["id"] != "vol4_8_epilogue":
            continue
        for st in ch["steps"]:
            if st.get("op") == "video":
                return st["subtitles"]
    raise RuntimeError("video 步骤未找到")

def text_mask(text, font, tracking_px, stroke, cw, lh):
    """返回 (字形 mask, 涂黑条 mask, 总宽)。'█' = 被涂黑的名字：手绘暗红黑条（红名涂黑效果）。"""
    glyph = Image.new("L", (cw, lh), 0)
    bars = Image.new("L", (cw, lh), 0)
    dg = ImageDraw.Draw(glyph)
    db = ImageDraw.Draw(bars)
    asc, desc = font.getmetrics()
    y = (lh - (asc + desc)) / 2.0 + asc
    size = font.size
    bar_w = max(8.0, size * 0.56)
    bar_gap = max(2.0, size * 0.13)
    bar_h = size * 0.74
    widths = []
    for ch in text:
        widths.append(bar_w if ch == "█" else dg.textlength(ch, font=font))
    total = sum(widths) + tracking_px * max(0, len(text) - 1)
    x = (cw - total) / 2.0
    bar_top = y - bar_h
    for ch, w in zip(text, widths):
        if ch == "█":
            db.rectangle([x, bar_top, x + bar_w, bar_top + bar_h], fill=255)
        else:
            dg.text((x, y), ch, font=font, fill=255, anchor="ls", stroke_width=stroke, stroke_fill=255)
        x += w + tracking_px
    return glyph, bars, total

def fit_font(path, text, size_start, max_width, tracking_em, stroke):
    size = size_start
    while size > 18:
        font = ImageFont.truetype(path, size)
        cw, lh = W, int(size * 1.7)
        glyph, bars, total = text_mask(text, font, tracking_em * size, stroke, cw, lh)
        if total <= max_width:
            return font, glyph, bars, lh, total, size
        size -= 2
    raise RuntimeError("文字放不下：" + text[:20])

def base_slice(base_rgb, lh, y_frac):
    """从底版裁一条与文字行同宽高比的横向纹理，提亮/加对比让血锈与金纹在笔画里可辨。"""
    bw, bh = base_rgb.size
    crop_h = max(8, int(bw * lh / W))
    y0 = int((bh - crop_h) * max(0.0, min(1.0, y_frac)))
    crop = base_rgb.crop((0, y0, bw, y0 + crop_h)).resize((W, lh), Image.LANCZOS)
    arr = np.asarray(crop).astype(np.float32)
    # 底版偏暗（血锈铁板）：gamma 提亮 + 线性抬升，让笔画内部既看得清血锈/金纹、又保证可读性
    arr = np.clip((arr / 255.0) ** 0.5 * 218.0 + 22.0, 0.0, 255.0)
    # 竖向明暗：上亮下略暗，字有体积感
    ys = np.linspace(1.06, 0.86, lh, dtype=np.float32)[:, None, None]
    arr = np.clip(arr * ys, 0.0, 255.0)
    return arr

def composite_bars(canvas, bars, lh, center_y):
    if bars is None or not bars.getbbox():
        return
    cw = W
    glow = bars.filter(ImageFilter.GaussianBlur(8)).point(lambda v: int(v * 0.30))
    gl = Image.new("RGBA", (cw, lh), (255, 96, 60, 0)); gl.putalpha(glow)
    outline = bars.filter(ImageFilter.MaxFilter(5))
    ol = Image.new("RGBA", (cw, lh), (176, 132, 70, 0)); ol.putalpha(outline.point(lambda v: int(v * 0.85)))
    body = Image.new("RGBA", (cw, lh), (22, 12, 11, 0)); body.putalpha(bars.point(lambda v: int(v * 0.96)))
    arr = np.asarray(bars).astype(np.float32) / 255.0
    ys = np.linspace(0.0, 1.0, lh)[:, None]
    hl = (arr * np.clip(1.0 - ys * 6.0, 0, 1) * 0.35 * 255).astype(np.uint8)
    high = Image.new("RGBA", (cw, lh), (150, 56, 42, 0)); high.putalpha(Image.fromarray(hl))
    img = Image.new("RGBA", (cw, lh), (0, 0, 0, 0))
    img = Image.alpha_composite(img, gl)
    img = Image.alpha_composite(img, ol)
    img = Image.alpha_composite(img, body)
    img = Image.alpha_composite(img, high)
    canvas.alpha_composite(img, (0, int(center_y - lh / 2.0)))

def composite_text_fill(canvas, mask, lh, center_y, face_rgb):
    """底版纹理填充的字：暖色外发光 → 下偏移投影 → 深色描边 → 右下 5 层暗青铜挤出 → 底版字面 + 内缘高光。"""
    cw = W
    m = np.asarray(mask).astype(np.float32) / 255.0
    # 外发光：暖红金（底版的血色/金光呼应）
    gl = np.asarray(mask.filter(ImageFilter.GaussianBlur(16)), dtype=np.float32) * 0.46
    glow = Image.new("RGBA", (cw, lh), (255, 122, 72, 0))
    glow.putalpha(Image.fromarray(np.clip(gl, 0, 255).astype(np.uint8)))
    # 投影
    sh = np.asarray(ImageChops.offset(mask, 0, 9).filter(ImageFilter.GaussianBlur(7)), dtype=np.float32) * 0.94
    shd = Image.new("RGBA", (cw, lh), (16, 8, 5, 0))
    shd.putalpha(Image.fromarray(np.clip(sh, 0, 255).astype(np.uint8)))
    # 外描边
    outline_mask = mask.filter(ImageFilter.MaxFilter(9))
    outline = Image.new("RGBA", (cw, lh), (34, 12, 8, 0))
    outline.putalpha(outline_mask.point(lambda v: int(v * 0.94)))
    # 立体挤出
    ext = Image.new("RGBA", (cw, lh), (0, 0, 0, 0))
    for k in range(5, 0, -1):
        shifted = ImageChops.offset(mask, k, k)
        layer = Image.new("RGBA", (cw, lh), (78, 38, 16, 0))
        layer.putalpha(shifted.point(lambda v, k=k: int(v * (0.55 + 0.05 * (5 - k)))))
        ext = Image.alpha_composite(ext, layer)
    # 字面 = 底版切片 + 内缘高光（小幅度，避免把底纹洗白）
    blur = np.asarray(mask.filter(ImageFilter.GaussianBlur(2.0)), dtype=np.float32) / 255.0
    hi = np.clip(m - blur, 0, 1)
    arr = face_rgb.copy()
    arr += hi[..., None] * 42.0
    face = np.zeros((lh, cw, 4), dtype=np.float32)
    face[..., :3] = np.clip(arr, 0, 255)
    face[..., 3] = m * 255.0
    img = Image.new("RGBA", (cw, lh), (0, 0, 0, 0))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, shd)
    img = Image.alpha_composite(img, outline)
    img = Image.alpha_composite(img, ext)
    img = Image.alpha_composite(img, Image.fromarray(face.astype(np.uint8), "RGBA"))
    canvas.alpha_composite(img, (0, int(center_y - lh / 2.0)))

def main():
    lines = load_subtitles()
    os.makedirs(OUT_DIR, exist_ok=True)
    base_rgb = Image.open(BASE_PATH).convert("RGB")
    for i, line in enumerate(lines):
        card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        font_cn, mask_cn, bars_cn, lh_cn, total_cn, size_cn = fit_font(FONT_CN, line["cn"], 54, 1440, 0.05, 2)
        slice_cn = base_slice(base_rgb, lh_cn, 0.12 + (i % 5) * 0.17)
        composite_text_fill(card, mask_cn, lh_cn, 86, slice_cn)
        composite_bars(card, bars_cn, lh_cn, 86)
        font_en, mask_en, bars_en, lh_en, total_en, size_en = fit_font(FONT_EN, line["en"], 36, 1480, 0.06, 1)
        slice_en = base_slice(base_rgb, lh_en, 0.48 + (i % 4) * 0.13)
        composite_text_fill(card, mask_en, lh_en, 166, slice_en)
        composite_bars(card, bars_en, lh_en, 166)
        out = os.path.join(OUT_DIR, "sub_%02d.png" % (i + 1))
        card.save(out, "PNG")
        print("saved", os.path.basename(out), "cn_size=%d(w=%.0f) en_size=%d(w=%.0f)" % (size_cn, total_cn, size_en, total_en))
    prev = Image.new("RGBA", (1920, 1080), (14, 11, 10, 255))
    for k, idx in enumerate((0, 4, 6)):
        card = Image.open(os.path.join(OUT_DIR, "sub_%02d.png" % (idx + 1))).convert("RGBA")
        y = 120 + k * 260
        prev.alpha_composite(card, ((1920 - W) // 2, y))
    prev.convert("RGB").save(PREVIEW_PATH, "PNG")
    print("preview ->", PREVIEW_PATH)

if __name__ == "__main__":
    main()
