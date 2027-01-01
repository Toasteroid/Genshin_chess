# game/tools/riot_clock_import.py
# 第六章「作乱」时钟计量槽 V2 素材本地处理（game_material 整图生成后的免费后处理；不是手拼美术）：
#   1) 抠除生成图的纯绿幕 #00FF00（外框背景 + 空白计量窗口），轻微 despill；
#   2) 从「被外框包围的窗口绿区」按列提取并插值生成 window mask（供 BossBarFrameView 填充遮罩）；
#   3) 预乘 Lanczos 缩放到 2100×400（与 BOSS 血条同规格）；
#   4) 写出 data/ui/riot_clock_style.json（bar_rect 由 mask 实际包围盒换算到 reference_width=520 坐标系）。
# 用法：python game/tools/riot_clock_import.py <raw_png> [--write]
import sys
import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
GAME = HERE.parent
RAW = Path(sys.argv[1]) if len(sys.argv) > 1 else None
WRITE = '--write' in sys.argv
OUT_FRAME = GAME / 'assets' / 'ui' / 'riot' / 'clock_frame.png'
OUT_MASK = GAME / 'data' / 'ui' / 'riot_clock_masks' / 'riot_clock_window.png'
OUT_STYLE = GAME / 'data' / 'ui' / 'riot_clock_style.json'
TARGET = (2100, 400)
REF_W = 520.0
FRAME_W = 900.0
JOB_ID = 'imycfyau3be11e9'


def green_mask(a: np.ndarray) -> np.ndarray:
    r, g, b = a[..., 0].astype(np.int16), a[..., 1].astype(np.int16), a[..., 2].astype(np.int16)
    return (g > r + 25) & (g > b + 25) & (g > 70)


def find_window_components(green: np.ndarray):
    """找「被外框包围、横向细长」的窗口绿区连通域（非边框连通域）。"""
    h, w = green.shape
    s = 4
    gh, gw = h // s, w // s
    small = green[:gh * s, :gw * s].reshape(gh, s, gw, s).mean(axis=(1, 3)) > 0.5
    seen = np.zeros_like(small, dtype=bool)
    comps = []
    for y in range(gh):
        for x in range(gw):
            if not small[y, x] or seen[y, x]:
                continue
            q = deque([(y, x)])
            seen[y, x] = True
            area = 0
            minx = maxx = x
            miny = maxy = y
            border = False
            while q:
                cy, cx = q.popleft()
                area += 1
                if cy == 0 or cx == 0 or cy == gh - 1 or cx == gw - 1:
                    border = True
                minx = min(minx, cx); maxx = max(maxx, cx)
                miny = min(miny, cy); maxy = max(maxy, cy)
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < gh and 0 <= nx < gw and small[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            if border:
                continue
            bbox = (minx * s, miny * s, maxx * s + s - 1, maxy * s + s - 1)
            bw = bbox[2] - bbox[0] + 1
            bh = bbox[3] - bbox[1] + 1
            cy_mid = (bbox[1] + bbox[3]) * 0.5
            if area >= 50 and bw > 100 and bh < 200 and 180 <= cy_mid <= 340:
                comps.append((area, bbox))
    comps.sort(reverse=True)
    return comps


def build_mask(green: np.ndarray, comps):
    """按列填充窗口：有绿像素的列取 min/max y；中间被中央时钟/装饰挡住的列线性插值。"""
    if not comps:
        raise RuntimeError('未找到计量槽窗口绿区连通域')
    chosen = comps[:2] if len(comps) >= 2 else comps[:1]
    x0 = min(c[1][0] for c in chosen)
    x1 = max(c[1][2] for c in chosen)
    y0 = min(c[1][1] for c in chosen) - 10
    y1 = max(c[1][3] for c in chosen) + 10
    h, w = green.shape
    y0 = max(0, y0); y1 = min(h - 1, y1)
    tops = np.full(w, -1, dtype=np.int32)
    bots = np.full(w, -1, dtype=np.int32)
    for x in range(x0, x1 + 1):
        col = np.where(green[y0:y1 + 1, x])[0]
        if col.size > 0:
            tops[x] = y0 + int(col.min())
            bots[x] = y0 + int(col.max())
    valid = np.where(tops >= 0)[0]
    if valid.size == 0:
        raise RuntimeError('窗口列没有绿像素')
    # 线性插值补齐中间无绿列
    xs = np.arange(x0, x1 + 1)
    tops_interp = np.interp(xs, valid, tops[valid]).round().astype(np.int32)
    bots_interp = np.interp(xs, valid, bots[valid]).round().astype(np.int32)
    mask = np.zeros((h, w), dtype=np.uint8)
    for i, x in enumerate(xs):
        t = max(0, int(tops_interp[i])); b = min(h - 1, int(bots_interp[i]))
        if b >= t:
            mask[t:b + 1, x] = 255
    return mask


def resize_premultiplied(rgba: Image.Image, size):
    arr = np.asarray(rgba).astype(np.float32) / 255.0
    alpha = arr[..., 3]
    chans = []
    for c in range(3):
        prem = arr[..., c] * alpha
        chans.append(np.asarray(Image.fromarray(prem, mode='F').resize(size, Image.LANCZOS)))
    a_out = np.asarray(Image.fromarray(alpha, mode='F').resize(size, Image.LANCZOS))
    a_out = np.clip(a_out, 0.0, 1.0)
    out = np.zeros((size[1], size[0], 4), dtype=np.uint8)
    for c in range(3):
        with np.errstate(divide='ignore', invalid='ignore'):
            val = np.where(a_out > 1e-4, chans[c] / np.maximum(a_out, 1e-4), 0.0)
        out[..., c] = np.clip(val, 0.0, 1.0) * 255.0 + 0.5
    out[..., 3] = np.clip(a_out, 0.0, 1.0) * 255.0 + 0.5
    return Image.fromarray(out.astype(np.uint8), 'RGBA')


def main():
    if RAW is None or not RAW.exists():
        raise SystemExit('用法：python game/tools/riot_clock_import.py <raw_png> [--write]')
    raw = Image.open(RAW).convert('RGBA')
    a = np.asarray(raw)
    green = green_mask(a)
    comps = find_window_components(green)
    print('窗口绿区连通域：', [(c[0], c[1]) for c in comps[:4]])
    mask_full = build_mask(green, comps)
    # ---- 抠绿幕 + despill
    rgba = a.astype(np.float32)
    r = rgba[..., 0]; g = rgba[..., 1]; b = rgba[..., 2]
    rgba[..., 3] = np.where(green, 0.0, rgba[..., 3])
    maxrb = np.maximum(r, b)
    g2 = np.where((~green) & (g > maxrb), maxrb, g)
    rgba[..., 1] = g2
    # 半透明边缘轻微抵消绿色溢出
    edge = (~green) & (rgba[..., 3] > 0) & (g2 > maxrb - 2)
    keyed = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), 'RGBA')
    frame = resize_premultiplied(keyed, TARGET)
    # mask 用同一尺寸（Lanczos 后二值化）
    mask_img = Image.fromarray(mask_full, mode='L').resize(TARGET, Image.LANCZOS)
    mask_arr = np.asarray(mask_img)
    mask_bin = (mask_arr > 128).astype(np.uint8) * 255
    mask_rgba = np.zeros((TARGET[1], TARGET[0], 4), dtype=np.uint8)
    mask_rgba[..., 0:3] = 255
    mask_rgba[..., 3] = mask_bin
    mask_out = Image.fromarray(mask_rgba, 'RGBA')
    # 计算 bar_rect（reference_width=520 坐标系）
    ys, xs = np.where(mask_bin > 0)
    if xs.size == 0:
        raise RuntimeError('蒙版为空')
    f = REF_W / float(TARGET[0])
    bar_rect = {
        'x': round(float(xs.min()) * f, 2),
        'y': round(float(ys.min()) * f, 2),
        'w': round(float(xs.max() - xs.min() + 1) * f, 2),
        'h': round(float(ys.max() - ys.min() + 1) * f, 2),
    }
    style = {
        'schema_version': 1,
        '_comment': '第六章作乱时钟计量槽的唯一样式数据面（用户 2027-01-01 确认：参考 Vesna_Alter 血条纤细潇洒飘逸风格但去蝴蝶、改红/铁锈/金；V2 整图无刻度，窗口空白由运行时按剩余回合填充 1/12 步进，下方显示 X/12）。外框整图由 game_material 生成（job ' + JOB_ID + '，候选 0 已人工 approve），本地只做抠像/蒙版/缩放，不手绘。',
        'style': {
            'frame_texture_key': 'riot.clock_frame',
            'window_mask_path': 'res://data/ui/riot_clock_masks/riot_clock_window.png',
            'frame_width': FRAME_W,
            'reference_width': REF_W,
            'fallback_frame_height': round(TARGET[1] * f, 2),
            'bar_rect': bar_rect,
            'hp_fill': ['#D2352C', '#7E1D1A'],
            'shield_fill': ['#C9A14A', '#6E4A3A'],
            'lost_fill': ['#1E1412', '#120C0A'],
            'text_color': '#E8C56A',
            'font_size': 24,
        },
    }
    print('bar_rect（reference_width=520）：', bar_rect)
    print('frame:', OUT_FRAME, 'mask:', OUT_MASK)
    if WRITE:
        OUT_FRAME.parent.mkdir(parents=True, exist_ok=True)
        OUT_MASK.parent.mkdir(parents=True, exist_ok=True)
        OUT_STYLE.parent.mkdir(parents=True, exist_ok=True)
        frame.save(OUT_FRAME)
        mask_out.save(OUT_MASK)
        OUT_STYLE.write_text(json.dumps(style, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print('written')
    else:
        print('DRY-RUN（加 --write 才写盘）')


if __name__ == '__main__':
    main()
