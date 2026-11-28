# 栅栏 4×4 → 32×32 连接变体。
# 不再猜测 4×4 的 mask 排列：用「横向直段 + 右端件」作为基础，
# 按 N/E/S/W 旋转/叠加，生成 16 个真正连续的连接件。
from PIL import Image
import os, glob, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'assets', 'fences')
OUT = os.path.join(ROOT, 'assets', 'ui', 'fence')
os.makedirs(OUT, exist_ok=True)
CELL = 32

def norm(cell):
    cell = cell.convert('RGBA')
    bbox = cell.getchannel('A').getbbox()
    if bbox: cell = cell.crop(bbox)
    if cell.width >= cell.height * 0.6:
        return cell.resize((CELL, CELL), Image.Resampling.LANCZOS)
    cell.thumbnail((CELL, CELL), Image.Resampling.LANCZOS)
    canvas = Image.new('RGBA', (CELL, CELL), (0, 0, 0, 0))
    canvas.alpha_composite(cell, ((CELL - cell.width) // 2, (CELL - cell.height) // 2))
    return canvas

def rot(im, cw):
    return im.rotate(-90 * cw, expand=False, resample=Image.Resampling.BICUBIC)

def series_name(name):
    return re.sub(r'[^A-Za-z0-9]+', '_', os.path.splitext(name)[0]).strip('_')

for path in sorted(glob.glob(os.path.join(SRC, '*.png'))):
    src = Image.open(path).convert('RGBA')
    if src.width % 4 or src.height % 4:
        print('skip', path); continue
    cw, ch = src.width // 4, src.height // 4
    def tile(r, c):
        return norm(src.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)))
    straight_h = tile(1, 2)   # 横向直段
    end_e = tile(3, 2)        # 右端（左柱 + 右横杆）
    post = tile(3, 0)         # 单柱
    pieces = {
        'E': end_e,
        'W': rot(end_e, 2),
        'S': rot(end_e, 1),
        'N': rot(end_e, 3),
        'H': straight_h,
        'V': rot(straight_h, 1),
        'P': post,
    }
    outdir = os.path.join(OUT, series_name(os.path.basename(path)))
    os.makedirs(outdir, exist_ok=True)
    # mask: N=1 E=2 S=4 W=8；用方向件叠加，角落同时有两条边
    for mask in range(16):
        canvas = Image.new('RGBA', (CELL, CELL), (0, 0, 0, 0))
        if mask == 0:
            canvas.alpha_composite(pieces['P'])
        else:
            e = bool(mask & 2); w = bool(mask & 8); n = bool(mask & 1); s = bool(mask & 4)
            if e and w: canvas.alpha_composite(pieces['H'])
            elif e: canvas.alpha_composite(pieces['E'])
            elif w: canvas.alpha_composite(pieces['W'])
            if n and s: canvas.alpha_composite(pieces['V'])
            elif s: canvas.alpha_composite(pieces['S'])
            elif n: canvas.alpha_composite(pieces['N'])
        # 文件名仍是墙的 rXcY，自动连接代码无需改
        row = 3 - (mask // 4)
        col = mask % 4
        canvas.save(os.path.join(outdir, 'r%dc%d.png' % (row, col)))
    print(series_name(os.path.basename(path)), 'procedural 16')
