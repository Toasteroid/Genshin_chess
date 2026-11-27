#!/usr/bin/env python3
"""把「黑底不透明」的 PNG 背景改成透明（只处理与边缘连通的近黑像素，内部阴影不受影响）。

用法：
  python strip_black_background.py <目录或 png> [--apply]
默认 dry-run，只报告会处理多少张；加 --apply 才写回文件。
"""
import os
import sys
from collections import deque
from PIL import Image


def strip(path):
    im = Image.open(path).convert('RGBA')
    w, h = im.size
    px = im.load()

    def is_bg(x, y):
        r, g, b, a = px[x, y]
        return a > 96 and r < 36 and g < 36 and b < 36

    seen = [[False] * h for _ in range(w)]
    queue = deque()
    for x in range(w):
        for y in (0, h - 1):
            if is_bg(x, y) and not seen[x][y]:
                seen[x][y] = True
                queue.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if is_bg(x, y) and not seen[x][y]:
                seen[x][y] = True
                queue.append((x, y))
    changed = 0
    while queue:
        x, y = queue.popleft()
        px[x, y] = (0, 0, 0, 0)
        changed += 1
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny] and is_bg(nx, ny):
                seen[nx][ny] = True
                queue.append((nx, ny))
    return im, changed


def main():
    args = [a for a in sys.argv[1:] if a != '--apply']
    apply = '--apply' in sys.argv[1:]
    if not args:
        print('用法：python strip_black_background.py <目录或 png> [--apply]')
        return 1
    targets = []
    for target in args:
        if os.path.isdir(target):
            for root, _, names in os.walk(target):
                targets.extend(os.path.join(root, n) for n in names if n.lower().endswith('.png'))
        else:
            targets.append(target)
    processed = 0
    for path in targets:
        try:
            im, changed = strip(path)
        except Exception as error:
            print('跳过', path, error)
            continue
        if changed <= 0:
            continue
        processed += 1
        print(('处理 ' if apply else '将处理 ') + path + '（' + str(changed) + ' 像素）')
        if apply:
            im.save(path)
    print(('已处理 ' if apply else 'dry-run：将处理 ') + str(processed) + ' 张')
    return 0


if __name__ == '__main__':
    sys.exit(main())
