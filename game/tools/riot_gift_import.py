# game/tools/riot_gift_import.py
# 第六章礼盒 A–E：game_material 整图生成（人工验收）后的本地免费后处理：
#   抠除背景（绿幕/白底；C/D/E 生成图背景未完全按绿幕要求，由用户 2027-01-01 验收同意本地抠除）
#   → 取 alpha 包围盒 → 预乘 Lanczos 缩放并居中到 128×128 透明图标（内含主体约 116px）。
# 不重绘、不改主体；仅抠像、裁剪、缩放。
# 用法：python game/tools/riot_gift_import.py [--write]
import sys
import json
import hashlib
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
GAME = HERE.parent
JOBS = {
    'A': 'imycg52n75e5790',
    'B': 'imycg52ne4f0374',
    'C': 'imycg52nk292519',
    'D': 'imycg52nq4154bf',
    'E': 'imycg52nw2062e5',
}
JOB_ROOT = Path(r'C:\Users\DELL\.dsh\game-material-master\image-jobs')
OUT_DIR = GAME / 'assets' / 'ui' / 'valuables'
WRITE = '--write' in sys.argv
SIZE = 128
INNER = 116


def is_green(a: np.ndarray) -> np.ndarray:
    r, g, b = a[..., 0].astype(np.int16), a[..., 1].astype(np.int16), a[..., 2].astype(np.int16)
    return (g > r + 25) & (g > b + 25) & (g > 70)


def is_white(a: np.ndarray) -> np.ndarray:
    r, g, b = a[..., 0].astype(np.int16), a[..., 1].astype(np.int16), a[..., 2].astype(np.int16)
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    return (mn >= 238) & ((mx - mn) <= 22)


def border_flood(candidate: np.ndarray) -> np.ndarray:
    h, w = candidate.shape
    out = np.zeros_like(candidate, dtype=bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if candidate[y, x] and not out[y, x]:
                out[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if candidate[y, x] and not out[y, x]:
                out[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and candidate[ny, nx] and not out[ny, nx]:
                out[ny, nx] = True
                q.append((ny, nx))
    return out


def resize_premultiplied(rgba: Image.Image, size):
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


def process(tier: str, job_id: str):
    raw_path = JOB_ROOT / job_id / 'out' / 'img-00.png'
    raw = Image.open(raw_path).convert('RGBA')
    a = np.asarray(raw)
    rgb = a[..., :3]
    green = is_green(a)
    white = is_white(a)
    flood = border_flood(green | white)
    bg = flood
    rgba = a.astype(np.float32)
    rgba[..., 3] = np.where(bg, 0.0, rgba[..., 3])
    # 去掉任何仍残留的纯绿（被主体包围的小绿块），并 despill 绿边
    enclosed_green = green & ~bg
    rgba[..., 3] = np.where(enclosed_green, 0.0, rgba[..., 3])
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    maxrb = np.maximum(r, b)
    rgba[..., 1] = np.where((~bg) & (~enclosed_green) & (g > maxrb), maxrb, g)
    alpha = rgba[..., 3]
    # 只保留最大连通主体（去掉背景残渣/边缘孤立像素），再取包围盒
    solid = alpha > 16
    h, w = solid.shape
    seen = np.zeros_like(solid, dtype=bool)
    best_size = 0
    best_bbox = None
    for sy in range(h):
        row = np.where(solid[sy] & ~seen[sy])[0]
        for sx in row:
            if seen[sy, sx]:
                continue
            q = deque([(int(sy), int(sx))])
            seen[sy, sx] = True
            cnt = 0
            minx = maxx = int(sx); miny = maxy = int(sy)
            while q:
                cy, cx = q.popleft()
                cnt += 1
                if cx < minx: minx = cx
                if cx > maxx: maxx = cx
                if cy < miny: miny = cy
                if cy > maxy: maxy = cy
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and solid[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            if cnt > best_size:
                best_size = cnt
                best_bbox = (minx, miny, maxx + 1, maxy + 1)
    if best_bbox is None:
        raise RuntimeError('全透明：' + tier)
    x0, y0, x1, y1 = best_bbox
    # 主体外区域 alpha 清零（保留主体内部半透明边缘）
    keep = np.zeros_like(solid, dtype=bool)
    # 标记最大连通域（重新走一遍 BFS 太慢；用包围盒外全清 + 内部小岛保留亦可，这里直接按 alpha>16 仅在主体框内）
    inside = np.zeros_like(solid, dtype=bool)
    inside[y0:y1, x0:x1] = True
    rgba[..., 3] = np.where(inside, rgba[..., 3], 0.0)
    crop = Image.fromarray(np.clip(rgba[y0:y1, x0:x1], 0, 255).astype(np.uint8), 'RGBA')
    scale = INNER / float(max(crop.width, crop.height))
    nw, nh = max(1, round(crop.width * scale)), max(1, round(crop.height * scale))
    small = resize_premultiplied(crop, (nw, nh))
    out = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    out.alpha_composite(small, ((SIZE - nw) // 2, (SIZE - nh) // 2))
    out_path = OUT_DIR / ('gift_' + tier + '.png')
    source_sha = hashlib.sha256(raw_path.read_bytes()).hexdigest()
    result = {
        'tier': tier, 'job_id': job_id, 'index': 0,
        'source_file': 'out/img-00.png',
        'source_sha256': source_sha,
        'background_removed': 'green+white_border_flood' if tier != 'A' and tier != 'B' else 'green_border_flood',
        'crop_bbox': [x0, y0, x1, y1],
        'final_size': [SIZE, SIZE],
        'path': 'res://assets/ui/valuables/gift_' + tier + '.png',
    }
    if WRITE:
        OUT_DIR.mkdir(parents=True, exist_ok=True)
        out.save(out_path)
        result['sha256'] = hashlib.sha256(out_path.read_bytes()).hexdigest()
    return result


def main():
    results = []
    for tier, job_id in JOBS.items():
        res = process(tier, job_id)
        results.append(res)
        print(tier, res.get('sha256', '(dry)'), res['background_removed'], res['crop_bbox'])
    if not WRITE:
        print('DRY-RUN（加 --write 才写盘）')
    else:
        print(json.dumps(results, ensure_ascii=False))


if __name__ == '__main__':
    main()
