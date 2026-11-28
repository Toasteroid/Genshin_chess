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
            # 去掉每格透明边再 fit 到 32×32：否则相邻格之间会留下 2~4px 的透明缝
            bbox = cell.getchannel('A').getbbox()
            if bbox:
                cell = cell.crop(bbox)
            # 横向/转角件必须铺满整格，否则相邻格会留下透明缝；细立柱保持比例居中
            if cell.width >= cell.height * 0.6:
                cell = cell.resize((32, 32), Image.Resampling.LANCZOS)
                canvas = cell
            else:
                cell.thumbnail((32, 32), Image.Resampling.LANCZOS)
                canvas = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
                canvas.alpha_composite(cell, ((32 - cell.width) // 2, (32 - cell.height) // 2))
            # 去掉 1px 外轮廓再铺满：相邻格的黑边不会叠成一条缝
            canvas = canvas.crop((1, 1, 31, 31)).resize((32, 32), Image.Resampling.LANCZOS)
            canvas.save(os.path.join(outdir, 'r%dc%d.png' % (row, col)))
    print(series, 'cut', cw, ch)
