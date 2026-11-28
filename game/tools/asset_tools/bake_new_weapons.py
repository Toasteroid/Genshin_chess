# 把新增武器/子弹裁掉透明边并统一烘焙成 32x32（与现有武器同一口径）。
# 源文件保留；输出到 assets/equipment/baked/ 与 assets/projectile/baked/。
from PIL import Image
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC_MELEE = os.path.join(ROOT, 'assets', 'equipment', 'weaponmelee')
SRC_RANGED = os.path.join(ROOT, 'assets', 'equipment', 'weaponranged')
SRC_PROJ = os.path.join(ROOT, 'assets', 'projectile')
OUT_MELEE = os.path.join(ROOT, 'assets', 'equipment', 'baked', 'weaponmelee')
OUT_RANGED = os.path.join(ROOT, 'assets', 'equipment', 'baked', 'weaponranged')
OUT_PROJ = os.path.join(ROOT, 'assets', 'projectile', 'baked')
for d in (OUT_MELEE, OUT_RANGED, OUT_PROJ):
    os.makedirs(d, exist_ok=True)

# name: (source subdir, output subdir, rotate_clockwise_degrees)
WEAPONS = {
    'Chosen_Katana': (SRC_MELEE, OUT_MELEE, 0),
    'Chosen_Arashi': (SRC_RANGED, OUT_RANGED, 0),
    'Chosen_Darkclaw': (SRC_RANGED, OUT_RANGED, 0),
    'Chosen_Darklance': (SRC_RANGED, OUT_RANGED, 0),
    'Chosen_DisruptorRifle': (SRC_RANGED, OUT_RANGED, 0),
    'fatui_inscribed_katana': (SRC_MELEE, OUT_MELEE, 45),
    'fatui_inscribed_lance': (SRC_MELEE, OUT_MELEE, 45),
    'fatui_inscribed_reaper': (SRC_MELEE, OUT_MELEE, 0),
    'fatui_inscribed_sword': (SRC_MELEE, OUT_MELEE, 45),
    'fatui_inscribed_sword2': (SRC_MELEE, OUT_MELEE, 45),
    'fatui_inscribed_lasergun': (SRC_RANGED, OUT_RANGED, 0),
}
BULLETS = {
    'Bullet_Chosen_Big': SRC_PROJ,
    'Bullet_Chosen_Shotgun': SRC_PROJ,
    'Bullet_Chosen_Small': SRC_PROJ,
    'inscribed_bullet': SRC_PROJ,
}


def alpha_trim(im: Image.Image) -> Image.Image:
    im = im.convert('RGBA')
    # Chosen 系列有 alpha=3 的黑底，阈值以下直接清成透明
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a <= 8:
                px[x, y] = (0, 0, 0, 0)
    bbox = im.getchannel('A').getbbox()
    return im.crop(bbox) if bbox else im


def bake(src: str, dst: str, rotate_cw: int = 0) -> None:
    im = alpha_trim(Image.open(src))
    if rotate_cw:
        # PIL rotate 正角为逆时针；屏幕坐标顺时针用负角
        im = im.rotate(-rotate_cw, expand=True, resample=Image.Resampling.BICUBIC)
        im = alpha_trim(im)
    im.thumbnail((32, 32), Image.Resampling.LANCZOS)
    canvas = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    canvas.alpha_composite(im, ((32 - im.width) // 2, (32 - im.height) // 2))
    canvas.save(dst)
    print('baked', os.path.basename(dst), canvas.size)


for name, (src_dir, out_dir, rot) in WEAPONS.items():
    bake(os.path.join(src_dir, name + '.png'), os.path.join(out_dir, name.lower() + '.png'), rot)
for name, src_dir in BULLETS.items():
    bake(os.path.join(src_dir, name + '.png'), os.path.join(OUT_PROJ, name.lower() + '.png'), 0)
