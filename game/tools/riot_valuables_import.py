# game/tools/riot_valuables_import.py
# 第六章高价值物品图鉴合集（5 张，人工验收）→ 31 张独立物品弹窗图（assets/ui/valuables/items/*.png）；
# 作乱技能图标合集（1 张，人工验收）→ 3 张 64×64 技能图标（assets/ui/char_skill_assets/riot/*.png）。
# 只做本地抠绿幕/抠白底、按主体聚类切图、裁边、预乘 Lanczos 缩放；不重绘。
# 用法：python game/tools/riot_valuables_import.py [--write]
import sys
import json
import hashlib
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
GAME = HERE.parent
JOB_ROOT = Path(r'C:\Users\DELL\.dsh\game-material-master\image-jobs')
WRITE = '--write' in sys.argv

SHEET_JOBS = {
    'A': 'imycgbn6hfcec1e',
    'B': 'imycgbn6sf4f7ba',
    'C': 'imycgbn7200f9c8',
    'D': 'imycgbn7d6d632c',
    'E': 'imycgbn7m5202f6',
}
ITEMS = {
    'A': ['A_piano', 'A_cello', 'A_curio_cabinet', 'A_record_player', 'A_matryoshka', 'A_birch_juice', 'A_mora_crate'],
    'B': ['B_floor_clock', 'B_silk_tapestry', 'B_glass_cabinet', 'B_carved_bed', 'B_silver_tea_set', 'B_crystal_chandelier'],
    'C': ['C_bookshelf', 'C_dressing_table', 'C_sewing_machine', 'C_oil_painting', 'C_ceramic_set', 'C_brass_gramophone'],
    'D': ['D_round_table', 'D_photo_frame', 'D_liquor_crate', 'D_typewriter', 'D_flowerpot', 'D_wooden_chest'],
    'E': ['E_earthen_jar', 'E_wooden_stool', 'E_copper_candlestick', 'E_rye_basket', 'E_wall_clock', 'E_drawer'],
}
ITEM_SIZE = 512
ITEM_INNER = 480
SKILL_JOB = 'imycgbn7ua5c899'
SKILL_IDS = ['riot_wild_strike', 'riot_sweep', 'riot_sabotage']
SKILL_SIZE = 64
SKILL_INNER = 58


def green_mask(a):
    r, g, b = a[..., 0].astype(np.int16), a[..., 1].astype(np.int16), a[..., 2].astype(np.int16)
    return (g > r + 25) & (g > b + 25) & (g > 70)


def white_mask(a):
    r, g, b = a[..., 0].astype(np.int16), a[..., 1].astype(np.int16), a[..., 2].astype(np.int16)
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    return (mn >= 238) & ((mx - mn) <= 22)


def border_flood(candidate):
    h, w = candidate.shape
    out = np.zeros_like(candidate, dtype=bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if candidate[y, x] and not out[y, x]:
                out[y, x] = True; q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if candidate[y, x] and not out[y, x]:
                out[y, x] = True; q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and candidate[ny, nx] and not out[ny, nx]:
                out[ny, nx] = True; q.append((ny, nx))
    return out


def clusters(fg, s=4, dilate=13, min_area=40):
    """把前景掩码降采样 → 膨胀（合并同一物品的零散部件）→ 连通域 → 还原到全图坐标的 bbox。"""
    h, w = fg.shape
    gh, gw = h // s, w // s
    small = fg[:gh * s, :gw * s].reshape(gh, s, gw, s).mean(axis=(1, 3)) > 0.35
    im = Image.fromarray((small.astype(np.uint8) * 255), 'L')
    im = im.filter(ImageFilter.MaxFilter(dilate))
    arr = np.asarray(im) > 128
    seen = np.zeros_like(arr, dtype=bool)
    out = []
    for y in range(gh):
        for x in range(gw):
            if not arr[y, x] or seen[y, x]:
                continue
            q = deque([(y, x)]); seen[y, x] = True
            area = 0; minx = maxx = x; miny = maxy = y
            while q:
                cy, cx = q.popleft(); area += 1
                if cx < minx: minx = cx
                if cx > maxx: maxx = cx
                if cy < miny: miny = cy
                if cy > maxy: maxy = cy
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < gh and 0 <= nx < gw and arr[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True; q.append((ny, nx))
            if area >= min_area:
                out.append((minx * s, miny * s, min((maxx + 1) * s, w), min((maxy + 1) * s, h)))
    return out


def order_rows(boxes, row_tol=0.35):
    """按行（y 中心）再按列（x 中心）排序；返回从上到下、每行从左到右。"""
    if not boxes:
        return []
    boxes = sorted(boxes, key=lambda b: (b[1] + b[3]) * 0.5)
    rows = []
    for b in boxes:
        cy = (b[1] + b[3]) * 0.5
        placed = False
        for row in rows:
            rcy = sum((x[1] + x[3]) * 0.5 for x in row) / len(row)
            rh = sum(x[3] - x[1] for x in row) / len(row)
            if abs(cy - rcy) <= max(row_tol * rh, (b[3] - b[1]) * 0.6):
                row.append(b); placed = True; break
        if not placed:
            rows.append([b])
    rows.sort(key=lambda row: sum((x[1] + x[3]) * 0.5 for x in row) / len(row))
    ordered = []
    for row in rows:
        row.sort(key=lambda b: (b[0] + b[2]) * 0.5)
        ordered.extend(row)
    return ordered


def resize_premultiplied(rgba, size):
    arr = np.asarray(rgba).astype(np.float32) / 255.0
    alpha = arr[..., 3]
    chans = []
    for c in range(3):
        prem = arr[..., c] * alpha
        chans.append(np.asarray(Image.fromarray(prem, mode='F').resize(size, Image.LANCZOS)))
    a_out = np.clip(np.asarray(Image.fromarray(alpha, mode='F').resize(size, Image.LANCZOS)), 0.0, 1.0)
    out = np.zeros((size[1], size[0], 4), dtype=np.uint8)
    for c in range(3):
        with np.errstate(divide='ignore', invalid='ignore'):
            val = np.where(a_out > 1e-4, chans[c] / np.maximum(a_out, 1e-4), 0.0)
        out[..., c] = np.clip(val, 0.0, 1.0) * 255.0 + 0.5
    out[..., 3] = a_out * 255.0 + 0.5
    return Image.fromarray(out.astype(np.uint8), 'RGBA')


def remove_small_components(img, min_area=300):
    """移除 512 图标里来自相邻物品/背景残渣的孤立小块（保留主体与较大部件如琴弓、吊灯链）。"""
    a = np.asarray(img).copy()
    m = a[..., 3] > 24
    h, w = m.shape
    seen = np.zeros_like(m, dtype=bool)
    keep = np.zeros_like(m, dtype=bool)
    for y in range(h):
        for x in range(w):
            if not m[y, x] or seen[y, x]:
                continue
            q = deque([(y, x)]); seen[y, x] = True
            cells = []
            while q:
                cy, cx = q.popleft(); cells.append((cy, cx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and m[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True; q.append((ny, nx))
            if len(cells) >= min_area:
                for cy, cx in cells:
                    keep[cy, cx] = True
    # 只清掉小块；保留其周围半透明边缘不算（小块 alpha 置 0）
    a[~keep & m, 3] = 0
    return Image.fromarray(a, 'RGBA')


def extract_icon(rgba_full, bbox, size, inner, margin_crop=6):
    """按 bbox（全图坐标）+crop 边距抠出主体，裁到实际 alpha 包围盒，缩放居中到 size×size。"""
    h, w = rgba_full.shape[:2]
    x0 = max(0, bbox[0] - margin_crop); y0 = max(0, bbox[1] - margin_crop)
    x1 = min(w, bbox[2] + margin_crop); y1 = min(h, bbox[3] + margin_crop)
    sub = rgba_full[y0:y1, x0:x1]
    alpha = sub[..., 3]
    # 去孤立小噪点：只保留 alpha>16 的连通块中面积 >= 面积阈值(全图 1/400000) 的（简单用 bbox 压缩）
    mask = alpha > 16
    # 找 alpha>16 的最小包围盒（忽略零星 1~2px 噪点：要求该行/列至少 2 个像素）
    rows = np.where(mask.sum(axis=1) >= 2)[0]
    cols = np.where(mask.sum(axis=0) >= 2)[0]
    if rows.size == 0 or cols.size == 0:
        return None
    ya, yb = int(rows.min()), int(rows.max()) + 1
    xa, xb = int(cols.min()), int(cols.max()) + 1
    sub2 = sub[ya:yb, xa:xb]
    crop = Image.fromarray(np.clip(sub2, 0, 255).astype(np.uint8), 'RGBA')
    scale = inner / float(max(crop.width, crop.height))
    nw, nh = max(1, round(crop.width * scale)), max(1, round(crop.height * scale))
    small = resize_premultiplied(crop, (nw, nh))
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.alpha_composite(small, ((size - nw) // 2, (size - nh) // 2))
    return out, [x0 + xa, y0 + ya, x0 + xb, y0 + yb]


def process_item_sheet(tier, job_id):
    raw_path = JOB_ROOT / job_id / 'out' / 'img-00.png'
    raw = Image.open(raw_path).convert('RGBA')
    a = np.asarray(raw)
    green = green_mask(a)
    fg = ~green & (a[..., 3] > 0)
    boxes = order_rows(clusters(fg, s=4, dilate=13, min_area=40))
    items = ITEMS[tier]
    if len(boxes) != len(items):
        raise RuntimeError('%s 级图鉴合集聚类数 %d != 期望 %d：%s' % (tier, len(boxes), len(items), boxes))
    rgba = a.astype(np.float32)
    rgba[..., 3] = np.where(green, 0.0, rgba[..., 3])
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    maxrb = np.maximum(r, b)
    rgba[..., 1] = np.where((~green) & (g > maxrb), maxrb, g)
    out_dir = GAME / 'assets' / 'ui' / 'valuables' / 'items'
    source_sha = hashlib.sha256(raw_path.read_bytes()).hexdigest()
    results = []
    for idx, (item_id, box) in enumerate(zip(items, boxes)):
        extracted = extract_icon(rgba, box, ITEM_SIZE, ITEM_INNER)
        if extracted is None:
            raise RuntimeError('空物品：' + item_id)
        icon, used_box = extracted
        icon = remove_small_components(icon, 300)
        out_path = out_dir / (item_id + '.png')
        rec = {
            'id': item_id, 'tier': tier, 'sheet_job_id': job_id, 'sheet_index': 0,
            'source_file': 'out/img-00.png', 'source_sha256': source_sha,
            'sheet_bbox': box, 'used_bbox': used_box, 'final_size': [ITEM_SIZE, ITEM_SIZE],
            'image': 'res://assets/ui/valuables/items/' + item_id + '.png',
        }
        if WRITE:
            out_dir.mkdir(parents=True, exist_ok=True)
            icon.save(out_path)
            rec['sha256'] = hashlib.sha256(out_path.read_bytes()).hexdigest()
        results.append(rec)
    return results


def process_skill_sheet():
    raw_path = JOB_ROOT / SKILL_JOB / 'out' / 'img-00.png'
    raw = Image.open(raw_path).convert('RGBA')
    a = np.asarray(raw)
    green = green_mask(a)
    white = white_mask(a)
    bg = border_flood(green | white)
    rgba = a.astype(np.float32)
    rgba[..., 3] = np.where(bg, 0.0, rgba[..., 3])
    fg = ~bg & (a[..., 3] > 0)
    boxes = clusters(fg, s=4, dilate=9, min_area=80)
    # 技能图标：按 x 中心从左到右
    boxes = sorted(boxes, key=lambda b: (b[0] + b[2]) * 0.5)
    if len(boxes) != len(SKILL_IDS):
        raise RuntimeError('技能图标聚类数 %d != 期望 %d：%s' % (len(boxes), len(SKILL_IDS), boxes))
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    rgba[..., 0] = np.where(bg, 0.0, r)
    rgba[..., 1] = np.where(bg | (g > np.maximum(r, b)), np.minimum(g, np.maximum(r, b)), g) if False else np.where(bg, 0.0, np.where(g > np.maximum(r, b), np.maximum(r, b), g))
    out_dir = GAME / 'assets' / 'ui' / 'char_skill_assets' / 'riot'
    source_sha = hashlib.sha256(raw_path.read_bytes()).hexdigest()
    results = []
    for idx, (skill_id, box) in enumerate(zip(SKILL_IDS, boxes)):
        extracted = extract_icon(rgba, box, SKILL_SIZE, SKILL_INNER)
        if extracted is None:
            raise RuntimeError('空技能图标：' + skill_id)
        icon, used_box = extracted
        icon_path = out_dir / (skill_id + '.png')
        rec = {
            'id': skill_id, 'job_id': SKILL_JOB, 'index': 0,
            'source_file': 'out/img-00.png', 'source_sha256': source_sha,
            'sheet_bbox': box, 'used_bbox': used_box, 'final_size': [SKILL_SIZE, SKILL_SIZE],
            'path': 'res://assets/ui/char_skill_assets/riot/' + skill_id + '.png',
        }
        if WRITE:
            out_dir.mkdir(parents=True, exist_ok=True)
            icon.save(icon_path)
            rec['sha256'] = hashlib.sha256(icon_path.read_bytes()).hexdigest()
        results.append(rec)
    return results


def main():
    all_items = []
    for tier, job_id in SHEET_JOBS.items():
        res = process_item_sheet(tier, job_id)
        all_items.extend(res)
        print('sheet', tier, 'clusters=', len(res), 'boxes=', [r['sheet_bbox'] for r in res])
    skills = process_skill_sheet()
    print('skill icons:', [(s['id'], s['sheet_bbox']) for s in skills])
    if not WRITE:
        print('DRY-RUN（加 --write 才写盘）')
        return
    prov = {'schema_version': 1, 'items': all_items, 'skill_icons': skills}
    print(json.dumps({'items': len(all_items), 'skills': len(skills)}, ensure_ascii=False))
    out = GAME / 'tools' / 'mapgen' / 'riot_art_provenance_items.json'
    out.write_text(json.dumps(prov, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
