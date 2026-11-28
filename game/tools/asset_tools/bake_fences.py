# 4x4 栅栏组合图 → 每格 160px → 32x32，输出 assets/ui/fence/<series>/rXcY.png
from PIL import Image
import os, glob, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'assets', 'fences')
OUT = os.path.join(ROOT, 'assets', 'ui', 'fence')
os.makedirs(OUT, exist_ok=True)

def series_name(name):
    return re.sub(r'[^A-Za-z0-9]+', '_', os.path.splitext(name)[0]).strip('_')

for path in sorted(glob.glob(os.path.join(SRC, '*.png'))):
    im = Image.open(path).convert('RGBA')
    if im.width % 4 or im.height % 4:
        print('skip non-4x4', path, im.size); continue
    cw, ch = im.width // 4, im.height // 4
    series = series_name(os.path.basename(path))
    outdir = os.path.join(OUT, series)
    os.makedirs(outdir, exist_ok=True)
    for row in range(4):
        for col in range(4):
            cell = im.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))
            # 关键：同一组 16 格必须使用**同一个裁切框**，否则每格独立居中/裁边
            # 会把连接用的柱子/横杆挪到不同位置，转角就接不上。
            inset = 10
            cell = cell.crop((inset, inset, cw - inset, ch - inset))
            cell = cell.resize((32, 32), Image.Resampling.LANCZOS)
            # 统一裁掉每格 2px 的外轮廓：相邻两格不会各自保留一条黑边
            cell = cell.crop((2, 2, 30, 30)).resize((32, 32), Image.Resampling.LANCZOS)
            cell.save(os.path.join(outdir, 'r%dc%d.png' % (row, col)))
    print(series, 'cut', cw, ch)
